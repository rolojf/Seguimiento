module WorkPlan exposing (Actor(..), Agenda, AppointmentFields, Block, BlockState(..), Color(..), Command(..), Context, Edit(..), Fields, History, Link(..), Relation(..), Model, Proposal, Ref, Slot, Snapshot, Status(..), Work, apply, blocked, canExtend, empty, emptyAgenda, history, initBlocks, isAppointment, isFree, linkId, lunch, maxTitleLength, preview, proposalSlots, realized, remaining, scheduleNext, slotKey, slotLabel, started, stateSlot, toAgenda, validate, withWorks, workLink)

import Dict exposing (Dict)
import Set
import WorkDate


type Link
    = OpportunityLink String
    | ProcessLink String


-- Only an appointment may exist without a parent.
type Relation
    = WorkRelation Link
    | AppointmentRelation (Maybe Link)


type Color
    = AppointmentColor
    | VentexOpportunity
    | VentexResponsibility
    | ContractorOpportunity
    | ContractorResponsibility
    | ProcessColor


type alias Snapshot =
    { link : Link, title : String, color : Color }


type alias History =
    { link : Maybe Link, title : String, color : Color }


type alias Slot =
    { day : WorkDate.Day, index : Int }


type BlockState
    = Unscheduled
    | Scheduled Slot
    | Started Slot History
    | Realized Slot History


type alias Block =
    { id : String, state : BlockState }


type Status
    = Open
    | Finished
    | Deleted


type alias Work =
    { id : String, title : String, relation : Relation, status : Status, blocks : List Block, version : Int }


type alias Fields =
    { title : String, link : Link, count : Int }


type alias AppointmentFields =
    { title : String, link : Maybe Link, count : Int }


type alias Ref =
    { id : String, version : Int }


type Edit
    = Create Fields
    | CreateAt Fields Slot
    | Update Ref String Link
    | Schedule Ref Slot
    | Move Ref String Slot
    | MoveToDate Ref String WorkDate.Day
    | Unschedule Ref String
    | Delete Ref


type alias Proposal =
    { id : String, revision : Int, edits : List Edit, nextId : Int }


type alias Agenda =
    { unavailable : Dict String (List Int)
    , lunch : Dict String (List Int)
    , proposals : Dict String Proposal
    , nextId : Int
    }


type alias Model =
    { works : Dict String Work
    , unavailable : Dict String (List Int)
    , lunch : Dict String (List Int)
    , proposals : Dict String Proposal
    , nextId : Int
    }


type Actor
    = Rolo
    | Dot


type alias Context =
    { actor : Actor, links : List Snapshot, day : WorkDate.Day, minute : Int, revision : Int }


type Command
    = Apply Edit
    | CreateAppointment AppointmentFields (Maybe Slot)
    | UpdateAppointment Ref String (Maybe Link)
    | Realize Ref String
    | Finish Ref
    | DeleteBlock Ref String
    | Unplan Ref
    | Reactivate Ref
    | Purge Ref
    | Extend Ref String
    | SetUnavailable WorkDate.Day (List Int)
    | SetAvailability WorkDate.Day (List Int) (List Edit)
    | SetLunch WorkDate.Day Int Int
    | Propose (List Edit)
    | Accept String Int (List Edit)
    | Reject String
    | ScheduleNext Ref Int


maxTitleLength : Int
maxTitleLength =
    30


empty : Model
empty =
    withWorks Dict.empty emptyAgenda


emptyAgenda : Agenda
emptyAgenda =
    { unavailable = Dict.empty, lunch = Dict.empty, proposals = Dict.empty, nextId = 1 }


withWorks : Dict String Work -> Agenda -> Model
withWorks works agenda =
    Model works agenda.unavailable agenda.lunch agenda.proposals agenda.nextId


toAgenda : Model -> Agenda
toAgenda model =
    Agenda model.unavailable model.lunch model.proposals model.nextId


initBlocks : String -> Int -> Result String (List Block)
initBlocks id count =
    if count < 1 || count > 1000 then
        Err "La actividad requiere entre 1 y 1000 bloques."

    else
        Ok (List.range 1 count |> List.map (\index -> Block (id ++ "-block-" ++ String.fromInt index) Unscheduled))


linkId : Link -> String
linkId link =
    case link of
        OpportunityLink id ->
            "opportunity:" ++ id

        ProcessLink id ->
            "process:" ++ id


slotKey : Slot -> String
slotKey slot =
    WorkDate.iso slot.day ++ ":" ++ String.padLeft 2 '0' (String.fromInt slot.index)


slotLabel : Int -> String
slotLabel index =
    String.padLeft 2 '0' (String.fromInt (7 + index // 2))
        ++ (if modBy 2 index == 0 then
                ":00"

            else
                ":30"
           )


remaining : Work -> Int
remaining work =
    List.filter (\block -> block.state == Unscheduled) work.blocks |> List.length


realized : Work -> List ( Slot, History )
realized work =
    List.filterMap
        (\block ->
            case block.state of
                Realized slot snapshot ->
                    Just ( slot, snapshot )

                _ ->
                    Nothing
        )
        work.blocks



-- Finishing records that a slot started, never that Rolo marked it realized.


started : Work -> List ( Slot, History )
started work =
    List.filterMap
        (\block ->
            case block.state of
                Started slot snapshot ->
                    Just ( slot, snapshot )

                _ ->
                    Nothing
        )
        work.blocks


workLink : Work -> Maybe Link
workLink work =
    case work.relation of
        WorkRelation link ->
            Just link

        AppointmentRelation link ->
            link


isAppointment : Work -> Bool
isAppointment work =
    case work.relation of
        AppointmentRelation _ ->
            True

        WorkRelation _ ->
            False


history : List Snapshot -> Work -> Maybe History
history links work =
    case workLink work of
        Just link ->
            links
                |> List.filter (\snapshot -> snapshot.link == link)
                |> List.head
                |> Maybe.map (\snapshot -> History (Just link) snapshot.title snapshot.color)

        Nothing ->
            Just (History Nothing work.title AppointmentColor)


blocked : Model -> WorkDate.Day -> List Int
blocked model day =
    (Dict.get (WorkDate.iso day) model.unavailable |> Maybe.withDefault [])
        ++ lunch model day
        |> Set.fromList
        |> Set.toList


lunch : Model -> WorkDate.Day -> List Int
lunch model day =
    Dict.get (WorkDate.iso day) model.lunch |> Maybe.withDefault [ 15, 16, 17 ]


validSlot : Slot -> Bool
validSlot slot =
    slot.index >= 0 && slot.index < 32


stateSlot : BlockState -> Maybe Slot
stateSlot state =
    case state of
        Unscheduled ->
            Nothing

        Scheduled slot ->
            Just slot

        Started slot _ ->
            Just slot

        Realized slot _ ->
            Just slot


occupied : Model -> List Slot
occupied model =
    Dict.values model.works |> List.concatMap (.blocks >> List.filterMap (.state >> stateSlot))


confirmedFree : Model -> Slot -> Bool
confirmedFree model slot =
    validSlot slot
        && not (List.member slot.index (blocked model slot.day))
        && not (List.member slot (occupied model))


isFree : Model -> Slot -> Bool
isFree model slot =
    confirmedFree model slot && not (List.any (\( _, _, proposed ) -> proposed == slot) (proposalSlots model))


future : Context -> Slot -> Bool
future context slot =
    WorkDate.iso slot.day
        > WorkDate.iso context.day
        || (slot.day == context.day && 420 + 30 * slot.index > context.minute)


canExtend : Work -> Block -> Bool
canExtend work block =
    let
        last =
            work.blocks
                |> List.filterMap (\item -> stateSlot item.state |> Maybe.map (\slot -> ( slotKey slot, item.id )))
                |> List.sortBy Tuple.first
                |> List.reverse
                |> List.head
                |> Maybe.map Tuple.second
    in
    work.status
        == Open
        && remaining work
        == 0
        && last
        == Just block.id


apply : Context -> Command -> Model -> Result String Model
apply context command model =
    case command of
        Propose edits ->
            if List.isEmpty edits || List.length edits > 100 then
                Err "La propuesta debe contener entre 1 y 100 cambios."

            else
                let
                    id =
                        "proposal-" ++ String.fromInt model.nextId

                    proposal =
                        { id = id, revision = context.revision, edits = edits, nextId = model.nextId + 1 }

                    createCount =
                        List.filter isCreate edits
                            |> List.length

                    proposed =
                        { model | proposals = Dict.insert id proposal model.proposals, nextId = model.nextId + createCount + 1 }
                in
                preview proposal model
                    |> Result.andThen (validateLinks context)
                    |> Result.andThen (\_ -> validatePreview model proposed)

        _ ->
            if context.actor /= Rolo then
                Err "Dot solo puede enviar propuestas de Trabajo Profundo."

            else
                applyRolo context command model


applyRolo : Context -> Command -> Model -> Result String Model
applyRolo context command model =
    case command of
        Apply edit ->
            applyEdits context [ edit ] model |> Result.andThen (validateFinal context)

        CreateAppointment fields start ->
            createWork context fields.title (AppointmentRelation fields.link) fields.count start model
                |> Result.andThen (validateFinal context)

        UpdateAppointment reference title link ->
            changeWork reference
                (\work ->
                    if isAppointment work then
                        rename title (AppointmentRelation link) work

                    else
                        Err "La actividad no es una cita."
                )
                model
                |> Result.andThen (validateFinal context)

        Realize reference blockId ->
            changeWork reference
                (\work ->
                    case history context.links work of
                        Nothing ->
                            Err "La relación del trabajo ya no existe."

                        Just snapshot ->
                            changeBlock blockId
                                (\state ->
                                    case state of
                                        Scheduled slot ->
                                            if future context slot then
                                                Err "El bloque todavía está en el futuro."

                                            else
                                                Ok (Realized slot snapshot)

                                        _ ->
                                            Err "Solo se puede realizar un bloque agendado."
                                )
                                work
                )
                model

        Finish reference ->
            changeWork reference
                (\work ->
                    case history context.links work of
                        Nothing ->
                            Err "La relación del trabajo ya no existe."

                        Just snapshot ->
                            Ok
                                { work
                                    | status = Finished
                                    , blocks =
                                        List.filterMap
                                            (\block ->
                                                case block.state of
                                                    Unscheduled ->
                                                        Nothing

                                                    Scheduled slot ->
                                                        if future context slot then
                                                            Nothing

                                                        else
                                                            Just { block | state = Started slot snapshot }

                                                    Started _ _ ->
                                                        Just block

                                                    Realized _ _ ->
                                                        Just block
                                            )
                                            work.blocks
                                }
                )
                model

        ScheduleNext reference count ->
            scheduleNext context Nothing reference count model

        DeleteBlock reference blockId ->
            findWork reference model
                |> Result.andThen
                    (\work ->
                        if not (List.any (\block -> block.id == blockId) work.blocks) then
                            Err "El bloque ya no existe."

                        else
                            let
                                blocks =
                                    List.filter (\block -> block.id /= blockId) work.blocks

                                status =
                                    if List.isEmpty blocks then
                                        Deleted

                                    else
                                        work.status
                            in
                            Ok (saveWork { work | blocks = blocks, status = status } model)
                    )

        Unplan reference ->
            changeWork reference (returnToQueue >> Ok) model
                |> Result.andThen (validateFinal context)

        Reactivate reference ->
            findWork reference model
                |> Result.andThen
                    (\work ->
                        if work.status == Open then
                            Err "El trabajo ya está abierto."

                        else
                            Ok (saveWork (returnToQueue { work | status = Open }) model)
                    )
                |> Result.andThen (validateFinal context)

        Purge reference ->
            findWork reference model
                |> Result.andThen
                    (\work ->
                        if work.status == Open then
                            Err "Solo se pueden borrar definitivamente trabajos terminados o borrados."

                        else
                            Ok { model | works = Dict.remove work.id model.works }
                    )

        Extend reference blockId ->
            changeWork reference
                (\work ->
                    case List.filter (\block -> block.id == blockId) work.blocks |> List.head of
                        Just block ->
                            if canExtend work block then
                                let
                                    next =
                                        stateSlot block.state |> Maybe.map (\slot -> { slot | index = slot.index + 1 })

                                    state =
                                        case next of
                                            Just slot ->
                                                if isFree model slot then
                                                    Scheduled slot

                                                else
                                                    Unscheduled

                                            Nothing ->
                                                Unscheduled
                                in
                                Ok { work | blocks = work.blocks ++ [ { id = newBlockId work, state = state } ] }

                            else
                                Err "Solo el último bloque de un trabajo abierto sin bloques por agendar permite añadir otro."

                        Nothing ->
                            Err "El bloque ya no existe."
                )
                model

        SetLunch day start end ->
            if start < 0 || end > 32 || start > end then
                Err "El horario de comida no es válido."

            else
                let
                    indices =
                        List.range start (end - 1)

                    updated =
                        { model | lunch = Dict.insert (WorkDate.iso day) indices model.lunch }
                in
                if List.any (\slot -> slot.day == day && List.member slot.index (blocked updated day)) (scheduledSlots model) then
                    Err "Reubica los bloques antes de cambiar la comida."

                else
                    Ok updated

        SetAvailability day indices rehomes ->
            applyEdits context rehomes model
                |> Result.andThen (applyRolo context (SetUnavailable day indices))
                |> Result.andThen (validateFinal context)

        SetUnavailable day indices ->
            if List.any (\index -> index < 0 || index >= 32) indices then
                Err "Horario no válido."

            else if List.any (\slot -> slot.day == day && List.member slot.index indices) (scheduledSlots model) then
                Err "Reubica los bloques antes de bloquear ese horario."

            else
                let
                    previousLunch =
                        lunch model day

                    currentLunch =
                        List.filter (\index -> List.member index indices) previousLunch

                    manual =
                        List.filter (\index -> not (List.member index previousLunch)) indices |> Set.fromList |> Set.toList
                in
                Ok { model | unavailable = Dict.insert (WorkDate.iso day) manual model.unavailable, lunch = Dict.insert (WorkDate.iso day) currentLunch model.lunch }

        Accept id revision resolutions ->
            if revision /= context.revision then
                Err "El tablero cambió. Revisa la propuesta de nuevo."

            else
                case Dict.get id model.proposals of
                    Nothing ->
                        Err "La propuesta ya no existe."

                    Just proposal ->
                        let
                            without =
                                { model | proposals = Dict.remove id model.proposals }
                        in
                        applyEdits { context | actor = Dot } proposal.edits { without | nextId = proposal.nextId }
                            |> Result.andThen
                                (\projected ->
                                    applyResolutions context model projected resolutions
                                )
                            |> Result.map (\updated -> { updated | nextId = max model.nextId updated.nextId })
                            |> Result.andThen (validateFinal context)

        Reject id ->
            if Dict.member id model.proposals then
                Ok { model | proposals = Dict.remove id model.proposals }

            else
                Err "La propuesta ya no existe."

        Propose _ ->
            Err "Operación de propuesta no válida."



-- Bound the search rather than looping forever on a full calendar. No model
-- is returned unless the complete requested quantity fits within that horizon.


scheduleHorizon : Int
scheduleHorizon =
    366


scheduleNext : Context -> Maybe Slot -> Ref -> Int -> Model -> Result String Model
scheduleNext context after reference count model =
    if context.actor /= Rolo then
        Err "Solo Rolo puede agendar directamente."

    else
        changeWork reference
            (\work ->
                if count < 1 || count > remaining work then
                    Err "Elige entre uno y el número de bloques aún por agendar."

                else
                    let
                        allowed slot =
                            future context slot
                                && (after |> Maybe.map (\limit -> slotKey slot > slotKey limit) |> Maybe.withDefault True)
                                && isFree model slot

                        slots =
                            List.range 0 (scheduleHorizon - 1)
                                |> List.concatMap (\offset -> List.range 0 31 |> List.map (\index -> Slot (WorkDate.shift offset context.day) index))
                                |> List.filter allowed
                                |> List.take count

                        place block ( available, accumulated ) =
                            case ( block.state, available ) of
                                ( Unscheduled, slot :: rest ) ->
                                    ( rest, { block | state = Scheduled slot } :: accumulated )

                                _ ->
                                    ( available, block :: accumulated )
                    in
                    if List.length slots /= count then
                        Err "No caben todos los bloques solicitados en el próximo año; no se cambió la agenda."

                    else
                        Ok { work | blocks = List.foldl place ( slots, [] ) work.blocks |> Tuple.second |> List.reverse }
            )
            model
            |> Result.andThen (validateFinal context)


newBlockId : Work -> String
newBlockId work =
    let
        -- Closing a work can retain a high-numbered realized block on its own.
        -- Reactivation must not reuse that block's identifier.
        highest =
            work.blocks
                |> List.filterMap (.id >> String.split "-" >> List.reverse >> List.head >> Maybe.andThen String.toInt)
                |> List.maximum
                |> Maybe.withDefault 0
    in
    work.id ++ "-block-" ++ String.fromInt (max highest (work.version + List.length work.blocks) + 1)



-- Returning to the queue preserves historical slots and snapshots. A closed
-- or fully realized work needs one new block to make scheduling possible.


returnToQueue : Work -> Work
returnToQueue work =
    let
        blocks =
            List.map
                (\block ->
                    case block.state of
                        Scheduled _ ->
                            { block | state = Unscheduled }

                        _ ->
                            block
                )
                work.blocks
    in
    { work
        | blocks =
            if List.any (\block -> block.state == Unscheduled) blocks then
                blocks

            else
                blocks ++ [ { id = newBlockId work, state = Unscheduled } ]
    }


findWork : Ref -> Model -> Result String Work
findWork reference model =
    case Dict.get reference.id model.works of
        Nothing ->
            Err "El trabajo ya no existe."

        Just work ->
            if work.version /= reference.version then
                Err "El trabajo cambió. Vuelve a revisarlo."

            else
                Ok work


saveWork : Work -> Model -> Model
saveWork work model =
    { model | works = Dict.insert work.id { work | version = work.version + 1 } model.works }


changeWork : Ref -> (Work -> Result String Work) -> Model -> Result String Model
changeWork reference transform model =
    case Dict.get reference.id model.works of
        Nothing ->
            Err "El trabajo ya no existe."

        Just work ->
            if work.version /= reference.version then
                Err "El trabajo cambió. Vuelve a revisarlo."

            else if work.status /= Open then
                Err "El trabajo ya está terminado o borrado."

            else
                transform work
                    |> Result.map (\updated -> { model | works = Dict.insert work.id { updated | version = work.version + 1 } model.works })


changeBlock : String -> (BlockState -> Result String BlockState) -> Work -> Result String Work
changeBlock id transform work =
    if not (List.any (\block -> block.id == id) work.blocks) then
        Err "El bloque ya no existe."

    else
        List.foldr
            (\block result ->
                Result.map2 (::)
                    (if block.id == id then
                        transform block.state |> Result.map (\state -> { block | state = state })

                     else
                        Ok block
                    )
                    result
            )
            (Ok [])
            work.blocks
            |> Result.map (\blocks -> { work | blocks = blocks })


applyEdits : Context -> List Edit -> Model -> Result String Model
applyEdits context edits model =
    -- Each reference is checked against the initial batch version. Multiple edits of
    -- one work stay atomic without making clients guess intermediate versions.
    let
        createdIds =
            edits
                |> List.filter isCreate
                |> List.indexedMap (\index _ -> "work-" ++ String.fromInt (model.nextId + index))

        check edit =
            case editRef edit of
                Nothing ->
                    Ok ()

                Just reference ->
                    case Dict.get reference.id model.works of
                        Just work ->
                            if context.actor == Dot && isAppointment work then
                                Err "Las propuestas de Dot solo pueden modificar trabajos."

                            else if work.version /= reference.version then
                                Err "La propuesta quedó obsoleta: el trabajo cambió."

                            else
                                Ok ()

                        Nothing ->
                            if reference.version == 1 && List.member reference.id createdIds then
                                Ok ()

                            else
                                Err "El trabajo de la propuesta ya no existe."

        run edit result =
            result |> Result.andThen (\current -> applyEdit context (refreshRef current edit) current)
    in
    List.foldl (\edit result -> result |> Result.andThen (\_ -> check edit)) (Ok ()) edits
        |> Result.andThen (\_ -> List.foldl run (Ok model) edits)


isCreate : Edit -> Bool
isCreate edit =
    case edit of
        Create _ ->
            True

        CreateAt _ _ ->
            True

        _ ->
            False


editRef : Edit -> Maybe Ref
editRef edit =
    case edit of
        Create _ ->
            Nothing

        CreateAt _ _ ->
            Nothing

        Update reference _ _ ->
            Just reference

        Schedule reference _ ->
            Just reference

        Move reference _ _ ->
            Just reference

        MoveToDate reference _ _ ->
            Just reference

        Unschedule reference _ ->
            Just reference

        Delete reference ->
            Just reference


refreshRef : Model -> Edit -> Edit
refreshRef model edit =
    let
        fresh reference =
            { reference | version = Dict.get reference.id model.works |> Maybe.map .version |> Maybe.withDefault reference.version }
    in
    case edit of
        Create _ ->
            edit

        CreateAt _ _ ->
            edit

        Update reference title link ->
            Update (fresh reference) title link

        Schedule reference slot ->
            Schedule (fresh reference) slot

        Move reference block slot ->
            Move (fresh reference) block slot

        MoveToDate reference block day ->
            MoveToDate (fresh reference) block day

        Unschedule reference block ->
            Unschedule (fresh reference) block

        Delete reference ->
            Delete (fresh reference)


applyEdit : Context -> Edit -> Model -> Result String Model
applyEdit context edit model =
    case edit of
        Create fields ->
            createWork context fields.title (WorkRelation fields.link) fields.count Nothing model

        CreateAt fields start ->
            createWork context fields.title (WorkRelation fields.link) fields.count (Just start) model

        Update reference title link ->
            changeWork reference
                (\work ->
                    if isAppointment work then
                        Err "Edita la cita desde su formulario."

                    else
                        rename title (WorkRelation link) work
                )
                model

        Schedule reference start ->
            changeWork reference (scheduleWork context model start) model

        Move reference blockId slot ->
            if validSlot slot then
                changeWork reference (changeBlock blockId (moveState slot)) model

            else
                Err "Horario no válido."

        MoveToDate reference blockId day ->
            let
                cleared =
                    Dict.get reference.id model.works
                        |> Maybe.map (\work -> { model | works = Dict.insert work.id { work | blocks = List.filter (\block -> block.id /= blockId) work.blocks } model.works })
                        |> Maybe.withDefault model

                available =
                    List.range 0 31 |> List.map (\index -> { day = day, index = index }) |> List.filter (isFree cleared) |> List.head
            in
            case available of
                Nothing ->
                    Err "La fecha está llena. El bloque conserva su horario."

                Just slot ->
                    changeWork reference (changeBlock blockId (moveState slot)) model

        Unschedule reference blockId ->
            changeWork reference
                (changeBlock blockId
                    (\state ->
                        case state of
                            Scheduled _ ->
                                Ok Unscheduled

                            _ ->
                                Err "Solo se puede reagendar un bloque sin realizar."
                    )
                )
                model

        Delete reference ->
            case Dict.get reference.id model.works of
                Nothing ->
                    Err "El trabajo ya no existe."

                Just work ->
                    if work.version /= reference.version || work.status == Deleted then
                        Err "El trabajo cambió o ya fue borrado."

                    else
                        Ok
                            { model
                                | works =
                                    Dict.insert work.id
                                        { work
                                            | status = Deleted
                                            , version = work.version + 1
                                            , blocks =
                                                List.filter
                                                    (\block ->
                                                        case block.state of
                                                            Started _ _ ->
                                                                True

                                                            Realized _ _ ->
                                                                True

                                                            _ ->
                                                                False
                                                    )
                                                    work.blocks
                                        }
                                        model.works
                            }


rename : String -> Relation -> Work -> Result String Work
rename title relation work =
    if String.isEmpty (String.trim title) || (title /= work.title && String.length title > maxTitleLength) then
        Err "El título requiere entre 1 y 30 caracteres."

    else
        Ok { work | title = String.trim title, relation = relation }


createWork : Context -> String -> Relation -> Int -> Maybe Slot -> Model -> Result String Model
createWork context title relation count start model =
    let
        id =
            "work-" ++ String.fromInt model.nextId
    in
    if Dict.member id model.works then
        Err "El identificador del nuevo trabajo ya existe."

    else if String.isEmpty (String.trim title) || String.length title > maxTitleLength then
        Err "El título requiere entre 1 y 30 caracteres."

    else
        initBlocks id count
            |> Result.andThen
                (\blocks ->
                    let
                        work =
                            Work id (String.trim title) relation Open blocks 1
                    in
                    case start of
                        Nothing ->
                            Ok work

                        Just slot ->
                            scheduleWork context model slot work
                )
            -- Insert only after scheduling succeeds: an unavailable start creates nothing.
            |> Result.map (\updated -> { model | works = Dict.insert id updated model.works, nextId = model.nextId + 1 })


scheduleWork : Context -> Model -> Slot -> Work -> Result String Work
scheduleWork context model start work =
    let
        step block ( index, stopped, accumulated ) =
            if block.state /= Unscheduled || stopped then
                ( index, stopped, accumulated ++ [ block ] )

            else
                let
                    slot =
                        { start | index = index }

                    available =
                        if context.actor == Dot then
                            validSlot slot && not (List.member slot.index (blocked model slot.day))

                        else
                            isFree model slot
                in
                if available then
                    ( index + 1, False, accumulated ++ [ { block | state = Scheduled slot } ] )

                else
                    ( index, True, accumulated ++ [ block ] )

        ( _, _, blocks ) =
            List.foldl step ( start.index, False, [] ) work.blocks
    in
    if not (validSlot start) then
        Err "Horario no válido."

    else if blocks == work.blocks then
        Err "No hay espacio consecutivo disponible desde ese horario."

    else
        Ok { work | blocks = blocks }


moveState : Slot -> BlockState -> Result String BlockState
moveState slot state =
    case state of
        Scheduled _ ->
            Ok (Scheduled slot)

        Unscheduled ->
            Ok (Scheduled slot)

        Started _ _ ->
            Err "Un bloque empezado conserva su fecha histórica."

        Realized _ _ ->
            Err "Un bloque realizado conserva su fecha histórica."


validateLinks : Context -> Model -> Result String Model
validateLinks context model =
    if Dict.values model.works |> List.any (\work -> work.status == Open && history context.links work == Nothing) then
        Err "Cada trabajo abierto necesita una oportunidad o proceso existente."

    else
        Ok model


validateFinal : Context -> Model -> Result String Model
validateFinal context model =
    let
        slots =
            occupied model

        keys =
            List.map slotKey slots

        blockedScheduled =
            Dict.values model.works
                |> List.concatMap .blocks
                |> List.any
                    (\block ->
                        case block.state of
                            Scheduled slot ->
                                not (validSlot slot) || List.member slot.index (blocked model slot.day)

                            _ ->
                                False
                    )
    in
    if Set.size (Set.fromList keys) /= List.length keys then
        Err "Hay bloques que se empalman. Reubícalos antes de confirmar el conjunto."

    else if blockedScheduled then
        Err "La planificación contiene horarios no disponibles."

    else
        validateLinks context model



-- A stable seed reserves identifiers when Dot submits new work. Rolo can move
-- its preview blocks during the same atomic acceptance, without inventing ids.


preview : Proposal -> Model -> Result String Model
preview proposal model =
    case WorkDate.parse "2000-01-01" of
        Nothing ->
            Err "Fecha interna inválida."

        Just day ->
            applyEdits
                { actor = Dot, links = [], day = day, minute = 0, revision = proposal.revision }
                proposal.edits
                { model | proposals = Dict.empty, nextId = proposal.nextId }


applyResolutions : Context -> Model -> Model -> List Edit -> Result String Model
applyResolutions context original projected edits =
    let
        check edit =
            case editRef edit of
                Nothing ->
                    Ok ()

                Just reference ->
                    let
                        matches model =
                            Dict.get reference.id model.works |> Maybe.map (\work -> work.version == reference.version) |> Maybe.withDefault False
                    in
                    if matches original || matches projected then
                        Ok ()

                    else
                        Err "Un trabajo de la resolución cambió."
    in
    List.foldl (\edit result -> result |> Result.andThen (\_ -> check edit)) (Ok ()) edits
        |> Result.andThen (\_ -> List.foldl (\edit result -> result |> Result.andThen (\current -> applyEdit context (refreshRef current edit) current)) (Ok projected) edits)


proposalTargets : Model -> Proposal -> List ( String, String, Slot )
proposalTargets model proposal =
    preview proposal model
        |> Result.toMaybe
        |> Maybe.map
            (\projected ->
                Dict.values projected.works
                    |> List.concatMap
                        (\work ->
                            let
                                before =
                                    Dict.get work.id model.works |> Maybe.map .blocks |> Maybe.withDefault []
                            in
                            work.blocks
                                |> List.filter (\block -> not (List.member block before))
                                |> List.filterMap
                                    (\block ->
                                        case block.state of
                                            Scheduled slot ->
                                                Just ( proposal.id, work.title, slot )

                                            _ ->
                                                Nothing
                                    )
                        )
            )
        |> Maybe.withDefault []


proposalOrigins : Model -> Proposal -> List ( String, String, Slot )
proposalOrigins model proposal =
    let
        annotate label reference selected =
            Dict.get reference.id model.works
                |> Maybe.map
                    (\work ->
                        work.blocks
                            |> List.filter (\block -> selected == Nothing || selected == Just block.id)
                            |> List.filterMap
                                (\block ->
                                    case block.state of
                                        Scheduled slot ->
                                            Just ( proposal.id, label ++ work.title, slot )

                                        _ ->
                                            Nothing
                                )
                    )
                |> Maybe.withDefault []

        origin edit =
            case edit of
                Update reference _ _ ->
                    annotate "Cambiar · " reference Nothing

                Unschedule reference block ->
                    annotate "Retirar · " reference (Just block)

                Delete reference ->
                    annotate "Borrar · " reference Nothing

                Move reference block _ ->
                    annotate "Mover · " reference (Just block)

                MoveToDate reference block _ ->
                    annotate "Mover · " reference (Just block)

                _ ->
                    []
    in
    List.concatMap origin proposal.edits


proposalSlots : Model -> List ( String, String, Slot )
proposalSlots model =
    let
        add ( id, title, slot ) grouped =
            Dict.update (id ++ ":" ++ slotKey slot)
                (\previous ->
                    case previous of
                        Nothing ->
                            Just ( id, title, slot )

                        Just ( _, previousTitle, _ ) ->
                            Just
                                ( id
                                , if previousTitle == title then
                                    title

                                  else
                                    previousTitle ++ " / " ++ title
                                , slot
                                )
                )
                grouped

        project proposal =
            proposalTargets model proposal ++ proposalOrigins model proposal
    in
    Dict.values model.proposals
        |> List.concatMap project
        |> List.foldl add Dict.empty
        |> Dict.values


validatePreview : Model -> Model -> Result String Model
validatePreview _ proposed =
    let
        keys =
            proposalSlots proposed |> List.map (\( _, _, slot ) -> slotKey slot)

        targets =
            Dict.values proposed.proposals |> List.concatMap (proposalTargets proposed) |> List.map (\( _, _, slot ) -> slotKey slot)
    in
    if Set.size (Set.fromList keys) /= List.length keys || Set.size (Set.fromList targets) /= List.length targets then
        Err "Ese horario ya tiene una propuesta visible. Revisa la propuesta anterior."

    else
        Ok proposed


scheduledSlots : Model -> List Slot
scheduledSlots model =
    Dict.values model.works
        |> List.concatMap .blocks
        |> List.filterMap
            (\block ->
                case block.state of
                    Scheduled slot ->
                        Just slot

                    _ ->
                        Nothing
            )


validate : Context -> Model -> Result String ()
validate context model =
    let
        workIds =
            Dict.keys model.works

        proposalIds =
            Dict.keys model.proposals

        blockIds =
            Dict.values model.works |> List.concatMap (.blocks >> List.map .id)

        unique values =
            Set.size (Set.fromList values) == List.length values

        sequence prefix id =
            if String.startsWith prefix id then
                String.dropLeft (String.length prefix) id |> String.toInt |> Maybe.withDefault 0

            else
                0

        reserved proposal =
            proposal.nextId
                + List.length (List.filter isCreate proposal.edits)
                - 1

        reservedIds proposal =
            List.range proposal.nextId (reserved proposal) |> List.map (\index -> "work-" ++ String.fromInt index)

        reservations =
            Dict.values model.proposals |> List.concatMap reservedIds

        validReservations =
            unique reservations
                && not (List.any (\id -> Dict.member id model.works) reservations)
                && List.all (\proposal -> proposal.nextId > 0 && proposal.revision >= 0 && not (List.isEmpty proposal.edits) && List.length proposal.edits <= 100) (Dict.values model.proposals)

        maxSequence =
            List.maximum (List.map (sequence "work-") workIds ++ List.map (sequence "proposal-") proposalIds ++ List.map reserved (Dict.values model.proposals)) |> Maybe.withDefault 0

        nextFree =
            model.nextId > maxSequence

        validWork work =
            not (String.isEmpty (String.trim work.title))
                && String.length work.title
                <= 90
                && work.version
                >= 1
                && not (List.isEmpty work.blocks && work.status == Open)
                && List.all
                    (\block ->
                        case ( work.status, block.state ) of
                            ( Deleted, Started _ _ ) ->
                                True

                            ( Deleted, Realized _ _ ) ->
                                True

                            ( Deleted, _ ) ->
                                False

                            ( Finished, Unscheduled ) ->
                                False

                            _ ->
                                True
                    )
                    work.blocks
                && List.all (\block -> not (String.isEmpty block.id) && (stateSlot block.state |> Maybe.map validSlot |> Maybe.withDefault True)) work.blocks

        validDays =
            (Dict.toList model.unavailable ++ Dict.toList model.lunch) |> List.all (\( day, indices ) -> WorkDate.parse day /= Nothing && List.all (\index -> index >= 0 && index < 32) indices && unique indices)
    in
    if model.nextId < 1 || not nextFree || not validReservations || not (unique blockIds) || not validDays || not (List.all validWork (Dict.values model.works)) then
        Err "El respaldo contiene datos de Trabajo Profundo no válidos."

    else
        validateFinal context model |> Result.map (\_ -> ())
