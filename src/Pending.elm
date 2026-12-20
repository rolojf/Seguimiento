module Pending exposing (ItemFilter(..), Model, Msg(..), RelatedAxis(..), SidebarHooks, add, columnIds, completeById, edit, endDrag, init, isAdd, isEditing, isLocal, isReview, isWaiting, reconcile, settle, sidebarView, startDrag, subscriptions, update, view)

import Activity
import ActivityUi
import Bitwise
import Box
import Browser.Dom
import Browser.Events
import Dict
import Domain exposing (Board, Change(..), Completion(..), CompletionEdit(..), Owner(..), PendingContent(..), PendingFields, PendingMove(..), PendingOrigin(..), PendingStatus(..), Ref, Review(..), SaveState(..), Target(..), User)
import Html exposing (Html)
import Html.Attributes as A
import Html.Events as E
import Html.Keyed as Keyed
import Json.Decode as Decode
import Process
import RelationSelect
import Task
import WorkDate
import WorkPlan


type alias Model =
    { ui : Ui
    , filter : ItemFilter
    , submitting : Submission
    , error : Maybe String
    , nextReview : Int
    , rightOwner : Owner
    , selectedOwner : Owner
    , draggedId : Maybe String
    , focusNext : Bool
    }


type Ui
    = Browsing
    | Editing Draft
    | EditingWork WorkDraft
    | ConfirmingPurgeAll Owner (List Ref)
    | ConfirmingPurgeOld Owner
    | Dragging Drag
    | Reviewing ReviewWait


type RelatedAxis
    = Ease
    | Nearness
    | Potential


type alias SidebarHooks msg =
    { toMsg : Msg -> msg
    , onDragPendingStart : Ref -> Maybe WorkPlan.Link -> msg
    , onDragEnd : msg
    , onDropWorkToPending : msg
    , hasDraggedWork : Bool
    , onReactivateWork : Ref -> msg
    , today : WorkDate.Day
    }


type alias ReviewWait =
    { ref : Ref, token : Int, deadline : Float }


type ItemFilter
    = ActiveItems
    | CompletedItems
    | DiscardedItems
    | BoxItems


type Submission
    = Idle
    | SaveChange
    | ParentChange
    | StatusChange


type RecordState
    = Active
    | Finished
    | Discarded


type DraftTarget
    = Adding
    | Saved Ref RecordState


type DraftContent
    = TaskDraft String PendingStatus
    | BlankDraft
    | SeparatorDraft String


type Relation
    = NoRelation
    | ExistingRelation WorkPlan.Link
    | NewRelation Domain.OpportunityFields


type alias Draft =
    { target : DraftTarget
    , content : DraftContent
    , owner : Owner
    , shift : String
    , orderRevision : Int
    , completion : CompletionEdit
    , origin : PendingOrigin
    , relation : Relation
    , relationSelect : RelationSelect.Model
    }


type WorkKind
    = InlineWork
    | InlineAppointment


type alias WorkDraft =
    { kind : WorkKind
    , title : String
    , relation : Relation
    , count : String
    , relationSelect : RelationSelect.Model
    , error : Maybe String
    , parentBefore : Maybe (List String)
    }



-- The original order and record version remain fixed throughout one drag.


type alias Drag =
    { source : Ref
    , owner : Owner
    , revision : Int
    , ids : List String
    , destination : Maybe String
    }


type Msg
    = AddTask
    | AddSeparator
    | AddWork
    | BoxAction Box.Msg
    | Edit String
    | ContentChanged String
    | KindChanged String
    | OwnerChanged Owner
    | ShiftChanged String
    | RelationSelectMsg RelationSelect.Msg
    | WorkRelationSelectMsg RelationSelect.Msg
    | WorkKindChanged String
    | WorkTitleChanged String
    | WorkCountChanged String
    | SaveWork
    | CreateWorkParent
    | RelatedTitle String
    | RelatedCategory Domain.Category
    | RelatedKind Domain.Kind
    | RelatedRating RelatedAxis Domain.Rating
    | RelatedProposed Bool
    | RelatedNotes String
    | CompletionChanged String
    | Save
    | Retry
    | Refresh
    | Cancel
    | DiscardEdit
    | RestoreEdit
    | PurgeEdit
    | SendBox Ref
    | Toggle Ref
    | ReviewClick Ref Float
    | ReviewElapsed ReviewWait
    | Confirm Ref
    | DiscardRow Ref
    | AskPurgeAll Owner (List Ref)
    | ConfirmPurgeAll
    | CancelPurgeAll
    | AskPurgeOldCompleted Owner
    | ConfirmPurgeOldCompleted
    | CancelPurgeOldCompleted
    | PurgeOne Owner Ref
    | DeleteSeparator Ref
    | Filter ItemFilter
    | SelectOwner Owner
    | BeginDrag Drag
    | HoverRow Owner String
    | LeaveRow Owner String
    | LeaveGroup Owner
    | ReleaseDrag
    | CancelDrag
    | DropOnRow String
    | DragNoop
    | FocusNextFrame
    | FocusedInput
    | ActivityAction ActivityUi.Msg
    | RightOwner Owner
    | RestoreRow Ref
    | PurgeRow Ref


add : Msg
add =
    AddTask


edit : String -> Msg
edit =
    Edit


isAdd : Msg -> Bool
isAdd msg =
    msg == AddTask || msg == AddSeparator || msg == AddWork


isEditing : Model -> Bool
isEditing model =
    case model.ui of
        Editing _ ->
            True

        EditingWork _ ->
            True

        ConfirmingPurgeAll _ _ ->
            True

        ConfirmingPurgeOld _ ->
            True

        _ ->
            False


startDrag : String -> Model -> Model
startDrag itemId model =
    { model | draggedId = Just itemId }


endDrag : Model -> Model
endDrag model =
    { model | draggedId = Nothing }


isWaitingTask : Board -> Domain.Pending -> Bool
isWaitingTask board item =
    Domain.pendingCompletion item.fields.content
        /= Nothing
        && not (List.isEmpty (Activity.unfinished (Domain.ActivityRef item.id) board))


columnIds : Board -> Domain.ActivityFilter -> Model -> Owner -> List String
columnIds board selected model owner =
    let
        items =
            if model.filter == BoxItems then
                Dict.values (Domain.pendings board)
                    |> List.filter (\item -> item.location == Domain.InBox && item.fields.owner == owner)
                    |> List.sortBy (\item -> ( item.position, item.createdAt, item.id ))

            else if model.filter == ActiveItems then
                let
                    ( ready, waiting ) =
                        Domain.visiblePending owner board
                            |> List.partition (not << isWaitingTask board)
                in
                ready ++ waiting

            else if model.filter == CompletedItems then
                Domain.completedPending owner board

            else
                discardedItems owner board
    in
    items
        |> List.filter (matchesRelation board selected)
        |> List.filter (\item -> Domain.pendingCompletion item.fields.content /= Nothing)
        |> List.map .id


completeById : User -> Board -> String -> Maybe Msg
completeById user board itemId =
    Dict.get itemId (Domain.pendings board)
        |> Maybe.andThen
            (\item ->
                if item.deleted || Domain.pendingCompletion item.fields.content == Nothing then
                    Nothing

                else if Domain.pendingApproval item.fields.content /= Nothing && not (Domain.mayCompleteUnapproved user item.fields.owner) then
                    Nothing

                else
                    Just (Toggle (Domain.ref item))
            )


init : Model
init =
    { ui = Browsing
    , filter = ActiveItems
    , submitting = Idle
    , error = Nothing
    , nextReview = 0
    , rightOwner = Dot
    , selectedOwner = Rolando
    , draggedId = Nothing
    , focusNext = False
    }


reviewDelay : Float
reviewDelay =
    3000


isWaiting : Model -> Bool
isWaiting model =
    case model.ui of
        Reviewing _ ->
            True

        _ ->
            False


isReview : Msg -> Bool
isReview msg =
    case msg of
        ReviewClick _ _ ->
            True

        ReviewElapsed _ ->
            True

        _ ->
            False


primaryButton : Int
primaryButton =
    0


primaryMask : Int
primaryMask =
    1


subscriptions : Model -> Sub Msg
subscriptions model =
    Sub.batch
        [ if model.focusNext then
            Browser.Events.onAnimationFrame (\_ -> FocusNextFrame)

          else
            dragSubscriptions model
        , case model.ui of
            Editing draft ->
                Sub.map RelationSelectMsg (RelationSelect.subscriptions draft.relationSelect)

            EditingWork draft ->
                Sub.map WorkRelationSelectMsg (RelationSelect.subscriptions draft.relationSelect)

            _ ->
                Sub.none
        ]


dragSubscriptions : Model -> Sub Msg
dragSubscriptions model =
    case model.ui of
        Dragging _ ->
            Sub.batch
                [ Browser.Events.onMouseUp (mouseButton ReleaseDrag)
                , Browser.Events.onMouseMove lostButton
                , Browser.Events.onKeyDown escapeKey
                , Browser.Events.onVisibilityChange (\_ -> CancelDrag)
                ]

        _ ->
            Sub.none


isLocal : Msg -> Bool
isLocal msg =
    case msg of
        HoverRow _ _ ->
            True

        LeaveRow _ _ ->
            True

        LeaveGroup _ ->
            True

        CancelDrag ->
            True

        FocusNextFrame ->
            True

        FocusedInput ->
            True

        RelationSelectMsg _ ->
            True

        WorkRelationSelectMsg _ ->
            True

        DragNoop ->
            True

        _ ->
            False


update : User -> Domain.ActivityFilter -> Msg -> Board -> Model -> ( Model, Cmd Msg, Maybe Change )
update user selected msg board model =
    case ( msg, model.ui ) of
        ( AddTask, Browsing ) ->
            let
                ( updated, change ) =
                    newDraft (TaskDraft "" Approved) board model
            in
            ( preselect selected { updated | focusNext = True }, Cmd.none, change )

        ( AddWork, Browsing ) ->
            ( { model
                | ui =
                    EditingWork
                        { kind = InlineWork
                        , title = ""
                        , relation = relationFromFilter selected
                        , count = "1"
                        , relationSelect = RelationSelect.init
                        , error = Nothing
                        , parentBefore = Nothing
                        }
                , filter = ActiveItems
                , error = Nothing
                , submitting = Idle
                , focusNext = True
              }
            , Cmd.none
            , Nothing
            )

        ( RelationSelectMsg action, Editing draft ) ->
            if draft.origin == Standalone && not (isReadOnly draft) && contentKind draft.content == "task" then
                let
                    ( picker, cmd, value ) =
                        RelationSelect.update (pendingRelationSpecials ++ relationOptions board draft.relation) action draft.relationSelect
                in
                ( { model
                    | ui =
                        Editing
                            { draft
                                | relationSelect = picker
                                , relation = Maybe.map (selectRelation user) value |> Maybe.withDefault draft.relation
                            }
                  }
                , Cmd.map RelationSelectMsg cmd
                , Nothing
                )

            else
                ( model, Cmd.none, Nothing )

        ( WorkRelationSelectMsg action, EditingWork draft ) ->
            let
                ( picker, cmd, value ) =
                    RelationSelect.update (workRelationSpecials draft.kind ++ relationOptions board draft.relation) action draft.relationSelect
            in
            ( { model
                | ui =
                    EditingWork
                        { draft
                            | relationSelect = picker
                            , relation = Maybe.map (selectRelation user) value |> Maybe.withDefault draft.relation
                            , error =
                                if value == Nothing then
                                    draft.error

                                else
                                    Nothing
                        }
              }
            , Cmd.map WorkRelationSelectMsg cmd
            , Nothing
            )

        ( FocusNextFrame, EditingWork _ ) ->
            ( { model | focusNext = False }, Task.attempt (\_ -> FocusedInput) (Browser.Dom.focus "pending-work-title"), Nothing )

        ( FocusNextFrame, Editing _ ) ->
            ( { model | focusNext = False }, Task.attempt (\_ -> FocusedInput) (Browser.Dom.focus "pending-content"), Nothing )

        ( FocusNextFrame, _ ) ->
            ( { model | focusNext = False }, Cmd.none, Nothing )

        ( ReviewClick reference clickedAt, Browsing ) ->
            if canReview user reference board then
                let
                    waiting =
                        { ref = reference, token = model.nextReview, deadline = clickedAt + reviewDelay }
                in
                ( { model
                    | ui = Reviewing waiting
                    , nextReview = model.nextReview + 1
                    , error = Nothing
                  }
                , Process.sleep reviewDelay |> Task.perform (\_ -> ReviewElapsed waiting)
                , Nothing
                )

            else
                ( model, Cmd.none, Nothing )

        ( ReviewClick reference clickedAt, Reviewing waiting ) ->
            if reference == waiting.ref then
                finishReview user
                    board
                    waiting
                    (if clickedAt < waiting.deadline then
                        RejectPendingCompletion reference

                     else
                        TogglePending reference
                    )
                    model

            else
                ( model, Cmd.none, Nothing )

        ( ReviewElapsed elapsed, Reviewing waiting ) ->
            -- Include the click deadline so stale timers cannot survive a new login.
            if elapsed == waiting then
                finishReview user board waiting (TogglePending waiting.ref) model

            else
                ( model, Cmd.none, Nothing )

        ( DragNoop, _ ) ->
            ( model, Cmd.none, Nothing )

        _ ->
            let
                ( updated, change ) =
                    if selected /= Domain.AllActivities && isOrderDrag msg then
                        ( { model | ui = Browsing }, Nothing )

                    else
                        updateReady user msg board (withoutShift selected model)
            in
            ( updated, Cmd.none, change )


isOrderDrag : Msg -> Bool
isOrderDrag msg =
    case msg of
        BeginDrag _ ->
            True

        ReleaseDrag ->
            True

        _ ->
            False


preselect : Domain.ActivityFilter -> Model -> Model
preselect selected model =
    case model.ui of
        Editing draft ->
            { model | ui = Editing { draft | relation = relationFromFilter selected } }

        _ ->
            model


relationFromFilter : Domain.ActivityFilter -> Relation
relationFromFilter selected =
    case selected of
        Domain.OpportunityFilter id ->
            ExistingRelation (WorkPlan.OpportunityLink id)

        Domain.ProcessFilter id ->
            ExistingRelation (WorkPlan.ProcessLink id)

        _ ->
            NoRelation


withoutShift : Domain.ActivityFilter -> Model -> Model
withoutShift selected model =
    case model.ui of
        Editing draft ->
            if selected /= Domain.AllActivities then
                { model | ui = Editing { draft | shift = "0" } }

            else
                model

        _ ->
            model


canReview : User -> Ref -> Board -> Bool
canReview user reference board =
    Dict.get reference.id (Domain.pendings board)
        |> Maybe.map
            (\item ->
                Domain.ref item
                    == reference
                    && not item.deleted
                    && Domain.pendingReview item.fields.content
                    == NeedsReview user
            )
        |> Maybe.withDefault False


finishReview : User -> Board -> ReviewWait -> Change -> Model -> ( Model, Cmd Msg, Maybe Change )
finishReview user board waiting change model =
    if canReview user waiting.ref board then
        ( { model | ui = Browsing, error = Nothing }, Cmd.none, Just change )

    else
        ( { model | ui = Browsing, error = Just "El pendiente cambió durante la espera. Revisa su estado actual." }, Cmd.none, Nothing )


updateReady : User -> Msg -> Board -> Model -> ( Model, Maybe Change )
updateReady user msg board model =
    case ( msg, model.ui ) of
        ( RightOwner owner, Browsing ) ->
            ( { model | rightOwner = owner }, Nothing )

        ( SelectOwner owner, Browsing ) ->
            ( { model | selectedOwner = owner, error = Nothing }, Nothing )

        ( DropOnRow destId, Browsing ) ->
            dropOnRow destId board model

        ( RestoreRow reference, Browsing ) ->
            ( model, Just (RestorePending reference) )

        ( PurgeRow reference, Browsing ) ->
            ( model, Just (PurgePending reference) )

        ( AddSeparator, Browsing ) ->
            newDraft (SeparatorDraft "") board model

        ( Edit itemId, Browsing ) ->
            case Dict.get itemId (Domain.pendings board) of
                Just item ->
                    ( { model
                        | ui = Editing (draftFrom board item)
                        , error = Nothing
                        , submitting = Idle
                      }
                    , Nothing
                    )

                Nothing ->
                    failure "Este pendiente ya no está disponible." model

        ( ContentChanged content, Editing draft ) ->
            editDraft { draft | content = changeContent content draft.content } model

        ( KindChanged kind, Editing draft ) ->
            if draft.origin == Standalone then
                editDraft { draft | content = changeKind kind draft.content, completion = KeepCompletion } model

            else
                failure "Un pendiente vinculado a un proceso no puede convertirse en separador." model

        ( OwnerChanged owner, Editing draft ) ->
            editDraft { draft | owner = owner } model

        ( ShiftChanged shift, Editing draft ) ->
            editDraft { draft | shift = shift } model

        ( RelatedTitle title, Editing draft ) ->
            relatedEdit (\fields -> { fields | title = title }) draft model

        ( RelatedCategory category, Editing draft ) ->
            relatedEdit (\fields -> { fields | category = category }) draft model

        ( RelatedRating axis rating, Editing draft ) ->
            relatedEdit (setRelatedRating axis rating) draft model

        ( RelatedProposed proposed, Editing draft ) ->
            relatedEdit (setRelatedProposed user proposed) draft model

        ( RelatedNotes notes, Editing draft ) ->
            relatedEdit (\fields -> { fields | notes = notes }) draft model

        ( RelatedTitle title, EditingWork draft ) ->
            editWorkParent (\fields -> { fields | title = title }) draft model

        ( RelatedCategory category, EditingWork draft ) ->
            editWorkParent (\fields -> { fields | category = category }) draft model

        ( RelatedKind kind, EditingWork draft ) ->
            editWorkParent (\fields -> { fields | kind = kind }) draft model

        ( RelatedRating axis rating, EditingWork draft ) ->
            editWorkParent (setRelatedRating axis rating) draft model

        ( RelatedProposed proposed, EditingWork draft ) ->
            editWorkParent (setRelatedProposed user proposed) draft model

        ( RelatedNotes notes, EditingWork draft ) ->
            editWorkParent (\fields -> { fields | notes = notes }) draft model

        ( WorkKindChanged value, EditingWork draft ) ->
            editWork { draft | kind = workKind value, relationSelect = RelationSelect.close draft.relationSelect } model

        ( WorkTitleChanged title, EditingWork draft ) ->
            editWork { draft | title = title } model

        ( WorkCountChanged count, EditingWork draft ) ->
            editWork { draft | count = count } model

        ( SaveWork, EditingWork draft ) ->
            saveWork draft model

        ( CreateWorkParent, EditingWork draft ) ->
            case draft.relation of
                NewRelation fields ->
                    let
                        title =
                            String.trim fields.title
                    in
                    if String.isEmpty title then
                        workError "Escribe el título de la relación nueva." draft model

                    else
                        ( { model
                            | ui = EditingWork { draft | parentBefore = Just (Dict.keys board.opportunities), error = Nothing }
                            , submitting = ParentChange
                          }
                        , Just (SaveOpportunity New { fields | title = title })
                        )

                _ ->
                    ( model, Nothing )

        ( Cancel, EditingWork _ ) ->
            ( { model | ui = Browsing, submitting = Idle }, Nothing )

        ( CompletionChanged value, Editing draft ) ->
            editDraft { draft | completion = selectedCompletion value draft, shift = "0" } model

        ( Save, Editing draft ) ->
            saveDraft draft model

        ( Retry, Editing draft ) ->
            retryDraft board draft model

        ( Refresh, Editing draft ) ->
            case refreshDraft board draft of
                Ok refreshed ->
                    ( { model | ui = Editing refreshed, error = Nothing }, Nothing )

                Err error ->
                    failure error model

        ( Cancel, Editing _ ) ->
            ( { model | ui = Browsing, error = Nothing, submitting = Idle }, Nothing )

        ( DiscardEdit, Editing draft ) ->
            editorAction Active RemovePending draft model

        ( RestoreEdit, Editing draft ) ->
            editorAction Discarded RestorePending draft model

        ( PurgeEdit, Editing draft ) ->
            editorAction Discarded PurgePending draft model

        ( BoxAction action, Browsing ) ->
            ( model, Box.change action )

        ( SendBox reference, Browsing ) ->
            ( model, Just (BoxPending reference) )

        ( Toggle reference, Browsing ) ->
            ( model, Just (TogglePending reference) )

        ( Confirm reference, Browsing ) ->
            ( model, Just (ConfirmPending reference) )

        ( Confirm reference, Editing draft ) ->
            case draft.target of
                Saved existing Active ->
                    if existing == reference then
                        ( { model | submitting = StatusChange }, Just (ConfirmPending reference) )

                    else
                        ( model, Nothing )

                _ ->
                    ( model, Nothing )

        ( DiscardRow reference, Browsing ) ->
            ( model, Just (RemovePending reference) )

        ( PurgeOne owner reference, Browsing ) ->
            ( model, Just (PurgeCompleted owner reference) )

        ( AskPurgeAll owner references, Browsing ) ->
            ( { model | ui = ConfirmingPurgeAll owner references }, Nothing )

        ( ConfirmPurgeAll, ConfirmingPurgeAll owner references ) ->
            ( { model | ui = Browsing }, Just (PurgeAllCompleted owner references) )

        ( CancelPurgeAll, ConfirmingPurgeAll _ _ ) ->
            ( { model | ui = Browsing }, Nothing )

        ( AskPurgeOldCompleted owner, Browsing ) ->
            ( { model | ui = ConfirmingPurgeOld owner }, Nothing )

        ( ConfirmPurgeOldCompleted, ConfirmingPurgeOld owner ) ->
            ( { model | ui = Browsing }, Just (PurgeOldCompleted owner) )

        ( CancelPurgeOldCompleted, ConfirmingPurgeOld _ ) ->
            ( { model | ui = Browsing }, Nothing )

        ( DeleteSeparator reference, Browsing ) ->
            ( model, Just (PurgeSeparator reference) )

        ( Filter itemFilter, Browsing ) ->
            ( { model | filter = itemFilter, error = Nothing }, Nothing )

        ( BeginDrag drag, Browsing ) ->
            if model.filter == ActiveItems then
                ( { model | ui = Dragging drag, error = Nothing }, Nothing )

            else
                ( model, Nothing )

        ( HoverRow owner itemId, Dragging drag ) ->
            ( { model
                | ui =
                    Dragging
                        { drag
                            | destination =
                                if owner == drag.owner && List.member itemId drag.ids then
                                    Just itemId

                                else
                                    Nothing
                        }
              }
            , Nothing
            )

        ( LeaveGroup owner, Dragging drag ) ->
            if owner == drag.owner then
                ( { model | ui = Dragging { drag | destination = Nothing } }, Nothing )

            else
                ( model, Nothing )

        ( LeaveRow owner itemId, Dragging drag ) ->
            if owner == drag.owner && drag.destination == Just itemId then
                ( { model | ui = Dragging { drag | destination = Nothing } }, Nothing )

            else
                ( model, Nothing )

        ( ReleaseDrag, Dragging drag ) ->
            releaseDrag board drag model

        ( CancelDrag, Dragging _ ) ->
            ( { model | ui = Browsing }, Nothing )

        _ ->
            ( model, Nothing )


newDraft : DraftContent -> Board -> Model -> ( Model, Maybe Change )
newDraft content board model =
    ( { model
        | ui = Editing { target = Adding, content = content, owner = model.selectedOwner, shift = "0", orderRevision = board.pendingOrderRevision, completion = KeepCompletion, origin = Standalone, relation = NoRelation, relationSelect = RelationSelect.init }
        , filter = ActiveItems
        , error = Nothing
        , submitting = Idle
      }
    , Nothing
    )


draftFrom : Board -> Domain.Pending -> Draft
draftFrom board item =
    { target =
        Saved (Domain.ref item) (recordState item)
    , content =
        case item.fields.content of
            PendingTask title status ->
                TaskDraft title status

            Separator "" ->
                BlankDraft

            Separator content ->
                SeparatorDraft content
    , owner = item.fields.owner
    , shift = "0"
    , orderRevision = board.pendingOrderRevision
    , completion = KeepCompletion
    , origin = item.origin
    , relation = Domain.pendingLink board item |> Maybe.map ExistingRelation |> Maybe.withDefault NoRelation
    , relationSelect = RelationSelect.init
    }


editDraft : Draft -> Model -> ( Model, Maybe Change )
editDraft draft model =
    if isReadOnly draft then
        ( model, Nothing )

    else
        ( { model | ui = Editing draft }, Nothing )


workKind : String -> WorkKind
workKind value =
    if value == "appointment" then
        InlineAppointment

    else
        InlineWork


editWork : WorkDraft -> Model -> ( Model, Maybe Change )
editWork draft model =
    ( { model | ui = EditingWork { draft | error = Nothing } }, Nothing )


editWorkParent : (Domain.OpportunityFields -> Domain.OpportunityFields) -> WorkDraft -> Model -> ( Model, Maybe Change )
editWorkParent transform draft model =
    case draft.relation of
        NewRelation fields ->
            editWork { draft | relation = NewRelation (transform fields) } model

        _ ->
            ( model, Nothing )


workError : String -> WorkDraft -> Model -> ( Model, Maybe Change )
workError error draft model =
    ( { model | ui = EditingWork { draft | error = Just error } }, Nothing )


saveWork : WorkDraft -> Model -> ( Model, Maybe Change )
saveWork draft model =
    let
        cleanTitle =
            String.trim draft.title

        send command =
            ( { model
                | ui = EditingWork { draft | relationSelect = RelationSelect.close draft.relationSelect, error = Nothing }
                , submitting = SaveChange
              }
            , Just (WorkChange command)
            )
    in
    if String.isEmpty cleanTitle || String.length cleanTitle > WorkPlan.maxTitleLength then
        workError ("Escribe un título de hasta " ++ String.fromInt WorkPlan.maxTitleLength ++ " caracteres.") draft model

    else
        case
            String.toInt draft.count
                |> Maybe.andThen
                    (\count ->
                        if count >= 1 && count <= 1000 then
                            Just count

                        else
                            Nothing
                    )
        of
            Nothing ->
                workError "Indica entre 1 y 1000 bloques previstos." draft model

            Just count ->
                case ( draft.kind, draft.relation ) of
                    ( _, NewRelation _ ) ->
                        workError "Crea y selecciona la relación antes de guardar." draft model

                    ( InlineWork, NoRelation ) ->
                        workError "Selecciona una relación para el trabajo." draft model

                    ( InlineWork, ExistingRelation link ) ->
                        send (WorkPlan.Apply (WorkPlan.Create { title = cleanTitle, link = link, count = count }))

                    ( InlineAppointment, NoRelation ) ->
                        send (WorkPlan.CreateAppointment { title = cleanTitle, link = Nothing, count = count } Nothing)

                    ( InlineAppointment, ExistingRelation link ) ->
                        send (WorkPlan.CreateAppointment { title = cleanTitle, link = Just link, count = count } Nothing)


changeContent : String -> DraftContent -> DraftContent
changeContent content current =
    case current of
        TaskDraft _ status ->
            TaskDraft content status

        BlankDraft ->
            BlankDraft

        SeparatorDraft _ ->
            SeparatorDraft content


changeKind : String -> DraftContent -> DraftContent
changeKind kind current =
    if kind == contentKind current then
        current

    else
        case kind of
            "blank" ->
                BlankDraft

            "separator" ->
                SeparatorDraft "- - -"

            _ ->
                TaskDraft "" Approved


contentKind : DraftContent -> String
contentKind content =
    case content of
        TaskDraft _ _ ->
            "task"

        BlankDraft ->
            "blank"

        SeparatorDraft _ ->
            "separator"


saveDraft : Draft -> Model -> ( Model, Maybe Change )
saveDraft draft model =
    if isReadOnly draft then
        failure "Restaura este pendiente antes de modificarlo." model

    else
        case String.toInt (String.trim draft.shift) of
            Nothing ->
                failure "El movimiento debe ser un número entero: positivo sube y negativo baja." model

            Just steps ->
                let
                    fields =
                        draftFields draft

                    move =
                        if steps == 0 then
                            KeepPosition

                        else
                            ShiftPosition { revision = draft.orderRevision, steps = steps }
                in
                if Domain.pendingCompletion fields.content /= Nothing && String.isEmpty (String.trim (Domain.pendingTitle fields.content)) then
                    failure "Escribe el texto del pendiente." model

                else
                    ( { model | ui = Editing draft, submitting = SaveChange }
                    , Just (saveLinked draft fields move)
                    )


retryDraft : Board -> Draft -> Model -> ( Model, Maybe Change )
retryDraft board draft model =
    case refreshDraft board draft of
        Err error ->
            failure error model

        Ok refreshed ->
            if refreshed.owner /= draft.owner then
                failure "La tarea se completó en otra sesión. Conservamos tu texto y recuperamos su responsable actual; guarda Pendiente antes de cambiarlo." { model | ui = Editing refreshed }

            else if isReadOnly refreshed then
                failure "El pendiente fue descartado. Restaura antes de modificarlo." { model | ui = Editing refreshed }

            else
                saveDraft refreshed model


refreshDraft : Board -> Draft -> Result String Draft
refreshDraft board draft =
    case draft.target of
        Adding ->
            Ok { draft | orderRevision = board.pendingOrderRevision }

        Saved reference _ ->
            case Dict.get reference.id (Domain.pendings board) of
                Nothing ->
                    Err "El pendiente fue borrado definitivamente. Conservamos tu texto; puedes copiarlo antes de cerrar."

                Just current ->
                    Ok
                        { draft
                            | target =
                                Saved (Domain.ref current) (recordState current)
                            , orderRevision = board.pendingOrderRevision
                            , relation =
                                if current.origin /= Standalone then
                                    Domain.pendingLink board current |> Maybe.map ExistingRelation |> Maybe.withDefault NoRelation

                                else
                                    draft.relation
                            , origin = current.origin
                            , owner =
                                if Domain.pendingCompletion current.fields.content == Just Done then
                                    current.fields.owner

                                else
                                    draft.owner
                            , content =
                                case ( draft.content, current.fields.content ) of
                                    ( TaskDraft title _, PendingTask _ status ) ->
                                        TaskDraft title status

                                    _ ->
                                        draft.content
                        }


editorAction : RecordState -> (Ref -> Change) -> Draft -> Model -> ( Model, Maybe Change )
editorAction expected action draft model =
    case draft.target of
        Saved reference state ->
            if state == expected then
                ( { model | submitting = StatusChange }, Just (action reference) )

            else
                ( model, Nothing )

        Adding ->
            ( model, Nothing )


domainTarget : DraftTarget -> Target
domainTarget target =
    case target of
        Adding ->
            New

        Saved reference _ ->
            Existing reference


draftFields : Draft -> PendingFields
draftFields draft =
    { content =
        case draft.content of
            TaskDraft title status ->
                PendingTask title status

            BlankDraft ->
                Separator ""

            SeparatorDraft content ->
                Separator content
    , owner = draft.owner
    }


draftCompletion : Draft -> Completion
draftCompletion draft =
    case draft.completion of
        KeepCompletion ->
            Domain.pendingCompletion (draftFields draft).content |> Maybe.withDefault Todo

        ChangeCompletion completion ->
            completion


selectedCompletion : String -> Draft -> CompletionEdit
selectedCompletion value draft =
    let
        selection =
            case value of
                "pending" ->
                    Just Todo

                "completed" ->
                    Just Done

                _ ->
                    Nothing
    in
    case selection of
        Just completion ->
            if Domain.pendingCompletion (draftFields draft).content == Just completion then
                KeepCompletion

            else
                ChangeCompletion completion

        Nothing ->
            draft.completion


isReadOnly : Draft -> Bool
isReadOnly draft =
    case draft.target of
        Saved _ Discarded ->
            True

        _ ->
            False


recordState : Domain.Pending -> RecordState
recordState item =
    if item.deleted then
        Discarded

    else if Domain.pendingIsComplete item.fields.content then
        Finished

    else
        Active



-- Convert DOM text at the boundary; an unknown value must not assign Rolo.


ownerInput : Decode.Decoder Msg
ownerInput =
    E.targetValue
        |> Decode.andThen
            (\value ->
                case List.filter (\owner -> Domain.ownerLabel owner == value) [ Rolando, Dot, Others ] |> List.head of
                    Just owner ->
                        Decode.succeed (OwnerChanged owner)

                    Nothing ->
                        Decode.fail "Responsable no reconocido."
            )


failure : String -> Model -> ( Model, Maybe Change )
failure error model =
    ( { model | error = Just error, submitting = Idle }, Nothing )


settle : Result String () -> Model -> Model
settle result model =
    case ( result, model.ui ) of
        ( Ok _, EditingWork _ ) ->
            { model
                | ui =
                    if model.submitting == SaveChange then
                        Browsing

                    else
                        model.ui
                , submitting = Idle
                , error = Nothing
            }

        ( Err error, EditingWork draft ) ->
            { model
                | ui = EditingWork { draft | error = Just error, parentBefore = Nothing }
                , submitting = Idle
            }

        ( Ok _, _ ) ->
            { model
                | ui =
                    if model.submitting /= Idle then
                        Browsing

                    else
                        model.ui
                , submitting = Idle
                , error = Nothing
            }

        ( Err error, _ ) ->
            -- Retain which editor action failed; restoring must never retry as a save.
            { model | error = Just error }


reconcile : Board -> Model -> Model
reconcile board model =
    case ( model.ui, model.submitting ) of
        ( EditingWork draft, Idle ) ->
            case ( draft.relation, draft.parentBefore ) of
                ( NewRelation fields, Just before ) ->
                    let
                        created =
                            Dict.values board.opportunities
                                |> List.filter
                                    (\item ->
                                        not (List.member item.id before)
                                            && item.fields.title
                                            == String.trim fields.title
                                            && item.fields.category
                                            == fields.category
                                            && item.fields.kind
                                            == fields.kind
                                    )
                                |> List.head
                    in
                    case created of
                        Just item ->
                            { model | ui = EditingWork { draft | relation = ExistingRelation (WorkPlan.OpportunityLink item.id), parentBefore = Nothing } }

                        Nothing ->
                            { model | ui = EditingWork { draft | parentBefore = Nothing, error = Just "La relación creada ya no está disponible." } }

                _ ->
                    model

        _ ->
            model


releaseDrag : Board -> Drag -> Model -> ( Model, Maybe Change )
releaseDrag board drag model =
    let
        boardIds =
            Domain.visiblePending drag.owner board |> List.map .id

        steps =
            Maybe.map2 (-) (indexOf drag.source.id boardIds) (drag.destination |> Maybe.andThen (\itemId -> indexOf itemId boardIds))
    in
    ( { model | ui = Browsing }
    , steps
        |> Maybe.andThen
            (\amount ->
                if amount == 0 then
                    Nothing

                else
                    Just (MovePending drag.source { revision = drag.revision, steps = amount })
            )
    )


indexOf : String -> List String -> Maybe Int
indexOf itemId ids =
    ids |> List.indexedMap Tuple.pair |> List.filter (\( _, current ) -> current == itemId) |> List.head |> Maybe.map Tuple.first


mouseButton : Msg -> Decode.Decoder Msg
mouseButton msg =
    Decode.field "button" Decode.int
        |> Decode.andThen
            (\buttonCode ->
                if buttonCode == primaryButton then
                    Decode.succeed msg

                else
                    Decode.fail "Only the primary mouse button starts or ends this drag."
            )


lostButton : Decode.Decoder Msg
lostButton =
    Decode.field "buttons" Decode.int
        |> Decode.andThen
            (\buttons ->
                if Bitwise.and buttons primaryMask == 0 then
                    Decode.succeed CancelDrag

                else
                    Decode.fail "The primary mouse button is still pressed."
            )


escapeKey : Decode.Decoder Msg
escapeKey =
    Decode.field "key" Decode.string
        |> Decode.andThen
            (\key ->
                if key == "Escape" then
                    Decode.succeed CancelDrag

                else
                    Decode.fail "Other key"
            )


view : SaveState -> User -> Board -> Domain.ActivityFilter -> Maybe Owner -> Maybe String -> Model -> Html msg -> (Msg -> msg) -> Html msg
view state user board selected focusedOwner focusedItem model central toMsg =
    let
        locked =
            if model.ui == Browsing then
                state

            else
                Saving

        column owner =
            let
                content =
                    case model.filter of
                        ActiveItems ->
                            groupViewWith (legacyRowConfig toMsg board) state user board selected focusedItem model owner

                        BoxItems ->
                            groupViewWith (legacyRowConfig toMsg board) state user board selected focusedItem model owner

                        CompletedItems ->
                            Html.map toMsg (completedGroup locked user board selected focusedItem owner)

                        DiscardedItems ->
                            Html.map toMsg (discardedListView locked board selected owner)
            in
            Html.div
                [ A.classList [ ( "activity-column", True ), ( "kbd-col-focused", focusedOwner == Just owner ) ]
                , E.onMouseLeave (toMsg (LeaveGroup owner))
                ]
                [ Html.map toMsg
                    (Html.div [ A.class "activity-column-header" ]
                        [ if owner == Rolando then
                            Html.h3 [] [ Html.text "Rolo" ]

                          else
                            rightOwnerSelect locked model.rightOwner
                        , if model.filter == CompletedItems then
                            purgeAllButton locked board selected owner

                          else
                            Html.text ""
                        ]
                    )
                , content
                ]
    in
    Html.section [ A.id "pendientes", A.class "section-pending rounded-sm border border-slate-200 bg-white p-2 sm:p-3" ]
        (Html.div [ A.class "activity-toolbar" ]
            [ Html.map toMsg (filterView locked model.filter)
            , Html.div [ A.class "activity-tools" ]
                [ Html.map toMsg (button locked AddWork "Nuevo trabajo")
                , Html.map toMsg (button locked AddTask "Añadir pendiente")
                , Html.map toMsg (button locked AddSeparator "Añadir separador")
                ]
            ]
            :: List.map (Html.map toMsg)
                ((if model.filter == BoxItems && selected == Domain.AllActivities && List.any (\item -> item.location == Domain.InBox) (Dict.values (Domain.pendings board)) then
                    Html.div [ A.class "mb-2" ] [ button locked (BoxAction (Box.All Box.PendingBox board.revision)) "Reactivar todos" ]

                  else
                    Html.text ""
                 )
                    :: uiBannerView state user board selected model
                )
            ++ [ Html.div [ A.class "activity-columns" ]
                    [ column Rolando
                    , central
                    , column model.rightOwner
                    ]
               ]
        )


sidebarView : SidebarHooks msg -> SaveState -> User -> Domain.ActivityFilter -> Maybe String -> Board -> Model -> Html msg
sidebarView hooks state user selected focusedItem board model =
    let
        locked =
            if model.ui == Browsing then
                state

            else
                Saving

        dropAttrs =
            if hooks.hasDraggedWork then
                [ E.custom "dragover" (Decode.succeed { message = hooks.toMsg DragNoop, stopPropagation = False, preventDefault = True })
                , E.custom "drop" (Decode.succeed { message = hooks.onDropWorkToPending, stopPropagation = True, preventDefault = True })
                ]

            else
                []
    in
    Html.aside
        ([ A.id "pendientes"
         , A.classList
            [ ( "pending-sidebar section-pending space-y-2 rounded-sm border border-slate-200 bg-white p-2", True )
            , ( "pending-drop-target", hooks.hasDraggedWork )
            ]
         , E.onMouseLeave (hooks.toMsg (LeaveGroup model.selectedOwner))
         ]
            ++ dropAttrs
        )
        (Html.map hooks.toMsg
            (Html.div [ A.class "space-y-1.5 border-b border-slate-200 pb-2" ]
                [ ownerTabsView locked board selected hooks.today model.selectedOwner
                , filterView locked model.filter
                , Html.div [ A.class "activity-tools" ]
                    [ button locked AddTask "+ Pendiente"
                    , button locked AddSeparator "+ Separador"
                    ]
                ]
            )
            :: List.map (Html.map hooks.toMsg) (uiBannerView state user board selected model)
            ++ [ sidebarContent hooks locked state user board selected focusedItem model ]
        )


uiBannerView : SaveState -> User -> Board -> Domain.ActivityFilter -> Model -> List (Html Msg)
uiBannerView state user board selected model =
    [ case model.error of
        Just error ->
            Html.p [ A.class "mb-2 rounded-sm border border-red-200 bg-red-50 p-2 text-sm text-red-800", A.attribute "role" "alert" ] [ Html.text error ]

        Nothing ->
            Html.text ""
    , case model.ui of
        Editing draft ->
            editorView state user board selected model.error model.submitting draft

        EditingWork draft ->
            workEditorView state user board draft

        ConfirmingPurgeAll owner references ->
            Html.div [ A.class "mb-3 space-y-2 rounded-sm border border-red-200 bg-red-50 p-2.5 text-sm text-red-800" ]
                [ Html.p [ A.attribute "role" "alert" ]
                    [ Html.text
                        ("¿Borrar definitivamente los "
                            ++ String.fromInt (List.length references)
                            ++ " completados de "
                            ++ Domain.ownerLabel owner
                            ++ "? Esta acción no se puede deshacer."
                        )
                    ]
                , Html.div [ A.class "flex gap-2" ]
                    [ button state ConfirmPurgeAll "Confirmar"
                    , button state CancelPurgeAll "Cancelar"
                    ]
                ]

        ConfirmingPurgeOld owner ->
            Html.div [ A.class "mb-3 space-y-2 rounded-sm border border-red-200 bg-red-50 p-2.5 text-sm text-red-800" ]
                [ Html.p [ A.attribute "role" "alert" ]
                    [ Html.text
                        ("¿Borrar definitivamente los completados de más de 1 mes de "
                            ++ Domain.ownerLabel owner
                            ++ "? Esta acción no se puede deshacer."
                        )
                    ]
                , Html.div [ A.class "flex gap-2" ]
                    [ button state ConfirmPurgeOldCompleted "Confirmar"
                    , button state CancelPurgeOldCompleted "Cancelar"
                    ]
                ]

        Dragging _ ->
            Html.div [ A.class "mb-2 flex flex-wrap items-center gap-2 text-xs", A.attribute "role" "status" ]
                [ Html.text "Suelta sobre otro elemento del mismo responsable. Fuera del grupo o Escape cancela."
                , button Ready CancelDrag "Cancelar arrastre"
                ]

        Reviewing _ ->
            Html.span [ A.class "sr-only", A.attribute "role" "status" ]
                [ Html.text "Esperando tres segundos. Otro clic deja la tarea pendiente; sin otro clic confirma el cumplimiento." ]

        Browsing ->
            Html.text ""
    ]


sidebarContent : SidebarHooks msg -> SaveState -> SaveState -> User -> Board -> Domain.ActivityFilter -> Maybe String -> Model -> Html msg
sidebarContent hooks locked state user board selected focusedItem model =
    case model.filter of
        ActiveItems ->
            groupViewWith (sidebarRowConfig hooks board selected model) state user board selected focusedItem model model.selectedOwner

        BoxItems ->
            sidebarBoxView hooks locked state user board selected focusedItem model

        CompletedItems ->
            let
                completedItems =
                    visibleCompleted board selected model.selectedOwner

                hasAnyCompleted =
                    not (List.isEmpty (Domain.completedPending model.selectedOwner board))
            in
            Html.map hooks.toMsg
                (Html.div [ A.class "space-y-1.5" ]
                    [ if not (List.isEmpty completedItems) || hasAnyCompleted then
                        Html.div [ A.class "flex flex-wrap items-center gap-1.5" ]
                            [ if List.isEmpty completedItems then
                                Html.text ""

                              else
                                button locked (AskPurgeAll model.selectedOwner (List.map Domain.ref completedItems)) "Borrar todos los completados"
                            , if hasAnyCompleted then
                                button locked (AskPurgeOldCompleted model.selectedOwner) "Borrar > 1 mes"

                              else
                                Html.text ""
                            ]

                      else
                        Html.text ""
                    , completedGroup locked user board selected focusedItem model.selectedOwner
                    ]
                )

        DiscardedItems ->
            Html.map hooks.toMsg (discardedListView locked board selected model.selectedOwner)


sidebarBoxView : SidebarHooks msg -> SaveState -> SaveState -> User -> Board -> Domain.ActivityFilter -> Maybe String -> Model -> Html msg
sidebarBoxView hooks locked state user board selected focusedItem model =
    let
        boxedPendings =
            Dict.values (Domain.pendings board)
                |> List.filter (\item -> item.location == Domain.InBox && item.fields.owner == model.selectedOwner)
                |> List.sortBy (\item -> ( item.position, item.createdAt, item.id ))
                |> List.filter (matchesRelation board selected)

        boxedWorks =
            Domain.boxedWorks board
                |> List.filter (matchesActivityFilter selected)

        reactivateAll =
            if selected == Domain.AllActivities && List.any (\item -> item.location == Domain.InBox) (Dict.values (Domain.pendings board)) then
                Html.div [ A.class "mb-1" ]
                    [ Html.map hooks.toMsg (button locked (BoxAction (Box.All Box.PendingBox board.revision)) "Reactivar todos") ]

            else
                Html.text ""
    in
    Html.div [ A.class "space-y-2" ]
        [ reactivateAll
        , if List.isEmpty boxedPendings && List.isEmpty boxedWorks then
            Html.p [ A.class "text-xs text-slate-500" ] [ Html.text "Sin elementos en Box" ]

          else
            Html.div [ A.class "space-y-2" ]
                [ if List.isEmpty boxedPendings then
                    Html.text ""

                  else
                    Keyed.node "ul"
                        [ A.class "space-y-0.5" ]
                        (List.map
                            (\item ->
                                ( item.id
                                , activeRowWith (sidebarRowConfig hooks board selected model) state user board board.pendingOrderRevision [] model (focusedItem == Just item.id) item
                                )
                            )
                            boxedPendings
                        )
                , if List.isEmpty boxedWorks then
                    Html.text ""

                  else
                    Html.div [ A.class "space-y-1" ]
                        [ Html.p [ A.class "pending-waiting-header" ]
                            [ Html.text ("Trabajos y citas en Box (" ++ String.fromInt (List.length boxedWorks) ++ ")") ]
                        , Keyed.node "ul"
                            [ A.class "space-y-1" ]
                            (List.map (\workItem -> ( workItem.id, boxedWorkRow hooks locked workItem )) boxedWorks)
                        ]
                ]
        ]


boxedWorkRow : SidebarHooks msg -> SaveState -> Domain.Actividad -> Html msg
boxedWorkRow hooks state item =
    let
        badge =
            case item.modalidad of
                Domain.Cita _ _ ->
                    "Cita"

                _ ->
                    "Trabajo"

        realizedCount =
            Domain.asWork item
                |> Maybe.map (WorkPlan.realized >> List.length)
                |> Maybe.withDefault 0

        realizedHint =
            if realizedCount > 0 then
                Html.span [ A.class "shrink-0 text-[0.7rem] text-slate-600" ]
                    [ Html.text
                        (String.fromInt realizedCount
                            ++ (if realizedCount == 1 then
                                    " hecho"

                                else
                                    " hechos"
                               )
                        )
                    ]

            else
                Html.text ""
    in
    Html.li [ A.class "flex items-center justify-between gap-1.5 rounded-sm border border-slate-200 px-1.5 py-1 text-xs" ]
        [ Html.div [ A.class "flex min-w-0 flex-1 items-center gap-1.5" ]
            [ Html.span [ A.class "work-unscheduled-badge shrink-0" ] [ Html.text badge ]
            , Html.span [ A.class "activity-title font-medium" ] [ Html.text item.title ]
            , realizedHint
            ]
        , Html.button
            [ A.type_ "button"
            , E.onClick (hooks.onReactivateWork (Domain.ref item))
            , A.disabled (state == Saving)
            , A.class "shrink-0 rounded-sm border border-slate-300 bg-white px-1.5 py-0.5 text-xs font-medium text-slate-700 hover:bg-slate-50 disabled:opacity-50"
            , A.attribute "aria-label" ("Reactivar " ++ item.title)
            ]
            [ Html.text "Reactivar" ]
        ]


discardedListView : SaveState -> Board -> Domain.ActivityFilter -> Owner -> Html Msg
discardedListView state board selected owner =
    case discardedItems owner board |> List.filter (matchesRelation board selected) of
        [] ->
            Html.p [ A.class "text-xs text-slate-500" ] [ Html.text "Sin descartados" ]

        rows ->
            Keyed.node "ul" [ A.class "space-y-1" ]
                (List.map (\item -> ( item.id, discardedRow state item )) rows)


rightOwnerSelect : SaveState -> Owner -> Html Msg
rightOwnerSelect state owner =
    Html.select
        [ A.class "rounded-sm border border-slate-300 bg-white px-1.5 py-0.5 text-xs"
        , A.attribute "aria-label" "Responsable de la tercera columna"
        , A.disabled (state == Saving)
        , E.onInput (\value -> RightOwner (if value == "dot" then Dot else Others))
        ]
        [ Html.option [ A.value "dot", A.selected (owner == Dot) ] [ Html.text "Dot" ]
        , Html.option [ A.value "others", A.selected (owner == Others) ] [ Html.text "Otros" ]
        ]


matchesLink : Domain.ActivityFilter -> Maybe WorkPlan.Link -> Bool
matchesLink selected link =
    case selected of
        Domain.AllActivities ->
            True

        Domain.OpportunityFilter id ->
            link == Just (WorkPlan.OpportunityLink id)

        Domain.ProcessFilter id ->
            link == Just (WorkPlan.ProcessLink id)

        Domain.UnlinkedPending ->
            link == Nothing


matchesRelation : Board -> Domain.ActivityFilter -> Domain.Pending -> Bool
matchesRelation board selected item =
    matchesLink selected (Domain.pendingLink board item)


matchesActivityFilter : Domain.ActivityFilter -> Domain.Actividad -> Bool
matchesActivityFilter selected item =
    matchesLink selected (Domain.activityLink item)


discardedItems : Owner -> Board -> List Domain.Pending
discardedItems owner board =
    Dict.values (Domain.pendings board)
        |> List.filter (\item -> item.deleted && item.location == Domain.OnBoard && item.fields.owner == owner)
        |> List.sortBy (\item -> ( item.updatedAt, item.id ))
        |> List.reverse


placedToday : WorkDate.Day -> Board -> Domain.Pending -> Bool
placedToday today board item =
    case Dict.get item.id board.activity.dailySlots of
        Just slot ->
            slot.day == today

        Nothing ->
            False


ownerTabsView : SaveState -> Board -> Domain.ActivityFilter -> WorkDate.Day -> Owner -> Html Msg
ownerTabsView state board selected today current =
    let
        countFor owner =
            Domain.visiblePending owner board
                |> List.filter (matchesRelation board selected)
                |> List.filter (not << placedToday today board)
                |> List.filter (\item -> Domain.pendingCompletion item.fields.content /= Nothing)
                |> List.length
    in
    Html.div [ A.class "activity-status-filter flex flex-wrap gap-1", A.attribute "role" "group", A.attribute "aria-label" "Responsable" ]
        (List.map
            (\owner ->
                segmentedButton state (SelectOwner owner) (current == owner) (Domain.ownerLabel owner ++ " (" ++ String.fromInt (countFor owner) ++ ")")
            )
            [ Rolando, Dot, Others ]
        )


filterView : SaveState -> ItemFilter -> Html Msg
filterView state current =
    Html.div [ A.class "activity-status-filter", A.attribute "role" "group", A.attribute "aria-label" "Estado de actividades" ]
        (List.map
            (\( filter, title ) -> segmentedButton state (Filter filter) (current == filter) title)
            [ ( ActiveItems, "Activos" ), ( BoxItems, "Box" ), ( CompletedItems, "Completados" ), ( DiscardedItems, "Descartados" ) ]
        )


segmentedButton : SaveState -> Msg -> Bool -> String -> Html Msg
segmentedButton state msg isActive title =
    Html.button
        [ A.type_ "button"
        , E.onClick msg
        , A.disabled (state == Saving)
        , A.attribute "aria-pressed"
            (if isActive then
                "true"

             else
                "false"
            )
        , A.class
            (if isActive then
                "rounded-sm border px-2 py-0.5 text-xs font-semibold"

             else
                "rounded-sm border border-slate-300 px-2 py-0.5 text-xs text-slate-700 hover:bg-slate-50"
            )
        ]
        [ Html.text title ]


type alias RowDragConfig msg =
    { toMsg : Msg -> msg
    , onDragStart : Domain.Pending -> msg
    , onDragEnd : msg
    , hasDraggedWork : Bool
    , onDropRow : String -> msg
    , hidePlacedToday : Maybe WorkDate.Day
    }


legacyRowConfig : (Msg -> msg) -> Board -> RowDragConfig msg
legacyRowConfig toMsg _ =
    { toMsg = toMsg
    , onDragStart = \item -> toMsg (ActivityAction (ActivityUi.BeginDrag (Domain.ActivityRef item.id)))
    , onDragEnd = toMsg (ActivityAction ActivityUi.EndDrag)
    , hasDraggedWork = False
    , onDropRow = \itemId -> toMsg (ActivityAction (ActivityUi.DropOn (Domain.ActivityRef itemId)))
    , hidePlacedToday = Nothing
    }


sidebarRowConfig : SidebarHooks msg -> Board -> Domain.ActivityFilter -> Model -> RowDragConfig msg
sidebarRowConfig hooks board selected model =
    { toMsg = hooks.toMsg
    , onDragStart = \item -> hooks.onDragPendingStart (Domain.ref item) (Domain.pendingLink board item)
    , onDragEnd = hooks.onDragEnd
    , hasDraggedWork = hooks.hasDraggedWork
    , onDropRow =
        \itemId ->
            hooks.toMsg
                (if model.draggedId /= Nothing && selected == Domain.AllActivities && model.filter == ActiveItems then
                    DropOnRow itemId

                 else
                    ActivityAction (ActivityUi.DropOn (Domain.ActivityRef itemId))
                )
    , hidePlacedToday = Just hooks.today
    }


groupViewWith : RowDragConfig msg -> SaveState -> User -> Board -> Domain.ActivityFilter -> Maybe String -> Model -> Owner -> Html msg
groupViewWith config state user board selected focusedItem model owner =
    let
        items =
            (if model.filter == BoxItems then
                Dict.values (Domain.pendings board)
                    |> List.filter (\item -> item.location == Domain.InBox && item.fields.owner == owner)
                    |> List.sortBy (\item -> ( item.position, item.createdAt, item.id ))

             else
                Domain.visiblePending owner board
                    |> (case ( model.filter, config.hidePlacedToday ) of
                            ( ActiveItems, Just today ) ->
                                List.filter (not << placedToday today board)

                            _ ->
                                identity
                       )
            )
                |> List.filter (matchesRelation board selected)

        ( readyItems, waitingItems ) =
            if model.filter == ActiveItems then
                List.partition (not << isWaitingTask board) items

            else
                ( items, [] )

        visualItems =
            readyItems ++ waitingItems

        ids =
            if selected == Domain.AllActivities && model.filter == ActiveItems then
                List.map .id visualItems

            else
                []

        renderList list =
            Keyed.node "ul"
                [ A.class "space-y-0.5" ]
                (List.map (\item -> ( item.id, activeRowWith config state user board board.pendingOrderRevision ids model (focusedItem == Just item.id) item )) list)
    in
    Html.div []
        [ if List.isEmpty visualItems then
            Html.p [ A.class "text-xs text-slate-500" ] [ Html.text "Sin pendientes" ]

          else
            Html.div [ A.class "space-y-2" ]
                [ if List.isEmpty readyItems then
                    Html.text ""

                  else
                    renderList readyItems
                , if List.isEmpty waitingItems then
                    Html.text ""

                  else
                    Html.div [ A.class "space-y-1" ]
                        [ Html.p [ A.class "pending-waiting-header" ]
                            [ Html.text ("En espera (" ++ String.fromInt (List.length waitingItems) ++ ")") ]
                        , renderList waitingItems
                        ]
                ]
        ]


completedGroup : SaveState -> User -> Board -> Domain.ActivityFilter -> Maybe String -> Owner -> Html Msg
completedGroup state user board selected focusedItem owner =
    let
        items =
            visibleCompleted board selected owner
    in
    Html.div []
        [ if List.isEmpty items then
            Html.p [ A.class "text-xs text-slate-500" ] [ Html.text "Sin completados" ]

          else
            Keyed.node "ul"
                [ A.class "space-y-1.5" ]
                (List.map
                    (\item ->
                        ( item.id
                        , Html.li
                            [ A.id ("kbd-item-" ++ item.id)
                            , A.tabindex -1
                            , A.classList [ ( "space-y-0.5 rounded-sm px-1 py-0.5", True ), ( "kbd-item-focused", focusedItem == Just item.id ) ]
                            ]
                            [ contentView state user Browsing [] (Just owner) item
                            , Html.time [ A.datetime item.updatedAt, A.class "block text-[0.65rem] leading-tight text-slate-600" ]
                                [ Html.text ((String.left 19 item.updatedAt |> String.replace "T" " ") ++ " UTC") ]
                            ]
                        )
                    )
                    items
                )
        ]


visibleCompleted : Board -> Domain.ActivityFilter -> Owner -> List Domain.Pending
visibleCompleted board selected owner =
    Domain.completedPending owner board |> List.filter (matchesRelation board selected)


purgeAllButton : SaveState -> Board -> Domain.ActivityFilter -> Owner -> Html Msg
purgeAllButton state board selected owner =
    case visibleCompleted board selected owner of
        [] ->
            Html.text ""

        items ->
            reviewButton state
                (AskPurgeAll owner (List.map Domain.ref items))
                ("Borrar todos los completados de " ++ Domain.ownerLabel owner)
                "✕"


activeRowWith : RowDragConfig msg -> SaveState -> User -> Board -> Int -> List String -> Model -> Bool -> Domain.Pending -> Html msg
activeRowWith config state user board revision ids model isFocused item =
    let
        ui =
            model.ui

        locked =
            if ui == Browsing then
                state

            else
                Saving

        missing =
            if Domain.pendingCompletion item.fields.content /= Nothing then
                Activity.unfinished (Domain.ActivityRef item.id) board

            else
                []

        waiting =
            not (List.isEmpty missing)

        checkboxState =
            case ui of
                Reviewing waitingReview ->
                    if waitingReview.ref == Domain.ref item then
                        state

                    else
                        locked

                _ ->
                    locked

        tip =
            if Domain.pendingCompletion item.fields.content /= Nothing then
                ActivityUi.activityTip board (Domain.ActivityRef item.id)

            else
                ""

        isDraggable =
            locked == Ready && Domain.pendingCompletion item.fields.content /= Nothing

        dragEventAttrs =
            if isDraggable then
                [ E.on "dragstart" (Decode.succeed (config.onDragStart item))
                , E.on "dragend" (Decode.succeed config.onDragEnd)
                ]

            else
                []

        dropEventAttrs =
            if config.hasDraggedWork then
                []

            else
                [ E.preventDefaultOn "dragover" (Decode.succeed ( config.toMsg DragNoop, True ))
                , E.custom "drop" (Decode.succeed { message = config.onDropRow item.id, stopPropagation = True, preventDefault = True })
                ]
    in
    Html.li
        ([ A.id ("kbd-item-" ++ item.id)
         , A.tabindex -1
         , A.classList
            [ ( "rounded-sm px-1 py-0.5 " ++ dragClass ui model.draggedId item.id, True )
            , ( "pending-waiting", waiting )
            , ( "kbd-item-focused", isFocused )
            ]
         , A.draggable
            (if isDraggable then
                "true"

             else
                "false"
            )
         , E.onMouseEnter (config.toMsg (HoverRow item.fields.owner item.id))
         , E.onMouseLeave (config.toMsg (LeaveRow item.fields.owner item.id))
         ]
            ++ dragEventAttrs
            ++ dropEventAttrs
            ++ (if String.isEmpty tip then
                    []

                else
                    [ A.title tip ]
               )
        )
        [ Html.map config.toMsg
            (Html.div [ A.class "activity-line" ]
                [ if item.location == Domain.InBox then
                    Html.text ""

                  else
                    dragHandle
                        (if List.isEmpty ids then
                            Saving

                         else
                            locked
                        )
                        revision
                        ids
                        item
                , Html.div [ A.class "min-w-0 flex-1" ]
                    [ contentView checkboxState user ui (List.map (Activity.title board) missing) Nothing item ]
                , if item.location == Domain.OnBoard && not item.deleted && Domain.pendingApproval item.fields.content == Just user then
                    Html.div [ A.class "flex shrink-0 items-center gap-1" ]
                        [ reviewButton locked (Confirm (Domain.ref item)) "Confirmar pendiente" "✓"
                        , reviewButton locked (DiscardRow (Domain.ref item)) "Descartar pendiente" "✕"
                        ]

                  else
                    Html.text ""
                , if item.location == Domain.OnBoard then
                    itemActions locked item

                  else if not item.deleted && Domain.pendingApproval item.fields.content == Just user then
                    reviewButton locked (Confirm (Domain.ref item)) "Confirmar pendiente" "✓"

                  else
                    Html.text ""
                , if locked == Ready && Domain.pendingCompletion item.fields.content /= Nothing then
                    Html.map ActivityAction (ActivityUi.action user board "R/C" (Domain.ActivityRef item.id))

                  else
                    Html.text ""
                , if item.location == Domain.InBox || (not item.deleted && not (Domain.pendingIsComplete item.fields.content)) then
                    locationButton locked item

                  else
                    Html.text ""
                ]
            )
        ]


contentView : SaveState -> User -> Ui -> List String -> Maybe Owner -> Domain.Pending -> Html Msg
contentView state user ui missingTitles purgeOwner item =
    case item.fields.content of
        PendingTask title _ ->
            let
                reviewNeeded =
                    Domain.pendingReview item.fields.content == NeedsReview user

                complete =
                    Domain.pendingCompletion item.fields.content == Just Done

                waiting =
                    not (List.isEmpty missingTitles) && not complete

                interaction =
                    if reviewNeeded then
                        E.preventDefaultOn "click"
                            (Decode.field "timeStamp" Decode.float
                                |> Decode.map (\time -> ( ReviewClick (Domain.ref item) time, True ))
                            )

                    else if waiting then
                        E.preventDefaultOn "click" (Decode.succeed ( Toggle (Domain.ref item), True ))

                    else
                        E.onCheck (\_ -> Toggle (Domain.ref item))

                description =
                    if reviewNeeded then
                        title ++ ". Completado por el otro usuario. Un clic espera tres segundos y confirma; otro clic dentro de esos tres segundos lo deja pendiente."

                    else if waiting then
                        title ++ ". En espera — completa primero: " ++ String.join ", " missingTitles

                    else if Domain.pendingIsComplete item.fields.content then
                        title ++ ". Desmarca para reabrir este pendiente."

                    else
                        title
            in
            Html.div [ A.class "flex min-w-0 items-start gap-1.5 text-sm leading-snug" ]
                [ Html.span [ A.class "mt-0.5 inline-flex shrink-0 flex-nowrap items-center gap-1" ]
                    [ Html.input
                        [ A.type_ "checkbox"
                        , A.id ("pending-complete-" ++ item.id)
                        , A.checked complete
                        , A.disabled (state == Saving || item.deleted || (Domain.pendingApproval item.fields.content /= Nothing && not (Domain.mayCompleteUnapproved user item.fields.owner)))
                        , A.classList
                            [ ( "h-3.5 w-3.5 shrink-0", True )
                            , ( "ring-2 ring-amber-500 ring-offset-1"
                              , case ui of
                                    Reviewing waitingReview ->
                                        waitingReview.ref == Domain.ref item

                                    _ ->
                                        False
                              )
                            ]
                        , A.attribute "aria-label" description
                        , interaction
                        ]
                        []
                    , case purgeOwner of
                        Just owner ->
                            reviewButton state (PurgeOne owner (Domain.ref item)) ("Borrar definitivamente: " ++ itemLabel item) "✕"

                        Nothing ->
                            Html.text ""
                    , if reviewNeeded then
                        Html.span [ A.class "text-sm font-bold leading-none text-amber-700", A.attribute "aria-hidden" "true" ] [ Html.text "!" ]

                      else
                        Html.text ""
                    ]
                , Html.span
                    [ A.classList [ ( "activity-title", True ), ( "text-slate-400 line-through", complete ) ] ]
                    [ Html.text title ]
                ]

        Separator content ->
            Html.div
                [ A.class "min-h-5 whitespace-pre-wrap break-words text-center text-xs text-slate-600"
                , A.style "overflow-wrap" "anywhere"
                , A.attribute "aria-label"
                    (if String.isEmpty content then
                        "Separador vacío"

                     else
                        "Separador: " ++ content
                    )
                ]
                [ Html.text content ]


locationButton : SaveState -> Domain.Pending -> Html Msg
locationButton state item =
    let
        ( action, title ) =
            if item.location == Domain.InBox then
                ( BoxAction (Box.Pending (Domain.ref item)), "Reactivar: " ++ itemLabel item )

            else
                ( SendBox (Domain.ref item), "Mover a Box: " ++ itemLabel item )
    in
    Html.button
        [ A.type_ "button"
        , E.onClick action
        , A.disabled (state == Saving)
        , A.title title
        , A.attribute "aria-label" title
        , A.classList [ ( "box-toggle-btn", True ), ( "box-toggle-btn-in-box", item.location == Domain.InBox ) ]
        ]
        []


itemActions : SaveState -> Domain.Pending -> Html Msg
itemActions state item =
    case item.fields.content of
        Separator _ ->
            reviewButton state (DeleteSeparator (Domain.ref item)) ("Borrar definitivamente " ++ itemLabel item) "✕"

        PendingTask _ _ ->
            editButton state item


dragHandle : SaveState -> Int -> List String -> Domain.Pending -> Html Msg
dragHandle state revision ids item =
    let
        drag =
            { source = Domain.ref item, owner = item.fields.owner, revision = revision, ids = ids, destination = Just item.id }
    in
    Html.button
        [ A.type_ "button"
        , A.disabled (state == Saving)
        , A.class "shrink-0 cursor-grab rounded px-1 text-base text-slate-500 active:cursor-grabbing"
        , A.attribute "aria-label"
            ("Arrastrar "
                ++ itemLabel item
                ++ (case item.fields.content of
                        PendingTask _ _ ->
                            ". También puedes cambiar su posición desde Editar."

                        Separator _ ->
                            ""
                   )
            )
        , E.preventDefaultOn "mousedown" (Decode.map (\msg -> ( msg, True )) (mouseButton (BeginDrag drag)))
        ]
        [ Html.text "↕" ]


dragClass : Ui -> Maybe String -> String -> String
dragClass ui draggedId itemId =
    if draggedId == Just itemId then
        "border-y-2 border-transparent opacity-50"

    else
        case ui of
            Dragging drag ->
                if itemId == drag.source.id then
                    "border-y-2 border-transparent opacity-50"

                else if drag.destination == Just itemId then
                    case Maybe.map2 compare (indexOf drag.source.id drag.ids) (indexOf itemId drag.ids) of
                        Just LT ->
                            "border-y-2 border-t-transparent border-b-blue-600"

                        Just GT ->
                            "border-y-2 border-b-transparent border-t-blue-600"

                        _ ->
                            "border-y-2 border-transparent"

                else
                    "border-y-2 border-transparent"

            _ ->
                "border-y-2 border-transparent"


discardedRow : SaveState -> Domain.Pending -> Html Msg
discardedRow state item =
    Html.li [ A.id ("kbd-item-" ++ item.id), A.tabindex -1, A.class "min-w-0 space-y-2 rounded border border-slate-200 bg-white p-3" ]
        [ Html.p [ A.class "break-words text-base font-medium text-slate-700", A.style "overflow-wrap" "anywhere" ] [ Html.text (itemLabel item) ]
        , Html.p [ A.class "text-sm text-slate-600" ] [ Html.text (Domain.ownerLabel item.fields.owner ++ " · Descartado") ]
        , Html.time [ A.datetime item.updatedAt, A.class "block text-sm text-slate-600" ]
            [ Html.text ((String.left 19 item.updatedAt |> String.replace "T" " ") ++ " UTC") ]
        , Html.div [ A.class "flex items-center gap-2" ]
            [ button state (RestoreRow (Domain.ref item)) "Reactivar"
            , reviewButton state (PurgeRow (Domain.ref item)) ("Borrar definitivamente: " ++ itemLabel item) "✕"
            , itemActions state item
            ]
        ]


itemLabel : Domain.Pending -> String
itemLabel item =
    case item.fields.content of
        PendingTask title _ ->
            title

        Separator "" ->
            "Separador vacío"

        Separator content ->
            content


editorView : SaveState -> User -> Board -> Domain.ActivityFilter -> Maybe String -> Submission -> Draft -> Html Msg
editorView state user board selected error submission draft =
    let
        fieldState =
            if isReadOnly draft then
                Saving

            else
                state

        wasDone =
            Domain.pendingCompletion (draftFields draft).content == Just Done
    in
    Html.form [ E.onSubmit Save, A.class "mb-3 space-y-2.5 rounded-sm border border-slate-200 p-2.5" ]
        [ Html.h3 [ A.class "text-sm font-semibold" ]
            [ Html.text
                (if draft.target == Adding then
                    "Nuevo elemento"

                 else
                    "Editar elemento"
                )
            ]
        , case draft.content of
            TaskDraft title _ ->
                field "pending-content"
                    "Pendiente"
                    (Html.input [ A.id "pending-content", A.class inputClass, A.value title, A.required True, A.maxlength 90, A.disabled (fieldState == Saving), E.onInput ContentChanged ] [])

            BlankDraft ->
                Html.p [ A.class "text-sm text-slate-600" ] [ Html.text "Se dejará un espacio visible dentro del grupo." ]

            SeparatorDraft content ->
                field "pending-content"
                    "Texto del separador"
                    (Html.input [ A.id "pending-content", A.class inputClass, A.value content, A.placeholder "- - -", A.maxlength 90, A.disabled (fieldState == Saving), E.onInput ContentChanged ] [])
        , field "pending-owner"
            "Responsable"
            (Html.select [ A.id "pending-owner", A.class inputClass, A.value (Domain.ownerLabel draft.owner), A.disabled (fieldState == Saving || wasDone), E.on "input" ownerInput ]
                (List.map (\owner -> Html.option [ A.value (Domain.ownerLabel owner) ] [ Html.text (Domain.ownerLabel owner) ]) [ Rolando, Dot, Others ])
            )
        , approvalView fieldState user board draft
        , completionField fieldState user draft
        , editorOptions fieldState user board selected draft
        , if draft.origin /= Standalone then
            Html.p [ A.class "text-sm text-slate-600" ]
                [ Html.text "Vinculado a un proceso. Puedes editar su texto, responsable o estado como cualquier pendiente; su relación con el proceso se conserva." ]

          else if wasDone && not (isReadOnly draft) then
            Html.p [ A.class "text-sm text-slate-600" ]
                [ Html.text "Para cambiar el responsable o el tipo, primero guarda el estado Pendiente." ]

          else
            Html.text ""
        , if isReadOnly draft then
            Html.p [ A.class "text-base text-slate-600" ]
                [ Html.text "Restaura para modificar este pendiente. Borrar definitivamente lo elimina del tablero y de sus próximos respaldos." ]

          else
            Html.text ""
        , Html.div [ A.class "flex flex-wrap gap-2" ]
            (editorButtons state draft
                ++ [ button state Cancel "Cerrar" ]
            )
        , if error /= Nothing && (isReadOnly draft || submission == StatusChange) then
            Html.div [ A.class "space-y-2 text-sm text-slate-600" ]
                [ Html.p [] [ Html.text "Actualiza la versión antes de volver a descartar, restaurar o borrar. Este botón no modifica el registro." ]
                , button state Refresh "Actualizar versión"
                ]

          else if error /= Nothing then
            Html.div [ A.class "space-y-2 text-sm text-slate-600" ]
                [ Html.p [] [ Html.text "Tu texto, estado elegido y movimiento siguen aquí. Revisa la lista antes de aplicarlos sobre la versión actual." ]
                , button state Retry "Aplicar sobre versión actual"
                ]

          else
            Html.text ""
        ]


approvalView : SaveState -> User -> Board -> Draft -> Html Msg
approvalView state user board draft =
    case ( draft.target, draft.content ) of
        ( Saved reference Active, TaskDraft _ status ) ->
            Html.div [ A.class "flex flex-wrap items-center gap-2 text-xs" ]
                [ Html.map ActivityAction (ActivityUi.action user board "R" (Domain.ActivityRef reference.id))
                , case status of
                    AwaitingApproval reviewer ->
                        Html.span [ A.class "text-amber-700" ] [ Html.text ("Por aprobar: " ++ Domain.userName reviewer) ]

                    _ ->
                        Html.span [] [ Html.text "Aprobado" ]
                , if status == AwaitingApproval user then
                    button state (Confirm reference) "Aprobar"

                  else
                    Html.text ""
                ]

        _ ->
            Html.text ""


editorOptions : SaveState -> User -> Board -> Domain.ActivityFilter -> Draft -> Html Msg
editorOptions state user board selected draft =
    Html.div [ A.class "space-y-4" ]
        [ relationField state user board draft
        , if draft.target == Adding then
            Html.text ""

          else
            field "pending-kind"
                "Tipo"
                (Html.select
                    [ A.id "pending-kind"
                    , A.class inputClass
                    , A.value (contentKind draft.content)
                    , A.disabled (state == Saving || draft.origin /= Standalone || Domain.pendingCompletion (draftFields draft).content == Just Done)
                    , E.onInput KindChanged
                    ]
                    [ Html.option [ A.value "task" ] [ Html.text "Pendiente" ]
                    , Html.option [ A.value "blank" ] [ Html.text "Separador vacío" ]
                    , Html.option [ A.value "separator" ] [ Html.text "Separador con texto" ]
                    ]
                )
        , if isReadOnly draft || draftCompletion draft == Done then
            Html.text ""

          else
            Html.div [ A.class "space-y-1" ]
                [ field "pending-shift"
                    "Mover posiciones"
                    (Html.input
                        [ A.id "pending-shift"
                        , A.type_ "number"
                        , A.step "1"
                        , A.required True
                        , A.class inputClass
                        , A.value draft.shift
                        , A.disabled (state == Saving || selected /= Domain.AllActivities)
                        , E.onInput ShiftChanged
                        , A.attribute "aria-describedby" "pending-shift-hint"
                        ]
                        []
                    )
                , Html.p [ A.id "pending-shift-hint", A.class "text-sm text-slate-600" ] [ Html.text "Positivo sube; negativo baja; 0 conserva la posición. El movimiento se guarda junto con los campos dentro del responsable elegido." ]
                ]
        ]


editorButtons : SaveState -> Draft -> List (Html Msg)
editorButtons state draft =
    case draft.target of
        Saved _ Discarded ->
            [ button state RestoreEdit "Restaurar"
            , Html.button [ A.type_ "button", A.disabled (state == Saving), E.onClick PurgeEdit, A.class "rounded border border-red-300 px-3 py-2 text-base font-medium text-red-700 disabled:opacity-50" ] [ Html.text "Borrar definitivamente" ]
            ]

        _ ->
            [ Html.button [ A.type_ "submit", A.disabled (state == Saving), A.class "rounded bg-slate-900 px-4 py-2 text-base font-medium text-white disabled:opacity-50" ] [ Html.text "Guardar" ]
            ]
                ++ (case draft.target of
                        Saved _ Active ->
                            [ button state DiscardEdit "Descartar" ]

                        _ ->
                            []
                   )


completionField : SaveState -> User -> Draft -> Html Msg
completionField state user draft =
    case ( draft.target, draft.content ) of
        ( Saved _ _, TaskDraft _ status ) ->
            let
                needsApproval =
                    case status of
                        AwaitingApproval _ ->
                            not (Domain.mayCompleteUnapproved user draft.owner)

                        _ ->
                            False
            in
            Html.div [ A.class "space-y-1" ]
                [ field "pending-completion"
                    "Estado"
                    (Html.select
                        [ A.id "pending-completion"
                        , A.class inputClass
                        , A.value
                            (if draftCompletion draft == Done then
                                "completed"

                             else
                                "pending"
                            )
                        , A.disabled (state == Saving)
                        , E.onInput CompletionChanged
                        ]
                        [ Html.option [ A.value "pending" ] [ Html.text "Pendiente" ]
                        , Html.option [ A.value "completed", A.disabled needsApproval ] [ Html.text "Completado" ]
                        ]
                    )
                , if needsApproval then
                    Html.p [ A.class "text-sm text-slate-600" ] [ Html.text "Primero debe aprobarse la tarea para marcarla como completada." ]

                  else
                    Html.text ""
                ]

        _ ->
            Html.text ""


field : String -> String -> Html Msg -> Html Msg
field controlId title control =
    Html.div [ A.class "min-w-0 space-y-0.5" ]
        [ Html.label [ A.for controlId, A.class "block text-xs font-medium" ] [ Html.text title ]
        , control
        ]



-- Compact controls keep their full action names for keyboard and screen-reader users.


reviewButton : SaveState -> Msg -> String -> String -> Html Msg
reviewButton state msg title symbol =
    Html.button
        [ A.type_ "button"
        , E.onClick msg
        , A.disabled (state == Saving)
        , A.title title
        , A.attribute "aria-label" title
        , A.class "inline-flex h-5 w-5 items-center justify-center rounded-sm border border-slate-300 bg-white text-xs font-semibold text-slate-700 hover:bg-slate-50 disabled:opacity-50"
        ]
        [ Html.span [ A.attribute "aria-hidden" "true" ] [ Html.text symbol ] ]


editButton : SaveState -> Domain.Pending -> Html Msg
editButton state item =
    Html.button
        [ A.type_ "button"
        , E.onClick (Edit item.id)
        , A.disabled (state == Saving)
        , A.class "shrink-0 rounded-sm border border-slate-300 bg-white px-1 py-0 text-xs leading-tight font-medium text-slate-700 hover:bg-slate-50 disabled:opacity-50"
        , A.attribute "aria-label" ("Editar " ++ itemLabel item)
        ]
        [ Html.text "Editar" ]


button : SaveState -> Msg -> String -> Html Msg
button state msg title =
    Html.button
        ([ A.type_ "button", E.onClick msg, A.disabled (state == Saving), A.class "rounded-sm border border-slate-300 px-2 py-0.5 text-xs font-medium hover:bg-slate-50 disabled:opacity-50" ]
            ++ (case msg of
                    AddTask ->
                        [ A.id "pending-add", A.title "Añadir pendiente (Ctrl+O)", A.attribute "aria-keyshortcuts" "Control+O" ]

                    _ ->
                        []
               )
        )
        (if title == "Añadir pendiente" then
            [ Html.u [] [ Html.text "A" ], Html.text "ñadir pendiente" ]

         else
            [ Html.text title ]
        )


inputClass : String
inputClass =
    "block w-full min-w-0 rounded-sm border border-slate-300 bg-white px-2 py-1 text-sm text-slate-900 disabled:opacity-60"



-- The fields, order and parent travel in one change so failed saves cannot split them.


saveLinked : Draft -> PendingFields -> PendingMove -> Change
saveLinked draft fields move =
    if Domain.pendingCompletion fields.content == Nothing then
        SaveLinkedPending (domainTarget draft.target) fields move draft.completion Nothing

    else
        case draft.relation of
            NoRelation ->
                SaveLinkedPending (domainTarget draft.target) fields move draft.completion Nothing

            ExistingRelation link ->
                SaveLinkedPending (domainTarget draft.target) fields move draft.completion (Just link)

            NewRelation opportunity ->
                SaveRelatedPending (domainTarget draft.target) fields move draft.completion opportunity


selectRelation : User -> String -> Relation
selectRelation user value =
    if value == "new" then
        NewRelation
            { title = ""
            , category = Domain.Ventex
            , kind = Domain.OpportunityKind
            , x = Domain.Three
            , y = Domain.Three
            , z = Domain.Three
            , notes = ""
            , source = ""
            , proposed = user /= Domain.UserOne
            }

    else if String.startsWith "opportunity:" value then
        ExistingRelation (WorkPlan.OpportunityLink (String.dropLeft 12 value))

    else if String.startsWith "process:" value then
        ExistingRelation (WorkPlan.ProcessLink (String.dropLeft 8 value))

    else
        NoRelation


setRelatedRating : RelatedAxis -> Domain.Rating -> Domain.OpportunityFields -> Domain.OpportunityFields
setRelatedRating axis rating fields =
    case axis of
        Ease ->
            { fields | x = rating }

        Nearness ->
            { fields | y = rating }

        Potential ->
            { fields | z = rating }


setRelatedProposed : User -> Bool -> Domain.OpportunityFields -> Domain.OpportunityFields
setRelatedProposed user proposed fields =
    if user == Domain.UserOne then
        { fields | proposed = proposed }

    else
        fields


dropOnRow : String -> Board -> Model -> ( Model, Maybe Change )
dropOnRow destId board model =
    case model.draggedId of
        Just sourceId ->
            if sourceId == destId then
                ( { model | draggedId = Nothing }, Nothing )

            else
                case Dict.get sourceId (Domain.pendings board) of
                    Just sourceItem ->
                        let
                            boardIds =
                                Domain.visiblePending sourceItem.fields.owner board |> List.map .id

                            steps =
                                Maybe.map2 (-) (indexOf sourceId boardIds) (indexOf destId boardIds)
                        in
                        ( { model | draggedId = Nothing }
                        , steps
                            |> Maybe.andThen
                                (\amount ->
                                    if amount == 0 then
                                        Nothing

                                    else
                                        Just (MovePending (Domain.ref sourceItem) { revision = board.pendingOrderRevision, steps = amount })
                                )
                        )

                    Nothing ->
                        ( { model | draggedId = Nothing }, Nothing )

        Nothing ->
            ( model, Nothing )


relatedEdit : (Domain.OpportunityFields -> Domain.OpportunityFields) -> Draft -> Model -> ( Model, Maybe Change )
relatedEdit transform draft model =
    case draft.relation of
        NewRelation fields ->
            editDraft { draft | relation = NewRelation (transform fields) } model

        _ ->
            ( model, Nothing )


relationValue : Relation -> String
relationValue relation =
    case relation of
        NoRelation ->
            ""

        ExistingRelation link ->
            WorkPlan.linkId link

        NewRelation _ ->
            "new"


relationOptions : Board -> Relation -> List RelationSelect.Option
relationOptions board relation =
    RelationSelect.optionsFromBoard board (Just (relationValue relation))


createRelationOption : RelationSelect.Option
createRelationOption =
    { value = "new", label = "Crear nueva…", sortKey = "" }


pendingRelationSpecials : List RelationSelect.Option
pendingRelationSpecials =
    [ { value = "", label = "Sin relación", sortKey = "" }, createRelationOption ]


workRelationSpecials : WorkKind -> List RelationSelect.Option
workRelationSpecials kind =
    case kind of
        InlineWork ->
            [ createRelationOption ]

        InlineAppointment ->
            [ { value = "", label = "Sin vínculo", sortKey = "" }, createRelationOption ]


relationField : SaveState -> User -> Board -> Draft -> Html Msg
relationField state user board draft =
    if contentKind draft.content /= "task" then
        Html.text ""

    else
        Html.div [ A.class "space-y-3" ]
            [ field "pending-relation"
                "Relación"
                (RelationSelect.view
                    { id = "pending-relation"
                    , toMsg = RelationSelectMsg
                    , selected = relationValue draft.relation
                    , placeholder = "Sin relación"
                    , disabled = state == Saving || draft.origin /= Standalone
                    , options = relationOptions board draft.relation
                    , specialOptions = pendingRelationSpecials
                    }
                    draft.relationSelect
                )
            , case draft.relation of
                NewRelation fields ->
                    Html.div [ A.class "space-y-3 rounded border border-emerald-200 p-3" ]
                        (relatedFields "pending-related" "Nueva oportunidad" state user fields
                            ++ [ Html.p [ A.class "text-sm text-slate-600" ] [ Html.text "Se creará y vinculará al guardar el pendiente." ] ]
                        )

                _ ->
                    Html.text ""
            ]


relatedFields : String -> String -> SaveState -> User -> Domain.OpportunityFields -> List (Html Msg)
relatedFields prefix title state user fields =
    let
        titleId =
            prefix ++ "-title"

        categoryId =
            prefix ++ "-category"

        notesId =
            prefix ++ "-notes"

        categories =
            [ ( "ventex", Domain.Ventex ), ( "contractor", Domain.Contractor ), ( "personal", Domain.Personal ) ]

        ratingField axisId labelText axis current =
            field (prefix ++ "-" ++ axisId)
                labelText
                (Html.select
                    [ A.id (prefix ++ "-" ++ axisId)
                    , A.class inputClass
                    , A.value (String.fromInt (Domain.rating current))
                    , A.disabled (state == Saving)
                    , E.onInput
                        (\value ->
                            RelatedRating axis (String.toInt value |> Maybe.withDefault 3 |> Domain.fromRating)
                        )
                    ]
                    (List.range 1 5
                        |> List.map
                            (\number ->
                                let
                                    str =
                                        String.fromInt number
                                in
                                Html.option [ A.value str, A.selected (Domain.rating current == number) ] [ Html.text str ]
                            )
                    )
                )
    in
    [ field titleId
        title
        (Html.input [ A.id titleId, A.class inputClass, A.value fields.title, A.required True, A.maxlength 90, A.disabled (state == Saving), E.onInput RelatedTitle ] [])
    , field categoryId
        "Categoría"
        (Html.select
            [ A.id categoryId
            , A.class inputClass
            , A.disabled (state == Saving)
            , E.onInput
                (\value ->
                    categories
                        |> List.filter (Tuple.first >> (==) value)
                        |> List.head
                        |> Maybe.map Tuple.second
                        |> Maybe.withDefault Domain.Ventex
                        |> RelatedCategory
                )
            ]
            (List.map
                (\( value, category ) ->
                    Html.option [ A.value value, A.selected (fields.category == category) ]
                        [ Html.text (Domain.categoryLabel category) ]
                )
                categories
            )
        )
    , Html.div [ A.class "grid grid-cols-3 gap-2" ]
        [ ratingField "ease" "Facilidad" Ease fields.x
        , ratingField "nearness" "Caliente" Nearness fields.y
        , ratingField "potential" "Potencial" Potential fields.z
        ]
    , Html.label [ A.class "flex items-center gap-2 text-xs text-slate-700" ]
        [ Html.input
            [ A.type_ "checkbox"
            , A.checked fields.proposed
            , A.disabled (state == Saving || user /= Domain.UserOne)
            , E.onCheck RelatedProposed
            ]
            []
        , Html.span [] [ Html.text "Por validar" ]
        ]
    , field notesId
        "Notas (opcional)"
        (Html.textarea
            [ A.id notesId
            , A.rows 2
            , A.maxlength 2000
            , A.value fields.notes
            , A.disabled (state == Saving)
            , A.class (inputClass ++ " font-prose")
            , E.onInput RelatedNotes
            ]
            []
        )
    ]


workEditorView : SaveState -> User -> Board -> WorkDraft -> Html Msg
workEditorView state user board draft =
    Html.form [ E.onSubmit SaveWork, A.class "mb-3 space-y-2.5 rounded-sm border border-slate-200 p-2.5" ]
        [ Html.h3 [ A.class "text-sm font-semibold" ] [ Html.text "Nuevo trabajo o cita" ]
        , field "pending-work-title"
            "Título"
            (Html.input
                [ A.id "pending-work-title"
                , A.class inputClass
                , A.value draft.title
                , A.maxlength WorkPlan.maxTitleLength
                , A.required True
                , A.disabled (state == Saving)
                , E.onInput WorkTitleChanged
                ]
                []
            )
        , field "pending-work-kind"
            "Modalidad"
            (Html.select [ A.id "pending-work-kind", A.class inputClass, A.disabled (state == Saving), E.onInput WorkKindChanged ]
                [ Html.option [ A.value "work", A.selected (draft.kind == InlineWork) ] [ Html.text "Trabajo" ]
                , Html.option [ A.value "appointment", A.selected (draft.kind == InlineAppointment) ] [ Html.text "Cita" ]
                ]
            )
        , field "pending-work-relation"
            "Relación"
            (RelationSelect.view
                { id = "pending-work-relation"
                , toMsg = WorkRelationSelectMsg
                , selected = relationValue draft.relation
                , placeholder = "Selecciona una relación obligatoria"
                , disabled = state == Saving
                , options = relationOptions board draft.relation
                , specialOptions = workRelationSpecials draft.kind
                }
                draft.relationSelect
            )
        , case draft.relation of
            NewRelation fields ->
                Html.div [ A.class "space-y-3 rounded border border-emerald-200 p-3" ]
                    (relatedFields "pending-work-parent" "Título de la relación nueva" state user fields
                        ++ [ field "pending-work-parent-kind"
                                "Tipo"
                                (Html.select
                                    [ A.id "pending-work-parent-kind"
                                    , A.class inputClass
                                    , A.disabled (state == Saving)
                                    , E.onInput
                                        (\value ->
                                            RelatedKind
                                                (if value == "responsibility" then
                                                    Domain.Responsibility

                                                 else
                                                    Domain.OpportunityKind
                                                )
                                        )
                                    ]
                                    [ Html.option [ A.value "opportunity", A.selected (fields.kind == Domain.OpportunityKind) ] [ Html.text "Oportunidad" ]
                                    , Html.option [ A.value "responsibility", A.selected (fields.kind == Domain.Responsibility) ] [ Html.text "Responsabilidad" ]
                                    ]
                                )
                           , button state CreateWorkParent "Crear y seleccionar relación"
                           ]
                    )

            _ ->
                Html.text ""
        , field "pending-work-count"
            "Bloques previstos"
            (Html.input
                [ A.id "pending-work-count"
                , A.class inputClass
                , A.type_ "number"
                , A.min "1"
                , A.max "1000"
                , A.step "1"
                , A.required True
                , A.value draft.count
                , A.disabled (state == Saving)
                , E.onInput WorkCountChanged
                ]
                []
            )
        , case draft.error of
            Just error ->
                Html.p [ A.class "text-sm text-red-800", A.attribute "role" "alert" ] [ Html.text error ]

            Nothing ->
                Html.text ""
        , Html.div [ A.class "flex flex-wrap gap-2" ]
            [ Html.button [ A.type_ "submit", A.disabled (state == Saving), A.class "rounded bg-slate-900 px-4 py-2 text-base font-medium text-white disabled:opacity-50" ] [ Html.text "Guardar" ]
            , button state Cancel "Cerrar"
            ]
        ]
