module BoardStore exposing (apply, preview, timestamp, validDate, validOffset, validTimestamp, validateOpportunity, validatePending, validateProcess)

import Activity
import Dict exposing (Dict)
import Domain exposing (..)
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


taskNotesLimit : Int
taskNotesLimit =
    10000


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


templateVersion : Int
templateVersion =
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
                    |> Result.andThen (syncLinkedPending now board)
                    |> Result.andThen (syncWorkOrigins now board)
                    |> Result.andThen validatePendLinks
                    |> Result.map syncWorkOrder
                    |> Result.andThen (Activity.prepare board)



-- Keep the full manual order, including archives; filtering never rewrites it.


syncWorkOrder : Board -> Board
syncWorkOrder board =
    let
        activity =
            board.activity

        retained =
            List.filter (\id -> Dict.member id board.workPlan.works) activity.workOrder

        added =
            Dict.keys board.workPlan.works |> List.filter (\id -> not (List.member id retained))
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

        ConvertToWork revision reference fields ->
            checkRevision revision board
                |> Result.andThen (\_ -> convertToWork actor now reference fields board)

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

                        result =
                            case command of
                                WorkPlan.ScheduleNext reference count ->
                                    Activity.earliest (WorkRef reference.id) board
                                        |> Result.andThen (\limit -> WorkPlan.scheduleNext context limit reference count board.workPlan)

                                _ ->
                                    WorkPlan.apply context command board.workPlan
                    in
                    result |> Result.map (\workPlan -> { board | workPlan = workPlan })

        SetPendingLink reference link ->
            setPendingLink now reference link board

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
                                        Dict.keys updated.pending |> List.filter (\key -> not (Dict.member key board.pending)) |> List.head |> Maybe.withDefault ""
                        in
                        case Dict.get id updated.pending of
                            Just pending ->
                                setPendingLink now { id = id, version = pending.version } link updated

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
            active reference board.pending
                |> Result.andThen
                    (\item ->
                        if pendingCompletion item.fields.content == Nothing || pendingIsComplete item.fields.content then
                            Err "Solo se pueden enviar tareas pendientes a Box."

                        else
                            Ok { board | pending = Dict.insert item.id (touch now { item | location = InBox }) board.pending }
                                |> Result.map (advancePendingOrder board)
                    )

        ReactivateOpportunity reference ->
            current reference board.opportunities
                |> Result.andThen (reactivateItem now)
                |> Result.map (\item -> { board | opportunities = Dict.insert item.id item board.opportunities })

        ReactivatePending reference ->
            current reference board.pending
                |> Result.andThen (reactivateItem now)
                |> Result.map
                    (\item ->
                        { board | pending = Dict.insert item.id item board.pending }
                            |> normalizePending item.fields.owner
                    )
                |> Result.map (advancePendingOrder board)

        ReactivateAll revision ->
            if revision /= board.revision then
                Err "El tablero cambió. Revisa Box antes de reactivar todos."

            else
                Ok
                    { board
                        | opportunities = Dict.map (\_ -> reactivateIfBoxed now) board.opportunities
                        , pending = Dict.map (\_ -> reactivateIfBoxed now) board.pending
                    }
                    |> Result.map normalizeAllPending
                    |> Result.map (advancePendingOrder board)

        SaveOpportunity target fields ->
            validateOpportunity fields
                |> Result.andThen (\_ -> saveOpportunity actor now target fields board)

        MoveOpportunity reference placement ->
            if validOffset placement.dx && validOffset placement.dy then
                changeOpportunity now
                    reference
                    (\item ->
                        let
                            fields =
                                item.fields
                        in
                        { item | fields = { fields | x = placement.x, z = placement.y }, dx = placement.dx, dy = placement.dy }
                    )
                    board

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

        PurgeSeparator reference ->
            purgeSeparator reference board

        CreateProcess fields ->
            validateProcess fields
                |> Result.map (\_ -> createProcess now fields board)

        SendToPending reference taskId ->
            sendToPending actor now reference taskId board

        WithdrawPending reference taskId ->
            withdrawPending now reference taskId board

        ChangeTask reference taskId changeTask ->
            changeProcess actor now reference taskId changeTask board

        SaveTaskNotes reference taskId notes ->
            saveTaskNotes now reference taskId notes board

        CompleteProcess reference ->
            completeProcess actor now reference board

        PurgeProcess reference ->
            purgeProcess actor reference board



-- Synchronize only status transitions, never deletions: purging a pending preserves its result.


syncLinkedPending : String -> Board -> Board -> Result String Board
syncLinkedPending now previous updated =
    Dict.values updated.pending
        |> List.filter
            (\item ->
                item.origin
                    /= Standalone
                    && not item.deleted
                    && (case Dict.get item.id previous.pending of
                            Nothing ->
                                True

                            Just old ->
                                old.deleted || pendingStatus old /= pendingStatus item
                       )
            )
        |> List.foldl
            (\item result -> Result.andThen (syncPendingTask item) result)
            (Ok updated)
        |> Result.map
            (\synced ->
                { synced
                    | processes =
                        Dict.map
                            (\id process ->
                                if Maybe.map .states (Dict.get id updated.processes) /= Just process.states then
                                    touch now process

                                else
                                    process
                            )
                            synced.processes
                }
            )



-- A converted process activity is completed only by finishing its work, never
-- by scheduling or realizing a block. Reopening clears that exact owner's part.


syncWorkOrigins : String -> Board -> Board -> Result String Board
syncWorkOrigins now previous updated =
    Dict.toList updated.activity.workOrigins
        |> List.foldl
            (\( id, origin ) result ->
                result
                    |> Result.andThen
                        (\board ->
                            case ( Dict.get id previous.workPlan.works, Dict.get id updated.workPlan.works ) of
                                ( Just old, Just work ) ->
                                    if old.status == work.status || work.status == WorkPlan.Deleted then
                                        Ok board

                                    else
                                        let
                                            item =
                                                Pending id (PendingFields (PendingTask work.title Approved) Rolando) False 1 now now 0 origin OnBoard
                                        in
                                        linkedTask item board
                                            |> Result.map
                                                (\( process, state ) ->
                                                    case origin of
                                                        ProcessTask _ taskId ->
                                                            let
                                                                completion =
                                                                    if work.status == WorkPlan.Finished then
                                                                        Done

                                                                    else
                                                                        Todo

                                                                changed =
                                                                    setOwnerState (OwnerState Rolando completion Reviewed) state
                                                            in
                                                            { board | processes = Dict.insert process.id (touch now { process | states = Dict.insert taskId changed process.states }) board.processes }

                                                        Standalone ->
                                                            board
                                                )

                                _ ->
                                    Ok board
                        )
            )
            (Ok updated)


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
            active reference board.pending
                |> Result.andThen
                    (\item ->
                        if pendingCompletion item.fields.content == Nothing then
                            Err "Un separador no puede tener requisitos."

                        else
                            Ok (save (PendingRef item.id) { board | pending = Dict.insert item.id (touch now item) board.pending })
                    )

        WorkTarget reference ->
            current reference board.workPlan.works
                |> Result.andThen
                    (\work ->
                        if actor /= UserOne || work.status /= WorkPlan.Open then
                            Err "Solo Rolo puede editar los requisitos de un trabajo abierto."

                        else
                            let
                                plan =
                                    board.workPlan
                            in
                            Ok (save (WorkRef work.id) { board | workPlan = { plan | works = Dict.insert work.id { work | version = work.version + 1 } plan.works } })
                    )


convertToWork : User -> String -> Ref -> WorkPlan.Fields -> Board -> Result String Board
convertToWork actor now reference fields board =
    active reference board.pending
        |> Result.andThen
            (\item ->
                if actor /= UserOne || item.fields.owner /= Rolando || pendingStatus item /= Just Approved then
                    Err "Solo Rolo puede convertir un pendiente suyo aprobado y sin completar."

                else if pendingLink board item |> Maybe.map ((/=) fields.link) |> Maybe.withDefault False then
                    Err "El trabajo debe conservar la relación del pendiente."

                else
                    let
                        workId =
                            "work-" ++ String.fromInt board.workPlan.nextId

                        activity =
                            board.activity
                    in
                    changeBoard actor now (WorkChange (WorkPlan.Apply (WorkPlan.Create fields))) board
                        |> Result.map
                            (\created ->
                                { created
                                    | pending = Dict.remove item.id created.pending
                                    , pendingLinks = Dict.remove item.id created.pendingLinks
                                    , activity =
                                        { activity
                                            | workOrigins =
                                                if item.origin == Standalone then
                                                    activity.workOrigins

                                                else
                                                    Dict.insert workId item.origin activity.workOrigins
                                        }
                                }
                                    |> Activity.redirect (PendingRef item.id) (WorkRef workId)
                                    |> normalizePending Rolando
                                    |> advancePendingOrder board
                            )
            )


convertToPending : User -> String -> Ref -> Board -> Result String Board
convertToPending actor now reference board =
    current reference board.workPlan.works
        |> Result.andThen
            (\work ->
                if actor /= UserOne || work.status /= WorkPlan.Open then
                    Err "Solo Rolo puede convertir un trabajo abierto en pendiente."

                else
                    let
                        ( id, nextId ) =
                            freshId board

                        origin =
                            Dict.get work.id board.activity.workOrigins |> Maybe.withDefault Standalone

                        item =
                            Pending id (PendingFields (PendingTask work.title Approved) Rolando) False initialVersion now now (List.length (orderedPending Rolando board)) origin OnBoard

                        plan =
                            board.workPlan

                        activity =
                            board.activity
                    in
                    Ok
                        { board
                            | pending = Dict.insert id item board.pending
                            , pendingLinks = Dict.insert id work.link board.pendingLinks
                            , nextId = nextId
                            , workPlan = { plan | works = Dict.remove work.id plan.works }
                            , activity = { activity | workOrigins = Dict.remove work.id activity.workOrigins }
                        }
                        |> Result.map (Activity.redirect (WorkRef work.id) (PendingRef id) >> advancePendingOrder board)
            )


moveWork : User -> Ref -> Int -> Board -> Result String Board
moveWork actor reference steps board =
    current reference board.workPlan.works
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


pendingStatus : Pending -> Maybe PendingStatus
pendingStatus item =
    case item.fields.content of
        PendingTask _ status ->
            Just status

        Separator _ ->
            Nothing


syncPendingTask : Pending -> Board -> Result String Board
syncPendingTask item board =
    linkedTask item board
        |> Result.map
            (\( process, state ) ->
                let
                    completion =
                        if pendingIsComplete item.fields.content then
                            Done

                        else
                            Todo

                    updated =
                        setOwnerState (OwnerState item.fields.owner completion Reviewed) state
                in
                case item.origin of
                    ProcessTask _ taskId ->
                        { board | processes = Dict.insert process.id { process | states = Dict.insert taskId updated process.states } board.processes }

                    Standalone ->
                        board
            )


linkedTask : Pending -> Board -> Result String ( Process, TaskState )
linkedTask item board =
    case item.origin of
        Standalone ->
            Err "El pendiente no está vinculado a un proceso."

        ProcessTask processId taskId ->
            case Dict.get processId board.processes of
                Nothing ->
                    Err "El proceso vinculado ya no existe."

                Just process ->
                    activeProcess (ref process) board
                        |> Result.andThen
                            (\_ ->
                                case ( List.filter (\task -> task.id == taskId) (tasks process.fields.kind), Dict.get taskId process.states ) of
                                    ( [ task ], Just state ) ->
                                        assignedOwner task item.fields.owner
                                            |> Result.andThen
                                                (\_ ->
                                                    if state.applicability == Applicable then
                                                        Ok ( process, state )

                                                    else
                                                        Err "Restaura la actividad cancelada antes de recuperar o reabrir sus pendientes."
                                                )

                                    _ ->
                                        Err "La actividad vinculada no pertenece al proceso."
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
                        offset =
                            if item.fields.x == fields.x && item.fields.z == fields.z then
                                Offset item.dx item.dy

                            else
                                nextOffset fields (Just item.id) board
                    in
                    { item | fields = fields, dx = offset.dx, dy = offset.dy }
                )
                board

        New ->
            let
                ( id, nextId ) =
                    freshId board

                offset =
                    nextOffset fields Nothing board

                item =
                    Opportunity id fields offset.dx offset.dy (ActiveOpportunity NoCompletionProposal) initialVersion now now (NeedsReview (otherUser actor)) OnBoard
            in
            Ok { board | opportunities = Dict.insert id item board.opportunities, nextId = nextId }


savePending : User -> String -> Target -> PendingFields -> PendingMove -> CompletionEdit -> Board -> Result String Board
savePending actor now target fields move completionEdit board =
    checkPendingMove move board
        |> Result.andThen
            (\_ ->
                case target of
                    Existing reference ->
                        active reference board.pending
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
                                                        { board | pending = Dict.insert id item board.pending, nextId = nextId }
                                                in
                                                shiftIfRequested move item saved
                                            )
                                )
            )
        |> Result.map (advancePendingOrder board)


saveExistingPending : User -> String -> PendingFields -> PendingMove -> CompletionEdit -> Pending -> Board -> Result String Board
saveExistingPending actor now fields move completionEdit item board =
    if item.origin /= Standalone && fields.owner /= item.fields.owner then
        Err "El responsable de un pendiente vinculado pertenece al proceso y no se puede cambiar."

    else if item.origin /= Standalone && pendingCompletion fields.content == Nothing then
        Err "Un pendiente vinculado a un proceso no se puede convertir en separador."

    else if pendingCompletion item.fields.content == Just Done && fields.owner /= item.fields.owner then
        Err "Reabre el pendiente antes de cambiar su responsable."

    else if pendingCompletion item.fields.content == Just Done && pendingCompletion fields.content == Nothing then
        Err "Reabre el pendiente antes de convertirlo en separador."

    else
        applyCompletionEdit actor completionEdit (editPendingFields actor fields item)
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
                                        { board | pending = Dict.insert item.id edited board.pending }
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
        ( PendingTask title _, PendingTask _ status ) ->
            if fields.owner == item.fields.owner then
                { fields | content = PendingTask title status }

            else
                withApproval actor fields

        _ ->
            withApproval actor fields



-- Approval and completion are independent of Box; editing and ordering stay on board.


pendingAction : Ref -> Board -> Result String Pending
pendingAction reference board =
    current reference board.pending
        |> Result.andThen
            (\item ->
                if item.deleted then
                    Err "El registro está eliminado."

                else
                    Ok item
            )


togglePending : User -> String -> Ref -> Board -> Result String Board
togglePending actor now reference board =
    pendingAction reference board
        |> Result.andThen
            (\item ->
                case item.fields.content of
                    Separator _ ->
                        Err "Un separador no se puede marcar como completado."

                    PendingTask title status ->
                        togglePendingStatus actor item.fields.owner status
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
        { board | pending = Dict.insert item.id updated board.pending }

    else
        { board | pending = Dict.insert item.id updated board.pending }
            |> normalizePending fields.owner
            |> advancePendingOrder board


discardPending : String -> Ref -> Board -> Result String Board
discardPending now reference board =
    active reference board.pending
        |> Result.andThen
            (\item ->
                case item.fields.content of
                    Separator _ ->
                        Err "Los separadores se borran directamente; no se descartan."

                    PendingTask _ _ ->
                        Ok
                            ({ board | pending = Dict.insert item.id (touch now { item | deleted = True }) board.pending }
                                |> normalizePending item.fields.owner
                                |> advancePendingOrder board
                            )
            )


restorePending : User -> String -> Ref -> Board -> Result String Board
restorePending actor now reference board =
    onBoard reference board.pending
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
                        ({ board | pending = Dict.insert item.id restored board.pending }
                            |> advancePendingOrder board
                        )

                else
                    Err "El pendiente ya está activo."
            )


purgePending : Ref -> Board -> Result String Board
purgePending reference board =
    onBoard reference board.pending
        |> Result.andThen
            (\item ->
                if item.deleted then
                    Ok (removePendingItem item board)

                else
                    Err "Descarta el pendiente antes de borrarlo definitivamente."
            )


purgeCompleted : Owner -> Ref -> Board -> Result String Board
purgeCompleted owner reference board =
    active reference board.pending
        |> Result.andThen
            (\item ->
                if item.fields.owner /= owner || not (pendingIsComplete item.fields.content) then
                    Err "El pendiente no pertenece a los completados de este responsable."

                else if (completedPending owner board |> List.reverse |> List.head |> Maybe.map .id) /= Just item.id then
                    Err "Solo se puede borrar el último pendiente de la lista de completados actual."

                else
                    Ok (removePendingItem item board)
            )


purgeSeparator : Ref -> Board -> Result String Board
purgeSeparator reference board =
    onBoard reference board.pending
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
    { board | pending = Dict.remove item.id board.pending, pendingLinks = Dict.remove item.id board.pendingLinks, pendingOrderRevision = board.pendingOrderRevision + 1 }
        |> normalizePending item.fields.owner


movePending : String -> Ref -> PendingShift -> Board -> Result String Board
movePending now reference shift board =
    active reference board.pending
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
                                    { moved | pending = Dict.update item.id (Maybe.map (touch now)) moved.pending }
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
        | pending =
            ids
                |> List.indexedMap Tuple.pair
                |> List.foldl
                    (\( position, id ) items -> Dict.update id (Maybe.map (\item -> { item | position = position })) items)
                    board.pending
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
    activeOpportunity reference board
        |> Result.andThen
            (\item ->
                case item.review of
                    NeedsReview _ ->
                        confirmOpportunity actor now reference board

                    Reviewed ->
                        changeOpportunity now reference markValidated board
            )


confirmOpportunity : User -> String -> Ref -> Board -> Result String Board
confirmOpportunity actor now reference board =
    activeOpportunity reference board
        |> Result.andThen
            (\item ->
                requireReview actor item.review
                    |> Result.map
                        (\_ ->
                            { board | opportunities = Dict.insert item.id (touch now (markValidated item)) board.opportunities }
                        )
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
                            Ok { board | pending = Dict.insert item.id approved board.pending }

                        else
                            Err "La aprobación de este pendiente corresponde al otro usuario."

                    _ ->
                        Err "Este elemento no está esperando aprobación."
            )


requireReview : User -> Review -> Result String ()
requireReview actor review =
    if review == NeedsReview actor then
        Ok ()

    else
        Err "No hay una confirmación pendiente para este usuario."


createProcess : String -> ProcessFields -> Board -> Board
createProcess now fields board =
    let
        ( id, nextId ) =
            freshId board

        states =
            tasks fields.kind
                |> List.map (\task -> ( task.id, initialTaskState task ))
                |> Dict.fromList

        item =
            Process id { fields | client = String.trim fields.client } ActiveProcess states Open "" templateVersion initialVersion now now
    in
    { board | processes = Dict.insert id item board.processes, nextId = nextId }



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

                    else if item.location == OnBoard && (opportunityComplete item || opportunityDiscarded item) then
                        -- The retained sequence prevents a deleted identifier from being reused.
                        Ok { board | opportunities = Dict.remove item.id board.opportunities }

                    else
                        Err "Descarta o completa la oportunidad antes de borrarla definitivamente."
                )


assignedOwner : Task -> Owner -> Result String ()
assignedOwner task owner =
    if List.member owner (taskOwners task) then
        Ok ()

    else
        Err "El responsable no está asignado a esta actividad."


setOwnerState : OwnerState -> TaskState -> TaskState
setOwnerState part state =
    { state
        | completions =
            if List.any (\currentPart -> currentPart.owner == part.owner) state.completions then
                List.map
                    (\currentPart ->
                        if currentPart.owner == part.owner then
                            part

                        else
                            currentPart
                    )
                    state.completions

            else
                state.completions ++ [ part ]
    }


checkTaskLink : String -> String -> TaskChange -> Board -> Result String ()
checkTaskLink processId taskId change board =
    case change of
        SetCompletion owner _ ->
            if linkedWork processId taskId owner board || (Dict.values board.pending |> List.any (\item -> item.origin == ProcessTask processId taskId && item.fields.owner == owner && not item.deleted)) then
                Err "Gestiona el cumplimiento de este responsable desde Pendientes."

            else
                Ok ()

        ExcludeTask ->
            if linkedWork processId taskId Rolando board then
                Err "Convierte el trabajo vinculado en pendiente antes de cancelar esta actividad."

            else
                Ok ()

        _ ->
            Ok ()


sendToPending : User -> String -> Ref -> String -> Board -> Result String Board
sendToPending actor now reference taskId board =
    activeProcess reference board
        |> Result.andThen
            (\process ->
                case ( List.filter (\task -> task.id == taskId) (tasks process.fields.kind), Dict.get taskId process.states ) of
                    ( [ task ], Just state ) ->
                        if state.applicability == NotApplicable then
                            Err "Restaura la actividad antes de enviarla a Pendientes."

                        else
                            taskOwners task
                                |> List.filter (\owner -> (ownerState owner state).completion /= Done && not (linkedWork process.id task.id owner board))
                                |> List.foldl (sendOwnerPending actor now process task) board
                                |> advancePendingOrder board
                                |> advanceLinkVersion now process board
                                |> Ok

                    _ ->
                        Err "El paso no pertenece a la plantilla del proceso."
            )


sendOwnerPending : User -> String -> Process -> Task -> Owner -> Board -> Board
sendOwnerPending actor now process task owner board =
    case linkedPending process.id task.id owner board of
        Just item ->
            if not item.deleted || pendingIsComplete item.fields.content then
                board

            else
                let
                    restored =
                        touch now
                            { item
                                | deleted = False
                                , fields = withApproval actor item.fields
                                , position = List.length (orderedPending owner board)
                            }
                in
                { board | pending = Dict.insert item.id restored board.pending }
                    |> normalizePending owner

        Nothing ->
            let
                ( id, nextId ) =
                    freshId board

                prefix =
                    String.left (titleLimit // 3) process.fields.client ++ " " ++ processLabel process.fields.kind ++ " "

                title =
                    prefix ++ String.left (titleLimit - String.length prefix) task.label

                fields =
                    PendingFields (PendingTask title (initialApproval actor owner)) owner

                item =
                    Pending id fields False initialVersion now now (List.length (orderedPending owner board)) (ProcessTask process.id task.id) OnBoard
            in
            { board | pending = Dict.insert id item board.pending, nextId = nextId }
                |> normalizePending owner



-- Detach finalized copies without touching their completion date or the task's reviews.


withdrawPending : String -> Ref -> String -> Board -> Result String Board
withdrawPending now reference taskId board =
    if linkedWork reference.id taskId Rolando board then
        Err "Convierte primero el trabajo vinculado en pendiente para retirar sus copias."

    else
        withdrawCopies now reference taskId board


withdrawCopies : String -> Ref -> String -> Board -> Result String Board
withdrawCopies now reference taskId board =
    activeProcess reference board
        |> Result.andThen
            (\process ->
                case ( List.filter (\task -> task.id == taskId) (tasks process.fields.kind), Dict.get taskId process.states ) of
                    ( [ _ ], Just _ ) ->
                        { board
                            | pending =
                                Dict.map
                                    (\_ item ->
                                        if item.origin == ProcessTask process.id taskId && pendingIsComplete item.fields.content then
                                            { item | origin = Standalone, version = item.version + 1 }

                                        else
                                            item
                                    )
                                    board.pending
                        }
                            |> discardTaskPending now process.id taskId
                            |> advanceLinkVersion now process board
                            |> Ok

                    _ ->
                        Err "El paso no pertenece a la plantilla del proceso."
            )



-- Link changes invalidate earlier send/withdraw intentions even when task states stay the same.


advanceLinkVersion : String -> Process -> Board -> Board -> Board
advanceLinkVersion now process previous updated =
    if previous.pending == updated.pending then
        updated

    else
        { updated | processes = Dict.insert process.id (touch now process) updated.processes }



-- Cancellation retains finalized work and discards every unfinished linked pending atomically.


discardTaskPending : String -> String -> String -> Board -> Board
discardTaskPending now processId taskId board =
    let
        discarded =
            { board
                | pending =
                    Dict.map
                        (\_ item ->
                            if item.origin == ProcessTask processId taskId && not item.deleted && not (pendingIsComplete item.fields.content) then
                                touch now { item | deleted = True }

                            else
                                item
                        )
                        board.pending
            }
    in
    List.foldl normalizePending discarded [ Rolando, Dot, Others ]
        |> advancePendingOrder board


changeProcess : User -> String -> Ref -> String -> TaskChange -> Board -> Result String Board
changeProcess actor now reference taskId change board =
    activeProcess reference board
        |> Result.andThen
            (\process ->
                case ( List.filter (\task -> task.id == taskId) (tasks process.fields.kind), Dict.get taskId process.states ) of
                    ( [ task ], Just state ) ->
                        checkTaskLink process.id taskId change board
                            |> Result.andThen (\_ -> updateTask actor task change state)
                            |> Result.map
                                (\updated ->
                                    let
                                        -- Recognizing an alert changes its version, not the business timestamp.
                                        updatedAt =
                                            if updated.applicability == state.applicability && List.map .completion updated.completions == List.map .completion state.completions then
                                                process.updatedAt

                                            else
                                                now

                                        changed =
                                            { process
                                                | states = Dict.insert taskId updated process.states
                                                , version = process.version + 1
                                                , updatedAt = updatedAt
                                            }

                                        saved =
                                            { board | processes = Dict.insert process.id changed board.processes }
                                    in
                                    if updated.applicability == NotApplicable then
                                        discardTaskPending now process.id taskId saved

                                    else
                                        saved
                                )

                    _ ->
                        Err "El paso no pertenece a la plantilla del proceso."
            )



-- Completed processes retain their task state, but reject every task mutation.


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
                    if WorkPlan.hasUnfinished (WorkPlan.ProcessLink process.id) board.workPlan || (Dict.values board.pending |> List.any (\item -> pendingProcess item == Just process.id && not item.deleted && not (pendingIsComplete item.fields.content))) then
                        Err "Finaliza o descarta los pendientes vinculados antes de completar el proceso."

                    else
                        Ok { board | processes = Dict.insert process.id (touch now { process | status = CompletedProcess }) board.processes }
                )


purgeProcess : User -> Ref -> Board -> Result String Board
purgeProcess actor reference board =
    if actor /= UserOne then
        Err "Solo Rolo puede borrar un proceso."

    else
        current reference board.processes
            |> Result.andThen
                (\process ->
                    if linkedUnfinished (WorkPlan.ProcessLink process.id) board then
                        Err "Termina los trabajos y pendientes vinculados antes de borrar el proceso."

                    else if process.status == CompletedProcess then
                        Ok
                            { board
                                | processes = Dict.remove process.id board.processes
                                , pending =
                                    Dict.map
                                        (\_ item ->
                                            if pendingProcess item == Just process.id then
                                                { item | origin = Standalone, version = item.version + 1 }

                                            else
                                                item
                                        )
                                        board.pending
                            }

                    else
                        Err "Completa el proceso antes de borrarlo definitivamente."
                )


saveTaskNotes : String -> Ref -> String -> String -> Board -> Result String Board
saveTaskNotes now reference taskId notes board =
    if String.length notes > taskNotesLimit then
        Err "Las notas del paso admiten hasta 10000 caracteres."

    else
        activeProcess reference board
            |> Result.andThen
                (\process ->
                    case ( List.filter (\task -> task.id == taskId) (tasks process.fields.kind), Dict.get taskId process.states ) of
                        ( [ _ ], Just state ) ->
                            let
                                updated =
                                    touch now { process | states = Dict.insert taskId { state | notes = String.trim notes } process.states }
                            in
                            Ok { board | processes = Dict.insert process.id updated board.processes }

                        _ ->
                            Err "El paso no pertenece a la plantilla del proceso."
                )



-- Evidence and personal closure remain independent of task completion.


updateTask : User -> Task -> TaskChange -> TaskState -> Result String TaskState
updateTask actor task change state =
    case change of
        SetCompletion owner completion ->
            assignedOwner task owner
                |> Result.andThen (\_ -> canChange actor (ownerState owner state).review)
                |> Result.andThen
                    (\_ ->
                        if state.applicability == NotApplicable then
                            Err "Restaura el paso antes de cambiar su confirmación."

                        else if (ownerState owner state).completion == completion then
                            Ok state

                        else
                            Ok (setOwnerState (OwnerState owner completion (NeedsReview (otherUser actor))) state)
                    )

        ExcludeTask ->
            canChange actor state.applicabilityReview
                |> Result.andThen
                    (\_ ->
                        if not task.allowNotApplicable then
                            Err "Este paso no permite marcar No aplica."

                        else if state.applicability == NotApplicable then
                            Ok state

                        else
                            Ok
                                { state
                                    | applicability = NotApplicable
                                    , applicabilityReview = NeedsReview (otherUser actor)
                                }
                    )

        RestoreTask ->
            canChange actor state.applicabilityReview
                |> Result.map
                    (\_ ->
                        if state.applicability == Applicable then
                            state

                        else
                            { state
                                | applicability = Applicable
                                , applicabilityReview = NeedsReview (otherUser actor)
                            }
                    )

        Acknowledge checkbox ->
            case checkbox of
                CompletionBox owner ->
                    assignedOwner task owner
                        |> Result.andThen (\_ -> acknowledge actor checkbox state)

                ApplicabilityBox ->
                    acknowledge actor checkbox state


canChange : User -> Review -> Result String ()
canChange actor review =
    if review == NeedsReview actor then
        Err "Primero reconoce el cambio del otro usuario en esta casilla."

    else
        Ok ()



-- Each control has its own recipient; acknowledgement never notifies the author.


acknowledge : User -> Checkbox -> TaskState -> Result String TaskState
acknowledge actor checkbox state =
    let
        review =
            case checkbox of
                ApplicabilityBox ->
                    state.applicabilityReview

                CompletionBox owner ->
                    (ownerState owner state).review
    in
    if review /= NeedsReview actor then
        Err "Esta casilla no tiene un cambio pendiente de tu reconocimiento."

    else
        case checkbox of
            ApplicabilityBox ->
                Ok { state | applicabilityReview = Reviewed }

            CompletionBox owner ->
                let
                    part =
                        ownerState owner state
                in
                Ok (setOwnerState { part | review = Reviewed } state)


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
    if Dict.member id board.opportunities || Dict.member id board.pending || Dict.member id board.processes then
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
        Err "El cliente es obligatorio y admite hasta 90 caracteres."

    else if not (validDate fields.startDate) then
        Err "La fecha de inicio debe ser una fecha real con formato AAAA-MM-DD."

    else if String.length fields.context > contextLimit then
        Err "El contexto admite hasta 240 caracteres."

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


linkedUnfinished : WorkPlan.Link -> Board -> Bool
linkedUnfinished link board =
    WorkPlan.hasUnfinished link board.workPlan
        || (Dict.values board.pending
                |> List.any (\pending -> pendingLink board pending == Just link && not (pendingIsComplete pending.fields.content) && pendingCompletion pending.fields.content /= Nothing)
           )


setPendingLink : String -> Ref -> Maybe WorkPlan.Link -> Board -> Result String Board
setPendingLink now reference link board =
    current reference board.pending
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
                                    | pendingLinks =
                                        case link of
                                            Nothing ->
                                                Dict.remove pending.id board.pendingLinks

                                            Just value ->
                                                Dict.insert pending.id value board.pendingLinks
                                    , pending = Dict.insert pending.id (touch now pending) board.pending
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
        Ok { board | pending = Dict.map (\_ -> reactivateIfBoxed now) board.pending }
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
    if Dict.values board.pending |> List.any dangling then
        Err "El elemento relacionado fue borrado. Edita la tarea para elegir otra relación o ninguna."

    else
        Ok board
