module BoardStore exposing (apply, preview, timestamp, validDate, validOffset, validTimestamp, validateOpportunity, validatePending, validateProcess, validateTemplate)

import Activity
import Dict exposing (Dict)
import Domain exposing (..)
import Set exposing (Set)
import Time
import Url
import WorkDate
import WorkPlan


titleLimit : Int
titleLimit =
    90


textLimit : Int
textLimit =
    2000


contextLimit : Int
contextLimit =
    240


offsetLimit : Float
offsetLimit =
    0.32


type alias Offset =
    { dx : Float, dy : Float }


cornerOffset : Float
cornerOffset =
    0.3


initialVersion : Int
initialVersion =
    1



-- Every accepted command advances one board revision; rejected commands change nothing.


apply : User -> String -> Change -> Board -> Result String Board
apply actor now change board =
    let
        accept ( updated, impact ) =
            if impact == { releases = [], removed = [] } then
                Ok { updated | revision = board.revision + 1 }

            else
                Err "Este cambio requiere revisar y confirmar las reservas o los requisitos afectados."
    in
    case change of
        ConfirmImpact revision expected inner ->
            if actor /= UserOne then
                Err "Solo Rolo puede confirmar cambios que afectan reservas o requisitos."

            else if revision /= board.revision then
                Err "El tablero cambió. Revisa otra vez el impacto antes de confirmar."

            else
                preview actor now inner board
                    |> Result.andThen
                        (\( updated, actual ) ->
                            if actual == expected then
                                Ok { updated | revision = board.revision + 1 }

                            else
                                Err "El impacto cambió. Revisa los bloques afectados otra vez."
                        )

        _ ->
            preview actor now change board |> Result.andThen accept


preview : User -> String -> Change -> Board -> Result String ( Board, Impact )
preview actor now change board =
    if not (validTimestamp now) then
        Err "La fecha del servidor no es válida."

    else
        case change of
            ConfirmImpact _ _ _ ->
                Err "No se pueden anidar confirmaciones."

            _ ->
                changeBoard actor now change board
                    |> Result.andThen Activity.checkCopies
                    |> Result.andThen validatePendLinks
                    |> Result.andThen (checkClosedLinks board)
                    |> Result.map syncWorkOrder
                    |> Result.andThen (Activity.prepare now board)



-- Keep the full manual order, including archives; filtering never rewrites it.


syncWorkOrder : Board -> Board
syncWorkOrder board =
    let
        activity =
            board.activity

        retained =
            List.filter (\id -> Dict.member id (works board)) activity.workOrder

        added =
            Dict.keys (works board) |> List.filter (\id -> not (List.member id retained))
    in
    { board | activity = { activity | workOrder = retained ++ added } }


changeBoard : User -> String -> Change -> Board -> Result String Board
changeBoard actor now change board =
    case change of
        ConfirmImpact _ _ _ ->
            Err "Confirma el cambio desde el límite de la transacción."

        SetRequirements revision target requirements ->
            checkRevision revision board
                |> Result.andThen (\_ -> setRequirements actor now target requirements board)

        ConvertToWork revision reference link count ->
            checkRevision revision board
                |> Result.andThen (\_ -> convertToWork actor now reference link count board)

        ConvertToPending revision reference ->
            checkRevision revision board
                |> Result.andThen (\_ -> convertToPending actor now reference board)

        MoveWork revision reference steps ->
            checkRevision revision board
                |> Result.andThen (\_ -> moveWork actor reference steps board)

        WorkChange command ->
            case WorkDate.fromTimestamp now of
                Nothing ->
                    Err "No se pudo determinar la fecha civil."

                Just clock ->
                    let
                        context =
                            { actor =
                                if actor == UserOne then
                                    WorkPlan.Rolo

                                else
                                    WorkPlan.Dot
                            , links = workLinks board
                            , day = clock.day
                            , minute = clock.minute
                            , revision = board.revision
                            }

                        plan =
                            agenda board

                        result =
                            case command of
                                WorkPlan.ScheduleNext reference count ->
                                    Activity.earliest (ActivityRef reference.id) board
                                        |> Result.andThen (\limit -> WorkPlan.scheduleNext context limit reference count plan)

                                WorkPlan.Finish reference ->
                                    checkPrerequisites (ActivityRef reference.id) board
                                        |> Result.andThen (\_ -> WorkPlan.apply context command plan)

                                WorkPlan.ApplyOperations ops ->
                                    let
                                        finishRefs =
                                            List.filterMap
                                                (\op ->
                                                    case op of
                                                        WorkPlan.OpFinish reference ->
                                                            Just (ActivityRef reference.id)

                                                        _ ->
                                                            Nothing
                                                )
                                                ops
                                    in
                                    WorkPlan.apply context command plan
                                        |> Result.andThen
                                            (\updated ->
                                                let
                                                    updatedBoard =
                                                        setAgenda now updated board
                                                in
                                                List.foldl
                                                    (\reqRef acc -> Result.andThen (\_ -> checkPrerequisites reqRef updatedBoard) acc)
                                                    (Ok ())
                                                    finishRefs
                                                    |> Result.map (\_ -> updated)
                                            )

                                _ ->
                                    WorkPlan.apply context command plan
                    in
                    result
                        |> Result.andThen
                            (\updated ->
                                let
                                    collides id =
                                        Dict.member id board.activities && not (Dict.member id plan.works)
                                in
                                if List.any collides (Dict.keys updated.works) then
                                    Err "El ID de agenda ya pertenece a otra actividad."

                                else
                                    Ok (setAgenda now updated board)
                            )

        SetPendingLink reference link ->
            setPendingLink actor now reference link board

        SaveLinkedPending target fields move completionEdit link ->
            validatePending fields
                |> Result.andThen (\_ -> savePending actor now target fields move completionEdit board)
                |> Result.andThen
                    (\updated ->
                        let
                            id =
                                case target of
                                    Existing reference ->
                                        reference.id

                                    New ->
                                        Dict.keys (pendings updated) |> List.filter (\key -> not (Dict.member key (pendings board))) |> List.head |> Maybe.withDefault ""
                        in
                        case Dict.get id (pendings updated) of
                            Just pending ->
                                setPendingLink actor now { id = id, version = pending.version } link updated

                            Nothing ->
                                Err "No se encontró el pendiente guardado."
                    )

        SaveRelatedPending target fields move completionEdit opportunityFields ->
            validateOpportunity opportunityFields
                |> Result.andThen (\_ -> saveOpportunity actor now New opportunityFields board)
                |> Result.andThen
                    (\updated ->
                        case Dict.keys updated.opportunities |> List.filter (\key -> not (Dict.member key board.opportunities)) |> List.head of
                            Nothing ->
                                Err "No se encontró la oportunidad creada."

                            Just id ->
                                changeBoard actor now (SaveLinkedPending target fields move completionEdit (Just (WorkPlan.OpportunityLink id))) updated
                    )

        ReactivatePendingBox revision ->
            reactivateSection now revision PendingSection board

        ReactivateOpportunityBox revision ->
            reactivateSection now revision OpportunitySection board

        BoxOpportunity reference ->
            activeOpportunity reference board
                |> Result.map (\item -> { board | opportunities = Dict.insert item.id (touch now { item | location = InBox }) board.opportunities })

        BoxPending reference ->
            active reference (pendings board)
                |> Result.andThen
                    (\item ->
                        if pendingCompletion item.fields.content == Nothing || pendingIsComplete item.fields.content then
                            Err "Solo se pueden enviar tareas pendientes a Box."

                        else
                            Ok
                                (putPending (touch now { item | location = InBox }) board
                                    |> removeDailySlot item.id
                                )
                                |> Result.map (advancePendingOrder board)
                    )

        BoxWork reference ->
            boxWork now reference board

        ReactivateOpportunity reference ->
            current reference board.opportunities
                |> Result.andThen (reactivateItem now)
                |> Result.map (\item -> { board | opportunities = Dict.insert item.id item board.opportunities })

        ReactivatePending reference ->
            current reference (pendings board)
                |> Result.andThen (reactivateItem now)
                |> Result.map
                    (\item ->
                        (putPending item board)
                            |> normalizePending item.fields.owner
                    )
                |> Result.map (advancePendingOrder board)

        ReactivateWork reference ->
            reactivateWork now reference board

        ReactivateAll revision ->
            if revision /= board.revision then
                Err "El tablero cambió. Revisa Box antes de reactivar todos."

            else
                Ok
                    { board
                        | opportunities = Dict.map (\_ -> reactivateIfBoxed now) board.opportunities
                        , activities = Dict.map (\_ -> reactivateActivityIfBoxed now) board.activities
                    }
                    |> Result.map normalizeAllPending
                    |> Result.map (advancePendingOrder board)

        SaveOpportunity target fields ->
            validateOpportunity fields
                |> Result.andThen (\_ -> saveOpportunity actor now target fields board)

        MoveOpportunity reference placement ->
            if validOffset placement.dx && validOffset placement.dy then
                current reference board.opportunities
                    |> Result.map
                        (\item ->
                            let
                                fields =
                                    item.fields

                                moved =
                                    { item | fields = { fields | x = placement.x, z = placement.y }, dx = placement.dx, dy = placement.dy }
                            in
                            { board | opportunities = Dict.insert item.id (touch now moved) board.opportunities }
                        )

            else
                Err "El desplazamiento debe estar entre -0.32 y 0.32."

        ValidateOpportunity reference ->
            validateProposal actor now reference board

        ConfirmOpportunity reference ->
            confirmOpportunity actor now reference board

        RemoveOpportunity reference ->
            changeOpportunity now reference (\item -> { item | status = DiscardedOpportunity, review = Reviewed }) board

        RestoreOpportunity reference ->
            current reference board.opportunities
                |> Result.andThen
                    (\item ->
                        if item.location == OnBoard && opportunityDiscarded item then
                            Ok { board | opportunities = Dict.insert item.id (touch now { item | status = ActiveOpportunity NoCompletionProposal }) board.opportunities }

                        else
                            Err "Solo se pueden restaurar oportunidades descartadas."
                    )

        SuggestCompletion reference proposal ->
            if actor == UserTwo then
                changeOpportunity now reference (\item -> { item | status = ActiveOpportunity proposal }) board

            else
                Err "Solo Dot puede sugerir candidatos a completado."

        CompleteOpportunity reference ->
            if actor == UserOne then
                changeOpportunity now reference (\item -> { item | status = CompletedOpportunity, review = Reviewed }) board

            else
                Err "Solo Rolo puede completar oportunidades."

        PurgeOpportunity reference ->
            purgeOpportunity actor reference board

        SavePending target fields move completionEdit ->
            validatePending fields
                |> Result.andThen (\_ -> savePending actor now target fields move completionEdit board)

        MovePending reference shift ->
            movePending now reference shift board

        MovePendingToPosition reference expectedOrderRevision targetPos ->
            movePendingToPosition now reference expectedOrderRevision targetPos board

        AssignDailySlot reference day hour ->
            assignDailySlot reference day hour board

        ClearDailySlot reference ->
            clearDailySlot reference board

        PurgeOldCompleted owner ->
            purgeOldCompleted now owner board

        TogglePending reference ->
            togglePending actor now reference board

        RejectPendingCompletion reference ->
            rejectPendingCompletion actor now reference board

        ConfirmPending reference ->
            confirmPending actor reference board

        RemovePending reference ->
            discardPending now reference board

        RestorePending reference ->
            restorePending actor now reference board

        PurgePending reference ->
            purgePending reference board

        PurgeCompleted owner reference ->
            purgeCompleted owner reference board

        PurgeAllCompleted owner references ->
            purgeAllCompleted owner references board

        PurgeSeparator reference ->
            purgeSeparator reference board

        CreateProcess fields ->
            validateProcess fields
                |> Result.andThen (\_ -> createProcess actor now fields board)

        CompleteProcess reference ->
            completeProcess actor now reference board

        PurgeProcess reference ->
            purgeProcess actor reference board

        SaveProcessTemplate target fields ->
            saveTemplate actor now target fields board

        DeleteProcessTemplate reference ->
            deleteTemplate actor reference board


checkRevision : Int -> Board -> Result String ()
checkRevision revision board =
    if revision == board.revision then
        Ok ()

    else
        Err "El tablero cambió. Vuelve a revisar esta operación."


setRequirements : User -> String -> ActivityTarget -> List ActivityRef -> Board -> Result String Board
setRequirements actor now target requirements board =
    if not (List.all (Activity.exists board) requirements) then
        Err "Uno de los requisitos ya no existe."

    else
        setCheckedReqs actor now target requirements board


setCheckedReqs : User -> String -> ActivityTarget -> List ActivityRef -> Board -> Result String Board
setCheckedReqs actor now target requirements board =
    let
        save source updated =
            let
                activity =
                    updated.activity
            in
            { updated | activity = { activity | requirements = List.filter (\edge -> edge.dependent /= source) activity.requirements ++ List.map (Requirement source) requirements } }
    in
    case target of
        PendingTarget reference ->
            active reference (pendings board)
                |> Result.andThen
                    (\item ->
                        if pendingCompletion item.fields.content == Nothing then
                            Err "Un separador no puede tener requisitos."

                        else
                            Ok (save (ActivityRef item.id) (putPending (touch now item) board))
                    )

        WorkTarget reference ->
            current reference (works board)
                |> Result.andThen
                    (\work ->
                        if actor /= UserOne || work.status /= WorkPlan.Open then
                            Err "Solo Rolo puede editar los requisitos de un trabajo abierto."

                        else
                            Ok (save (ActivityRef work.id) (putWork now { work | version = work.version + 1 } board))
                    )


convertToWork : User -> String -> Ref -> WorkPlan.Link -> Int -> Board -> Result String Board
convertToWork actor now reference link count board =
    active reference board.activities
        |> Result.andThen
            (\item ->
                case item.modalidad of
                    Simple previous ->
                        if (actor /= UserOne && actor /= UserTwo) || item.owner /= Rolando || item.status /= Approved then
                            Err "Solo se puede convertir un pendiente aprobado y sin completar de Rolo."

                        else if previous /= Nothing && previous /= Just link then
                            Err "El trabajo debe conservar la relación del pendiente."

                        else if not (List.any (\snapshot -> snapshot.link == link) (workLinks board)) then
                            Err "La relación seleccionada ya no existe."

                        else
                            let
                                nextStatus =
                                    if actor == UserTwo then
                                        AwaitingApproval UserOne

                                    else
                                        Approved
                            in
                            WorkPlan.initBlocks item.id count
                                |> Result.map
                                    (\blocks ->
                                        { board | activities = Dict.insert item.id (touch now { item | modalidad = Trabajo link blocks, status = nextStatus }) board.activities }
                                            |> removeDailySlot item.id
                                            |> normalizePending Rolando
                                            |> advancePendingOrder board
                                    )

                    _ ->
                        Err "Solo una actividad simple puede convertirse en trabajo."
            )


convertToPending : User -> String -> Ref -> Board -> Result String Board
convertToPending actor now reference board =
    active reference board.activities
        |> Result.andThen
            (\item ->
                case item.modalidad of
                    Trabajo link blocks ->
                        let
                            hasHistory =
                                List.any
                                    (\block ->
                                        case block.state of
                                            WorkPlan.Started _ _ ->
                                                True

                                            WorkPlan.Realized _ _ ->
                                                True

                                            _ ->
                                                False
                                    )
                                    blocks
                        in
                        if (actor /= UserOne && actor /= UserTwo) || (item.status /= Approved && item.status /= AwaitingApproval UserOne) then
                            Err "Solo se puede convertir un trabajo abierto en pendiente."

                        else if hasHistory then
                            Err "Un trabajo con bloques realizados no puede convertirse en pendiente."

                        else
                            let
                                position =
                                    List.length (orderedPending item.owner board)

                                nextStatus =
                                    if actor == UserTwo then
                                        AwaitingApproval UserOne

                                    else
                                        Approved

                                converted =
                                    touch now { item | modalidad = Simple (Just link), status = nextStatus, position = position }
                            in
                            Ok ({ board | activities = Dict.insert item.id converted board.activities } |> advancePendingOrder board)

                    _ ->
                        Err "Solo un trabajo puede convertirse en pendiente."
            )


moveWork : User -> Ref -> Int -> Board -> Result String Board
moveWork actor reference steps board =
    current reference (works board)
        |> Result.andThen
            (\work ->
                if actor /= UserOne || work.status /= WorkPlan.Open then
                    Err "Solo Rolo puede ordenar trabajos abiertos."

                else
                    let
                        openIds =
                            Activity.orderedWorks board |> List.filter (\item -> item.status == WorkPlan.Open) |> List.map .id

                        index =
                            openIds |> List.indexedMap Tuple.pair |> List.filter (Tuple.second >> (==) work.id) |> List.head |> Maybe.map Tuple.first |> Maybe.withDefault 0

                        rest =
                            List.filter ((/=) work.id) openIds

                        destination =
                            clamp 0 (List.length rest) (index + steps)

                        ordered =
                            List.take destination rest ++ [ work.id ] ++ List.drop destination rest

                        replace id ( available, result ) =
                            if List.member id openIds then
                                case available of
                                    first :: tail ->
                                        ( tail, result ++ [ first ] )

                                    [] ->
                                        ( [], result ++ [ id ] )

                            else
                                ( available, result ++ [ id ] )

                        activity =
                            board.activity
                    in
                    Ok { board | activity = { activity | workOrder = List.foldl replace ( ordered, [] ) activity.workOrder |> Tuple.second } }
            )


pendingProcess : Pending -> Maybe String
pendingProcess item =
    case item.origin of
        Standalone ->
            Nothing

        ProcessTask processId _ ->
            Just processId


saveOpportunity : User -> String -> Target -> OpportunityFields -> Board -> Result String Board
saveOpportunity actor now target fields board =
    case target of
        Existing reference ->
            changeOpportunity now
                reference
                (\item ->
                    let
                        normalizedFields =
                            if actor == UserTwo then
                                { fields | proposed = item.fields.proposed || fields.proposed }

                            else
                                fields

                        offset =
                            if item.fields.x == normalizedFields.x && item.fields.z == normalizedFields.z then
                                Offset item.dx item.dy

                            else
                                nextOffset normalizedFields (Just item.id) board

                        nextReview =
                            if actor == UserTwo then
                                NeedsReview UserOne

                            else if actor == UserOne && not normalizedFields.proposed then
                                Reviewed

                            else
                                item.review
                    in
                    { item | fields = normalizedFields, dx = offset.dx, dy = offset.dy, review = nextReview }
                )
                board

        New ->
            let
                ( id, nextId ) =
                    freshId board

                normalizedFields =
                    if actor == UserTwo then
                        { fields | proposed = True }

                    else
                        fields

                initialReview =
                    if actor == UserOne then
                        Reviewed

                    else
                        NeedsReview UserOne

                offset =
                    nextOffset normalizedFields Nothing board

                item =
                    Opportunity id normalizedFields offset.dx offset.dy (ActiveOpportunity NoCompletionProposal) initialVersion now now initialReview OnBoard
            in
            Ok { board | opportunities = Dict.insert id item board.opportunities, nextId = nextId }


savePending : User -> String -> Target -> PendingFields -> PendingMove -> CompletionEdit -> Board -> Result String Board
savePending actor now target fields move completionEdit board =
    checkPendingMove move board
        |> Result.andThen
            (\_ ->
                case target of
                    Existing reference ->
                        active reference (pendings board)
                            |> Result.andThen (\item -> saveExistingPending actor now fields move completionEdit item board)

                    New ->
                        applyCompletionEdit actor completionEdit (withApproval actor fields)
                            |> Result.andThen
                                (\updatedFields ->
                                    checkCompletedMove move updatedFields.content
                                        |> Result.map
                                            (\_ ->
                                                let
                                                    ( id, nextId ) =
                                                        freshId board

                                                    item =
                                                        Pending id updatedFields False initialVersion now now (List.length (orderedPending updatedFields.owner board)) Standalone OnBoard

                                                    saved =
                                                        putPending item { board | nextId = nextId }
                                                in
                                                shiftIfRequested move item saved
                                            )
                                )
            )
        |> Result.map (advancePendingOrder board)


saveExistingPending : User -> String -> PendingFields -> PendingMove -> CompletionEdit -> Pending -> Board -> Result String Board
saveExistingPending actor now fields move completionEdit item board =
    if item.origin /= Standalone && pendingCompletion fields.content == Nothing then
        Err "Un pendiente vinculado a un proceso no se puede convertir en separador."

    else if pendingCompletion item.fields.content == Just Done && fields.owner /= item.fields.owner then
        Err "Reabre el pendiente antes de cambiar su responsable."

    else if pendingCompletion item.fields.content == Just Done && pendingCompletion fields.content == Nothing then
        Err "Reabre el pendiente antes de convertirlo en separador."

    else
        (if pendingCompletion item.fields.content /= Just Done && completionEdit == ChangeCompletion Done then
            checkPrerequisites (ActivityRef item.id) board

         else
            Ok ()
        )
            |> Result.andThen (\_ -> applyCompletionEdit actor completionEdit (editPendingFields actor fields item))
            |> Result.andThen
                (\updatedFields ->
                    checkCompletedMove move updatedFields.content
                        |> Result.map
                            (\_ ->
                                let
                                    edited =
                                        { item
                                            | fields = updatedFields
                                            , version = item.version + 1
                                            , updatedAt =
                                                if pendingCompletion item.fields.content == Just Done && pendingCompletion updatedFields.content == Just Done then
                                                    item.updatedAt

                                                else
                                                    now
                                            , position =
                                                if item.fields.owner /= updatedFields.owner || (pendingIsComplete item.fields.content && not (pendingIsComplete updatedFields.content)) then
                                                    List.length (orderedPending updatedFields.owner board)

                                                else
                                                    item.position
                                        }

                                    saved =
                                        (putPending edited board)
                                            |> updateDailySlotOnTransition now item.id item.fields.content updatedFields.content
                                            |> normalizePending item.fields.owner
                                            |> normalizePending updatedFields.owner
                                in
                                shiftIfRequested move edited saved
                            )
                )


checkCompletedMove : PendingMove -> PendingContent -> Result String ()
checkCompletedMove move content =
    case move of
        ShiftPosition shift ->
            if pendingIsComplete content && shift.steps /= 0 then
                Err "Reabre el pendiente completado antes de moverlo."

            else
                Ok ()

        KeepPosition ->
            Ok ()



-- The editor sets a desired value; saving Done must never acknowledge a review.


applyCompletionEdit : User -> CompletionEdit -> PendingFields -> Result String PendingFields
applyCompletionEdit actor completionEdit fields =
    case ( completionEdit, fields.content ) of
        ( KeepCompletion, _ ) ->
            Ok fields

        ( ChangeCompletion _, Separator _ ) ->
            Err "Un separador no tiene estado de completado."

        ( ChangeCompletion desired, PendingTask title status ) ->
            editCompletionStatus actor fields.owner desired status
                |> Result.map (\updated -> { fields | content = PendingTask title updated })


editCompletionStatus : User -> Owner -> Completion -> PendingStatus -> Result String PendingStatus
editCompletionStatus actor owner desired status =
    case desired of
        Todo ->
            Ok (reopenPendingStatus actor owner status)

        Done ->
            case status of
                AwaitingApproval _ ->
                    if mayCompleteUnapproved actor owner then
                        Ok (completedStatus actor owner)

                    else
                        Err "Primero debe aprobarse el pendiente antes de completarlo."

                Approved ->
                    Ok (completedStatus actor owner)

                _ ->
                    Ok status



-- Approval is assigned by the backend; submitted fields cannot grant it.


initialApproval : User -> Owner -> PendingStatus
initialApproval actor owner =
    case ( actor, owner ) of
        ( UserOne, Rolando ) ->
            Approved

        ( UserOne, Dot ) ->
            AwaitingApproval UserTwo

        ( UserTwo, Rolando ) ->
            AwaitingApproval UserOne

        ( UserTwo, Dot ) ->
            AwaitingApproval UserOne

        ( _, Others ) ->
            AwaitingApproval (otherUser actor)


withApproval : User -> PendingFields -> PendingFields
withApproval actor fields =
    case fields.content of
        PendingTask title _ ->
            { fields | content = PendingTask title (initialApproval actor fields.owner) }

        Separator _ ->
            fields


editPendingFields : User -> PendingFields -> Pending -> PendingFields
editPendingFields actor fields item =
    case ( fields.content, item.fields.content ) of
        ( PendingTask title _, PendingTask currentTitle status ) ->
            if fields.owner == item.fields.owner then
                let
                    nextStatus =
                        if actor == UserTwo && not (pendingIsComplete item.fields.content) && title /= currentTitle then
                            AwaitingApproval UserOne

                        else
                            status
                in
                { fields | content = PendingTask title nextStatus }

            else
                withApproval actor fields

        _ ->
            withApproval actor fields



-- Approval and completion are independent of Box; editing and ordering stay on board.


pendingAction : Ref -> Board -> Result String Pending
pendingAction reference board =
    current reference (pendings board)
        |> Result.andThen
            (\item ->
                if item.deleted then
                    Err "El registro está eliminado."

                else
                    Ok item
            )


checkPrerequisites : ActivityRef -> Board -> Result String ()
checkPrerequisites ref board =
    case Activity.unfinished ref board of
        [] ->
            Ok ()

        missing ->
            Err ("No se puede completar todavía. Completa primero: " ++ String.join ", " (List.map (Activity.title board) missing))


togglePending : User -> String -> Ref -> Board -> Result String Board
togglePending actor now reference board =
    pendingAction reference board
        |> Result.andThen
            (\item ->
                case item.fields.content of
                    Separator _ ->
                        Err "Un separador no se puede marcar como completado."

                    PendingTask title status ->
                        (if pendingCompletion item.fields.content == Just Todo then
                            checkPrerequisites (ActivityRef item.id) board

                         else
                            Ok ()
                        )
                            |> Result.andThen (\_ -> togglePendingStatus actor item.fields.owner status)
                            |> Result.map (\updated -> storePendingStatus now item title updated board)
            )


rejectPendingCompletion : User -> String -> Ref -> Board -> Result String Board
rejectPendingCompletion actor now reference board =
    pendingAction reference board
        |> Result.andThen
            (\item ->
                case item.fields.content of
                    PendingTask title (CompletedBy author (NeedsReview reviewer)) ->
                        if reviewer == actor && actor /= author then
                            Ok (storePendingStatus now item title (AwaitingApproval author) board)

                        else
                            Err "Solo el otro usuario pendiente de revisión puede rechazar este completado."

                    _ ->
                        Err "El pendiente ya no tiene un completado por revisar."
            )


togglePendingStatus : User -> Owner -> PendingStatus -> Result String PendingStatus
togglePendingStatus actor owner status =
    case status of
        AwaitingApproval _ ->
            if mayCompleteUnapproved actor owner then
                Ok (completedStatus actor owner)

            else
                Err "Primero debe aprobarse el pendiente antes de completarlo."

        Approved ->
            Ok (completedStatus actor owner)

        CompletedBy author review ->
            if review == NeedsReview actor then
                Ok (CompletedBy author Reviewed)

            else
                Ok (reopenPendingStatus actor owner status)

        LegacyCompleted ->
            Ok (reopenPendingStatus actor owner status)


completedStatus : User -> Owner -> PendingStatus
completedStatus actor owner =
    CompletedBy actor
        (if actor == UserOne && owner == Rolando then
            Reviewed

         else
            NeedsReview (otherUser actor)
        )


reopenPendingStatus : User -> Owner -> PendingStatus -> PendingStatus
reopenPendingStatus actor owner status =
    case status of
        CompletedBy author _ ->
            if actor == author then
                initialApproval actor owner

            else
                AwaitingApproval author

        LegacyCompleted ->
            initialApproval actor owner

        _ ->
            status


storePendingStatus : String -> Pending -> String -> PendingStatus -> Board -> Board
storePendingStatus now item title status board =
    let
        fields =
            item.fields

        content =
            PendingTask title status

        updated =
            touch now
                { item
                    | fields = { fields | content = content }
                    , position =
                        if item.location == OnBoard && pendingIsComplete fields.content && not (pendingIsComplete content) then
                            List.length (orderedPending fields.owner board)

                        else
                            item.position
                }
    in
    if item.location == InBox then
        -- Completion changes no Box position or location.
        (putPending updated board)
            |> updateDailySlotOnTransition now item.id fields.content content

    else
        (putPending updated board)
            |> updateDailySlotOnTransition now item.id fields.content content
            |> normalizePending fields.owner
            |> advancePendingOrder board


discardPending : String -> Ref -> Board -> Result String Board
discardPending now reference board =
    active reference (pendings board)
        |> Result.andThen
            (\item ->
                case item.fields.content of
                    Separator _ ->
                        Err "Los separadores se borran directamente; no se descartan."

                    PendingTask _ _ ->
                        Ok
                            (putPending (touch now { item | deleted = True }) board
                                |> removeDailySlot item.id
                                |> normalizePending item.fields.owner
                                |> advancePendingOrder board
                            )
            )


restorePending : User -> String -> Ref -> Board -> Result String Board
restorePending actor now reference board =
    onBoard reference (pendings board)
        |> Result.andThen
            (\item ->
                if item.deleted then
                    let
                        restored =
                            touch now
                                { item
                                    | deleted = False
                                    , fields =
                                        if item.origin /= Standalone && not (pendingIsComplete item.fields.content) then
                                            withApproval actor item.fields

                                        else
                                            item.fields
                                    , position =
                                        if pendingIsComplete item.fields.content then
                                            item.position

                                        else
                                            List.length (orderedPending item.fields.owner board)
                                }
                    in
                    Ok
                        ((putPending restored board)
                            |> advancePendingOrder board
                        )

                else
                    Err "El pendiente ya está activo."
            )


purgePending : Ref -> Board -> Result String Board
purgePending reference board =
    onBoard reference (pendings board)
        |> Result.andThen
            (\item ->
                if item.deleted then
                    Ok (removePendingItem item board)

                else
                    Err "Descarta el pendiente antes de borrarlo definitivamente."
            )


purgeCompleted : Owner -> Ref -> Board -> Result String Board
purgeCompleted owner reference board =
    active reference (pendings board)
        |> Result.andThen
            (\item ->
                if item.fields.owner /= owner || not (pendingIsComplete item.fields.content) then
                    Err "El pendiente no pertenece a los completados de este responsable."

                else
                    Ok (removePendingItem item board)
            )


purgeAllCompleted : Owner -> List Ref -> Board -> Result String Board
purgeAllCompleted owner references board =
    if List.isEmpty references then
        Err "No hay completados para borrar."

    else
        List.foldl
            (\reference result -> Result.andThen (purgeCompleted owner reference) result)
            (Ok board)
            references


purgeSeparator : Ref -> Board -> Result String Board
purgeSeparator reference board =
    onBoard reference (pendings board)
        |> Result.andThen
            (\item ->
                case item.fields.content of
                    Separator _ ->
                        Ok (removePendingItem item board)

                    PendingTask _ _ ->
                        Err "Esta acción solo puede borrar separadores."
            )


removePendingItem : Pending -> Board -> Board
removePendingItem item board =
    -- Keep nextId unchanged: deleting a record never makes its identifier reusable.
    { board | activities = Dict.remove item.id board.activities, pendingOrderRevision = board.pendingOrderRevision + 1 }
        |> removeDailySlot item.id
        |> normalizePending item.fields.owner


movePending : String -> Ref -> PendingShift -> Board -> Result String Board
movePending now reference shift board =
    active reference (pendings board)
        |> Result.andThen
            (\item ->
                if pendingIsComplete item.fields.content then
                    Err "Reabre el pendiente completado antes de moverlo."

                else
                    checkPendingMove (ShiftPosition shift) board
                        |> Result.map
                            (\_ ->
                                let
                                    moved =
                                        shiftPending item shift.steps board |> advancePendingOrder board
                                in
                                if moved.pendingOrderRevision == board.pendingOrderRevision then
                                    moved

                                else
                                    { moved | activities = Dict.update item.id (Maybe.map (touch now)) moved.activities }
                            )
            )


checkPendingMove : PendingMove -> Board -> Result String ()
checkPendingMove move board =
    case move of
        KeepPosition ->
            Ok ()

        ShiftPosition shift ->
            if shift.revision == board.pendingOrderRevision then
                Ok ()

            else
                Err "El orden de pendientes cambió. Revisa la lista antes de volver a mover el elemento."


shiftIfRequested : PendingMove -> Pending -> Board -> Board
shiftIfRequested move item board =
    case move of
        KeepPosition ->
            board

        ShiftPosition shift ->
            shiftPending item shift.steps board



-- Move IDs only; reindexing must never overwrite a neighbour's content or status.


shiftPending : Pending -> Int -> Board -> Board
shiftPending item steps board =
    let
        ids =
            visiblePending item.fields.owner board |> List.map .id

        position =
            ids |> List.indexedMap Tuple.pair |> List.filter (\( _, id ) -> id == item.id) |> List.head |> Maybe.map Tuple.first
    in
    case position of
        Nothing ->
            board

        Just previous ->
            let
                destination =
                    clamp 0 (List.length ids - 1) (previous - steps)

                remaining =
                    List.filter ((/=) item.id) ids
            in
            if destination == previous then
                board

            else
                setVisibleOrder item.fields.owner (List.take destination remaining ++ [ item.id ] ++ List.drop destination remaining) board



-- Replace visible slots only, leaving every boxed record in its reserved slot.


setVisibleOrder : Owner -> List String -> Board -> Board
setVisibleOrder owner visible board =
    let
        replace item ( remaining, result ) =
            if item.location == InBox then
                ( remaining, item.id :: result )

            else
                case remaining of
                    next :: rest ->
                        ( rest, next :: result )

                    [] ->
                        ( [], item.id :: result )

        ( _, reversed ) =
            List.foldl replace ( visible, [] ) (orderedPending owner board)
    in
    setPendingOrder (List.reverse reversed) board


reactivateItem : String -> { a | location : Location, version : Int, updatedAt : String } -> Result String { a | location : Location, version : Int, updatedAt : String }
reactivateItem now item =
    if item.location == InBox then
        Ok (reactivateIfBoxed now item)

    else
        Err "El elemento ya no está en Box."


reactivateIfBoxed : String -> { a | location : Location, version : Int, updatedAt : String } -> { a | location : Location, version : Int, updatedAt : String }
reactivateIfBoxed now item =
    if item.location == InBox then
        touch now { item | location = OnBoard }

    else
        item



reactivateActivityIfBoxed : String -> Actividad -> Actividad
reactivateActivityIfBoxed now item =
    if item.location == InBox then
        let
            updatedModalidad =
                case item.modalidad of
                    Trabajo link blocks ->
                        Trabajo link (ensureUnscheduledBlock item.id item.version blocks)

                    Cita link blocks ->
                        Cita link (ensureUnscheduledBlock item.id item.version blocks)

                    _ ->
                        item.modalidad
        in
        touch now { item | location = OnBoard, modalidad = updatedModalidad }

    else
        item


ensureUnscheduledBlock : String -> Int -> List WorkPlan.Block -> List WorkPlan.Block
ensureUnscheduledBlock activityId version blocks =
    if List.any (\block -> block.state == WorkPlan.Unscheduled) blocks then
        blocks

    else
        let
            highest =
                blocks
                    |> List.filterMap (.id >> String.split "-" >> List.reverse >> List.head >> Maybe.andThen String.toInt)
                    |> List.maximum
                    |> Maybe.withDefault 0

            nextIdx =
                max highest (version + List.length blocks) + 1
        in
        blocks ++ [ { id = activityId ++ "-block-" ++ String.fromInt nextIdx, state = WorkPlan.Unscheduled } ]


clockDayAndHour : String -> Maybe ( WorkDate.Day, Int )
clockDayAndHour now =
    WorkDate.fromTimestamp now
        |> Maybe.map (\clock -> ( clock.day, clamp 7 22 (clock.minute // 60) ))


removeDailySlot : String -> Board -> Board
removeDailySlot id board =
    let
        activity =
            board.activity
    in
    { board | activity = { activity | dailySlots = Dict.remove id activity.dailySlots } }


recordCompletionSlot : String -> String -> Board -> Board
recordCompletionSlot now pendingId board =
    case clockDayAndHour now of
        Nothing ->
            board

        Just ( today, currentHour ) ->
            let
                activity =
                    board.activity

                keepExisting =
                    case Dict.get pendingId activity.dailySlots of
                        Just existing ->
                            existing.day == today

                        Nothing ->
                            False
            in
            if keepExisting then
                board

            else
                { board
                    | activity =
                        { activity
                            | dailySlots = Dict.insert pendingId { day = today, hour = currentHour } activity.dailySlots
                        }
                }


pruneStaleDailySlot : String -> String -> Board -> Board
pruneStaleDailySlot now pendingId board =
    case clockDayAndHour now of
        Nothing ->
            board

        Just ( today, _ ) ->
            case Dict.get pendingId board.activity.dailySlots of
                Just slot ->
                    if slot.day /= today then
                        removeDailySlot pendingId board

                    else
                        board

                Nothing ->
                    board


updateDailySlotOnTransition : String -> String -> PendingContent -> PendingContent -> Board -> Board
updateDailySlotOnTransition now pendingId previous next board =
    if (pendingCompletion previous == Just Todo && pendingCompletion next == Just Done) || (not (pendingIsComplete previous) && pendingIsComplete next) then
        recordCompletionSlot now pendingId board

    else if pendingCompletion previous == Just Done && pendingCompletion next == Just Todo then
        pruneStaleDailySlot now pendingId board

    else
        board


assignDailySlot : Ref -> WorkDate.Day -> Int -> Board -> Result String Board
assignDailySlot reference day hour board =
    if hour < 7 || hour > 22 then
        Err "La hora debe estar entre 07:00 y 22:00."

    else
        active reference (pendings board)
            |> Result.andThen
                (\item ->
                    if pendingCompletion item.fields.content == Nothing then
                        Err "Un separador no puede asignarse a un horario diario."

                    else if pendingIsComplete item.fields.content then
                        Err "Reabre el pendiente completado antes de asignarle un horario diario."

                    else
                        let
                            targetSlot =
                                { day = day, hour = hour }

                            occupiedCount =
                                Dict.values (pendings board)
                                    |> List.filter
                                        (\other ->
                                            other.id
                                                /= item.id
                                                && not other.deleted
                                                && other.location
                                                == OnBoard
                                                && pendingCompletion other.fields.content
                                                /= Nothing
                                                && Dict.get other.id board.activity.dailySlots
                                                == Just targetSlot
                                        )
                                    |> List.length
                        in
                        if occupiedCount >= 4 then
                            Err "Esa hora ya tiene el máximo de 4 pendientes."

                        else
                            let
                                activity =
                                    board.activity
                            in
                            Ok
                                { board
                                    | activity =
                                        { activity
                                            | dailySlots = Dict.insert item.id targetSlot activity.dailySlots
                                        }
                                }
                )


clearDailySlot : Ref -> Board -> Result String Board
clearDailySlot reference board =
    current reference (pendings board)
        |> Result.map (\item -> removeDailySlot item.id board)


boxWork : String -> Ref -> Board -> Result String Board
boxWork now reference board =
    active reference board.activities
        |> Result.andThen
            (\item ->
                let
                    boxBlocks blocks =
                        List.map
                            (\block ->
                                case block.state of
                                    WorkPlan.Realized _ _ ->
                                        block

                                    WorkPlan.Started slot hist ->
                                        { block | state = WorkPlan.Realized slot hist }

                                    WorkPlan.Scheduled _ ->
                                        { block | state = WorkPlan.Unscheduled }

                                    WorkPlan.Unscheduled ->
                                        block
                            )
                            blocks
                in
                if activityDone item then
                    Err "No se puede enviar a Box un trabajo o cita terminado."

                else
                    case item.modalidad of
                        Trabajo link blocks ->
                            Ok
                                { board
                                    | activities =
                                        Dict.insert item.id
                                            (touch now { item | location = InBox, modalidad = Trabajo link (boxBlocks blocks) })
                                            board.activities
                                }

                        Cita link blocks ->
                            Ok
                                { board
                                    | activities =
                                        Dict.insert item.id
                                            (touch now { item | location = InBox, modalidad = Cita link (boxBlocks blocks) })
                                            board.activities
                                }

                        _ ->
                            Err "Solo se pueden enviar trabajos o citas a Box."
            )


reactivateWork : String -> Ref -> Board -> Result String Board
reactivateWork now reference board =
    current reference board.activities
        |> Result.andThen
            (\item ->
                if item.deleted then
                    Err "El registro está eliminado."

                else if item.location /= InBox then
                    Err "El elemento ya no está en Box."

                else
                    case item.modalidad of
                        Trabajo link blocks ->
                            Ok
                                { board
                                    | activities =
                                        Dict.insert item.id
                                            (touch now { item | location = OnBoard, modalidad = Trabajo link (ensureUnscheduledBlock item.id item.version blocks) })
                                            board.activities
                                }

                        Cita link blocks ->
                            Ok
                                { board
                                    | activities =
                                        Dict.insert item.id
                                            (touch now { item | location = OnBoard, modalidad = Cita link (ensureUnscheduledBlock item.id item.version blocks) })
                                            board.activities
                                }

                        _ ->
                            Err "Solo se pueden reactivar trabajos o citas desde Box."
            )


purgeOldCompleted : String -> Owner -> Board -> Result String Board
purgeOldCompleted now owner board =
    case WorkDate.fromTimestamp now of
        Nothing ->
            Err "No se pudo determinar la fecha actual."

        Just clock ->
            let
                cutoffIso =
                    WorkDate.iso (WorkDate.shift -30 clock.day)

                isOldCompleted item =
                    not item.deleted
                        && item.location
                        == OnBoard
                        && item.fields.owner
                        == owner
                        && pendingIsComplete item.fields.content
                        && (case WorkDate.fromTimestamp item.updatedAt of
                                Just completedClock ->
                                    WorkDate.iso completedClock.day < cutoffIso

                                Nothing ->
                                    False
                           )

                targets =
                    Dict.values (pendings board)
                        |> List.filter isOldCompleted
                        |> List.map .id
                        |> Set.fromList
            in
            if Set.isEmpty targets then
                Err "No hay pendientes completados con más de un mes para borrar."

            else
                let
                    activity =
                        board.activity

                    isTarget id =
                        Set.member id targets

                    cleanedActivity =
                        { activity
                            | requirements =
                                List.filter
                                    (\edge -> not (isTarget (activityId edge.dependent) || isTarget (activityId edge.requirement)))
                                    activity.requirements
                            , dailySlots =
                                Dict.filter (\id _ -> not (isTarget id)) activity.dailySlots
                        }
                in
                Ok
                    ({ board
                        | activities = Dict.filter (\id _ -> not (isTarget id)) board.activities
                        , activity = cleanedActivity
                        , pendingOrderRevision = board.pendingOrderRevision + 1
                     }
                        |> normalizePending owner
                    )


movePendingToPosition : String -> Ref -> Int -> Int -> Board -> Result String Board
movePendingToPosition now reference expectedOrderRevision targetPos board =
    if expectedOrderRevision /= board.pendingOrderRevision then
        Err "El orden de pendientes cambió. Recarga antes de mover."

    else
        active reference (pendings board)
            |> Result.andThen
                (\item ->
                    if pendingIsComplete item.fields.content then
                        Err "Reabre el pendiente completado antes de moverlo."

                    else
                        let
                            visible =
                                visiblePending item.fields.owner board

                            currentIndex =
                                visible
                                    |> List.indexedMap Tuple.pair
                                    |> List.filter (\( _, row ) -> row.id == item.id)
                                    |> List.head
                                    |> Maybe.map Tuple.first
                                    |> Maybe.withDefault 0

                            clampedTarget =
                                clamp 0 (List.length visible - 1) targetPos

                            steps =
                                currentIndex - clampedTarget

                            moved =
                                shiftPending item steps board
                                    |> normalizePending item.fields.owner
                                    |> advancePendingOrder board
                        in
                        if moved.pendingOrderRevision == board.pendingOrderRevision then
                            Ok moved

                        else
                            Ok { moved | activities = Dict.update item.id (Maybe.map (touch now)) moved.activities }
                )


-- Reactivated completed records leave their Box slots; close gaps before the next append.


normalizeAllPending : Board -> Board
normalizeAllPending board =
    List.foldl normalizePending board [ Rolando, Dot, Others ]


normalizePending : Owner -> Board -> Board
normalizePending owner board =
    setPendingOrder (orderedPending owner board |> List.map .id) board


setPendingOrder : List String -> Board -> Board
setPendingOrder ids board =
    { board
        | activities =
            ids
                |> List.indexedMap Tuple.pair
                |> List.foldl
                    (\( position, id ) items -> Dict.update id (Maybe.map (\item -> { item | position = position })) items)
                    board.activities
    }


advancePendingOrder : Board -> Board -> Board
advancePendingOrder previous updated =
    let
        order board =
            List.map (\owner -> orderedPending owner board |> List.map (\item -> ( item.id, item.location ))) [ Rolando, Dot, Others ]
    in
    if order previous == order updated then
        updated

    else
        { updated | pendingOrderRevision = previous.pendingOrderRevision + 1 }


validateProposal : User -> String -> Ref -> Board -> Result String Board
validateProposal actor now reference board =
    if actor /= UserOne then
        Err "Solo Rolo puede validar oportunidades."

    else
        changeOpportunity now reference markValidated board


confirmOpportunity : User -> String -> Ref -> Board -> Result String Board
confirmOpportunity actor now reference board =
    if actor /= UserOne then
        Err "Solo Rolo puede confirmar oportunidades."

    else
        activeOpportunity reference board
            |> Result.andThen
                (\item ->
                    if item.review == Reviewed then
                        Err "Este elemento ya fue confirmado."

                    else
                        Ok { board | opportunities = Dict.insert item.id (touch now (markValidated item)) board.opportunities }
                )


markValidated : Opportunity -> Opportunity
markValidated item =
    let
        fields =
            item.fields
    in
    { item | fields = { fields | proposed = False }, review = Reviewed }


confirmPending : User -> Ref -> Board -> Result String Board
confirmPending actor reference board =
    pendingAction reference board
        |> Result.andThen
            (\item ->
                case item.fields.content of
                    PendingTask title (AwaitingApproval reviewer) ->
                        if actor == reviewer then
                            let
                                fields =
                                    item.fields

                                approved =
                                    { item | fields = { fields | content = PendingTask title Approved }, version = item.version + 1 }
                            in
                            Ok (putPending approved board)

                        else
                            Err "La aprobación de este pendiente corresponde al otro usuario."

                    _ ->
                        Err "Este elemento no está esperando aprobación."
            )


-- Creating a process generates one linked pending per template task and translates
-- template sequence rules into standard board activity requirements atomically.


createProcess : User -> String -> ProcessFields -> Board -> Result String Board
createProcess actor now fields board =
    case Dict.get fields.templateId board.processTemplates of
        Nothing ->
            Err "La plantilla seleccionada ya no existe."

        Just template ->
            let
                client =
                    String.trim fields.client

                context =
                    String.trim fields.context

                ( processId, afterProcessNextId ) =
                    freshId board

                process =
                    Process processId { fields | client = client, context = context } template.name ActiveProcess initialVersion now now

                withProcess =
                    { board
                        | processes = Dict.insert processId process board.processes
                        , nextId = afterProcessNextId
                    }

                prefix =
                    String.left 28 client ++ " · "

                addTask task ( accBoard, accMap ) =
                    let
                        ( pendingId, nextId ) =
                            freshId accBoard

                        title =
                            String.left titleLimit (prefix ++ String.trim task.title)

                        pendingFields =
                            PendingFields (PendingTask title (initialApproval actor task.owner)) task.owner

                        item =
                            Pending pendingId pendingFields False initialVersion now now (List.length (orderedPending task.owner accBoard)) (ProcessTask processId task.id) OnBoard
                    in
                    ( putPending item { accBoard | nextId = nextId }
                    , Dict.insert task.id pendingId accMap
                    )

                ( withTasks, idMap ) =
                    List.foldl addTask ( withProcess, Dict.empty ) template.tasks

                newRequirements =
                    template.tasks
                        |> List.concatMap
                            (\task ->
                                case Dict.get task.id idMap of
                                    Nothing ->
                                        []

                                    Just depId ->
                                        task.requires
                                            |> List.filterMap
                                                (\reqTaskId ->
                                                    Dict.get reqTaskId idMap
                                                        |> Maybe.map (\reqId -> Requirement (ActivityRef depId) (ActivityRef reqId))
                                                )
                            )

                activity =
                    withTasks.activity
            in
            Ok
                ({ withTasks
                    | activity = { activity | requirements = activity.requirements ++ newRequirements }
                 }
                    |> normalizeAllPending
                    |> advancePendingOrder board
                )


saveTemplate : User -> String -> Target -> ProcessTemplateFields -> Board -> Result String Board
saveTemplate actor now target fields board =
    if actor /= UserOne then
        Err "Solo Rolo puede administrar plantillas de procesos."

    else
        validateTemplate fields
            |> Result.andThen
                (\_ ->
                    let
                        normalizedName =
                            String.trim fields.name

                        normalizedTasks =
                            List.map normalizeTemplateTask fields.tasks
                    in
                    case target of
                        New ->
                            let
                                ( id, nextId ) =
                                    freshId board

                                template =
                                    ProcessTemplate id normalizedName normalizedTasks initialVersion now now
                            in
                            Ok { board | processTemplates = Dict.insert id template board.processTemplates, nextId = nextId }

                        Existing reference ->
                            current reference board.processTemplates
                                |> Result.map
                                    (\existing ->
                                        let
                                            updated =
                                                touch now { existing | name = normalizedName, tasks = normalizedTasks }
                                        in
                                        { board | processTemplates = Dict.insert existing.id updated board.processTemplates }
                                    )
                )


deleteTemplate : User -> Ref -> Board -> Result String Board
deleteTemplate actor reference board =
    if actor /= UserOne then
        Err "Solo Rolo puede administrar plantillas de procesos."

    else
        current reference board.processTemplates
            |> Result.map (\template -> { board | processTemplates = Dict.remove template.id board.processTemplates })


normalizeTemplateTask : TemplateTask -> TemplateTask
normalizeTemplateTask task =
    let
        deduped =
            List.foldl
                (\req acc ->
                    if List.member req acc then
                        acc

                    else
                        acc ++ [ req ]
                )
                []
                (List.map String.trim task.requires)
    in
    { id = String.trim task.id
    , title = String.trim task.title
    , owner = task.owner
    , requires = deduped
    }



-- Match the original chart's repeatable separation inside an occupied rating cell.


nextOffset : OpportunityFields -> Maybe String -> Board -> Offset
nextOffset fields excluding board =
    let
        occupied =
            Dict.values board.opportunities
                |> List.filter (\item -> opportunityActive item && item.fields.x == fields.x && item.fields.z == fields.z && Just item.id /= excluding)

        first =
            Offset (negate cornerOffset) (negate cornerOffset)

        candidates =
            [ Offset cornerOffset cornerOffset
            , Offset (negate cornerOffset) cornerOffset
            , Offset cornerOffset (negate cornerOffset)
            , Offset 0 (negate offsetLimit)
            , Offset 0 offsetLimit
            , Offset (negate offsetLimit) 0
            , Offset offsetLimit 0
            , Offset 0 0
            ]
    in
    if List.isEmpty occupied then
        Offset 0 0

    else
        List.foldl
            (\candidate best ->
                if nearestDistance occupied candidate > nearestDistance occupied best then
                    candidate

                else
                    best
            )
            first
            candidates


nearestDistance : List Opportunity -> Offset -> Float
nearestDistance occupied point =
    let
        distance item =
            (item.dx - point.dx) ^ 2 + (item.dy - point.dy) ^ 2
    in
    case occupied of
        [] ->
            0

        first :: rest ->
            List.foldl (\item closest -> min closest (distance item)) (distance first) rest


changeOpportunity : String -> Ref -> (Opportunity -> Opportunity) -> Board -> Result String Board
changeOpportunity now reference update board =
    activeOpportunity reference board
        |> Result.map
            (\item -> { board | opportunities = Dict.insert item.id (touch now (update item)) board.opportunities })


activeOpportunity : Ref -> Board -> Result String Opportunity
activeOpportunity reference board =
    current reference board.opportunities
        |> Result.andThen
            (\item ->
                if opportunityActive item then
                    Ok item

                else
                    Err "La oportunidad ya no está activa."
            )


purgeOpportunity : User -> Ref -> Board -> Result String Board
purgeOpportunity actor reference board =
    if actor /= UserOne then
        Err "Solo Rolo puede borrar oportunidades."

    else
        current reference board.opportunities
            |> Result.andThen
                (\item ->
                    if linkedUnfinished (WorkPlan.OpportunityLink item.id) board then
                        Err "Termina los trabajos y pendientes vinculados antes de borrar la oportunidad."

                    else if item.location == InBox || (item.location == OnBoard && (opportunityComplete item || opportunityDiscarded item)) then
                        -- The retained sequence prevents a deleted identifier from being reused.
                        Ok { board | opportunities = Dict.remove item.id board.opportunities }

                    else
                        Err "Envía a Box, descarta o completa la oportunidad antes de borrarla definitivamente."
                )


activeProcess : Ref -> Board -> Result String Process
activeProcess reference board =
    current reference board.processes
        |> Result.andThen
            (\process ->
                if process.status == ActiveProcess then
                    Ok process

                else
                    Err "El proceso está completado y no admite modificaciones."
            )


completeProcess : User -> String -> Ref -> Board -> Result String Board
completeProcess actor now reference board =
    if actor /= UserOne then
        Err "Solo Rolo puede completar un proceso."

    else
        activeProcess reference board
            |> Result.andThen
                (\process ->
                    if linkedUnfinished (WorkPlan.ProcessLink process.id) board then
                        Err "Finaliza o descarta los pendientes y trabajos vinculados antes de completar el proceso."

                    else
                        Ok { board | processes = Dict.insert process.id (touch now { process | status = CompletedProcess }) board.processes }
                )


-- Purging a completed process cleans up all of its completed or discarded linked
-- pendings and works together so no historical clutter remains attached to it.


purgeProcess : User -> Ref -> Board -> Result String Board
purgeProcess actor reference board =
    if actor /= UserOne then
        Err "Solo Rolo puede borrar un proceso."

    else
        current reference board.processes
            |> Result.andThen
                (\process ->
                    let
                        targetLink =
                            WorkPlan.ProcessLink process.id

                        shouldPurge item =
                            activityLink item == Just targetLink && (activityDone item || item.deleted)
                    in
                    if linkedUnfinished targetLink board then
                        Err "Termina o descarta los trabajos y pendientes vinculados antes de borrar el proceso."

                    else if process.status == CompletedProcess then
                        let
                            remainingActivities =
                                Dict.filter (\_ item -> not (shouldPurge item)) board.activities

                            activity =
                                board.activity

                            cleanedActivity =
                                { activity | dailySlots = Dict.filter (\id _ -> Dict.member id remainingActivities) activity.dailySlots }
                        in
                        Ok
                            ({ board
                                | processes = Dict.remove process.id board.processes
                                , activities = remainingActivities
                                , activity = cleanedActivity
                             }
                                |> normalizeAllPending
                                |> advancePendingOrder board
                            )

                    else
                        Err "Completa el proceso antes de borrarlo definitivamente."
                )


otherUser : User -> User
otherUser user =
    case user of
        UserOne ->
            UserTwo

        UserTwo ->
            UserOne


current : Ref -> Dict String { a | id : String, version : Int } -> Result String { a | id : String, version : Int }
current reference items =
    case Dict.get reference.id items of
        Nothing ->
            Err "El registro ya no está disponible."

        Just item ->
            if item.version == reference.version then
                Ok item

            else
                Err "El registro cambió en otro dispositivo. Revisa la versión actual antes de aplicar tu cambio."


onBoard : Ref -> Dict String { a | id : String, version : Int, location : Location } -> Result String { a | id : String, version : Int, location : Location }
onBoard reference items =
    current reference items
        |> Result.andThen
            (\item ->
                if item.location == OnBoard then
                    Ok item

                else
                    Err "Reactiva el registro desde Box antes de modificarlo."
            )


active : Ref -> Dict String { a | id : String, version : Int, deleted : Bool, location : Location } -> Result String { a | id : String, version : Int, deleted : Bool, location : Location }
active reference items =
    current reference items
        |> Result.andThen
            (\item ->
                if item.deleted then
                    Err "El registro está eliminado."

                else if item.location == InBox then
                    Err "Reactiva el registro desde Box antes de modificarlo."

                else
                    Ok item
            )


touch : String -> { a | version : Int, updatedAt : String } -> { a | version : Int, updatedAt : String }
touch now item =
    { item | version = item.version + 1, updatedAt = now }



-- One sequence covers all three tables, including imported and deleted records.


freshId : Board -> ( String, Int )
freshId board =
    seekId board (max 1 board.nextId)


seekId : Board -> Int -> ( String, Int )
seekId board candidate =
    let
        id =
            "elm-" ++ String.fromInt candidate
    in
    if Dict.member id board.opportunities || Dict.member id board.activities || Dict.member id board.processes || Dict.member id board.processTemplates then
        seekId board (candidate + 1)

    else
        ( id, candidate + 1 )


validateOpportunity : OpportunityFields -> Result String ()
validateOpportunity fields =
    if not (validTitle fields.title) then
        Err "El título es obligatorio y admite hasta 90 caracteres."

    else if String.length fields.notes > textLimit || String.length fields.source > textLimit then
        Err "Las notas y la fuente admiten hasta 2000 caracteres cada una."

    else if not (validSource fields.source) then
        Err "La fuente debe ser una dirección HTTP o HTTPS."

    else
        Ok ()


validatePending : PendingFields -> Result String ()
validatePending fields =
    case fields.content of
        PendingTask title _ ->
            if validTitle title then
                Ok ()

            else
                Err "El pendiente es obligatorio y admite hasta 90 caracteres."

        Separator title ->
            if String.length title <= titleLimit then
                Ok ()

            else
                Err "El separador admite hasta 90 caracteres."


validateProcess : ProcessFields -> Result String ()
validateProcess fields =
    if not (validTitle fields.client) then
        Err "OTI-Cliente es obligatorio y admite hasta 90 caracteres."

    else if String.isEmpty (String.trim fields.templateId) then
        Err "Selecciona una plantilla de proceso."

    else if not (validDate fields.startDate) then
        Err "La fecha de inicio debe ser una fecha real con formato AAAA-MM-DD."

    else if String.length fields.context > contextLimit then
        Err "El contexto admite hasta 240 caracteres."

    else
        Ok ()


validateTemplate : ProcessTemplateFields -> Result String ()
validateTemplate fields =
    let
        ids =
            List.map (.id >> String.trim) fields.tasks

        idSet =
            Set.fromList ids

        reqMap =
            fields.tasks
                |> List.map (\task -> ( String.trim task.id, List.map String.trim task.requires ))
                |> Dict.fromList

        hasCycle path taskId =
            if Set.member taskId path then
                True

            else
                Dict.get taskId reqMap
                    |> Maybe.withDefault []
                    |> List.any (hasCycle (Set.insert taskId path))

        invalidTask task =
            String.isEmpty (String.trim task.id) || not (validTitle task.title)

        invalidReq task =
            let
                selfId =
                    String.trim task.id
            in
            List.any (\req -> req == selfId || not (Set.member req idSet)) (List.map String.trim task.requires)
    in
    if not (validTitle fields.name) then
        Err "El nombre de la plantilla es obligatorio y admite hasta 90 caracteres."

    else if List.isEmpty fields.tasks then
        Err "La plantilla debe tener al menos un pendiente."

    else if List.any invalidTask fields.tasks then
        Err "Cada pendiente de la plantilla debe tener identificador y título válido (hasta 90 caracteres)."

    else if Set.size idSet /= List.length ids then
        Err "Los pendientes de la plantilla tienen identificadores duplicados."

    else if List.any invalidReq fields.tasks then
        Err "Un requisito previo apunta a un pendiente inexistente o a sí mismo."

    else if List.any (hasCycle Set.empty) ids then
        Err "La secuencia de la plantilla forma una cadena circular."

    else
        Ok ()


validTitle : String -> Bool
validTitle value =
    not (String.isEmpty (String.trim value)) && String.length value <= titleLimit


validSource : String -> Bool
validSource value =
    String.isEmpty value
        || ((String.startsWith "https://" value || String.startsWith "http://" value)
                && (Url.fromString value |> Maybe.map (\url -> not (String.isEmpty url.host)) |> Maybe.withDefault False)
           )


validOffset : Float -> Bool
validOffset value =
    not (isNaN value || isInfinite value) && abs value <= offsetLimit


validDate : String -> Bool
validDate value =
    case String.split "-" value of
        [ yearText, monthText, dayText ] ->
            case ( String.toInt yearText, String.toInt monthText, String.toInt dayText ) of
                ( Just year, Just month, Just day ) ->
                    value
                        == padded 4 year
                        ++ "-"
                        ++ padded 2 month
                        ++ "-"
                        ++ padded 2 day
                        && year
                        >= 0
                        && year
                        <= 9999
                        && month
                        >= 1
                        && month
                        <= 12
                        && day
                        >= 1
                        && day
                        <= daysInMonth year month

                _ ->
                    False

        _ ->
            False


daysInMonth : Int -> Int -> Int
daysInMonth year month =
    if month == 2 then
        if modBy 400 year == 0 || (modBy 4 year == 0 && modBy 100 year /= 0) then
            29

        else
            28

    else if List.member month [ 4, 6, 9, 11 ] then
        30

    else
        31


validTimestamp : String -> Bool
validTimestamp value =
    String.length value
        == 24
        && validDate (String.left 10 value)
        && String.slice 10 11 value
        == "T"
        && String.slice 13 14 value
        == ":"
        && String.slice 16 17 value
        == ":"
        && String.slice 19 20 value
        == "."
        && String.right 1 value
        == "Z"
        && timePart 23 (String.slice 11 13 value)
        && timePart 59 (String.slice 14 16 value)
        && timePart 59 (String.slice 17 19 value)
        && timePart 999 (String.slice 20 23 value)


timePart : Int -> String -> Bool
timePart maximum value =
    case String.toInt value of
        Just number ->
            number >= 0 && number <= maximum && value == padded (String.length value) number

        Nothing ->
            False


timestamp : Time.Posix -> String
timestamp value =
    padded 4 (Time.toYear Time.utc value)
        ++ "-"
        ++ padded 2 (monthNumber (Time.toMonth Time.utc value))
        ++ "-"
        ++ padded 2 (Time.toDay Time.utc value)
        ++ "T"
        ++ padded 2 (Time.toHour Time.utc value)
        ++ ":"
        ++ padded 2 (Time.toMinute Time.utc value)
        ++ ":"
        ++ padded 2 (Time.toSecond Time.utc value)
        ++ "."
        ++ padded 3 (modBy 1000 (Time.posixToMillis value))
        ++ "Z"


padded : Int -> Int -> String
padded width value =
    String.padLeft width '0' (String.fromInt value)


monthNumber : Time.Month -> Int
monthNumber month =
    case month of
        Time.Jan ->
            1

        Time.Feb ->
            2

        Time.Mar ->
            3

        Time.Apr ->
            4

        Time.May ->
            5

        Time.Jun ->
            6

        Time.Jul ->
            7

        Time.Aug ->
            8

        Time.Sep ->
            9

        Time.Oct ->
            10

        Time.Nov ->
            11

        Time.Dec ->
            12


-- A completed process is read-only for unfinished activity. Historical
-- inconsistencies must not prevent unrelated fixes to an imported old board.
checkClosedLinks : Board -> Board -> Result String Board
checkClosedLinks before after =
    let
        activeOnClosed board =
            Dict.values board.activities
                |> List.filterMap
                    (\item ->
                        case activityLink item of
                            Just (WorkPlan.ProcessLink id) ->
                                if not item.deleted && not (activityDone item) && (Dict.get id board.processes |> Maybe.map .status) == Just CompletedProcess then
                                    Just ( id, item.id )

                                else
                                    Nothing

                            _ ->
                                Nothing
                    )
                |> Set.fromList
    in
    if Set.isEmpty (Set.diff (activeOnClosed after) (activeOnClosed before)) then
        Ok after

    else
        Err "El proceso está completado. No se pueden vincular ni reabrir actividades allí."


linkedUnfinished : WorkPlan.Link -> Board -> Bool
linkedUnfinished link board =
    linkedActivities link board |> List.any (not << activityDone)


setPendingLink : User -> String -> Ref -> Maybe WorkPlan.Link -> Board -> Result String Board
setPendingLink actor now reference link board =
    current reference (pendings board)
        |> Result.andThen
            (\pending ->
                if link /= Nothing && not (List.any (\snapshot -> Just snapshot.link == link) (workLinks board)) then
                    Err "La relación seleccionada ya no existe."

                else if pendingCompletion pending.fields.content == Nothing && link /= Nothing then
                    Err "Un separador no puede tener relación."

                else
                    case pending.origin of
                        ProcessTask processId _ ->
                            if link == Just (WorkPlan.ProcessLink processId) then
                                Ok board

                            else
                                Err "El pendiente conserva la relación de su proceso de origen."

                        Standalone ->
                            Ok
                                { board
                                    | activities =
                                        Dict.update pending.id
                                            (Maybe.map
                                                (\item ->
                                                    if item.modalidad == Separador || item.modalidad == Simple link then
                                                        item

                                                    else
                                                        let
                                                            nextStatus =
                                                                if actor == UserTwo && not (activityDone item) then
                                                                    AwaitingApproval UserOne

                                                                else
                                                                    item.status
                                                        in
                                                        touch now { item | modalidad = Simple link, status = nextStatus }
                                                )
                                            )
                                            board.activities
                                }
            )


type BoxSection
    = PendingSection
    | OpportunitySection


reactivateSection : String -> Int -> BoxSection -> Board -> Result String Board
reactivateSection now revision section board =
    if revision /= board.revision then
        Err "El tablero cambió. Revisa Box antes de reactivar."

    else if section == PendingSection then
        Ok { board | activities = Dict.map (\_ -> reactivateActivityIfBoxed now) board.activities }
            |> Result.map normalizeAllPending
            |> Result.map (advancePendingOrder board)

    else
        Ok { board | opportunities = Dict.map (\_ -> reactivateIfBoxed now) board.opportunities }



-- A historical completed link may outlive its parent; reopening requires a live
-- relation again. The editor can clear or replace it in the same atomic save.


validatePendLinks : Board -> Result String Board
validatePendLinks board =
    let
        links =
            workLinks board |> List.map .link

        dangling pending =
            not (pendingIsComplete pending.fields.content)
                && (pendingLink board pending |> Maybe.map (\link -> not (List.member link links)) |> Maybe.withDefault False)
    in
    if Dict.values (pendings board) |> List.any dangling then
        Err "El elemento relacionado fue borrado. Edita la tarea para elegir otra relación o ninguna."

    else
        Ok board
