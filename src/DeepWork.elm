module DeepWork exposing (Model, Msg(..), finishWork, init, initCmd, isEditingOpen, isLocal, isModal, listView, newWork, openWorkIds, workIds, scheduleView, settle, subscriptions, update, view)

import Activity
import ActivityUi
import Browser.Dom
import Browser.Events
import Calendar
import Date exposing (Date)
import Dict exposing (Dict)
import Domain exposing (Board, Category(..), Change(..), Kind(..), SaveState(..), User(..))
import Html exposing (Html)
import Html.Attributes as A
import Html.Events as E
import Json.Decode as Decode
import Json.Encode as Encode
import Pending exposing (ItemFilter(..))
import Task
import Time
import WorkDate exposing (Day)
import WorkPlan as W



-- A single selected day drives every view; the actual clock remains independent.


type alias Model =
    { day : Day
    , clock : Maybe Int
    , scope : Calendar.Scope
    , title : String
    , link : String
    , count : String
    , editor : DraftMode
    , draftKind : DraftKind
    , viewport : { width : Int, height : Int }
    , blocking : Bool
    , menu : Maybe BlockMenu
    , chosen : Maybe Drag
    , drag : Maybe Drag
    , moveDate : String
    , moveTime : String
    , lunchStart : String
    , lunchEnd : String
    , lunchEditing : Bool
    , review : Maybe Review
    , error : Maybe String
    , listing : Listing
    , parentTitle : String
    , parentCategory : Category
    , parentKind : Kind
    , parentBefore : Maybe (List String)
    , request : Request
    , scheduling : Maybe ( W.Ref, String )
    , shifts : Dict String String
    }


type DraftKind
    = WorkDraft
    | AppointmentDraft


type DraftMode
    = ClosedEditor
    | NewWork
    | EditWork W.Ref
    | AtSlot W.Slot Anchor


type Listing
    = NoListing
    | OpenWorks
    | ArchivedWorks


type alias BlockMenu =
    { work : String, block : String, selected : String, anchor : Anchor }


type alias Anchor =
    { x : Float, y : Float }


type Request
    = Idle
    | SavingWork
    | SavingParent


type Drag
    = WholeWork String
    | OneBlock String String


type alias GridData =
    { confirmed : Dict String (List ( W.Work, W.Block ))
    , proposed : Dict String (List ( String, String, W.Slot ))
    , history : Dict String (List HistoryMark)
    }


type alias HistoryMark =
    { snapshot : W.History, status : W.Status, kind : HistoryKind }


type HistoryKind
    = ScheduledMark
    | RealizedMark
    | StartedMark


type alias Review =
    { id : String
    , revision : Int
    , moves : List W.Edit
    , work : String
    , block : String
    , day : String
    , time : String
    }


type Msg
    = Tick Time.Posix
    | Navigate Int
    | PickDate String
    | Today
    | Scope Calendar.Scope
    | Title String
    | SetDraftKind DraftKind
    | Link String
    | Count String
    | Save
    | Resize Int Int
    | Viewport Browser.Dom.Viewport
    | ClickSlot W.Slot Anchor
    | ToggleBlocking
    | Menu String String Anchor
    | MenuBlock String
    | Focused (Result Browser.Dom.Error ())
    | CloseOverlay
    | Edit String
    | Cancel
    | Choose Drag
    | ScheduleWork String
    | StartDrag Drag
    | EndDrag
    | Drop W.Slot
    | MoveDate String
    | MoveTime String
    | Place
    | Unplace
    | Do W.Command
    | Delete String
    | ToggleSlot W.Slot
    | ToggleDay
    | LunchStart String
    | LunchEnd String
    | SaveLunch
    | ReviewProposal String
    | ReviewWork String
    | ReviewBlock String
    | ReviewDate String
    | ReviewTime String
    | AddResolution
    | ClearResolutions
    | Accept
    | Reject String
    | ShowListing Listing
    | FocusAt String
    | ToggleEditor
    | OpenMenu String String Anchor
    | ParentTitle String
    | ParentCategory Category
    | ParentKind Kind
    | CreateParent
    | Ignore
    | ActivityAction ActivityUi.Msg
    | ScheduleCount String
    | SaveSchedule
    | CancelSchedule
    | WorkShift String String
    | ShiftWork String


init : Model
init =
    { day = WorkDate.today 0
    , clock = Nothing
    , scope = Calendar.Week
    , title = ""
    , link = ""
    , count = "1"
    , editor = ClosedEditor
    , draftKind = WorkDraft
    , viewport = { width = 1280, height = 800 }
    , blocking = False
    , menu = Nothing
    , chosen = Nothing
    , drag = Nothing
    , moveDate = ""
    , moveTime = "first"
    , lunchStart = "15"
    , lunchEnd = "18"
    , lunchEditing = False
    , review = Nothing
    , error = Nothing
    , listing = NoListing
    , parentTitle = ""
    , parentCategory = Ventex
    , parentKind = OpportunityKind
    , parentBefore = Nothing
    , request = Idle
    , scheduling = Nothing
    , shifts = Dict.empty
    }


initCmd : Cmd Msg
initCmd =
    Cmd.batch [ Task.perform Tick Time.now, Task.perform Viewport Browser.Dom.getViewport ]


subscriptions : Model -> Sub Msg
subscriptions _ =
    Sub.batch
        [ Time.every 1000 Tick
        , Browser.Events.onResize Resize
        , Browser.Events.onKeyDown
            (Decode.field "key" Decode.string
                |> Decode.andThen
                    (\key ->
                        if key == "Escape" then
                            Decode.succeed CloseOverlay

                        else
                            Decode.fail "Not Escape"
                    )
            )
        ]


isLocal : Msg -> Bool
isLocal msg =
    case msg of
        Tick _ ->
            True

        EndDrag ->
            True

        Resize _ _ ->
            True

        Viewport _ ->
            True

        Focused _ ->
            True

        FocusAt _ ->
            True

        CloseOverlay ->
            True

        Ignore ->
            True

        _ ->
            False


isModal : Model -> Bool
isModal model =
    model.listing /= NoListing || model.scheduling /= Nothing


settle : Result String () -> Model -> Model
settle result model =
    case result of
        Err error ->
            { model | error = Just error, parentBefore = Nothing, request = Idle }

        Ok () ->
            if model.request == SavingParent then
                { model | error = Nothing, request = Idle }

            else
                { model | title = "", editor = ClosedEditor, chosen = Nothing, drag = Nothing, menu = Nothing, review = Nothing, error = Nothing, lunchEditing = False, request = Idle }


update : User -> Maybe W.Link -> Msg -> Board -> Model -> ( Model, Cmd Msg, Maybe Change )
update user selectedLink msg board model =
    let
        local next =
            ( next, Cmd.none, Nothing )

        send command =
            ( { model | error = Nothing, drag = Nothing, menu = Nothing, request = SavingWork }
            , if model.listing /= NoListing then
                Task.attempt Focused (Browser.Dom.focus "work-list-dialog")

              else
                Cmd.none
            , Just (WorkChange command)
            )

        editCommand edit =
            if
                case edit of
                    W.Create fields ->
                        String.length fields.title > W.maxTitleLength

                    W.CreateAt fields _ ->
                        String.length fields.title > W.maxTitleLength

                    _ ->
                        False
            then
                local { model | error = Just "El título del trabajo debe tener como máximo 30 caracteres." }

            else if user == UserOne then
                send (W.Apply edit)

            else
                send (W.Propose [ edit ])

        fail message =
            local { model | error = Just message }
    in
    case msg of
        ActivityAction _ ->
            local model

        ScheduleCount value ->
            local { model | scheduling = Maybe.map (\( ref, _ ) -> ( ref, value )) model.scheduling }

        CancelSchedule ->
            local { model | scheduling = Nothing }

        SaveSchedule ->
            case model.scheduling of
                Just ( reference, value ) ->
                    case String.toInt value of
                        Just count ->
                            ( { model | scheduling = Nothing, request = SavingWork }, Cmd.none, Just (WorkChange (W.ScheduleNext reference count)) )

                        Nothing ->
                            fail "Elige una cantidad entera de bloques."

                Nothing ->
                    local model

        WorkShift id value ->
            local { model | shifts = Dict.insert id value model.shifts }

        ShiftWork id ->
            case ( Dict.get id (Domain.works board), Dict.get id model.shifts |> Maybe.andThen String.toInt ) of
                ( Just work, Just steps ) ->
                    ( model, Cmd.none, Just (MoveWork board.revision (refOf work) (negate steps)) )

                _ ->
                    fail "Indica cuántas posiciones mover."

        Tick now ->
            let
                millis =
                    Time.posixToMillis now

                selected =
                    case model.clock of
                        Nothing ->
                            WorkDate.today millis

                        Just _ ->
                            model.day

                newParent =
                    model.parentBefore
                        |> Maybe.andThen (\before -> Dict.keys board.opportunities |> List.filter (\id -> not (List.member id before) && (Dict.get id board.opportunities |> Maybe.map (\opportunity -> opportunity.fields.title == String.trim model.parentTitle && opportunity.fields.category == model.parentCategory && opportunity.fields.kind == model.parentKind) |> Maybe.withDefault False)) |> List.head)

                next =
                    { model
                        | clock = Just millis
                        , day = selected
                        , link = newParent |> Maybe.map (\id -> "o:" ++ id) |> Maybe.withDefault model.link
                        , parentBefore =
                            if newParent /= Nothing then
                                Nothing

                            else
                                model.parentBefore
                        , parentTitle =
                            if newParent /= Nothing then
                                ""

                            else
                                model.parentTitle
                    }
            in
            local
                (if model.lunchEditing then
                    next

                 else
                    selectDay board selected next
                )

        Navigate offset ->
            local (selectDay board (WorkDate.shift offset model.day) model)

        PickDate value ->
            case WorkDate.parse value of
                Just day ->
                    local (selectDay board day model)

                Nothing ->
                    local model

        Today ->
            local (selectDay board (model.clock |> Maybe.map WorkDate.today |> Maybe.withDefault model.day) model)

        Scope scope ->
            local { model | scope = scope }

        SetDraftKind kind ->
            if user == UserOne && not (isEditing model.editor) then
                local { model | draftKind = kind }

            else
                local model

        Title title ->
            local { model | title = title }

        Link link ->
            local { model | link = link }

        Count count ->
            local { model | count = count }

        Viewport viewport ->
            local { model | viewport = { width = round viewport.viewport.width, height = round viewport.viewport.height } }

        Resize width height ->
            local { model | viewport = { width = width, height = height } }

        ToggleEditor ->
            local
                { model
                    | draftKind = WorkDraft
                    , link =
                        if model.editor == ClosedEditor then
                            selectedLink |> Maybe.map linkValue |> Maybe.withDefault ""

                        else
                            model.link
                    , count =
                        if model.editor == ClosedEditor then
                            "1"

                        else
                            model.count
                    , editor =
                        if model.editor == ClosedEditor then
                            NewWork

                        else
                            ClosedEditor
                }

        FocusAt target ->
            ( model, Task.attempt Focused (Browser.Dom.focus target), Nothing )

        OpenMenu work block anchor ->
            local { model | menu = Just { work = work, block = block, selected = firstPending board work block, anchor = anchor } }

        CloseOverlay ->
            let
                next =
                    { model | menu = Nothing, error = Nothing, listing = NoListing, scheduling = Nothing }
            in
            case model.editor of
                AtSlot slot _ ->
                    ( { next | editor = ClosedEditor, title = "", link = "" }, Task.attempt Focused (Browser.Dom.focus (cellId slot)), Nothing )

                _ ->
                    if model.listing /= NoListing then
                        ( next, Task.attempt Focused (Browser.Dom.focus (listingTrigger model.listing)), Nothing )

                    else
                        local next

        Focused _ ->
            local model

        Menu work block anchor ->
            local
                { model
                    | menu =
                        if menuOpen model work block then
                            Nothing

                        else
                            Just { work = work, block = block, selected = firstPending board work block, anchor = anchor }
                }

        MenuBlock block ->
            local { model | menu = Maybe.map (\menu -> { menu | selected = block }) model.menu }

        ToggleBlocking ->
            if user == UserOne then
                local { model | blocking = not model.blocking, chosen = Nothing, editor = ClosedEditor, menu = Nothing }

            else
                local model

        ClickSlot slot anchor ->
            if model.chosen /= Nothing then
                update user selectedLink (Drop slot) board model

            else if List.member slot.index (W.blocked (Domain.agenda board) slot.day) then
                if user == UserOne then
                    update user selectedLink (ToggleSlot slot) board model

                else
                    local model

            else if model.blocking && user == UserOne then
                update user selectedLink (ToggleSlot slot) board model

            else
                ( { model | editor = AtSlot slot anchor, draftKind = WorkDraft, title = "", link = selectedLink |> Maybe.map linkValue |> Maybe.withDefault "", count = "1", error = Nothing, menu = Nothing }, Task.attempt Focused (Browser.Dom.focus "work-cell-title"), Nothing )

        Save ->
            let
                relation =
                    parseLink model.link

                new start create =
                    case String.toInt model.count of
                        Just count ->
                            create start count

                        Nothing ->
                            fail "Indica un número entero de bloques previstos."
            in
            case ( model.draftKind, relation ) of
                ( AppointmentDraft, _ ) ->
                    if user /= UserOne then
                        fail "Solo Rolo puede guardar citas."

                    else if model.link /= "" && relation == Nothing then
                        fail "Termina de crear la relación o elige Sin vínculo."

                    else
                        case model.editor of
                            ClosedEditor ->
                                local model

                            EditWork ref ->
                                send (W.UpdateAppointment ref model.title relation)

                            NewWork ->
                                new Nothing (\start count -> send (W.CreateAppointment (W.AppointmentFields model.title relation count) start))

                            AtSlot slot _ ->
                                new (Just slot) (\start count -> send (W.CreateAppointment (W.AppointmentFields model.title relation count) start))

                ( WorkDraft, Just link ) ->
                    case model.editor of
                        ClosedEditor ->
                            local model

                        EditWork ref ->
                            editCommand (W.Update ref model.title link)

                        NewWork ->
                            new Nothing (\_ count -> editCommand (W.Create (W.Fields model.title link count)))

                        AtSlot slot _ ->
                            new (Just slot) (\_ count -> editCommand (W.CreateAt (W.Fields model.title link count) slot))

                ( WorkDraft, Nothing ) ->
                    fail "Elige la oportunidad, responsabilidad o proceso de este trabajo."

        Edit id ->
            case Dict.get id (Domain.works board) of
                Just work ->
                    if work.status /= W.Open || (W.isAppointment work && user /= UserOne) then
                        local model

                    else
                        ( { model
                            | title = work.title
                            , link = W.workLink work |> Maybe.map linkValue |> Maybe.withDefault ""
                            , editor = EditWork (refOf work)
                            , draftKind = if W.isAppointment work then AppointmentDraft else WorkDraft
                            , listing = NoListing
                            , error = Nothing
                            , menu = Nothing
                          }
                        , Task.attempt Focused (Browser.Dom.focus "work-draft-title")
                        , Nothing
                        )

                Nothing ->
                    local model

        Cancel ->
            let
                next =
                    { model | title = "", link = "", editor = ClosedEditor, chosen = Nothing, review = Nothing, menu = Nothing, error = Nothing }
            in
            case model.editor of
                AtSlot slot _ ->
                    ( next, Task.attempt Focused (Browser.Dom.focus (cellId slot)), Nothing )

                _ ->
                    local next

        ScheduleWork id ->
            case user of
                UserOne ->
                    case Dict.get id (Domain.works board) of
                        Just work ->
                            ( { model | scheduling = Just ( refOf work, String.fromInt (W.remaining work) ), chosen = Nothing, drag = Nothing, menu = Nothing, listing = NoListing }
                            , Task.attempt Focused (Browser.Dom.focus "schedule-count")
                            , Nothing
                            )

                        Nothing ->
                            fail "El trabajo ya no existe."

                UserTwo ->
                    fail "Solo Rolo puede agendar directamente."

        Choose drag ->
            ( { model | chosen = Just drag, scheduling = Nothing, blocking = False, editor = ClosedEditor, listing = NoListing, menu = Nothing, moveDate = WorkDate.iso model.day, moveTime = "first" }
            , Task.attempt Focused (Browser.Dom.focus "work-placement")
            , Nothing
            )

        StartDrag drag ->
            local { model | drag = Just drag, blocking = False, editor = ClosedEditor, menu = Nothing }

        EndDrag ->
            local { model | drag = Nothing }

        Drop slot ->
            case model.drag of
                Just drag ->
                    case placement board drag slot of
                        Just edit ->
                            editCommand edit

                        Nothing ->
                            local { model | drag = Nothing }

                Nothing ->
                    case model.chosen |> Maybe.andThen (\drag -> placement board drag slot) of
                        Just edit ->
                            editCommand edit

                        Nothing ->
                            local model

        MoveDate value ->
            local { model | moveDate = value }

        MoveTime value ->
            local { model | moveTime = value }

        Place ->
            case ( model.chosen, WorkDate.parse model.moveDate ) of
                ( Just drag, Just day ) ->
                    case drag of
                        OneBlock workId blockId ->
                            case Dict.get workId (Domain.works board) of
                                Just work ->
                                    if model.moveTime == "first" then
                                        editCommand (W.MoveToDate (refOf work) blockId day)

                                    else
                                        case String.toInt model.moveTime of
                                            Just index ->
                                                editCommand (W.Move (refOf work) blockId { day = day, index = index })

                                            Nothing ->
                                                fail "Elige una hora válida."

                                Nothing ->
                                    fail "El trabajo ya no está disponible."

                        WholeWork _ ->
                            let
                                index =
                                    if model.moveTime == "first" then
                                        List.range 0 31 |> List.filter (\i -> W.isFree (Domain.agenda board) { day = day, index = i }) |> List.head

                                    else
                                        String.toInt model.moveTime
                            in
                            case index |> Maybe.andThen (\i -> placement board drag { day = day, index = i }) of
                                Just edit ->
                                    editCommand edit

                                Nothing ->
                                    fail "La fecha elegida está llena; el trabajo permanece por agendar."

                _ ->
                    fail "Selecciona un trabajo y una fecha válida."

        Unplace ->
            case model.chosen of
                Just (OneBlock workId blockId) ->
                    case Dict.get workId (Domain.works board) of
                        Just work ->
                            editCommand (W.Unschedule (refOf work) blockId)

                        Nothing ->
                            fail "El trabajo ya no está disponible."

                _ ->
                    local model

        Do command ->
            send command

        Delete id ->
            case Dict.get id (Domain.works board) of
                Just work ->
                    editCommand (W.Delete (refOf work))

                Nothing ->
                    local model

        ToggleSlot slot ->
            if user /= UserOne then
                local model

            else
                let
                    blocked =
                        W.blocked (Domain.agenda board) slot.day

                    indices =
                        if List.member slot.index blocked then
                            List.filter ((/=) slot.index) blocked

                        else
                            slot.index :: blocked
                in
                send (W.SetUnavailable slot.day indices)

        ToggleDay ->
            send
                (W.SetUnavailable model.day
                    (if List.length (W.blocked (Domain.agenda board) model.day) == 32 then
                        []

                     else
                        List.range 0 31
                    )
                )

        LunchStart value ->
            local { model | lunchStart = value, lunchEditing = True }

        LunchEnd value ->
            local { model | lunchEnd = value, lunchEditing = True }

        SaveLunch ->
            case ( String.toInt model.lunchStart, String.toInt model.lunchEnd ) of
                ( Just start, Just end ) ->
                    if end <= start then
                        fail "La comida debe terminar después de comenzar."

                    else
                        send (W.SetLunch model.day start end)

                _ ->
                    fail "Elige horas válidas para la comida."

        ReviewProposal id ->
            local { model | review = Just { id = id, revision = board.revision, moves = [], work = "", block = "", day = WorkDate.iso model.day, time = "0" } }

        ReviewWork id ->
            local { model | review = Maybe.map (\review -> { review | work = id, block = "" }) model.review }

        ReviewBlock id ->
            local { model | review = Maybe.map (\review -> { review | block = id }) model.review }

        ReviewDate day ->
            local { model | review = Maybe.map (\review -> { review | day = day }) model.review }

        ReviewTime time ->
            local { model | review = Maybe.map (\review -> { review | time = time }) model.review }

        AddResolution ->
            case model.review of
                Just review ->
                    case ( Dict.get review.work (reviewPlan board review).works, WorkDate.parse review.day, String.toInt review.time ) of
                        ( Just work, Just day, Just index ) ->
                            if String.isEmpty review.block then
                                fail "Selecciona el bloque que deseas reubicar."

                            else
                                local { model | review = Just { review | moves = review.moves ++ [ W.Move (refOf work) review.block { day = day, index = index } ] } }

                        _ ->
                            fail "Selecciona un trabajo, bloque, fecha y hora para la reubicación."

                Nothing ->
                    local model

        ClearResolutions ->
            local { model | review = Maybe.map (\review -> { review | moves = [] }) model.review }

        Accept ->
            case model.review of
                Just review ->
                    send (W.Accept review.id review.revision review.moves)

                Nothing ->
                    local model

        Reject id ->
            send (W.Reject id)

        ShowListing listing ->
            ( { model | listing = listing, menu = Nothing }, Task.attempt Focused (Browser.Dom.focus "work-list-close"), Nothing )

        ParentTitle value ->
            local { model | parentTitle = value }

        ParentCategory value ->
            local { model | parentCategory = value }

        ParentKind value ->
            local { model | parentKind = value }

        CreateParent ->
            if String.isEmpty (String.trim model.parentTitle) then
                fail "Escribe el título de la relación nueva."

            else
                ( { model | parentBefore = Just (Dict.keys board.opportunities), error = Nothing, request = SavingParent }
                , Cmd.none
                , Just
                    (SaveOpportunity Domain.New
                        { title = String.trim model.parentTitle, category = model.parentCategory, kind = model.parentKind, x = Domain.Three, y = Domain.Three, z = Domain.Three, notes = "", source = "", proposed = user /= UserOne }
                    )
                )

        Ignore ->
            local model


selectDay : Board -> Day -> Model -> Model
selectDay board day model =
    let
        meal =
            W.lunch (Domain.agenda board) day

        start =
            List.minimum meal |> Maybe.withDefault 15

        end =
            List.maximum meal |> Maybe.map ((+) 1) |> Maybe.withDefault 18
    in
    { model | day = day, lunchStart = String.fromInt start, lunchEnd = String.fromInt end, lunchEditing = False }


refOf : W.Work -> W.Ref
refOf work =
    { id = work.id, version = work.version }


placement : Board -> Drag -> W.Slot -> Maybe W.Edit
placement board drag slot =
    case drag of
        WholeWork id ->
            Dict.get id (Domain.works board) |> Maybe.map (\work -> W.Schedule (refOf work) slot)

        OneBlock id block ->
            Dict.get id (Domain.works board) |> Maybe.map (\work -> W.Move (refOf work) block slot)


linkValue : W.Link -> String
linkValue link =
    case link of
        W.OpportunityLink id ->
            "o:" ++ id

        W.ProcessLink id ->
            "p:" ++ id


parseLink : String -> Maybe W.Link
parseLink value =
    if String.startsWith "o:" value && String.length value > 2 then
        Just (W.OpportunityLink (String.dropLeft 2 value))

    else if String.startsWith "p:" value && String.length value > 2 then
        Just (W.ProcessLink (String.dropLeft 2 value))

    else
        Nothing


links : Board -> List W.Snapshot
links =
    Domain.workLinks


context : User -> Board -> Model -> W.Context
context user board model =
    let
        clock =
            Maybe.withDefault 0 model.clock
    in
    { actor =
        if user == UserOne then
            W.Rolo

        else
            W.Dot
    , links = links board
    , day = WorkDate.today clock
    , minute = WorkDate.minute clock
    , revision = board.revision
    }


isEditingOpen : Model -> Bool
isEditingOpen model =
    model.editor /= ClosedEditor || model.lunchEditing || model.scheduling /= Nothing || model.listing /= NoListing




openWorkIds : Board -> Domain.ActivityFilter -> List String
openWorkIds board filter =
    workIds board filter ActiveItems


workIds : Board -> Domain.ActivityFilter -> ItemFilter -> List String
workIds board filter state =
    orderedRows board filter state |> List.map .id


orderedRows : Board -> Domain.ActivityFilter -> ItemFilter -> List W.Work
orderedRows board filter state =
    let
        matches work =
            not (unrelated filter (W.workLink work))
                && (case state of
                        ActiveItems ->
                            work.status == W.Open

                        CompletedItems ->
                            work.status == W.Finished

                        DiscardedItems ->
                            work.status == W.Deleted

                        BoxItems ->
                            False
                   )

        rows =
            Activity.orderedWorks board |> List.filter matches

        ( ready, waiting ) =
            List.partition (\work -> List.isEmpty (Activity.unfinished (Domain.ActivityRef work.id) board)) rows
    in
    if state == ActiveItems then
        ready ++ waiting

    else
        rows


finishWork : User -> Board -> String -> Maybe Msg
finishWork user board id =
    if user /= UserOne then
        Nothing

    else
        Dict.get id (Domain.works board)
            |> Maybe.andThen
                (\work ->
                    if work.status == W.Open then
                        Just (Do (W.Finish (refOf work)))

                    else
                        Nothing
                )


newWork : SaveState -> Html Msg
newWork state =
    Html.button [ A.type_ "button", A.class "rounded-sm border border-slate-300 px-2 py-0.5 text-xs font-medium hover:bg-slate-50 disabled:opacity-50", A.disabled (state == Saving), E.onClick ToggleEditor ] [ Html.text "Nuevo trabajo" ]


listView : SaveState -> User -> Board -> Domain.ActivityFilter -> ItemFilter -> Bool -> Maybe String -> Html Msg
listView state user board filter itemState focusedCol focusedItem =
    let
        rows =
            orderedRows board filter itemState
    in
    Html.div
        [ A.attribute "role" "region"
        , A.attribute "aria-label" "Trabajos y citas de Rolo"
        , A.property "inert" (Encode.bool (state == Saving))
        , A.classList [ ( "activity-column", True ), ( "kbd-col-focused", focusedCol ) ]
        ]
        [ Html.div [ A.class "activity-column-header" ] [ Html.h3 [] [ Html.text "Trabajos y citas" ] ]
        , case rows of
            [] ->
                Html.p [ A.class "text-xs text-slate-500" ]
                    [ Html.text
                        (if itemState == BoxItems then
                            "Trabajos y citas no usan Box."

                         else
                            "Sin trabajos ni citas"
                        )
                    ]

            _ ->
                Html.div [ A.class "space-y-1" ]
                    (List.map (\work -> workCard user board filter (focusedItem == Just work.id) work) rows)
        ]


scheduleView : Board -> Model -> Html Msg
scheduleView board model =
    case model.scheduling of
        Just ( reference, count ) ->
            let
                maximum =
                    Dict.get reference.id (Domain.works board) |> Maybe.map W.remaining |> Maybe.withDefault 0
            in
            Html.div [ A.class "fixed inset-0 z-50 flex items-center justify-center bg-black/40 p-4" ]
                [ Html.div [ A.class "w-full max-w-md space-y-4 rounded-xl bg-white p-5 text-slate-900", A.attribute "role" "dialog", A.attribute "aria-modal" "true", A.attribute "aria-labelledby" "schedule-title" ]
                    [ Html.button [ A.class "sr-only", E.onFocus (FocusAt "schedule-cancel") ] [ Html.text "Volver al final del diálogo" ]
                    , Html.h3 [ A.id "schedule-title", A.class "font-semibold" ] [ Html.text "Agendar bloques en los primeros huecos" ]
                    , Html.label [ A.class "block" ] [ Html.text ("Cantidad (1–" ++ String.fromInt maximum ++ ")"), Html.input [ A.id "schedule-count", A.type_ "number", A.min "1", A.max (String.fromInt maximum), A.value count, E.onInput ScheduleCount, A.class "block rounded border p-2" ] [] ]
                    , button SaveSchedule "work-primary" "Agendar"
                    , Html.button [ A.id "schedule-cancel", A.type_ "button", A.class "work-button", E.onClick CancelSchedule ] [ Html.text "Cancelar" ]
                    , Html.button [ A.class "sr-only", E.onFocus (FocusAt "schedule-count") ] [ Html.text "Volver al inicio del diálogo" ]
                    ]
                ]

        Nothing ->
            Html.text ""


view : SaveState -> User -> Board -> Domain.ActivityFilter -> Model -> Html Msg
view state user board selected model =
    let
        busy =
            state == Saving
    in
    Html.section [ A.id "trabajo-profundo", A.class "work-section rounded-sm border p-1.5 sm:p-2" ]
        [ Html.div [ A.property "inert" (Encode.bool (isModal model)) ]
            [ case model.error of
                Just error ->
                    Html.p [ A.class "work-error", A.attribute "role" "alert" ] [ Html.text error ]

                Nothing ->
                    Html.text ""
            , Html.fieldset [ A.disabled busy, A.class "work-fieldset" ]
                [ editor user board model
                , Html.div [ A.class "work-layout" ]
                    [ Html.div [ A.class "work-calendar" ]
                        [ manualPlacement user board model
                        , toolbar user model
                        , if user == UserOne && model.scope == Calendar.Week then
                            availability board model

                          else
                            Html.text ""
                        , calendarView user board selected model
                        , legend
                        , Html.div [ A.class "work-actions" ]
                            [ Html.button [ A.id (listingTrigger OpenWorks), A.type_ "button", A.class "work-button", E.onClick (ShowListing OpenWorks) ] [ Html.text "Todos los trabajos" ]
                            , Html.button [ A.id (listingTrigger ArchivedWorks), A.type_ "button", A.class "work-link", E.onClick (ShowListing ArchivedWorks) ] [ Html.text "Ver trabajos terminados y borrados" ]
                            ]
                        ]
                    ]
                , proposals user board selected model
                , cellEditor user board model
                ]
            ]
        , Html.fieldset [ A.disabled busy, A.class "work-fieldset" ] [ listModal busy user board selected model ]
        ]



-- The same draft fields serve unscheduled work and an atomic create-at-cell.


editor : User -> Board -> Model -> Html Msg
editor user board model =
    case model.editor of
        AtSlot _ _ ->
            Html.text ""

        _ ->
            Html.details [ A.class "work-editor", A.property "open" (Encode.bool (model.editor /= ClosedEditor)) ]
                [ Html.summary [ A.class "font-semibold", E.preventDefaultOn "click" (Decode.succeed ( ToggleEditor, True )) ]
                    [ Html.text
                        (if isEditing model.editor then
                            if model.draftKind == AppointmentDraft then "Editar cita" else "Editar trabajo"

                         else
                            "Nuevo trabajo o cita"
                        )
                    ]
                , draftFields user board model
                , case model.editor of
                    EditWork ref ->
                        button (Delete ref.id) "work-danger" "Descartar conservando el historial"

                    _ ->
                        Html.text ""
                ]


isCellEditor : DraftMode -> Bool
isCellEditor mode =
    case mode of
        AtSlot _ _ ->
            True

        _ ->
            False


isEditing : DraftMode -> Bool
isEditing mode =
    case mode of
        EditWork _ ->
            True

        _ ->
            False


draftFields : User -> Board -> Model -> Html Msg
draftFields user board model =
    Html.div []
        [ Html.div [ A.class "work-form" ]
            [ if user == UserOne && not (isEditing model.editor) then
                field "Modalidad"
                    (Html.select
                        [ E.onInput (\value -> SetDraftKind (if value == "cita" then AppointmentDraft else WorkDraft)) ]
                        [ option "trabajo" (model.draftKind == WorkDraft) "Trabajo"
                        , option "cita" (model.draftKind == AppointmentDraft) "Cita"
                        ]
                    )

              else
                Html.text ""
            , field "Título"
                (Html.input
                    [ A.id
                        (if isCellEditor model.editor then
                            "work-cell-title"

                         else
                            "work-draft-title"
                        )
                    , A.type_ "text"
                    , A.value model.title
                    , E.onInput Title
                    , A.maxlength W.maxTitleLength
                    , A.required True
                    ]
                    []
                )
            , field "Oportunidad, responsabilidad o proceso" (linkSelect board model.draftKind model.link Link)
            , case model.editor of
                NewWork ->
                    field "Bloques previstos (30 min cada uno)" (Html.input [ A.type_ "number", A.min "1", A.max "1000", A.value model.count, E.onInput Count ] [])

                AtSlot _ _ ->
                    field "Bloques previstos (30 min cada uno)" (Html.input [ A.type_ "number", A.min "1", A.max "1000", A.value model.count, E.onInput Count ] [])

                _ ->
                    Html.text ""
            ]
        , if model.link == "new" then
            parentForm model

          else
            Html.text ""
        , case model.editor of
            EditWork ref ->
                if user == UserOne then
                    Html.div [ A.class "work-actions" ]
                        [ field "Mover posiciones"
                            (Html.input [ A.type_ "number", A.value (Dict.get ref.id model.shifts |> Maybe.withDefault "0"), E.onInput (WorkShift ref.id) ] [])
                        , button (ShiftWork ref.id) "work-link" "Mover"
                        ]

                else
                    Html.text ""

            _ ->
                Html.text ""
        , Html.div [ A.class "work-actions" ]
            [ button Save
                "work-primary"
                (if user == UserOne then
                    if model.draftKind == AppointmentDraft then "Guardar cita" else "Guardar trabajo"

                 else
                    "Proponer trabajo"
                )
            , button Cancel "work-button" "Cancelar"
            ]
        ]


parentForm : Model -> Html Msg
parentForm model =
    Html.div [ A.class "work-parent work-form" ]
        [ field "Título de la relación nueva" (Html.input [ A.value model.parentTitle, E.onInput ParentTitle ] [])
        , field "Categoría"
            (Html.select
                [ E.onInput
                    (\value ->
                        ParentCategory
                            (if value == "ventex" then
                                Ventex

                             else
                                Contractor
                            )
                    )
                ]
                [ option "ventex" (model.parentCategory == Ventex) "Ventex", option "contractor" (model.parentCategory == Contractor) "Contratista" ]
            )
        , field "Tipo"
            (Html.select
                [ E.onInput
                    (\value ->
                        ParentKind
                            (if value == "opportunity" then
                                OpportunityKind

                             else
                                Responsibility
                            )
                    )
                ]
                [ option "opportunity" (model.parentKind == OpportunityKind) "Oportunidad", option "responsibility" (model.parentKind == Responsibility) "Responsabilidad" ]
            )
        , button CreateParent "work-button" "Crear y seleccionar relación"
        ]


linkSelect : Board -> DraftKind -> String -> (String -> Msg) -> Html Msg
linkSelect board kind value toMsg =
    let
        required =
            kind == WorkDraft
    in
    Html.select [ A.value value, A.required required, E.onInput toMsg ]
        (Html.option [ A.value "", A.selected (value == ""), A.disabled required, A.hidden required ]
            [ Html.text (if required then "Selecciona una relación obligatoria" else "Sin vínculo") ]
            :: option "new" (value == "new") "Crear nueva…"
            :: List.map (\snapshot -> option (linkValue snapshot.link) (value == linkValue snapshot.link) (colorLabel snapshot.color ++ " · " ++ snapshot.title)) (links board)
        )


windowDays : Model -> Int
windowDays model =
    6


cellEditor : User -> Board -> Model -> Html Msg
cellEditor user board model =
    case model.editor of
        AtSlot slot anchor ->
            let
                width =
                    min 480 (model.viewport.width - 16)

                height =
                    min 440 (model.viewport.height - 16)

                left =
                    clamp 8 (toFloat (model.viewport.width - width - 8)) anchor.x

                top =
                    clamp 8 (toFloat (model.viewport.height - height - 8)) anchor.y
            in
            Html.div
                [ A.class "work-cell-editor", A.attribute "role" "dialog", A.attribute "aria-label" "Nueva actividad en este horario", A.style "width" (String.fromInt width ++ "px"), A.style "max-height" (String.fromInt height ++ "px"), A.style "left" (String.fromFloat left ++ "px"), A.style "top" (String.fromFloat top ++ "px") ]
                [ Html.div [ A.class "work-heading" ]
                    [ Html.strong [] [ Html.text ("Nueva actividad · " ++ WorkDate.iso slot.day ++ " · " ++ W.slotLabel slot.index) ]
                    , icon CloseOverlay "Cerrar editor (Escape)" "×"
                    ]
                , draftFields user board model
                , case model.error of
                    Just error ->
                        Html.p [ A.class "work-error", A.attribute "role" "alert" ] [ Html.text error ]

                    Nothing ->
                        Html.text ""
                ]

        _ ->
            Html.text ""


workCard : User -> Board -> Domain.ActivityFilter -> Bool -> W.Work -> Html Msg
workCard user board filter isFocused work =
    let
        active =
            work.status == W.Open

        mayEdit =
            user == UserOne || not (W.isAppointment work)

        ref =
            Domain.ActivityRef work.id

        remaining =
            W.remaining work

        scheduled =
            List.length work.blocks - remaining

        ( mark, description ) =
            if remaining == 0 then
                ( "●", "Agendado: todos los bloques" )

            else if scheduled == 0 then
                ( "○", "Sin agendar" )

            else
                ( "◐", "Parcialmente agendado: " ++ String.fromInt scheduled ++ " de " ++ String.fromInt (List.length work.blocks) )
        tip =
            if active then
                ActivityUi.blockedTip board ref

            else
                ""
    in
    Html.article
        ([ A.id ("kbd-item-" ++ work.id)
         , A.tabindex -1
         , A.classList
            [ ( "work-list-card", True )
            , ( "work-appointment", W.isAppointment work )
            , ( "pending-waiting", active && not (String.isEmpty tip) )
            , ( "kbd-item-focused", isFocused )
            ]
         , A.draggable (if active && user == UserOne then "true" else "false")
         , E.on "dragstart" (Decode.succeed (ActivityAction (ActivityUi.BeginDrag ref)))
         , E.on "dragend" (Decode.succeed (ActivityAction ActivityUi.EndDrag))
         , E.preventDefaultOn "dragover" (Decode.succeed ( ActivityAction ActivityUi.Noop, True ))
         , E.preventDefaultOn "drop" (Decode.succeed ( ActivityAction (ActivityUi.DropOn ref), True ))
         ]
            ++ (if String.isEmpty tip then
                    []

                else
                    [ A.title tip ]
               )
        )
        [ Html.div [ A.class "activity-line" ]
            ([ if W.isAppointment work then
                Html.span [ A.class "appointment-label" ] [ Html.text "Cita" ]

               else
                Html.text ""
             , Html.strong [ A.class "activity-title flex-1" ] [ Html.text work.title ]
             ]
                ++ (if active then
                        [ Html.span [ A.class "work-agenda-mark", A.title description, A.attribute "role" "img", A.attribute "aria-label" description ] [ Html.text mark ]
                        , if mayEdit && remaining > 0 then
                            icon (agendaAction user work.id) "Agendar" "↗"

                          else
                            Html.text ""
                        , if user == UserOne && remaining > 0 then
                            icon (Choose (WholeWork work.id)) manualLabel "▦"

                          else
                            Html.text ""
                        , if mayEdit then
                            icon (Edit work.id) "Editar" "Ed"

                          else
                            Html.text ""
                        , if user == UserOne then
                            icon (Do (W.Finish (refOf work))) "Terminar actividad" "✓"

                          else
                            Html.text ""
                        , Html.map ActivityAction (ActivityUi.action user board "R/C" ref)
                        ]

                    else
                        rowActions user board work
                            |> List.map (\( _, action, label ) ->
                                icon action label
                                    (if label == "Reactivar" then "↶" else "✕")
                            )
                   )
            )
        ]



-- One listing state prevents overlapping dialogs; each row owns its focus targets.


manualLabel : String
manualLabel =
    "Elegir celda inicial"


agendaAction : User -> String -> Msg
agendaAction user id =
    if user == UserOne then
        ScheduleWork id

    else
        Choose (WholeWork id)


listingTrigger : Listing -> String
listingTrigger listing =
    if listing == ArchivedWorks then
        "work-history-trigger"

    else
        "work-list-trigger"


rowActions : User -> Board -> W.Work -> List ( String, Msg, String )
rowActions user board work =
    if W.isAppointment work && user /= UserOne then
        []

    else if work.status == W.Open then
        [ ( "edit-" ++ work.id, Edit work.id, "Editar" ) ]
            ++ (if W.remaining work > 0 then
                    [ ( "schedule-" ++ work.id, agendaAction user work.id, "Agendar" ) ]
                        ++ (if user == UserOne then
                                [ ( "place-" ++ work.id, Choose (WholeWork work.id), manualLabel ) ]

                            else
                                []
                           )

                else
                    []
               )
            ++ (if user == UserOne then
                    [ ( "finish-" ++ work.id, Do (W.Finish (refOf work)), "Terminar" ) ]

                else
                    []
               )

    else if user == UserOne then
        (if W.history (links board) work /= Nothing then
            [ ( "reactivate-" ++ work.id, Do (W.Reactivate (refOf work)), "Reactivar" ) ]

         else
            []
        )
            ++ [ ( "purge-" ++ work.id, Do (W.Purge (refOf work)), "Borrar permanentemente" ) ]

    else
        []


historySummary : W.Work -> String
historySummary work =
    String.fromInt (List.length (W.realized work))
        ++ " realizados · "
        ++ String.fromInt (List.length (W.started work))
        ++ " empezados sin marcar"


listModal : Bool -> User -> Board -> Domain.ActivityFilter -> Model -> Html Msg
listModal busy user board selected model =
    if model.listing == NoListing then
        Html.text ""

    else
        let
            works =
                Dict.values (Domain.works board)
                    |> List.filter (\work -> (work.status == W.Open) == (model.listing == OpenWorks) && not (unrelated selected (W.workLink work)))

            targets =
                "work-list-close" :: List.concatMap (rowActions user board >> List.map (\( id, _, _ ) -> id)) works

            row work =
                Html.li [ A.class "work-list-row" ]
                    [ Html.strong [ A.title work.title ] [ Html.text (titleFor work) ]
                    , Html.span [ A.class "work-muted", A.title (agendaParent board work) ] [ Html.text (agendaParent board work) ]
                    , Html.span [ A.class "work-muted" ]
                        [ Html.text
                            (if work.status == W.Open then
                                String.fromInt (W.remaining work) ++ " por agendar · " ++ historySummary work

                             else
                                (if work.status == W.Deleted then
                                    "Borrado"

                                 else
                                    "Terminado"
                                )
                                    ++ " · "
                                    ++ historySummary work
                            )
                        ]
                    , Html.div [ A.class "work-row-actions" ]
                        (List.map
                            (\( id, msg, label ) -> Html.button [ A.id id, A.type_ "button", A.class "work-link", E.onClick msg ] [ Html.text label ])
                            (rowActions user board work)
                        )
                    ]
        in
        Html.div [ A.class "work-modal-backdrop" ]
            [ Html.div
                [ A.id "work-list-dialog"
                , A.class "work-list-dialog"
                , A.attribute "role" "dialog"
                , A.attribute "aria-modal" "true"
                , A.attribute "aria-labelledby" "work-list-title"
                , A.tabindex -1
                , E.preventDefaultOn "keydown"
                    (listKeys
                        (if busy then
                            [ "work-list-dialog" ]

                         else
                            targets
                        )
                    )
                ]
                [ Html.div [ A.class "work-heading" ]
                    [ Html.h3 [ A.id "work-list-title", A.class "font-semibold" ]
                        [ Html.text
                            (if model.listing == OpenWorks then
                                "Todos los trabajos abiertos"

                             else
                                "Trabajos terminados y borrados"
                            )
                        ]
                    , Html.button [ A.id "work-list-close", A.type_ "button", A.class "work-button", E.onClick CloseOverlay ] [ Html.text "Cerrar" ]
                    ]
                , if List.isEmpty works then
                    Html.p [ A.class "work-empty" ] [ Html.text "No hay trabajos en este listado." ]

                  else
                    Html.ul [ A.class "work-simple-list" ] (List.map row works)
                , case model.error of
                    Just error ->
                        Html.p [ A.class "work-error", A.attribute "role" "alert" ] [ Html.text error ]

                    Nothing ->
                        Html.text ""
                ]
            ]


listKeys : List String -> Decode.Decoder ( Msg, Bool )
listKeys targets =
    Decode.map3 (\key shift target -> ( key, shift, target ))
        (Decode.field "key" Decode.string)
        (Decode.field "shiftKey" Decode.bool)
        (Decode.at [ "target", "id" ] Decode.string)
        |> Decode.andThen
            (\( key, shift, target ) ->
                if key == "Tab" then
                    let
                        index =
                            List.indexedMap Tuple.pair targets
                                |> List.filter (\( _, id ) -> id == target)
                                |> List.head
                                |> Maybe.map Tuple.first
                                |> Maybe.withDefault -1

                        next =
                            modBy (List.length targets)
                                (index
                                    + (if shift then
                                        -1

                                       else
                                        1
                                      )
                                )
                    in
                    Decode.succeed ( FocusAt (List.drop next targets |> List.head |> Maybe.withDefault "work-list-close"), True )

                else
                    Decode.fail "Other key"
            )


manualPlacement : User -> Board -> Model -> Html Msg
manualPlacement user board model =
    case model.chosen of
        Nothing ->
            Html.text ""

        Just chosen ->
            Html.div [ A.id "work-placement", A.class "work-placement", A.tabindex -1 ]
                [ Html.h4 [ A.class "font-semibold" ] [ Html.text ("Colocar · " ++ selectionLabel board chosen) ]
                , Html.p [ A.class "work-muted" ]
                    [ Html.text
                        (case chosen of
                            WholeWork _ ->
                                "Elige la celda inicial o fecha/hora. Se colocan solo los bloques consecutivos disponibles; el resto queda por agendar."

                            OneBlock _ _ ->
                                "Elige fecha/hora o pulsa una celda. Una fecha llena conserva la ubicación original."
                        )
                    ]
                , field "Nueva fecha" (Html.input [ A.type_ "date", A.value model.moveDate, E.onInput MoveDate ] [])
                , field "Hora" (timeSelect model.moveTime MoveTime)
                , button Place
                    "work-primary"
                    (if user == UserOne then
                        "Colocar"

                     else
                        "Proponer ubicación"
                    )
                , case chosen of
                    OneBlock _ _ ->
                        button Unplace
                            "work-button"
                            (if user == UserOne then
                                "Devolver a por agendar"

                             else
                                "Proponer dejar por agendar"
                            )

                    WholeWork _ ->
                        Html.text ""
                , button Cancel "work-button" "Cancelar selección"
                ]


selectionLabel : Board -> Drag -> String
selectionLabel board chosen =
    let
        id =
            case chosen of
                WholeWork workId ->
                    workId

                OneBlock workId _ ->
                    workId
    in
    Dict.get id (Domain.works board) |> Maybe.map .title |> Maybe.withDefault id


toolbar : User -> Model -> Html Msg
toolbar user model =
    Html.div [ A.class "work-toolbar" ]
        [ icon (Navigate -1) "Día anterior" "‹"
        , field "Fecha seleccionada" (Html.input [ A.type_ "date", A.value (WorkDate.iso model.day), E.onInput PickDate ] [])
        , icon (Navigate 1) "Día siguiente" "›"
        , button Today "work-button" "Hoy"
        , if user == UserOne then
            Html.button
                [ A.type_ "button"
                , A.class "work-button work-block-mode"
                , A.attribute "aria-pressed"
                    (if model.blocking then
                        "true"

                     else
                        "false"
                    )
                , E.onClick ToggleBlocking
                , A.title "Activar o desactivar el bloqueo de horarios por clic"
                ]
                [ Html.text
                    (if model.blocking then
                        "X · Bloqueo activo"

                     else
                        "X · Bloquear horarios"
                    )
                ]

          else
            Html.text ""
        , Html.div [ A.class "work-scopes", A.attribute "role" "group", A.attribute "aria-label" "Vista del calendario" ]
            (List.map
                (\( scope, label ) ->
                    Html.button
                        [ A.type_ "button"
                        , A.class "work-button"
                        , A.attribute "aria-pressed"
                            (if model.scope == scope then
                                "true"

                             else
                                "false"
                            )
                        , E.onClick (Scope scope)
                        ]
                        [ Html.text label ]
                )
                [ ( Calendar.Week, "Semana · 6 días" ), ( Calendar.Month, "Mes" ) ]
            )
        ]


availability : Board -> Model -> Html Msg
availability board model =
    Html.details [ A.class "work-availability" ]
        [ Html.summary [] [ Html.text ("Disponibilidad · " ++ WorkDate.iso model.day) ]
        , Html.p [ A.class "work-muted" ] [ Html.text "Los cambios afectan solo esta fecha. Reubica primero los bloques de horarios que deseas bloquear; la agenda conserva su lugar si hay conflicto." ]
        , Html.p [ A.class "work-muted" ] [ Html.text ("Comida actual: " ++ mealLabel (W.lunch (Domain.agenda board) model.day)) ]
        , Html.div [ A.class "work-form" ]
            [ field "Comida desde" (slotSelect model.lunchStart LunchStart)
            , field "Comida hasta" (Html.select [ E.onInput LunchEnd ] (List.map (\index -> option (String.fromInt index) (model.lunchEnd == String.fromInt index) (endLabel index)) (List.range 1 32)))
            , button SaveLunch "work-button" "Aplicar comida a esta fecha"
            , button (Do (W.SetLunch model.day 0 0)) "work-button" "Quitar bloqueo de comida"
            , button ToggleDay
                "work-button"
                (if List.length (W.blocked (Domain.agenda board) model.day) == 32 then
                    "Habilitar día completo"

                 else
                    "Bloquear día completo"
                )
            ]
        ]


calendarView : User -> Board -> Domain.ActivityFilter -> Model -> Html Msg
calendarView user board selected model =
    let
        period =
            toDate model.day

        data =
            gridData board
    in
    Calendar.new { period = period, scope = model.scope }
        |> Calendar.with24HourTime
        |> Calendar.withWindowDays (windowDays model)
        |> Calendar.withViewSlot (\date index -> slotView user board selected model data { day = toDay date, index = index })
        |> Calendar.withViewDayOfWeekHeader (dayHeader model)
        |> Calendar.withViewWeekdayHeader (\_ weekday -> Html.div [ A.class "work-weekday" ] [ Html.text (weekdayLabel weekday) ])
        |> Calendar.withViewMonthHeader (\month -> Html.h3 [ A.class "work-month-title" ] [ Html.text (monthLabel month) ])
        |> Calendar.withViewDayOfMonth (\_ date -> activityDay data.history selected model date)
        |> Calendar.view


dayHeader : Model -> Date -> Html Msg
dayHeader model date =
    let
        day =
            toDay date

        isToday =
            model.clock |> Maybe.map (\clock -> WorkDate.today clock == day) |> Maybe.withDefault False
    in
    Html.button [ A.type_ "button", A.classList [ ( "work-day-label", True ), ( "work-selected", day == model.day ), ( "work-today", isToday ) ], E.onClick (PickDate (WorkDate.iso day)) ]
        [ Html.text (weekdayLabel (Date.weekday date) ++ " " ++ Date.format "dd/MM" date)
        , Html.small []
            [ Html.text
                ((if day == model.day then
                    "Seleccionado"

                  else
                    ""
                 )
                    ++ (if isToday then
                            " · Hoy"

                        else
                            ""
                       )
                )
            ]
        ]



-- Prepare projections once per render, rather than once for each calendar cell.


gridData : Board -> GridData
gridData board =
    let
        record work block =
            W.stateSlot block.state |> Maybe.map (\slot -> ( slot, ( work, block ) ))

        timed =
            Dict.values (Domain.works board) |> List.concatMap (\work -> List.filterMap (record work) work.blocks)

        group key entries =
            List.foldl (\( slot, value ) -> Dict.update (key slot) (\items -> Just (value :: Maybe.withDefault [] items))) Dict.empty entries

        mark ( slot, ( work, block ) ) =
            let
                snapshot kind info =
                    ( slot
                    , HistoryMark
                        (if W.isAppointment work then { info | color = W.AppointmentColor } else info)
                        work.status
                        kind
                    )
            in
            case block.state of
                W.Started _ info ->
                    Just (snapshot StartedMark info)

                W.Realized _ info ->
                    Just (snapshot RealizedMark info)

                W.Scheduled _ ->
                    W.history (links board) work |> Maybe.map (snapshot ScheduledMark)

                W.Unscheduled ->
                    Nothing

        proposalsInSlot =
            W.proposalSlots (Domain.agenda board) |> List.map (\(( _, _, slot ) as item) -> ( slot, item ))
    in
    { confirmed = group W.slotKey timed
    , proposed = group W.slotKey proposalsInSlot
    , history = List.filterMap mark timed |> group (.day >> WorkDate.iso)
    }


slotView : User -> Board -> Domain.ActivityFilter -> Model -> GridData -> W.Slot -> Html Msg
slotView user board selected model data slot =
    let
        occupied =
            Dict.get (W.slotKey slot) data.confirmed |> Maybe.withDefault []

        proposed =
            Dict.get (W.slotKey slot) data.proposed |> Maybe.withDefault [] |> List.take 1

        blocked =
            List.member slot.index (W.blocked (Domain.agenda board) slot.day)

        label =
            WorkDate.iso slot.day ++ " " ++ W.slotLabel slot.index
    in
    Html.div
        [ A.classList [ ( "work-half-hour", modBy 2 slot.index == 1 ), ( "work-slot", True ), ( "work-blocked", blocked ), ( "work-selected-column", slot.day == model.day ), ( "work-past", pastSlot model slot ) ]
        , A.attribute "data-slot" (W.slotKey slot)
        , E.preventDefaultOn "dragover" (Decode.succeed ( Ignore, True ))
        , E.preventDefaultOn "drop" (Decode.succeed ( Drop slot, True ))
        ]
        (List.map (\( work, block ) -> blockCard user board selected model work block) occupied
            ++ List.map (\( proposal, title, _ ) -> Html.button [ A.type_ "button", A.classList [ ( "work-proposed", True ), ( "work-unrelated", proposalUnrelated selected board proposal ) ], E.onClick (ReviewProposal proposal), A.title ("Revisar propuesta: " ++ title) ] [ Html.text ("Propuesta · " ++ title) ]) proposed
            ++ [ if List.isEmpty occupied && List.isEmpty proposed then
                    Html.button
                        [ A.type_ "button"
                        , A.id (cellId slot)
                        , A.class "work-cell-action"
                        , E.on "click" (Decode.map2 (\x y -> ClickSlot slot { x = x, y = y }) (Decode.field "clientX" Decode.float) (Decode.field "clientY" Decode.float))
                        , A.disabled (blocked && user /= UserOne)
                        , A.title
                            (label
                                ++ (if blocked then
                                        " · No disponible; clic para habilitar"

                                    else if model.blocking then
                                        " · Clic para bloquear"

                                    else
                                        " · Crear actividad aquí"
                                   )
                            )
                        , A.attribute "aria-label"
                            (label
                                ++ (if model.chosen /= Nothing then
                                        " · Colocar selección"

                                    else if blocked then
                                        " · Habilitar horario"

                                    else if model.blocking then
                                        " · Bloquear horario"

                                    else
                                        " · Crear actividad aquí"
                                   )
                            )
                        ]
                        [ Html.text
                            (if blocked then
                                "No disponible"

                             else if model.chosen /= Nothing then
                                "+"

                             else
                                ""
                            )
                        ]

                 else
                    Html.text ""
               ]
        )


cellId : W.Slot -> String
cellId slot =
    "work-cell-" ++ W.slotKey slot


menuOpen : Model -> String -> String -> Bool
menuOpen model work block =
    model.menu |> Maybe.map (\menu -> menu.work == work && menu.block == block) |> Maybe.withDefault False


menuPosition : Model -> List (Html.Attribute Msg)
menuPosition model =
    case model.menu of
        Just menu ->
            let
                width =
                    min 224 (model.viewport.width - 16)

                height =
                    min 340 (model.viewport.height - 16)
            in
            [ A.style "width" (String.fromInt width ++ "px")
            , A.style "max-height" (String.fromInt height ++ "px")
            , A.style "left" (String.fromFloat (clamp 8 (toFloat (model.viewport.width - width - 8)) menu.anchor.x) ++ "px")
            , A.style "top" (String.fromFloat (clamp 8 (toFloat (model.viewport.height - height - 8)) menu.anchor.y) ++ "px")
            ]

        Nothing ->
            []


blockSlot : W.Block -> Maybe W.Slot
blockSlot block =
    case block.state of
        W.Unscheduled ->
            Nothing

        W.Scheduled slot ->
            Just slot

        W.Started slot _ ->
            Just slot

        W.Realized slot _ ->
            Just slot



-- Keep each row independently movable while joining consecutive rows visually.


blockRun : W.Work -> W.Block -> List W.Block
blockRun work block =
    case blockSlot block of
        Nothing ->
            [ block ]

        Just slot ->
            List.reverse (adjacentBlocks work slot -1) ++ [ block ] ++ adjacentBlocks work slot 1


adjacentBlocks : W.Work -> W.Slot -> Int -> List W.Block
adjacentBlocks work slot direction =
    let
        next =
            { slot | index = slot.index + direction }
    in
    case List.filter (\block -> blockSlot block == Just next) work.blocks |> List.head of
        Just block ->
            block :: adjacentBlocks work next direction

        Nothing ->
            []


isRealized : W.Block -> Bool
isRealized block =
    case block.state of
        W.Realized _ _ ->
            True

        _ ->
            False


isStarted : W.Block -> Bool
isStarted block =
    case block.state of
        W.Started _ _ ->
            True

        _ ->
            False


isHistorical : W.Block -> Bool
isHistorical block =
    isRealized block || isStarted block


firstPending : Board -> String -> String -> String
firstPending board workId blockId =
    Dict.get workId (Domain.works board)
        |> Maybe.andThen
            (\work ->
                List.filter (\block -> block.id == blockId) work.blocks
                    |> List.head
                    |> Maybe.map (blockRun work)
            )
        |> Maybe.map
            (\blocks ->
                List.filter (not << isHistorical) blocks
                    |> List.head
                    |> Maybe.map .id
                    |> Maybe.withDefault (List.head blocks |> Maybe.map .id |> Maybe.withDefault blockId)
            )
        |> Maybe.withDefault blockId


blockCard : User -> Board -> Domain.ActivityFilter -> Model -> W.Work -> W.Block -> Html Msg
blockCard user board selected model work block =
    let
        run =
            blockRun work block

        first =
            (List.head run |> Maybe.map .id) == Just block.id

        lastId =
            List.reverse run |> List.head |> Maybe.map .id |> Maybe.withDefault block.id

        last =
            lastId == block.id

        done =
            isRealized block

        color =
            if W.isAppointment work then
                W.AppointmentColor

            else
                blockColor

        blockColor =
            case block.state of
                W.Started _ snapshot ->
                    snapshot.color

                W.Realized _ snapshot ->
                    snapshot.color

                _ ->
                    W.history (links board) work |> Maybe.map .color |> Maybe.withDefault W.ProcessColor

        label =
            titleFor work
                ++ " · "
                ++ (blockSlot block |> Maybe.map (\slot -> W.slotLabel slot.index) |> Maybe.withDefault "Por agendar")
                ++ (if done then
                        " · Realizado"

                    else if isStarted block then
                        " · Empezado sin marcar realizado"

                    else
                        " · Pendiente"
                   )
                ++ (if work.status == W.Finished then
                        " · Trabajo terminado (historial)"

                    else
                        ""
                   )
    in
    Html.article
        [ A.classList
            [ ( "work-block", True )
            , ( "work-appointment", W.isAppointment work )
            , ( colorClass color, True )
            , ( "work-run-first", first )
            , ( "work-run-last", last )
            , ( "work-completed", work.status == W.Finished )
            , ( "work-unrelated", unrelated selected (W.workLink work) )
            ]
        , E.on "dblclick" (Decode.map2 (\x y -> OpenMenu work.id lastId { x = x, y = y }) (Decode.field "clientX" Decode.float) (Decode.field "clientY" Decode.float))
        , A.title label
        , A.attribute "aria-label" label
        , A.draggable
            (if isHistorical block || work.status /= W.Open || (W.isAppointment work && user /= UserOne) then
                "false"

             else
                "true"
            )
        , E.on "dragstart" (Decode.succeed (StartDrag (OneBlock work.id block.id)))
        , E.on "dragend" (Decode.succeed EndDrag)
        ]
        [ Html.strong []
            [ Html.text
                (if first then
                    titleFor work

                 else
                    ""
                )
            ]
        , if done then
            Html.span
                [ A.class "work-done-mark"
                , A.attribute "aria-label"
                    (if work.status == W.Finished then
                        "Completado"

                     else
                        "Realizado"
                    )
                ]
                [ Html.text
                    (if work.status == W.Finished then
                        "✓ fin"

                     else
                        "✓"
                    )
                ]

          else if isStarted block then
            Html.span [ A.class "work-done-mark", A.attribute "aria-label" "Empezado sin marcar realizado" ] [ Html.text "◷ sin marcar" ]

          else
            Html.text ""
        , if last then
            Html.button
                [ A.type_ "button"
                , A.class "work-disclosure"
                , A.title "Acciones del trabajo y sus bloques"
                , A.attribute "aria-label" ("Acciones de " ++ work.title)
                , A.attribute "aria-expanded"
                    (if menuOpen model work.id block.id then
                        "true"

                     else
                        "false"
                    )
                , E.on "click" (Decode.map2 (\x y -> Menu work.id block.id { x = x, y = y }) (Decode.field "clientX" Decode.float) (Decode.field "clientY" Decode.float))
                ]
                [ Html.text "▾" ]

          else
            Html.text ""
        , if last && menuOpen model work.id block.id then
            blockMenu user model work block run

          else
            Html.text ""
        ]


blockMenu : User -> Model -> W.Work -> W.Block -> List W.Block -> Html Msg
blockMenu user model work lastBlock run =
    let
        selected =
            model.menu
                |> Maybe.andThen (\menu -> List.filter (\block -> block.id == menu.selected) run |> List.head)
                |> Maybe.withDefault lastBlock

        historical =
            isHistorical selected

        blockLabel block =
            (blockSlot block |> Maybe.map (\slot -> W.slotLabel slot.index) |> Maybe.withDefault "Por agendar")
                ++ (if isRealized block then
                        " · Realizado"

                    else if isStarted block then
                        " · Empezado sin marcar realizado"

                    else
                        " · Pendiente"
                   )
    in
    Html.div (A.class "work-block-menu" :: A.attribute "aria-label" "Acciones del trabajo y sus bloques" :: menuPosition model)
        [ field "Bloque / horario"
            (Html.select [ E.onInput MenuBlock ] (List.map (\block -> option block.id (block.id == selected.id) (blockLabel block)) run))
        , if not historical && work.status == W.Open && (user == UserOne || not (W.isAppointment work)) then
            button (Choose (OneBlock work.id selected.id)) "work-link" "Mover bloque"

          else
            Html.text ""
        , if not historical && user == UserOne && work.status == W.Open then
            button (Do (W.Realize (refOf work) selected.id)) "work-link" "Marcar bloque realizado"

          else
            Html.text ""
        , if user == UserOne && W.canExtend work lastBlock then
            -- Extending appends to the run; the selector targets move/realize only.
            button (Do (W.Extend (refOf work) lastBlock.id)) "work-link" "+ Añadir bloque"

          else
            Html.text ""
        , if isRealized selected then
            Html.span [ A.class "work-muted" ] [ Html.text "Bloque realizado" ]

          else if isStarted selected then
            Html.span [ A.class "work-muted" ] [ Html.text "Bloque empezado sin marcar realizado" ]

          else
            Html.text ""
        , if user == UserOne then
            button (Do (W.DeleteBlock (refOf work) selected.id)) "work-link" "Eliminar bloque"

          else
            Html.text ""
        , if user == UserOne && work.status == W.Open then
            button (Do (W.Unplan (refOf work))) "work-link" "Regresar trabajo a Por agendar"

          else
            Html.text ""
        , if user == UserOne && work.status == W.Open then
            button (Do (W.Finish (refOf work))) "work-link work-finish" "Terminar trabajo completo"

          else
            Html.text ""
        , button CloseOverlay "work-link" "Cerrar"
        ]



-- A selection changes emphasis only; the complete plan still owns availability.


unrelated : Domain.ActivityFilter -> Maybe W.Link -> Bool
unrelated selected link =
    case selected of
        Domain.AllActivities ->
            False

        Domain.UnlinkedPending ->
            link /= Nothing

        Domain.OpportunityFilter id ->
            link /= Just (W.OpportunityLink id)

        Domain.ProcessFilter id ->
            link /= Just (W.ProcessLink id)


proposalUnrelated : Domain.ActivityFilter -> Board -> String -> Bool
proposalUnrelated selected board proposalId =
    let
        editLink edit =
            case edit of
                W.Create fields ->
                    Just fields.link

                W.CreateAt fields _ ->
                    Just fields.link

                W.Update _ _ link ->
                    Just link

                W.Schedule ref _ ->
                    Dict.get ref.id (Domain.works board) |> Maybe.andThen W.workLink

                W.Move ref _ _ ->
                    Dict.get ref.id (Domain.works board) |> Maybe.andThen W.workLink

                W.MoveToDate ref _ _ ->
                    Dict.get ref.id (Domain.works board) |> Maybe.andThen W.workLink

                W.Unschedule ref _ ->
                    Dict.get ref.id (Domain.works board) |> Maybe.andThen W.workLink

                W.Delete ref ->
                    Dict.get ref.id (Domain.works board) |> Maybe.andThen W.workLink
    in
    case selected of
        Domain.AllActivities ->
            False

        _ ->
            Dict.get proposalId (Domain.agenda board).proposals
                |> Maybe.map (\proposal -> List.filterMap editLink proposal.edits |> List.all (Just >> unrelated selected))
                |> Maybe.withDefault False


pastSlot : Model -> W.Slot -> Bool
pastSlot model slot =
    model.clock
        |> Maybe.map
            (\clock ->
                let
                    today =
                        WorkDate.today clock
                in
                WorkDate.iso slot.day < WorkDate.iso today || (slot.day == today && 7 * 60 + slot.index * 30 < WorkDate.minute clock)
            )
        |> Maybe.withDefault False


activityDay : Dict String (List HistoryMark) -> Domain.ActivityFilter -> Model -> Date -> Html Msg
activityDay activity selected model date =
    let
        day =
            toDay date

        marks =
            Dict.get (WorkDate.iso day) activity |> Maybe.withDefault [] |> List.filter (\mark -> not (unrelated selected mark.snapshot.link))

        colors =
            List.map .snapshot marks

        completed =
            List.any (\mark -> mark.status == W.Finished) marks

        realizedCount =
            List.filter (\mark -> mark.kind == RealizedMark) marks |> List.length

        startedCount =
            List.filter (\mark -> mark.kind == StartedMark) marks |> List.length

        classes =
            [ W.AppointmentColor, W.VentexOpportunity, W.VentexResponsibility, W.ContractorOpportunity, W.ContractorResponsibility, W.ProcessColor ] |> List.filter (\color -> List.any (\snapshot -> snapshot.color == color) colors)
    in
    Html.div [ A.classList [ ( "work-activity-day", True ), ( "work-completed-day", completed ), ( "work-selected", day == model.day ), ( "work-today", model.clock |> Maybe.map (\clock -> WorkDate.today clock == day) |> Maybe.withDefault False ) ] ]
        [ Html.span [] [ Html.text (String.fromInt (Date.day date)) ]
        , Html.div [ A.class "flex flex-wrap justify-center gap-x-1 leading-tight" ]
            [ if completed then
                Html.span [ A.class "work-done-mark", A.title "Contiene historial de trabajos terminados" ] [ Html.text "fin" ]

              else
                Html.text ""
            , let
                scheduledCount = List.length (List.filter (\mark -> mark.kind == ScheduledMark) marks)
              in
              if scheduledCount > 0 then
                Html.span [ A.class "work-muted", A.title "Bloques agendados" ] [ Html.text ("●" ++ String.fromInt scheduledCount) ]

              else
                Html.text ""
            , if realizedCount > 0 then
                Html.span [ A.class "work-done-mark", A.title "Bloques realizados", A.attribute "aria-label" (String.fromInt realizedCount ++ " bloques realizados") ] [ Html.text ("✓" ++ String.fromInt realizedCount) ]

              else
                Html.text ""
            , if startedCount > 0 then
                Html.span [ A.class "work-done-mark", A.title "Bloques empezados sin marcar realizado", A.attribute "aria-label" (String.fromInt startedCount ++ " bloques empezados sin marcar realizado") ] [ Html.text ("◷" ++ String.fromInt startedCount) ]

              else
                Html.text ""
            ]
        , Html.div [ A.class "work-color-marks" ] (List.map (\color -> Html.span [ A.classList [ ( "work-color-mark", True ), ( colorClass color, True ) ], A.title (colorLabel color), A.attribute "aria-label" (colorLabel color) ] []) classes)
        ]


proposals : User -> Board -> Domain.ActivityFilter -> Model -> Html Msg
proposals user board selected model =
    Html.div [ A.class "work-proposals" ]
        [ Html.h3 [ A.class "font-semibold" ] [ Html.text "Propuestas de Dot" ]
        , if Dict.isEmpty (Domain.agenda board).proposals then
            Html.p [ A.class "work-muted" ] [ Html.text "No hay propuestas pendientes." ]

          else
            Html.div [ A.class "work-stack" ]
                (Dict.values (Domain.agenda board).proposals |> List.map (\proposal -> Html.article [ A.classList [ ( "work-proposal-card", True ), ( "work-unrelated", proposalUnrelated selected board proposal.id ) ] ] [ Html.strong [] [ Html.text ("Propuesta " ++ proposal.id) ], Html.ul [] (List.map (\edit -> Html.li [] [ Html.text (editLabel board edit) ]) proposal.edits), button (ReviewProposal proposal.id) "work-button" "Revisar conjunto" ]))
        , case model.review of
            Just review ->
                case Dict.get review.id (Domain.agenda board).proposals of
                    Nothing ->
                        Html.text ""

                    Just proposal ->
                        reviewPanel user board review proposal

            Nothing ->
                Html.text ""
        ]


reviewPanel : User -> Board -> Review -> W.Proposal -> Html Msg
reviewPanel user board review proposal =
    Html.div [ A.class "work-review" ]
        [ Html.h4 [ A.class "font-semibold" ] [ Html.text ("Revisar " ++ proposal.id ++ " · conjunto completo") ]
        , Html.p [] [ Html.text "El calendario muestra la propuesta junto a lo confirmado. Elige qué bloque reubicar y su destino. La aceptación guarda todo el conjunto o conserva toda la agenda si persiste un conflicto." ]
        , Html.ul [] (List.map (\edit -> Html.li [] [ Html.text (editLabel board edit) ]) proposal.edits)
        , if board.revision /= review.revision then
            Html.p [ A.class "work-error", A.attribute "role" "status" ] [ Html.text "El tablero cambió durante esta revisión. Cierra y vuelve a revisar antes de aceptar." ]

          else
            Html.text ""
        , if user == UserOne then
            Html.div []
                [ Html.div [ A.class "work-form" ]
                    [ field "Trabajo que deseas reubicar" (Html.select [ E.onInput ReviewWork ] (option "" (review.work == "") "Elige el trabajo" :: (Dict.values (reviewPlan board review).works |> List.filter (\work -> work.status == W.Open) |> List.map (\work -> option work.id (review.work == work.id) work.title))))
                    , field "Bloque que deseas mover"
                        (Html.select [ E.onInput ReviewBlock ]
                            (option "" (review.block == "") "Elige el bloque"
                                :: (Dict.get review.work (reviewPlan board review).works
                                        |> Maybe.map .blocks
                                        |> Maybe.withDefault []
                                        |> List.filterMap
                                            (\block ->
                                                case block.state of
                                                    W.Scheduled slot ->
                                                        Just (option block.id (review.block == block.id) (WorkDate.iso slot.day ++ " " ++ W.slotLabel slot.index))

                                                    W.Unscheduled ->
                                                        Just (option block.id (review.block == block.id) ("Por agendar · " ++ block.id))

                                                    W.Started _ _ ->
                                                        Nothing

                                                    W.Realized _ _ ->
                                                        Nothing
                                            )
                                   )
                            )
                        )
                    , field "Fecha de destino" (Html.input [ A.type_ "date", A.value review.day, E.onInput ReviewDate ] [])
                    , field "Hora de destino" (slotSelect review.time ReviewTime)
                    , button AddResolution "work-button" "Añadir reubicación al conjunto"
                    ]
                , Html.ul [] (List.map (\edit -> Html.li [] [ Html.text (editLabel board edit) ]) review.moves)
                , Html.div [ A.class "work-actions" ] [ button ClearResolutions "work-button" "Limpiar reubicaciones", button Accept "work-primary" "Aceptar conjunto completo", button (Reject proposal.id) "work-danger" "Rechazar conjunto", button Cancel "work-button" "Cerrar revisión" ]
                ]

          else
            Html.p [ A.class "work-muted" ] [ Html.text "Rolo confirma o rechaza este conjunto." ]
        ]



-- Include stable proposed work ids so Rolo can move either side of a conflict.


reviewPlan : Board -> Review -> W.Model
reviewPlan board review =
    Dict.get review.id (Domain.agenda board).proposals
        |> Maybe.andThen (\proposal -> W.preview proposal (Domain.agenda board) |> Result.toMaybe)
        |> Maybe.withDefault (Domain.agenda board)


editLabel : Board -> W.Edit -> String
editLabel board edit =
    let
        title ref =
            Dict.get ref.id (Domain.works board) |> Maybe.map .title |> Maybe.withDefault ref.id

        at slot =
            WorkDate.iso slot.day ++ " " ++ W.slotLabel slot.index
    in
    case edit of
        W.Create fields ->
            "Crear «" ++ fields.title ++ "» · " ++ String.fromInt fields.count ++ " bloques · " ++ parentLabel board fields.link

        W.CreateAt fields slot ->
            "Crear «" ++ fields.title ++ "» en " ++ at slot ++ " · " ++ parentLabel board fields.link

        W.Update ref value link ->
            "Editar «" ++ title ref ++ "» → «" ++ value ++ "» · " ++ parentLabel board link

        W.Schedule ref slot ->
            "Agendar «" ++ title ref ++ "» desde " ++ at slot

        W.Move ref block slot ->
            "Mover «" ++ title ref ++ "» (" ++ block ++ ") a " ++ at slot

        W.MoveToDate ref block day ->
            "Mover «" ++ title ref ++ "» (" ++ block ++ ") al primer horario libre del " ++ WorkDate.iso day

        W.Unschedule ref block ->
            "Devolver bloque de «" ++ title ref ++ "» (" ++ block ++ ") a por agendar"

        W.Delete ref ->
            "Borrar «" ++ title ref ++ "» conservando el historial"


titleFor : W.Work -> String
titleFor work =
    if W.isAppointment work then
        "Cita · " ++ work.title

    else
        work.title


agendaParent : Board -> W.Work -> String
agendaParent board work =
    W.workLink work |> Maybe.map (parentLabel board) |> Maybe.withDefault "Sin vínculo"


parentLabel : Board -> W.Link -> String
parentLabel board link =
    links board |> List.filter (\snapshot -> snapshot.link == link) |> List.head |> Maybe.map .title |> Maybe.withDefault ("Relación histórica " ++ W.linkId link)


legend : Html Msg
legend =
    Html.div [ A.class "work-legend", A.attribute "aria-label" "Colores de actividad e historial" ]
        (List.map (\color -> Html.span [] [ Html.i [ A.class ("work-color-mark " ++ colorClass color) ] [], Html.text (colorLabel color) ]) [ W.AppointmentColor, W.VentexOpportunity, W.VentexResponsibility, W.ContractorOpportunity, W.ContractorResponsibility, W.ProcessColor ])


colorClass : W.Color -> String
colorClass color =
    case color of
        W.AppointmentColor ->
            "work-color-appointment"

        W.VentexOpportunity ->
            "work-color-1"

        W.VentexResponsibility ->
            "work-color-2"

        W.ContractorOpportunity ->
            "work-color-3"

        W.ContractorResponsibility ->
            "work-color-4"

        W.ProcessColor ->
            "work-color-5"


colorLabel : W.Color -> String
colorLabel color =
    case color of
        W.AppointmentColor ->
            "Cita"

        W.VentexOpportunity ->
            "Oportunidad Ventex"

        W.VentexResponsibility ->
            "Responsabilidad Ventex"

        W.ContractorOpportunity ->
            "Oportunidad Contratista"

        W.ContractorResponsibility ->
            "Responsabilidad Contratista"

        W.ProcessColor ->
            "Proceso"


field : String -> Html Msg -> Html Msg
field label control =
    Html.label [ A.class "work-field" ] [ Html.span [] [ Html.text label ], control ]


button : Msg -> String -> String -> Html Msg
button msg class label =
    Html.button [ A.type_ "button", A.class class, E.onClick msg ] [ Html.text label ]


icon : Msg -> String -> String -> Html Msg
icon msg label glyph =
    Html.button [ A.type_ "button", A.class "work-icon", A.title label, A.attribute "aria-label" label, E.onClick msg ] [ Html.text glyph ]


option : String -> Bool -> String -> Html Msg
option value selected label =
    Html.option [ A.value value, A.selected selected ] [ Html.text label ]


timeSelect : String -> (String -> Msg) -> Html Msg
timeSelect value toMsg =
    Html.select [ E.onInput toMsg ]
        (option "first" (value == "first") "Primer horario libre" :: List.map (\index -> option (String.fromInt index) (value == String.fromInt index) (W.slotLabel index)) (List.range 0 31))


slotSelect : String -> (String -> Msg) -> Html Msg
slotSelect value toMsg =
    Html.select [ E.onInput toMsg ]
        (List.map (\index -> option (String.fromInt index) (value == String.fromInt index) (W.slotLabel index)) (List.range 0 31))


mealLabel : List Int -> String
mealLabel meal =
    case ( List.minimum meal, List.maximum meal ) of
        ( Just start, Just end ) ->
            W.slotLabel start ++ "–" ++ endLabel (end + 1)

        _ ->
            "Sin bloqueo"


endLabel : Int -> String
endLabel index =
    if index == 32 then
        "23:00"

    else
        W.slotLabel index


toDate : Day -> Date
toDate day =
    Date.fromIsoString (WorkDate.iso day) |> Result.withDefault (Date.fromCalendarDate 1970 Time.Jan 1)


toDay : Date -> Day
toDay date =
    WorkDate.parse (Date.toIsoString date) |> Maybe.withDefault (WorkDate.today 0)


monthLabel : Time.Month -> String
monthLabel month =
    case month of
        Time.Jan ->
            "Enero"

        Time.Feb ->
            "Febrero"

        Time.Mar ->
            "Marzo"

        Time.Apr ->
            "Abril"

        Time.May ->
            "Mayo"

        Time.Jun ->
            "Junio"

        Time.Jul ->
            "Julio"

        Time.Aug ->
            "Agosto"

        Time.Sep ->
            "Septiembre"

        Time.Oct ->
            "Octubre"

        Time.Nov ->
            "Noviembre"

        Time.Dec ->
            "Diciembre"


weekdayLabel : Time.Weekday -> String
weekdayLabel weekday =
    case weekday of
        Time.Mon ->
            "Lun"

        Time.Tue ->
            "Mar"

        Time.Wed ->
            "Mié"

        Time.Thu ->
            "Jue"

        Time.Fri ->
            "Vie"

        Time.Sat ->
            "Sáb"

        Time.Sun ->
            "Dom"
