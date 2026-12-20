module Dashboard exposing (Model, Msg, Section(..), init, initCmd, isLocal, isModal, isReview, isWaiting, notice, open, reconcile, settle, subscriptions, update, view)

import ActivityUi
import BoardStore
import Browser.Dom
import Browser.Events
import DeepWork
import Dict
import Domain exposing (ActivityFilter(..), Board, Change(..), Owner(..), SaveState(..), Target(..), User)
import Html exposing (Html)
import Html.Attributes as A
import Html.Events as E
import Json.Decode as Decode
import Json.Encode as Encode
import Opportunities
import Pending
import Process
import Processes
import Task
import Time
import WorkDate
import WorkPlan


type Section
    = MapSection
    | ProcessSection
    | WorkSection


type ActiveTarget
    = ActiveMap
    | ActiveProcess
    | ActivePending
    | ActiveWork


type CrossDrag
    = NoCrossDrag
    | DragPending Domain.Ref (Maybe WorkPlan.Link)
    | DragWork Domain.Ref Bool


type KeyPrefix
    = NoPrefix
    | CtrlCPrefix


type alias KeyEvent =
    { key : String
    , ctrl : Bool
    , alt : Bool
    , meta : Bool
    , shift : Bool
    , repeat : Bool
    , inField : Bool
    , inInteractive : Bool
    }


type alias Toast =
    { result : Result String String
    , ticks : Int
    }


type alias Model =
    { opportunities : Opportunities.Model
    , processes : Processes.Model
    , pending : Pending.Model
    , active : Maybe ActiveTarget
    , message : Maybe (Result String String)
    , pendingAction : Maybe String
    , toast : Maybe Toast
    , openSection : Maybe Section
    , deepWork : DeepWork.Model
    , opportunityFilter : ActivityFilter
    , activity : ActivityUi.Model
    , focusedSection : Section
    , focusedItem : Maybe String
    , keyPrefix : KeyPrefix
    , crossDrag : CrossDrag
    , pendingJump : Maybe ( Int, String )
    , jumpSeq : Int
    }


type Msg
    = OpportunityMsg Opportunities.Msg
    | ProcessMsg Processes.Msg
    | PendingMsg Pending.Msg
    | WorkMsg DeepWork.Msg
    | ToggleSection Section
    | OpenSection Section
    | ClearFilters
    | UnlinkedFilter
    | ActivityMsg ActivityUi.Msg
    | KeyDown KeyEvent
    | FocusedDom
    | ToastTick
    | DismissToast
    | DragPendingStart Domain.Ref (Maybe WorkPlan.Link)
    | DragPendingFromTodayStart Domain.Ref (Maybe WorkPlan.Link)
    | DragWorkStart Domain.Ref Bool
    | DragEnd
    | DropPendingToUnscheduled
    | DropPendingToTodayHour WorkDate.Day Int
    | DropWorkToPending
    | ToggleTodayPending Domain.Ref
    | ClearTodayPending Domain.Ref
    | ReactivateWorkFromBox Domain.Ref
    | CommitOpportunityJump Int String


open : Section -> Msg
open =
    OpenSection


init : Model
init =
    { opportunities = Opportunities.init
    , processes = Processes.init
    , pending = Pending.init
    , active = Nothing
    , message = Nothing
    , pendingAction = Nothing
    , toast = Nothing
    , openSection = Nothing
    , deepWork = DeepWork.init
    , opportunityFilter = AllActivities
    , activity = ActivityUi.init
    , focusedSection = WorkSection
    , focusedItem = Nothing
    , keyPrefix = NoPrefix
    , crossDrag = NoCrossDrag
    , pendingJump = Nothing
    , jumpSeq = 0
    }


initCmd : Cmd Msg
initCmd =
    Cmd.map WorkMsg DeepWork.initCmd


isModal : Model -> Bool
isModal model =
    Processes.isModal model.processes || DeepWork.isModal model.deepWork || ActivityUi.isModal model.activity


isWaiting : Model -> Bool
isWaiting model =
    Pending.isWaiting model.pending


isReview : Msg -> Bool
isReview msg =
    case msg of
        PendingMsg action ->
            Pending.isReview action

        _ ->
            False


isLocal : Msg -> Bool
isLocal msg =
    case msg of
        ProcessMsg action ->
            Processes.isLocal action

        PendingMsg action ->
            Pending.isLocal action

        WorkMsg action ->
            DeepWork.isLocal action

        ToggleSection _ ->
            True

        OpenSection _ ->
            True

        ClearFilters ->
            True

        UnlinkedFilter ->
            True

        ActivityMsg ActivityUi.Cancel ->
            True

        ActivityMsg ActivityUi.Noop ->
            True

        ActivityMsg (ActivityUi.Focus _) ->
            True

        ActivityMsg (ActivityUi.RelationSelectMsg _) ->
            True

        KeyDown _ ->
            True

        FocusedDom ->
            True

        ToastTick ->
            True

        DismissToast ->
            True

        DragPendingStart _ _ ->
            True

        DragPendingFromTodayStart _ _ ->
            True

        DragWorkStart _ _ ->
            True

        DragEnd ->
            True

        CommitOpportunityJump _ _ ->
            True

        _ ->
            False


subscriptions : Model -> Sub Msg
subscriptions model =
    Sub.batch
        [ Sub.map ProcessMsg (Processes.subscriptions model.processes)
        , Sub.map PendingMsg (Pending.subscriptions model.pending)
        , Sub.map WorkMsg (DeepWork.subscriptions model.deepWork)
        , Sub.map ActivityMsg (ActivityUi.subscriptions model.activity)
        , Browser.Events.onKeyDown keyEventDecoder
        , if model.toast /= Nothing then
            Time.every 1000 (\_ -> ToastTick)

          else
            Sub.none
        ]


keyEventDecoder : Decode.Decoder Msg
keyEventDecoder =
    Decode.map8 KeyEvent
        (Decode.field "key" Decode.string)
        (Decode.field "ctrlKey" Decode.bool)
        (Decode.field "altKey" Decode.bool)
        (Decode.field "metaKey" Decode.bool)
        (Decode.field "shiftKey" Decode.bool)
        (Decode.field "repeat" Decode.bool)
        inFieldDecoder
        inInteractiveDecoder
        |> Decode.map KeyDown


inFieldDecoder : Decode.Decoder Bool
inFieldDecoder =
    Decode.field "target"
        (Decode.map2
            (\tag editable ->
                editable || List.member (String.toUpper tag) [ "INPUT", "TEXTAREA", "SELECT" ]
            )
            (Decode.oneOf [ Decode.field "tagName" Decode.string, Decode.succeed "" ])
            (Decode.oneOf [ Decode.field "isContentEditable" Decode.bool, Decode.succeed False ])
        )


inInteractiveDecoder : Decode.Decoder Bool
inInteractiveDecoder =
    Decode.field "target"
        (Decode.map2
            (\tag editable ->
                editable || List.member (String.toUpper tag) [ "INPUT", "TEXTAREA", "SELECT", "BUTTON", "A", "SUMMARY" ]
            )
            (Decode.oneOf [ Decode.field "tagName" Decode.string, Decode.succeed "" ])
            (Decode.oneOf [ Decode.field "isContentEditable" Decode.bool, Decode.succeed False ])
        )


update : User -> Msg -> Board -> Model -> ( Model, Cmd Msg, Maybe Change )
update user msg board model =
    let
        ( updated, cmd, change ) =
            updateRaw user msg board model

        send proposed =
            ( { updated | pendingAction = Just (changeLabel proposed), message = Just (Ok "Guardando…") }, cmd, Just proposed )
    in
    case change of
        Nothing ->
            ( updated, cmd, Nothing )

        Just ((ConfirmImpact _ _ _) as proposed) ->
            send proposed

        Just proposed ->
            case model.deepWork.clock of
                Nothing ->
                    send proposed

                Just clock ->
                    case BoardStore.preview user (BoardStore.timestamp (Time.millisToPosix clock)) proposed board of
                        Err error ->
                            ( settle (Err error) updated, cmd, Nothing )

                        Ok ( _, impact ) ->
                            if impact == { releases = [], removed = [] } then
                                send proposed

                            else
                                ( { updated | activity = ActivityUi.review board.revision proposed impact updated.activity, message = Nothing }
                                , Cmd.batch [ cmd, Task.attempt (\_ -> ActivityMsg ActivityUi.Noop) (Browser.Dom.focus "activity-cancel") ]
                                , Nothing
                                )


updateRaw : User -> Msg -> Board -> Model -> ( Model, Cmd Msg, Maybe Change )
updateRaw user msg board model =
    case msg of
        ClearFilters ->
            ( { model | opportunityFilter = AllActivities, pendingJump = Nothing }, Cmd.none, Nothing )

        UnlinkedFilter ->
            ( { model | opportunityFilter = UnlinkedPending, pendingJump = Nothing }, Cmd.none, Nothing )

        ActivityMsg (ActivityUi.Focus id) ->
            ( model, Task.attempt (\_ -> ActivityMsg ActivityUi.Noop) (Browser.Dom.focus id), Nothing )

        ActivityMsg action ->
            let
                ( activity, cmd, change ) =
                    ActivityUi.update user model.opportunityFilter action board model.activity

                updated =
                    { model | activity = activity }
            in
            ( if action == ActivityUi.Cancel && model.active /= Nothing then
                settle (Err "Cambio cancelado; no se guardó nada.") updated

              else
                updated
            , if ActivityUi.isModal activity && not (ActivityUi.isModal model.activity) then
                Task.attempt (\_ -> ActivityMsg ActivityUi.Noop) (Browser.Dom.focus "activity-cancel")

              else
                Cmd.map ActivityMsg cmd
            , change
            )

        PendingMsg (Pending.ActivityAction action) ->
            updateRaw user (ActivityMsg action) board model

        WorkMsg (DeepWork.ActivityAction action) ->
            updateRaw user (ActivityMsg action) board model

        OpenSection section ->
            ( { model | openSection = Just section, focusedSection = section, keyPrefix = NoPrefix, pendingJump = Nothing }, Cmd.none, Nothing )

        ToggleSection section ->
            let
                nextOpen =
                    if model.openSection == Just section then
                        Nothing

                    else
                        Just section
            in
            ( { model
                | openSection = nextOpen
                , focusedSection = section
                , focusedItem =
                    if nextOpen == Nothing then
                        Nothing

                    else
                        model.focusedItem
                , keyPrefix = NoPrefix
                , pendingJump = Nothing
              }
            , Cmd.none
            , Nothing
            )

        FocusedDom ->
            ( model, Cmd.none, Nothing )

        ToastTick ->
            let
                toast =
                    model.toast
                        |> Maybe.andThen
                            (\current ->
                                if current.ticks <= 1 then
                                    Nothing

                                else
                                    Just { current | ticks = current.ticks - 1 }
                            )
            in
            ( { model | toast = toast }, Cmd.none, Nothing )

        DismissToast ->
            ( { model | toast = Nothing }, Cmd.none, Nothing )

        KeyDown event ->
            handleKey user event board model

        WorkMsg action ->
            let
                ( section, cmd, change ) =
                    DeepWork.update user (selectedLink model.opportunityFilter) action board model.deepWork

                base =
                    { model
                        | deepWork = section
                        , openSection =
                            if opensWork action then
                                Just WorkSection

                            else
                                model.openSection
                    }

                shouldClearDrag =
                    change
                        /= Nothing
                        || (case action of
                                DeepWork.Drop _ ->
                                    True

                                _ ->
                                    False
                           )

                updated =
                    if shouldClearDrag then
                        clearDrags base

                    else
                        base
            in
            ( markActive ActiveWork change updated
            , Cmd.map WorkMsg cmd
            , change
            )

        CommitOpportunityJump seq itemId ->
            if model.pendingJump == Just ( seq, itemId ) && model.openSection == Just MapSection && Dict.member itemId board.opportunities then
                ( { model
                    | pendingJump = Nothing
                    , opportunities = Opportunities.closePanel model.opportunities
                    , opportunityFilter = OpportunityFilter itemId
                    , openSection = Just WorkSection
                    , focusedSection = WorkSection
                  }
                , Cmd.none
                , Nothing
                )

            else
                ( { model | pendingJump = Nothing }, Cmd.none, Nothing )

        OpportunityMsg action ->
            let
                ( section, cmd, change ) =
                    Opportunities.update user action board model.opportunities

                selected =
                    Opportunities.selection action model.opportunities
                        |> Maybe.andThen (\id -> Dict.get id board.opportunities)

                jumped =
                    case ( Opportunities.jumpFilter action, selected ) of
                        ( Just _, Just item ) ->
                            Just item.id

                        _ ->
                            Nothing
            in
            case jumped of
                Just itemId ->
                    let
                        nextSeq =
                            model.jumpSeq + 1

                        opened =
                            openFor MapSection (Opportunities.isAdd action)
                                { model
                                    | opportunities = section
                                    , pendingJump = Just ( nextSeq, itemId )
                                    , jumpSeq = nextSeq
                                }
                    in
                    ( markActive ActiveMap change opened
                    , Cmd.batch
                        [ Cmd.map OpportunityMsg cmd
                        , Process.sleep 260 |> Task.perform (\_ -> CommitOpportunityJump nextSeq itemId)
                        ]
                    , change
                    )

                Nothing ->
                    let
                        opportunityFilter =
                            case selected of
                                Just item ->
                                    OpportunityFilter item.id

                                Nothing ->
                                    model.opportunityFilter

                        opened =
                            openFor MapSection (Opportunities.isAdd action)
                                { model
                                    | opportunities = section
                                    , opportunityFilter = opportunityFilter
                                    , pendingJump = Nothing
                                }
                    in
                    ( markActive ActiveMap change opened
                    , Cmd.map OpportunityMsg cmd
                    , change
                    )

        ProcessMsg action ->
            let
                ( section, cmd, change ) =
                    Processes.update user action board model.processes

                opportunityFilter =
                    case Processes.selection action model.processes of
                        Just id ->
                            if model.opportunityFilter == ProcessFilter id then
                                AllActivities

                            else if Dict.member id board.processes then
                                ProcessFilter id

                            else
                                model.opportunityFilter

                        Nothing ->
                            model.opportunityFilter
            in
            ( markActive ActiveProcess change (openFor ProcessSection (Processes.isAdd action) { model | processes = section, opportunityFilter = opportunityFilter })
            , Cmd.map ProcessMsg cmd
            , change
            )

        PendingMsg action ->
            let
                ( section, cmd, change ) =
                    Pending.update user model.opportunityFilter action board model.pending

                base =
                    openFor WorkSection (Pending.isAdd action) { model | pending = section }

                shouldClearDrag =
                    change
                        /= Nothing
                        || (case action of
                                Pending.DropOnRow _ ->
                                    True

                                _ ->
                                    False
                           )

                updated =
                    if shouldClearDrag then
                        clearDrags base

                    else
                        base
            in
            ( markActive ActivePending change updated, Cmd.map PendingMsg cmd, change )

        DragPendingStart ref maybeLink ->
            ( { model
                | crossDrag = DragPending ref maybeLink
                , pending = Pending.startDrag ref.id model.pending
              }
            , Cmd.none
            , Nothing
            )

        DragPendingFromTodayStart ref maybeLink ->
            ( { model | crossDrag = DragPending ref maybeLink }
            , Cmd.none
            , Nothing
            )

        DragWorkStart ref hasRealized ->
            ( { model
                | crossDrag = DragWork ref hasRealized
                , deepWork = DeepWork.startWorkDrag ref.id model.deepWork
              }
            , Cmd.none
            , Nothing
            )

        DragEnd ->
            ( clearDrags model, Cmd.none, Nothing )

        DropPendingToUnscheduled ->
            let
                cleaned =
                    clearDrags model
            in
            case model.crossDrag of
                DragPending ref (Just link) ->
                    ( cleaned, Cmd.none, Just (ConvertToWork board.revision ref link 1) )

                DragPending ref Nothing ->
                    ( { cleaned | activity = ActivityUi.openConversion ref "" cleaned.activity }
                    , Task.attempt (\_ -> ActivityMsg ActivityUi.Noop) (Browser.Dom.focus "activity-cancel")
                    , Nothing
                    )

                _ ->
                    ( cleaned, Cmd.none, Nothing )

        DropPendingToTodayHour day hour ->
            let
                cleaned =
                    clearDrags model
            in
            case model.crossDrag of
                DragPending ref _ ->
                    ( cleaned, Cmd.none, Just (AssignDailySlot ref day hour) )

                _ ->
                    ( cleaned, Cmd.none, Nothing )

        DropWorkToPending ->
            let
                cleaned =
                    clearDrags model
            in
            case model.crossDrag of
                DragWork _ True ->
                    ( notice (Err "Un trabajo con bloques realizados no puede convertirse en pendiente.") cleaned
                    , Cmd.none
                    , Nothing
                    )

                DragWork ref False ->
                    ( cleaned, Cmd.none, Just (ConvertToPending board.revision ref) )

                _ ->
                    ( cleaned, Cmd.none, Nothing )

        ToggleTodayPending ref ->
            ( model, Cmd.none, Just (TogglePending ref) )

        ClearTodayPending ref ->
            ( model, Cmd.none, Just (ClearDailySlot ref) )

        ReactivateWorkFromBox ref ->
            ( model, Cmd.none, Just (ReactivateWork ref) )



-- Shared snapshots may delete the selected item without a local interaction.


sectionOrder : List Section
sectionOrder =
    [ WorkSection, MapSection, ProcessSection ]


sectionHeadingId : Section -> String
sectionHeadingId section =
    case section of
        WorkSection ->
            "section-work-heading"

        ProcessSection ->
            "section-process-heading"

        MapSection ->
            "section-map-heading"


focusDom : String -> Cmd Msg
focusDom targetId =
    Browser.Dom.focus targetId |> Task.attempt (\_ -> FocusedDom)


isEditingAny : Model -> Bool
isEditingAny model =
    Pending.isEditing model.pending
        || Opportunities.isEditing model.opportunities
        || Processes.isEditing model.processes
        || DeepWork.isEditingOpen model.deepWork


handleKey : User -> KeyEvent -> Board -> Model -> ( Model, Cmd Msg, Maybe Change )
handleKey user event board model =
    let
        lower =
            String.toLower event.key
    in
    if event.key == "Escape" then
        let
            clearedPrefix =
                { model | keyPrefix = NoPrefix, pendingJump = Nothing }
        in
        if
            not event.inField
                && not (isModal model)
                && not (isEditingAny model)
                && not (isWaiting model)
                && not (DeepWork.hasOpenOverlay model.deepWork)
                && model.opportunityFilter
                /= AllActivities
        then
            ( notice (Ok "Filtro cancelado.") { clearedPrefix | opportunityFilter = AllActivities }
            , Cmd.none
            , Nothing
            )

        else
            ( clearedPrefix, Cmd.none, Nothing )

    else if event.inField || event.meta || isModal model || isEditingAny model || isWaiting model then
        ( model, Cmd.none, Nothing )

    else if event.ctrl && not event.alt && not event.shift && lower == "c" then
        if event.repeat then
            ( model, Cmd.none, Nothing )

        else if model.keyPrefix == CtrlCPrefix then
            completeFocused user board { model | keyPrefix = NoPrefix }

        else if model.openSection /= Nothing && model.focusedItem /= Nothing then
            ( { model | keyPrefix = CtrlCPrefix }, Cmd.none, Nothing )

        else
            ( { model | keyPrefix = NoPrefix }, Cmd.none, Nothing )

    else
        let
            cleared =
                { model | keyPrefix = NoPrefix }
        in
        if event.ctrl && not event.alt && not event.shift && lower == "o" then
            if event.repeat then
                ( cleared, Cmd.none, Nothing )

            else
                updateRaw user (PendingMsg Pending.add) board { cleared | openSection = Just WorkSection, focusedSection = WorkSection }

        else if event.key == "Tab" && not event.ctrl && not event.alt then
            if event.shift then
                let
                    target =
                        Maybe.withDefault cleared.focusedSection cleared.openSection
                in
                ( { cleared | openSection = Nothing, focusedSection = target, focusedItem = Nothing }
                , focusDom (sectionHeadingId target)
                , Nothing
                )

            else if cleared.openSection == Nothing then
                let
                    opened =
                        { cleared | openSection = Just cleared.focusedSection }

                    firstId =
                        List.head (itemsInSection board opened)
                in
                ( { opened | focusedItem = firstId }
                , case firstId of
                    Just itemId ->
                        focusDom ("kbd-item-" ++ itemId)

                    Nothing ->
                        focusDom (sectionHeadingId cleared.focusedSection)
                , Nothing
                )

            else
                ( cleared, Cmd.none, Nothing )

        else if cleared.openSection == Nothing && not event.ctrl && not event.alt && not event.shift && event.key == "n" then
            let
                nextSec =
                    stepList 1 cleared.focusedSection sectionOrder
            in
            ( { cleared | focusedSection = nextSec }, focusDom (sectionHeadingId nextSec), Nothing )

        else if cleared.openSection == Nothing && not event.ctrl && not event.alt && not event.shift && event.key == "p" then
            let
                prevSec =
                    stepList -1 cleared.focusedSection sectionOrder
            in
            ( { cleared | focusedSection = prevSec }, focusDom (sectionHeadingId prevSec), Nothing )

        else if event.alt && not event.ctrl && not event.shift && lower == "n" then
            moveItem 1 board cleared

        else if event.alt && not event.ctrl && not event.shift && lower == "p" then
            moveItem -1 board cleared

        else if event.alt && not event.ctrl && not event.shift && lower == "f" then
            moveColumn 1 board cleared

        else if event.alt && not event.ctrl && not event.shift && lower == "b" then
            moveColumn -1 board cleared

        else if not event.ctrl && not event.alt && not event.shift && event.key == "Enter" && not event.inInteractive then
            editFocused user board cleared

        else
            ( cleared, Cmd.none, Nothing )


stepList : Int -> a -> List a -> a
stepList delta current items =
    case items of
        [] ->
            current

        first :: _ ->
            let
                total =
                    List.length items

                idx =
                    items
                        |> List.indexedMap Tuple.pair
                        |> List.filter (\( _, value ) -> value == current)
                        |> List.head
                        |> Maybe.map Tuple.first
                        |> Maybe.withDefault 0

                nextIdx =
                    modBy total (idx + delta)
            in
            items |> List.drop nextIdx |> List.head |> Maybe.withDefault first


itemsInSection : Board -> Model -> List String
itemsInSection board model =
    case model.openSection of
        Just WorkSection ->
            Pending.columnIds board model.opportunityFilter model.pending model.pending.selectedOwner
                ++ DeepWork.openWorkIds board model.opportunityFilter

        Just ProcessSection ->
            Processes.visibleIds board model.processes

        Just MapSection ->
            Opportunities.visibleIds board model.opportunities

        Nothing ->
            []


moveItem : Int -> Board -> Model -> ( Model, Cmd Msg, Maybe Change )
moveItem delta board model =
    case itemsInSection board model of
        [] ->
            ( { model | focusedItem = Nothing }, Cmd.none, Nothing )

        first :: _ as ids ->
            let
                nextId =
                    case model.focusedItem of
                        Just current ->
                            if List.member current ids then
                                stepList delta current ids

                            else
                                first

                        Nothing ->
                            if delta < 0 then
                                List.reverse ids |> List.head |> Maybe.withDefault first

                            else
                                first
            in
            ( { model | focusedItem = Just nextId }, focusDom ("kbd-item-" ++ nextId), Nothing )


moveColumn : Int -> Board -> Model -> ( Model, Cmd Msg, Maybe Change )
moveColumn delta board model =
    case model.openSection of
        Just MapSection ->
            moveItem delta board model

        _ ->
            ( model, Cmd.none, Nothing )


editFocused : User -> Board -> Model -> ( Model, Cmd Msg, Maybe Change )
editFocused user board model =
    case ( model.openSection, model.focusedItem ) of
        ( Just WorkSection, Just itemId ) ->
            if Dict.member itemId (Domain.pendings board) then
                updateRaw user (PendingMsg (Pending.edit itemId)) board model

            else
                updateRaw user (WorkMsg (DeepWork.Edit itemId)) board model

        ( Just ProcessSection, Just itemId ) ->
            updateRaw user (ProcessMsg (Processes.select itemId)) board model

        ( Just MapSection, Just itemId ) ->
            updateRaw user (OpportunityMsg (Opportunities.edit itemId)) board model

        _ ->
            ( model, Cmd.none, Nothing )


completeFocused : User -> Board -> Model -> ( Model, Cmd Msg, Maybe Change )
completeFocused user board model =
    case ( model.openSection, model.focusedItem ) of
        ( Just WorkSection, Just itemId ) ->
            if Dict.member itemId (Domain.pendings board) then
                case Pending.completeById user board itemId of
                    Just pendingMsg ->
                        updateRaw user (PendingMsg pendingMsg) board model

                    Nothing ->
                        ( model, Cmd.none, Nothing )

            else
                case DeepWork.finishWork user board itemId of
                    Just workMsg ->
                        updateRaw user (WorkMsg workMsg) board model

                    Nothing ->
                        ( model, Cmd.none, Nothing )

        ( Just ProcessSection, Just itemId ) ->
            case Processes.askComplete user board itemId of
                Just processMsg ->
                    updateRaw user (ProcessMsg processMsg) board model

                Nothing ->
                    ( model, Cmd.none, Nothing )

        ( Just MapSection, Just itemId ) ->
            case Opportunities.askComplete user board itemId of
                Just oppMsg ->
                    updateRaw user (OpportunityMsg oppMsg) board model

                Nothing ->
                    ( model, Cmd.none, Nothing )

        _ ->
            ( model, Cmd.none, Nothing )


clearDrags : Model -> Model
clearDrags model =
    { model
        | crossDrag = NoCrossDrag
        , pending = Pending.endDrag model.pending
        , deepWork = DeepWork.endDrag model.deepWork
    }


reconcile : Board -> Model -> Model
reconcile board model =
    let
        filter =
            case model.opportunityFilter of
                OpportunityFilter id ->
                    if Dict.member id board.opportunities then
                        model.opportunityFilter

                    else
                        AllActivities

                ProcessFilter id ->
                    if Dict.member id board.processes then
                        model.opportunityFilter

                    else
                        AllActivities

                _ ->
                    model.opportunityFilter
    in
    { model | pending = Pending.reconcile board model.pending, opportunityFilter = filter }


opensWork : DeepWork.Msg -> Bool
opensWork action =
    case action of
        DeepWork.ToggleEditor ->
            True

        DeepWork.Edit _ ->
            True

        DeepWork.Choose _ ->
            True

        _ ->
            False


selectedOpportunity : ActivityFilter -> Maybe String
selectedOpportunity filter =
    case filter of
        OpportunityFilter id ->
            Just id

        _ ->
            Nothing


selectedProcess : ActivityFilter -> Maybe String
selectedProcess filter =
    case filter of
        ProcessFilter id ->
            Just id

        _ ->
            Nothing


selectedLink : ActivityFilter -> Maybe WorkPlan.Link
selectedLink filter =
    case filter of
        OpportunityFilter id ->
            Just (WorkPlan.OpportunityLink id)

        ProcessFilter id ->
            Just (WorkPlan.ProcessLink id)

        _ ->
            Nothing


openFor : Section -> Bool -> Model -> Model
openFor section adding model =
    if adding then
        { model | openSection = Just section }

    else
        model


markActive : ActiveTarget -> Maybe Change -> Model -> Model
markActive section change model =
    case change of
        Just _ ->
            { model | active = Just section, message = Just (Ok "Guardando…") }

        Nothing ->
            model


changeLabel : Change -> String
changeLabel change =
    case change of
        SaveOpportunity New _ ->
            "Elemento creado"

        SaveOpportunity (Existing _) _ ->
            "Elemento actualizado"

        MoveOpportunity _ _ ->
            "Posición actualizada"

        ValidateOpportunity _ ->
            "Elemento validado"

        ConfirmOpportunity _ ->
            "Elemento confirmado"

        RemoveOpportunity _ ->
            "Elemento descartado"

        RestoreOpportunity _ ->
            "Elemento reactivado"

        SuggestCompletion _ _ ->
            "Sugerencia actualizada"

        CompleteOpportunity _ ->
            "Elemento completado"

        PurgeOpportunity _ ->
            "Elemento borrado definitivamente"

        BoxOpportunity _ ->
            "Elemento movido a Box"

        ReactivateOpportunity _ ->
            "Elemento reactivado desde Box"

        ReactivateOpportunityBox _ ->
            "Elementos de Box reactivados"

        SavePending target _ _ _ ->
            pendingSaveLabel target

        SaveLinkedPending target _ _ _ _ ->
            pendingSaveLabel target

        SaveRelatedPending target _ _ _ _ ->
            pendingSaveLabel target

        MovePending _ _ ->
            "Orden de pendientes actualizado"

        TogglePending _ ->
            "Estado del pendiente actualizado"

        RejectPendingCompletion _ ->
            "Pendiente devuelto a activos"

        ConfirmPending _ ->
            "Pendiente confirmado"

        RemovePending _ ->
            "Pendiente descartado"

        RestorePending _ ->
            "Pendiente reactivado"

        PurgePending _ ->
            "Eliminado definitivamente"

        PurgeCompleted _ _ ->
            "Eliminado definitivamente"

        PurgeSeparator _ ->
            "Eliminado definitivamente"

        PurgeAllCompleted _ _ ->
            "Completados eliminados definitivamente"

        BoxPending _ ->
            "Pendiente movido a Box"

        ReactivatePending _ ->
            "Pendiente reactivado desde Box"

        ReactivatePendingBox _ ->
            "Elementos de Box reactivados"

        ReactivateAll _ ->
            "Elementos de Box reactivados"

        CreateProcess _ ->
            "Proceso creado"

        CompleteProcess _ ->
            "Proceso completado"

        PurgeProcess _ ->
            "Proceso eliminado definitivamente"

        SaveProcessTemplate _ _ ->
            "Plantilla guardada"

        DeleteProcessTemplate _ ->
            "Plantilla eliminada"

        SetPendingLink _ _ ->
            "Relación actualizada"

        SetRequirements _ _ _ ->
            "Requisitos actualizados"

        ConvertToWork _ _ _ _ ->
            "Convertido a trabajo"

        ConvertToPending _ _ ->
            "Convertido a pendiente"

        MoveWork _ _ _ ->
            "Orden de trabajos actualizado"

        AssignDailySlot _ _ _ ->
            "Pendiente colocado en hoy"

        ClearDailySlot _ ->
            "Pendiente retirado de hoy"

        PurgeOldCompleted _ ->
            "Completados antiguos eliminados"

        BoxWork _ ->
            "Trabajo movido a Box"

        ReactivateWork _ ->
            "Trabajo reactivado desde Box"

        MovePendingToPosition _ _ _ ->
            "Orden de pendientes actualizado"

        ConfirmImpact _ _ inner ->
            changeLabel inner

        WorkChange command ->
            workChangeLabel command


pendingSaveLabel : Target -> String
pendingSaveLabel target =
    case target of
        New ->
            "Pendiente creado"

        Existing _ ->
            "Pendiente guardado"


workChangeLabel : WorkPlan.Command -> String
workChangeLabel command =
    case command of
        WorkPlan.Apply (WorkPlan.Create _) ->
            "Trabajo creado"

        WorkPlan.Apply (WorkPlan.CreateAt _ _) ->
            "Trabajo creado"

        WorkPlan.CreateAppointment _ _ ->
            "Cita creada"

        WorkPlan.Apply (WorkPlan.Update _ _ _) ->
            "Actividad actualizada"

        WorkPlan.UpdateAppointment _ _ _ ->
            "Actividad actualizada"

        WorkPlan.Apply (WorkPlan.Schedule _ _) ->
            "Trabajo agendado"

        WorkPlan.ScheduleNext _ _ ->
            "Trabajo agendado"

        WorkPlan.Apply (WorkPlan.Move _ _ _) ->
            "Bloque movido"

        WorkPlan.Apply (WorkPlan.MoveToDate _ _ _) ->
            "Bloque movido"

        WorkPlan.Apply (WorkPlan.Unschedule _ _) ->
            "Regresado a Por agendar"

        WorkPlan.Unplan _ ->
            "Regresado a Por agendar"

        WorkPlan.Apply (WorkPlan.Delete _) ->
            "Actividad descartada"

        WorkPlan.Realize _ _ ->
            "Bloque marcado realizado"

        WorkPlan.Finish _ ->
            "Trabajo terminado"

        WorkPlan.DeleteBlock _ _ ->
            "Bloque eliminado"

        WorkPlan.Reactivate _ ->
            "Actividad reactivada"

        WorkPlan.Purge _ ->
            "Eliminado definitivamente"

        WorkPlan.Extend _ _ ->
            "Bloque añadido"

        WorkPlan.ConfirmWork _ ->
            "Cambio de Dot confirmado"

        WorkPlan.SetUnavailable _ _ ->
            "Disponibilidad actualizada"

        WorkPlan.SetAvailability _ _ _ ->
            "Disponibilidad actualizada"

        WorkPlan.SetLunch _ _ _ ->
            "Disponibilidad actualizada"

        _ ->
            "Agenda actualizada"


settle : Result String () -> Model -> Model
settle result model =
    let
        updated =
            case model.active of
                Just ActiveMap ->
                    { model | opportunities = Opportunities.settle result model.opportunities }

                Just ActiveProcess ->
                    { model | processes = Processes.settle result model.processes }

                Just ActivePending ->
                    { model | pending = Pending.settle result model.pending }

                Just ActiveWork ->
                    { model | deepWork = DeepWork.settle result model.deepWork }

                Nothing ->
                    model
    in
    notice (Result.map (\_ -> Maybe.withDefault "Cambio guardado" model.pendingAction) result)
        { updated | active = Nothing, pendingAction = Nothing }


notice : Result String String -> Model -> Model
notice message model =
    { model
        | toast =
            Just
                { result = message
                , ticks =
                    case message of
                        Ok _ ->
                            4

                        Err _ ->
                            6
                }
        , message = Nothing
    }


toastView : Maybe Toast -> Html Msg
toastView toast =
    case toast of
        Nothing ->
            Html.text ""

        Just current ->
            let
                ( style, role, text ) =
                    case current.result of
                        Ok message ->
                            ( "app-toast-ok", "status", message )

                        Err error ->
                            ( "app-toast-err", "alert", error )
            in
            Html.div [ A.class ("app-toast " ++ style) ]
                [ Html.p [ A.attribute "role" role ] [ Html.text text ]
                , Html.button
                    [ A.type_ "button"
                    , A.class "app-toast-close"
                    , A.attribute "aria-label" "Cerrar aviso"
                    , E.onClick DismissToast
                    ]
                    [ Html.text "✕" ]
                ]


view : SaveState -> User -> Board -> Model -> Html Msg
view state user board model =
    let
        activeFilter =
            (reconcile board model).opportunityFilter

        opportunityFilter =
            selectedOpportunity activeFilter

        processFilter =
            selectedProcess activeFilter

        sectionState =
            if isWaiting model then
                Saving

            else
                state
    in
    Html.main_
        [ A.class "mx-auto max-w-[90rem] space-y-2 px-2 py-2 sm:px-3" ]
        [ case model.message of
            Just (Ok message) ->
                Html.p [ A.attribute "role" "status", A.class "text-xs text-slate-600" ] [ Html.text message ]

            _ ->
                Html.text ""
        , toastView model.toast
        , if model.keyPrefix == CtrlCPrefix then
            Html.p [ A.attribute "role" "status", A.class "kbd-minibuffer" ]
                [ Html.text "C-c — pulsa Ctrl+c otra vez para completar el elemento enfocado, o Esc para cancelar." ]

          else
            Html.text ""
        , Html.div [ A.hidden True ]
            [ shortcut
                (if isModal model then
                    Saving

                 else
                    sectionState
                )
                "pending-shortcut"
                (PendingMsg Pending.add)
            , shortcut
                (if isModal model then
                    Saving

                 else
                    sectionState
                )
                "opportunity-shortcut"
                (OpportunityMsg Opportunities.add)
            , shortcut
                (if isModal model then
                    Saving

                 else
                    sectionState
                )
                "process-shortcut"
                (ProcessMsg Processes.add)
            ]
        , Html.map ActivityMsg (ActivityUi.view user board model.activity)
        , Html.map WorkMsg (DeepWork.scheduleView board model.deepWork)
        , Html.div [ A.property "inert" (Encode.bool (isModal model)) ] [ viewFilter board model.opportunityFilter ]
        -- Zonas de conversión por arrastre inhabilitadas temporalmente para evaluar el uso solo con botones.
        -- , Html.div [ A.property "inert" (Encode.bool (isModal model)) ] [ Html.map ActivityMsg (ActivityUi.zones user) ]
        , accordion model
            WorkSection
            "work"
            "Trabajo Profundo y Pendientes"
            "text-violet-700"
            (Processes.isModal model.processes)
            (let
                hasDraggedWork =
                    case model.crossDrag of
                        DragWork _ _ ->
                            True

                        _ ->
                            False

                hasDraggedPending =
                    case model.crossDrag of
                        DragPending _ _ ->
                            True

                        _ ->
                            False

                sidebarHtml =
                    Pending.sidebarView
                        { toMsg = PendingMsg
                        , onDragPendingStart = DragPendingStart
                        , onDragEnd = DragEnd
                        , onDropWorkToPending = DropWorkToPending
                        , hasDraggedWork = hasDraggedWork
                        , onReactivateWork = ReactivateWorkFromBox
                        , today = DeepWork.todayDay model.deepWork
                        }
                        sectionState
                        user
                        activeFilter
                        (if model.openSection == Just WorkSection then
                            model.focusedItem

                         else
                            Nothing
                        )
                        board
                        model.pending

                unifiedHooks =
                    { toMsg = WorkMsg
                    , sidebar = sidebarHtml
                    , hasDraggedPending = hasDraggedPending
                    , onDragWorkStart = DragWorkStart
                    , onDragEnd = DragEnd
                    , onDropPendingToUnscheduled = DropPendingToUnscheduled
                    , onDragPendingFromTodayStart = DragPendingFromTodayStart
                    , onDropPendingToTodayHour = DropPendingToTodayHour
                    , onToggleTodayPending = ToggleTodayPending
                    , onClearTodayPending = ClearTodayPending
                    }
             in
             DeepWork.viewUnified unifiedHooks sectionState user activeFilter board model.deepWork
            )
        , accordion model
            MapSection
            "map"
            "Oportunidades y responsabilidades"
            "text-emerald-700"
            (isModal model)
            (Html.map OpportunityMsg
                (Opportunities.view sectionState
                    user
                    board
                    opportunityFilter
                    (if model.openSection == Just MapSection then
                        model.focusedItem

                     else
                        Nothing
                    )
                    model.opportunities
                )
            )
        , accordion model
            ProcessSection
            "process"
            "Procesos"
            "text-indigo-700"
            (DeepWork.isModal model.deepWork)
            (Html.map ProcessMsg
                (Processes.view sectionState
                    user
                    board
                    processFilter
                    (if model.openSection == Just ProcessSection then
                        model.focusedItem

                     else
                        Nothing
                    )
                    model.processes
                )
            )
        ]



-- Keep the active filter reachable when its source accordion is collapsed.


viewFilter : Board -> ActivityFilter -> Html Msg
viewFilter board filter =
    case filter of
        OpportunityFilter id ->
            case Dict.get id board.opportunities of
                Just item ->
                    Html.div [ A.class "flex flex-wrap items-center justify-between gap-2 rounded-sm border border-emerald-200 bg-emerald-50 px-2.5 py-1 text-xs" ]
                        [ Html.p [ A.class "min-w-0 break-words text-emerald-900", A.attribute "role" "status" ]
                            [ Html.text "Filtro: "
                            , Html.strong [] [ Html.text item.fields.title ]
                            ]
                        , Html.button
                            [ A.type_ "button"
                            , A.class "rounded-sm border border-emerald-300 bg-white px-2 py-0.5 text-xs font-medium text-emerald-800 hover:bg-emerald-100 focus-visible:outline focus-visible:outline-2 focus-visible:outline-emerald-700"
                            , E.onClick ClearFilters
                            ]
                            [ Html.text "Quitar filtros" ]
                        ]

                Nothing ->
                    defaultFilterBar filter

        ProcessFilter id ->
            case Dict.get id board.processes of
                Just process ->
                    Html.div [ A.class "flex flex-wrap items-center justify-between gap-2 rounded-sm border border-indigo-200 bg-indigo-50 px-2.5 py-1 text-xs" ]
                        [ Html.p [ A.class "min-w-0 break-words text-indigo-900", A.attribute "role" "status" ]
                            [ Html.text "Filtro: Proceso · "
                            , Html.strong [] [ Html.text process.fields.client ]
                            , Html.text (" (" ++ process.templateName ++ ")")
                            ]
                        , Html.button
                            [ A.type_ "button"
                            , A.class "rounded-sm border border-indigo-300 bg-white px-2 py-0.5 text-xs font-medium text-indigo-800 hover:bg-indigo-100 focus-visible:outline focus-visible:outline-2 focus-visible:outline-indigo-700"
                            , E.onClick ClearFilters
                            ]
                            [ Html.text "Quitar filtros" ]
                        ]

                Nothing ->
                    defaultFilterBar filter

        _ ->
            defaultFilterBar filter


defaultFilterBar : ActivityFilter -> Html Msg
defaultFilterBar filter =
    Html.div [ A.class "flex items-center justify-between gap-2 text-xs" ]
        [ Html.button
            [ A.type_ "button"
            , E.onClick UnlinkedFilter
            , A.class "rounded-sm border border-slate-300 bg-white px-2 py-0.5 text-xs hover:bg-slate-50"
            , A.attribute "aria-pressed"
                (if filter == UnlinkedPending then
                    "true"

                 else
                    "false"
                )
            ]
            [ Html.text "Sin vínculo" ]
        , if filter == UnlinkedPending then
            Html.button [ A.type_ "button", E.onClick ClearFilters, A.class "rounded-sm border border-slate-300 bg-white px-2 py-0.5 text-xs hover:bg-slate-50" ] [ Html.text "Quitar filtros" ]

          else
            Html.text ""
        ]


accordion : Model -> Section -> String -> String -> String -> Bool -> Html Msg -> Html Msg
accordion model section key title color inert content =
    let
        expanded =
            model.openSection == Just section

        contentId =
            "section-" ++ key ++ "-content"

        headingId =
            "section-" ++ key ++ "-heading"
    in
    Html.section
        [ A.classList [ ( "rounded-sm border border-slate-200 bg-white", True ), ( "kbd-section-focused", model.focusedSection == section ) ]
        , A.property "inert" (Encode.bool (inert || ActivityUi.isModal model.activity || model.deepWork.scheduling /= Nothing))
        ]
        [ Html.h2 []
            [ Html.button
                [ A.id headingId
                , A.type_ "button"
                , A.disabled (isModal model)
                , A.class ("flex w-full items-center justify-between gap-2 px-3 py-1.5 text-left text-sm font-semibold " ++ color)
                , A.attribute "aria-expanded"
                    (if expanded then
                        "true"

                     else
                        "false"
                    )
                , A.attribute "aria-controls" contentId
                , E.onClick (ToggleSection section)
                ]
                [ Html.span []
                    [ Html.span [ A.attribute "aria-hidden" "true", A.class "mr-1.5 opacity-70" ]
                        [ Html.text
                            (if expanded then
                                "▾"

                             else
                                "▸"
                            )
                        ]
                    , Html.text title
                    ]
                , Html.span [ A.attribute "aria-hidden" "true", A.class "text-xs opacity-70" ]
                    [ Html.text
                        (if expanded then
                            "[-]"

                         else
                            "[+]"
                        )
                    ]
                ]
            ]
        , Html.div
            [ A.id contentId
            , A.hidden (not expanded)
            , A.attribute "aria-labelledby" headingId
            , A.class
                (if section == WorkSection then
                    "px-1 pb-1 sm:px-1.5 sm:pb-1.5"

                 else
                    "px-2 pb-2 pt-0"
                )
            ]
            [ content ]
        ]



-- Shortcut entry points remain available when their section or draft is hidden.


shortcut : SaveState -> String -> Msg -> Html Msg
shortcut state key msg =
    Html.button [ A.id key, A.type_ "button", A.disabled (state == Saving), E.onClick msg ] []
