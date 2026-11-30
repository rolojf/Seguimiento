module Pending exposing (ItemFilter(..), Model, Msg(..), add, columnIds, completeById, edit, init, isAdd, isEditing, isLocal, isReview, isWaiting, settle, subscriptions, update, view)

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
import Task
import WorkPlan


type alias Model =
    { ui : Ui
    , filter : ItemFilter
    , submitting : Submission
    , error : Maybe String
    , nextReview : Int
    , rightOwner : Owner
    , focusNext : Bool
    }


type Ui
    = Browsing
    | Editing Draft
    | Dragging Drag
    | Reviewing ReviewWait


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
    | BoxAction Box.Msg
    | Edit String
    | ContentChanged String
    | KindChanged String
    | OwnerChanged Owner
    | ShiftChanged String
    | RelationChanged String
    | RelatedTitle String
    | RelatedCategory Domain.Category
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
    | PurgeLast Owner Ref
    | DeleteSeparator Ref
    | Filter ItemFilter
    | BeginDrag Drag
    | HoverRow Owner String
    | LeaveRow Owner String
    | LeaveGroup Owner
    | ReleaseDrag
    | CancelDrag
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
    msg == AddTask || msg == AddSeparator


isEditing : Model -> Bool
isEditing model =
    case model.ui of
        Editing _ ->
            True

        _ ->
            False


isWaitingTask : Board -> Domain.Pending -> Bool
isWaitingTask board item =
    Domain.pendingCompletion item.fields.content /= Nothing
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
    { ui = Browsing, filter = ActiveItems, submitting = Idle, error = Nothing, nextReview = 0, rightOwner = Dot, focusNext = False }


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
    if model.focusNext then
        Browser.Events.onAnimationFrame (\_ -> FocusNextFrame)

    else
        dragSubscriptions model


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
    case ( selected, model.ui ) of
        ( Domain.OpportunityFilter id, Editing draft ) ->
            { model | ui = Editing { draft | relation = ExistingRelation (WorkPlan.OpportunityLink id) } }

        ( Domain.ProcessFilter id, Editing draft ) ->
            { model | ui = Editing { draft | relation = ExistingRelation (WorkPlan.ProcessLink id) } }

        _ ->
            model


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

        ( RelationChanged value, Editing draft ) ->
            if draft.origin == Standalone then
                editDraft { draft | relation = selectRelation user value } model

            else
                ( model, Nothing )

        ( RelatedTitle title, Editing draft ) ->
            relatedEdit (\fields -> { fields | title = title }) draft model

        ( RelatedCategory category, Editing draft ) ->
            relatedEdit (\fields -> { fields | category = category }) draft model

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

        ( PurgeLast owner reference, Browsing ) ->
            ( model, Just (PurgeCompleted owner reference) )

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
        | ui = Editing { target = Adding, content = content, owner = Rolando, shift = "0", orderRevision = board.pendingOrderRevision, completion = KeepCompletion, origin = Standalone, relation = NoRelation }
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
    }


editDraft : Draft -> Model -> ( Model, Maybe Change )
editDraft draft model =
    if isReadOnly draft then
        ( model, Nothing )

    else
        ( { model | ui = Editing draft }, Nothing )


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
    case result of
        Ok _ ->
            { model
                | ui =
                    if model.submitting /= Idle then
                        Browsing

                    else
                        model.ui
                , submitting = Idle
                , error = Nothing
            }

        Err error ->
            -- Retain which editor action failed; restoring must never retry as a save.
            { model | error = Just error }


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


view : SaveState -> User -> Board -> Domain.ActivityFilter -> Maybe Owner -> Maybe String -> Model -> Html msg -> Html msg -> (Msg -> msg) -> Html msg
view state user board selected focusedOwner focusedItem model newWork central toMsg =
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
                            groupView state user board selected focusedItem model owner

                        BoxItems ->
                            groupView state user board selected focusedItem model owner

                        CompletedItems ->
                            completedGroup locked user board selected focusedItem owner

                        DiscardedItems ->
                            case discardedItems owner board |> List.filter (matchesRelation board selected) of
                                [] ->
                                    Html.p [ A.class "text-xs text-slate-500" ] [ Html.text "Sin descartados" ]

                                rows ->
                                    Keyed.node "ul" [ A.class "space-y-1" ]
                                        (List.map (\item -> ( item.id, discardedRow locked item )) rows)
            in
            Html.div
                [ A.classList [ ( "activity-column", True ), ( "kbd-col-focused", focusedOwner == Just owner ) ]
                , E.onMouseLeave (LeaveGroup owner)
                ]
                [ Html.div [ A.class "activity-column-header" ]
                    [ if owner == Rolando then
                        Html.h3 [] [ Html.text "Rolo" ]

                      else
                        rightOwnerSelect locked model.rightOwner
                    , if model.filter == CompletedItems then
                        purgeLastButton locked board selected owner

                      else
                        Html.text ""
                    ]
                , content
                ]
    in
    Html.section [ A.id "pendientes", A.class "section-pending rounded-sm border border-slate-200 bg-white p-2 sm:p-3" ]
        (Html.div [ A.class "activity-toolbar" ]
            [ Html.map toMsg (filterView locked model.filter)
            , Html.div [ A.class "activity-tools" ]
                [ newWork
                , Html.map toMsg (button locked AddTask "Añadir pendiente")
                , Html.map toMsg (button locked AddSeparator "Añadir separador")
                ]
            ]
            :: List.map (Html.map toMsg)
            [ if model.filter == BoxItems && selected == Domain.AllActivities && List.any (\item -> item.location == Domain.InBox) (Dict.values (Domain.pendings board)) then
                Html.div [ A.class "mb-2" ] [ button locked (BoxAction (Box.All Box.PendingBox board.revision)) "Reactivar todos" ]

              else
                Html.text ""
            , case model.error of
                Just error ->
                    Html.p [ A.class "mb-2 rounded-sm border border-red-200 bg-red-50 p-2 text-sm text-red-800", A.attribute "role" "alert" ] [ Html.text error ]

                Nothing ->
                    Html.text ""
            , case model.ui of
                Editing draft ->
                    editorView state user board selected model.error model.submitting draft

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
            ++ [ Html.div [ A.class "activity-columns" ]
                    [ Html.map toMsg (column Rolando)
                    , central
                    , Html.map toMsg (column model.rightOwner)
                    ]
               ]
        )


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


matchesRelation : Board -> Domain.ActivityFilter -> Domain.Pending -> Bool
matchesRelation board selected item =
    case selected of
        Domain.AllActivities ->
            True

        Domain.OpportunityFilter id ->
            Domain.pendingLink board item == Just (WorkPlan.OpportunityLink id)

        Domain.ProcessFilter id ->
            Domain.pendingLink board item == Just (WorkPlan.ProcessLink id)

        Domain.UnlinkedPending ->
            Domain.pendingLink board item == Nothing


discardedItems : Owner -> Board -> List Domain.Pending
discardedItems owner board =
    Dict.values (Domain.pendings board)
        |> List.filter (\item -> item.deleted && item.location == Domain.OnBoard && item.fields.owner == owner)
        |> List.sortBy (\item -> ( item.updatedAt, item.id ))
        |> List.reverse


filterView : SaveState -> ItemFilter -> Html Msg
filterView state current =
    Html.div [ A.class "activity-status-filter", A.attribute "role" "group", A.attribute "aria-label" "Estado de actividades" ]
        (List.map
            (\( filter, title ) ->
                Html.button
                    [ A.type_ "button"
                    , E.onClick (Filter filter)
                    , A.disabled (state == Saving)
                    , A.attribute "aria-pressed"
                        (if current == filter then
                            "true"

                         else
                            "false"
                        )
                    , A.class
                        (if current == filter then
                            "rounded-sm border px-2 py-0.5 text-xs font-semibold"

                         else
                            "rounded-sm border border-slate-300 px-2 py-0.5 text-xs text-slate-700 hover:bg-slate-50"
                        )
                    ]
                    [ Html.text title ]
            )
            [ ( ActiveItems, "Activos" ), ( CompletedItems, "Completados" ), ( DiscardedItems, "Descartados" ), ( BoxItems, "Box" ) ]
        )


groupView : SaveState -> User -> Board -> Domain.ActivityFilter -> Maybe String -> Model -> Owner -> Html Msg
groupView state user board selected focusedItem model owner =
    let
        items =
            (if model.filter == BoxItems then
                Dict.values (Domain.pendings board)
                    |> List.filter (\item -> item.location == Domain.InBox && item.fields.owner == owner)
                    |> List.sortBy (\item -> ( item.position, item.createdAt, item.id ))

             else
                Domain.visiblePending owner board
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
                (List.map (\item -> ( item.id, activeRow state user board board.pendingOrderRevision ids model.ui (focusedItem == Just item.id) item )) list)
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
            Domain.completedPending owner board |> List.filter (matchesRelation board selected)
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
                            [ Html.div [ A.class "flex items-start gap-1.5" ]
                                [ Html.div [ A.class "min-w-0 flex-1" ] [ contentView state user Browsing [] item ]
                                , editButton state item
                                ]
                            , Html.time [ A.datetime item.updatedAt, A.class "block text-[0.65rem] leading-tight text-slate-600" ]
                                [ Html.text ((String.left 19 item.updatedAt |> String.replace "T" " ") ++ " UTC") ]
                            ]
                        )
                    )
                    items
                )
        ]


purgeLastButton : SaveState -> Board -> Domain.ActivityFilter -> Owner -> Html Msg
purgeLastButton state board selected owner =
    case List.reverse (Domain.completedPending owner board) |> List.head of
        Just item ->
            if matchesRelation board selected item then
                reviewButton state
                    (PurgeLast owner (Domain.ref item))
                    ("Borrar definitivamente el completado más antiguo de " ++ Domain.ownerLabel owner ++ ": " ++ itemLabel item)
                    "✕"

            else
                Html.text ""

        Nothing ->
            Html.text ""


activeRow : SaveState -> User -> Board -> Int -> List String -> Ui -> Bool -> Domain.Pending -> Html Msg
activeRow state user board revision ids ui isFocused item =
    let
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
    in
    Html.li
        ([ A.id ("kbd-item-" ++ item.id)
         , A.tabindex -1
         , A.classList
            [ ( "rounded-sm px-1 py-0.5 " ++ dragClass ui item.id, True )
            , ( "pending-waiting", waiting )
            , ( "kbd-item-focused", isFocused )
            ]
         , A.draggable
            (if locked == Ready && Domain.pendingCompletion item.fields.content /= Nothing then
                "true"

             else
                "false"
            )
         , E.on "dragstart" (Decode.succeed (ActivityAction (ActivityUi.BeginDrag (Domain.ActivityRef item.id))))
         , E.on "dragend" (Decode.succeed (ActivityAction ActivityUi.EndDrag))
         , E.preventDefaultOn "dragover" (Decode.succeed ( ActivityAction ActivityUi.Noop, True ))
         , E.preventDefaultOn "drop" (Decode.succeed ( ActivityAction (ActivityUi.DropOn (Domain.ActivityRef item.id)), True ))
         , E.onMouseEnter (HoverRow item.fields.owner item.id)
         , E.onMouseLeave (LeaveRow item.fields.owner item.id)
         ]
            ++ (if String.isEmpty tip then
                    []

                else
                    [ A.title tip ]
               )
        )
        [ Html.div [ A.class "activity-line" ]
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
                [ contentView checkboxState user ui (List.map (Activity.title board) missing) item ]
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
            ]
        ]


contentView : SaveState -> User -> Ui -> List String -> Domain.Pending -> Html Msg
contentView state user ui missingTitles item =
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
            -- The text labels completion while Box remains an independent action.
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
                    , if item.location == Domain.InBox || (not item.deleted && not (Domain.pendingIsComplete item.fields.content)) then
                        locationButton state ui item

                      else
                        Html.text ""
                    , if reviewNeeded then
                        Html.span [ A.class "text-sm font-bold leading-none text-amber-700", A.attribute "aria-hidden" "true" ] [ Html.text "!" ]

                      else
                        Html.text ""
                    ]
                , Html.label
                    [ A.for ("pending-complete-" ++ item.id)
                    , A.classList [ ( "activity-title", True ), ( "text-slate-400 line-through", complete ) ]
                    ]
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
                [ if item.location == Domain.InBox then
                    Html.div [ A.class "flex items-start gap-1.5" ]
                        [ locationButton state ui item
                        , Html.span [ A.class "min-w-0 flex-1" ] [ Html.text content ]
                        ]

                  else
                    Html.text content
                ]


locationButton : SaveState -> Ui -> Domain.Pending -> Html Msg
locationButton state ui item =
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
        , A.disabled (state == Saving || ui /= Browsing)
        , A.title title
        , A.attribute "aria-label" title
        , A.class "h-3.5 w-3.5 shrink-0 rounded-sm border border-slate-300 bg-white hover:bg-slate-50 disabled:opacity-50"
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


dragClass : Ui -> String -> String
dragClass ui itemId =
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
        , editorOptions fieldState board selected draft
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


editorOptions : SaveState -> Board -> Domain.ActivityFilter -> Draft -> Html Msg
editorOptions state board selected draft =
    Html.div [ A.class "space-y-4" ]
        [ relationField state board draft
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
        (case msg of
            AddTask ->
                [ Html.u [] [ Html.text "A" ], Html.text "ñadir pendiente" ]

            _ ->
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

        ExistingRelation (WorkPlan.OpportunityLink itemId) ->
            "opportunity:" ++ itemId

        ExistingRelation (WorkPlan.ProcessLink itemId) ->
            "process:" ++ itemId

        NewRelation _ ->
            "new"


relationField : SaveState -> Board -> Draft -> Html Msg
relationField state board draft =
    if contentKind draft.content /= "task" then
        Html.text ""

    else
        let
            selected =
                relationValue draft.relation

            option value label =
                Html.option [ A.value value, A.selected (value == selected) ] [ Html.text label ]

            opportunities =
                Dict.values board.opportunities
                    |> List.filter (\item -> Domain.opportunityActive item || selected == "opportunity:" ++ item.id)
                    |> List.sortBy .createdAt
                    |> List.map (\item -> option ("opportunity:" ++ item.id) (Domain.kindLabel item.fields.kind ++ " · " ++ item.fields.title))

            processes =
                Dict.values board.processes
                    |> List.filter (\item -> item.status == Domain.ActiveProcess || selected == "process:" ++ item.id)
                    |> List.sortBy (.fields >> .client)
                    |> List.map (\item -> option ("process:" ++ item.id) ("Proceso · " ++ item.fields.client))
        in
        Html.div [ A.class "space-y-3" ]
            [ field "pending-relation"
                "Relación"
                (Html.select
                    [ A.id "pending-relation"
                    , A.class inputClass
                    , A.value selected
                    , A.disabled (state == Saving || draft.origin /= Standalone)
                    , E.onInput RelationChanged
                    ]
                    (option "" "Sin relación" :: option "new" "Crear oportunidad relacionada…" :: (opportunities ++ processes))
                )
            , case draft.relation of
                NewRelation fields ->
                    Html.div [ A.class "space-y-3 rounded border border-emerald-200 p-3" ]
                        [ field "pending-related-title"
                            "Nueva oportunidad"
                            (Html.input [ A.id "pending-related-title", A.class inputClass, A.value fields.title, A.required True, A.disabled (state == Saving), E.onInput RelatedTitle ] [])
                        , field "pending-related-category"
                            "Categoría"
                            (Html.select
                                [ A.id "pending-related-category"
                                , A.class inputClass
                                , A.disabled (state == Saving)
                                , E.onInput
                                    (\value ->
                                        RelatedCategory
                                            (if value == "ventex" then
                                                Domain.Ventex

                                             else if value == "personal" then
                                                Domain.Personal

                                             else
                                                Domain.Contractor
                                            )
                                    )
                                ]
                                [ Html.option [ A.value "ventex", A.selected (fields.category == Domain.Ventex) ] [ Html.text "Ventex" ]
                                , Html.option [ A.value "contractor", A.selected (fields.category == Domain.Contractor) ] [ Html.text "Contratista" ]
                                , Html.option [ A.value "personal", A.selected (fields.category == Domain.Personal) ] [ Html.text "Personal" ]
                                ]
                            )
                        , Html.p [ A.class "text-sm text-slate-600" ] [ Html.text "Se creará y vinculará al guardar el pendiente, con revisión del otro usuario." ]
                        ]

                _ ->
                    Html.text ""
            ]
