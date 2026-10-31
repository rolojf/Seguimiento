module Opportunities exposing (Model, Msg, add, init, isAdd, selection, settle, update, view)

import Box
import Browser.Dom as Dom
import Dict
import Domain exposing (Board, Category(..), Change(..), CompletionProposal(..), Kind(..), Opportunity, OpportunityFields, Placement, Rating(..), Ref, Review(..), SaveState(..), Target(..), User(..))
import Html exposing (Html)
import Html.Attributes as Attr
import Html.Events as Events
import Json.Decode as Decode
import Task
import Url


type alias Model =
    { category : Maybe Category
    , kind : Maybe Kind
    , status : ViewStatus
    , panel : Panel
    , request : Request
    , undo : Maybe String
    , error : Maybe String
    , drag : DragState
    , dragToken : Int
    , skipClick : Maybe String
    }


type ViewStatus
    = ActiveOnly
    | CompletedOnly
    | DiscardedOnly
    | BoxOnly


type Panel
    = Closed
    | Detail String
    | Editor Target OpportunityFields
    | Confirmation Action Ref


type Action
    = Complete
    | PermanentlyDelete


type Request
    = Idle
    | Waiting Intent


type Intent
    = SaveForm Target
    | DeleteItem String
    | RestoreItem String
    | CompleteItem String
    | PurgeItem String
    | BoxItem String
    | ChangeItem


type DragState
    = Still
    | Measuring Drag
    | Moving Drag Dom.Element


type alias Drag =
    { token : Int
    , ref : Ref
    , pointerId : Int
    , start : Point
    , current : Point
    , original : Placement
    }


type alias Point =
    { x : Float, y : Float }


type TextField
    = Title
    | Notes
    | Source


type Axis
    = Ease
    | Nearness
    | Potential


type Direction
    = Left
    | Right
    | Up
    | Down


type Step
    = Cell
    | Fine


type Validation
    = Proposed
    | Validated


type Msg
    = FilterCategory (Maybe Category)
    | FilterKind (Maybe Kind)
    | FilterStatus ViewStatus
    | Select String
    | Add
    | BoxAction Box.Msg
    | Edit String
    | Close
    | Escape
    | SetText TextField String
    | SetCategory Category
    | SetKind Kind
    | SetRating Axis Rating
    | SetValidation Validation
    | Save
    | Validate Ref
    | Confirm Ref
    | SendBox Ref
    | Discard Ref
    | Restore Ref
    | Suggest Ref CompletionProposal
    | AskComplete Ref
    | AskPurge Ref
    | ConfirmAction
    | CancelAction
    | Ignore
    | DismissUndo
    | StartDrag String Int Point
    | GotBounds Int (Result Dom.Error Dom.Element)
    | MovePointer Int Point
    | EndDrag Int Point
    | CancelDrag
    | MoveKey String Direction Step


add : Msg
add =
    Add


isAdd : Msg -> Bool
isAdd msg =
    msg == Add



-- Only an intentional detail click selects; dragging and editor actions do not.


selection : Msg -> Model -> Maybe String
selection msg model =
    case msg of
        Select id ->
            if model.request == Idle && model.skipClick /= Just id then
                Just id

            else
                Nothing

        _ ->
            Nothing


init : Model
init =
    { category = Nothing
    , kind = Nothing
    , status = ActiveOnly
    , panel = Closed
    , request = Idle
    , undo = Nothing
    , error = Nothing
    , drag = Still
    , dragToken = 0
    , skipClick = Nothing
    }


plotId : String
plotId =
    "opportunity-map"


offsetLimit : Float
offsetLimit =
    0.32


fineStep : Float
fineStep =
    0.06


dragThreshold : Float
dragThreshold =
    5


blank : OpportunityFields
blank =
    { title = ""
    , category = Ventex
    , kind = OpportunityKind
    , x = Three
    , y = Three
    , z = Three
    , notes = ""
    , source = ""
    , proposed = True
    }


update : Msg -> Board -> Model -> ( Model, Cmd Msg, Maybe Change )
update msg board model =
    case model.request of
        Waiting _ ->
            unchanged model

        Idle ->
            updateReady msg board model


updateReady : Msg -> Board -> Model -> ( Model, Cmd Msg, Maybe Change )
updateReady msg board model =
    case msg of
        FilterCategory category ->
            unchanged { model | category = category, drag = Still }

        FilterKind kind ->
            unchanged { model | kind = kind, drag = Still }

        FilterStatus status ->
            unchanged { model | status = status, panel = Closed, drag = Still, error = Nothing, skipClick = Nothing }

        Select id ->
            if model.skipClick == Just id then
                unchanged { model | skipClick = Nothing }

            else
                unchanged { model | panel = Detail id, error = Nothing, skipClick = Nothing }

        Add ->
            if canAdd model then
                ( { model
                    | panel =
                        Editor New
                            { blank
                                | category = Maybe.withDefault Ventex model.category
                                , kind = Maybe.withDefault OpportunityKind model.kind
                            }
                    , status = ActiveOnly
                    , error = Nothing
                    , drag = Still
                  }
                , Dom.focus "opportunity-title" |> Task.attempt (\_ -> Ignore)
                , Nothing
                )

            else
                unchanged model

        Edit id ->
            case active id board of
                Just item ->
                    unchanged { model | panel = Editor (Existing (Domain.ref item)) item.fields, error = Nothing, drag = Still }

                Nothing ->
                    unchanged { model | panel = Closed }

        Close ->
            unchanged { model | panel = Closed, error = Nothing, drag = Still }

        Escape ->
            case model.drag of
                Still ->
                    unchanged { model | panel = Closed, error = Nothing }

                _ ->
                    unchanged (cancelDrag model)

        SetText textField value ->
            editFields (setText textField value) model

        SetCategory category ->
            editFields (\fields -> { fields | category = category }) model

        SetKind kind ->
            editFields (\fields -> { fields | kind = kind }) model

        SetRating axis rating ->
            editFields (setRating axis rating) model

        SetValidation validation ->
            editFields (\fields -> { fields | proposed = validation == Proposed }) model

        Save ->
            case model.panel of
                Editor target fields ->
                    let
                        clean =
                            { fields | title = String.trim fields.title, notes = String.trim fields.notes, source = String.trim fields.source }
                    in
                    if String.isEmpty clean.title then
                        unchanged { model | error = Just "Escribe el nombre del elemento." }

                    else if clean.source /= "" && Url.fromString clean.source == Nothing then
                        unchanged { model | error = Just "La fuente debe ser un enlace http:// o https://." }

                    else
                        submit (SaveForm target)
                            (SaveOpportunity target clean)
                            { model
                                | category = keepFilter clean.category model.category
                                , kind = keepFilter clean.kind model.kind
                            }

                _ ->
                    unchanged model

        Validate ref ->
            submit ChangeItem (ValidateOpportunity ref) model

        Confirm ref ->
            submit ChangeItem (ConfirmOpportunity ref) model

        BoxAction action ->
            case Box.change action of
                Just change ->
                    submit ChangeItem change model

                Nothing ->
                    unchanged model

        SendBox ref ->
            submit (BoxItem ref.id) (BoxOpportunity ref) model

        Discard ref ->
            submit (DeleteItem ref.id) (RemoveOpportunity ref) model

        Restore ref ->
            submit (RestoreItem ref.id) (RestoreOpportunity ref) model

        Suggest ref proposal ->
            submit ChangeItem (SuggestCompletion ref proposal) model

        AskComplete ref ->
            beginConfirmation Complete ref board model

        AskPurge ref ->
            beginConfirmation PermanentlyDelete ref board model

        ConfirmAction ->
            case model.panel of
                Confirmation Complete ref ->
                    submit (CompleteItem ref.id) (CompleteOpportunity ref) model

                Confirmation PermanentlyDelete ref ->
                    submit (PurgeItem ref.id) (PurgeOpportunity ref) model

                _ ->
                    unchanged model

        CancelAction ->
            case model.panel of
                Confirmation _ ref ->
                    unchanged { model | panel = Detail ref.id, error = Nothing }

                _ ->
                    unchanged model

        Ignore ->
            unchanged model

        DismissUndo ->
            unchanged { model | undo = Nothing }

        StartDrag id pointerId point ->
            startDrag id pointerId point board model

        GotBounds token result ->
            case ( model.drag, result ) of
                ( Measuring drag, Ok bounds ) ->
                    if drag.token == token && bounds.element.width > 0 && bounds.element.height > 0 then
                        unchanged { model | drag = Moving drag bounds }

                    else
                        unchanged model

                ( Measuring drag, Err _ ) ->
                    if drag.token == token then
                        unchanged { model | drag = Still }

                    else
                        unchanged model

                _ ->
                    unchanged model

        MovePointer pointerId point ->
            unchanged (movePointer pointerId point model)

        EndDrag pointerId point ->
            endDrag pointerId point model

        CancelDrag ->
            unchanged (cancelDrag model)

        MoveKey id direction step ->
            case model.panel of
                Editor _ _ ->
                    unchanged model

                Confirmation _ _ ->
                    unchanged model

                _ ->
                    case active id board of
                        Just item ->
                            let
                                next =
                                    keyboardPlacement direction step (placement item)
                            in
                            if next == placement item then
                                unchanged model

                            else
                                submit ChangeItem (MoveOpportunity (Domain.ref item) next) model

                        Nothing ->
                            unchanged model


unchanged : Model -> ( Model, Cmd Msg, Maybe Change )
unchanged model =
    ( model, Cmd.none, Nothing )


submit : Intent -> Change -> Model -> ( Model, Cmd Msg, Maybe Change )
submit intent change model =
    ( { model | request = Waiting intent, error = Nothing, drag = Still }, Cmd.none, Just change )


settle : Result String () -> Model -> Model
settle result model =
    case model.request of
        Idle ->
            model

        Waiting intent ->
            case result of
                Err message ->
                    -- A rejected write keeps the editor and its original version.
                    { model | request = Idle, error = Just message, skipClick = Nothing }

                Ok () ->
                    let
                        ready =
                            { model | request = Idle, error = Nothing, skipClick = Nothing }
                    in
                    case intent of
                        SaveForm New ->
                            { ready | panel = Closed }

                        SaveForm (Existing ref) ->
                            { ready | panel = Detail ref.id }

                        DeleteItem id ->
                            { ready | panel = Closed, undo = Just id }

                        RestoreItem id ->
                            { ready | panel = Detail id, undo = Nothing, category = Nothing, kind = Nothing, status = ActiveOnly }

                        CompleteItem id ->
                            { ready | panel = Detail id, status = CompletedOnly, undo = Nothing }

                        PurgeItem _ ->
                            { ready | panel = Closed, undo = Nothing }

                        BoxItem _ ->
                            { ready | panel = Closed, undo = Nothing }

                        ChangeItem ->
                            ready


keepFilter : a -> Maybe a -> Maybe a
keepFilter value current =
    if current == Just value then
        current

    else
        Nothing


active : String -> Board -> Maybe Opportunity
active id board =
    Dict.get id board.opportunities
        |> Maybe.andThen
            (\item ->
                if Domain.opportunityActive item then
                    Just item

                else
                    Nothing
            )


beginConfirmation : Action -> Ref -> Board -> Model -> ( Model, Cmd Msg, Maybe Change )
beginConfirmation action reference board model =
    case Dict.get reference.id board.opportunities of
        Just item ->
            if Domain.ref item == reference && actionAvailable action item then
                unchanged { model | panel = Confirmation action reference, error = Nothing, drag = Still }

            else
                unchanged { model | error = Just "El elemento cambió. Revisa sus datos antes de continuar." }

        Nothing ->
            unchanged { model | panel = Closed, error = Just "Este elemento ya no está disponible." }


actionAvailable : Action -> Opportunity -> Bool
actionAvailable action item =
    case action of
        Complete ->
            Domain.opportunityActive item

        PermanentlyDelete ->
            item.location == Domain.OnBoard && (Domain.opportunityComplete item || Domain.opportunityDiscarded item)


editFields : (OpportunityFields -> OpportunityFields) -> Model -> ( Model, Cmd Msg, Maybe Change )
editFields change model =
    case model.panel of
        Editor target fields ->
            unchanged { model | panel = Editor target (change fields), error = Nothing }

        _ ->
            unchanged model


setText : TextField -> String -> OpportunityFields -> OpportunityFields
setText textField value fields =
    case textField of
        Title ->
            { fields | title = value }

        Notes ->
            { fields | notes = value }

        Source ->
            { fields | source = value }


setRating : Axis -> Rating -> OpportunityFields -> OpportunityFields
setRating axis rating fields =
    case axis of
        Ease ->
            { fields | x = rating }

        Nearness ->
            { fields | y = rating }

        Potential ->
            { fields | z = rating }


placement : Opportunity -> Placement
placement item =
    { x = item.fields.x, y = item.fields.z, dx = item.dx, dy = item.dy }


startDrag : String -> Int -> Point -> Board -> Model -> ( Model, Cmd Msg, Maybe Change )
startDrag id pointerId point board model =
    case model.panel of
        Editor _ _ ->
            unchanged model

        Confirmation _ _ ->
            unchanged model

        _ ->
            case active id board of
                Just item ->
                    let
                        token =
                            model.dragToken + 1

                        drag =
                            { token = token, ref = Domain.ref item, pointerId = pointerId, start = point, current = point, original = placement item }
                    in
                    ( { model | drag = Measuring drag, dragToken = token, skipClick = Nothing }
                    , Dom.getElement plotId |> Task.attempt (GotBounds token)
                    , Nothing
                    )

                Nothing ->
                    unchanged model


movePointer : Int -> Point -> Model -> Model
movePointer pointerId point model =
    case model.drag of
        Measuring drag ->
            if drag.pointerId == pointerId then
                { model | drag = Measuring { drag | current = point } }

            else
                model

        Moving drag bounds ->
            if drag.pointerId == pointerId then
                { model | drag = Moving { drag | current = point } bounds }

            else
                model

        Still ->
            model


endDrag : Int -> Point -> Model -> ( Model, Cmd Msg, Maybe Change )
endDrag pointerId point model =
    case (movePointer pointerId point model).drag of
        Moving drag bounds ->
            if drag.pointerId == pointerId then
                if moved drag then
                    submit ChangeItem
                        (MoveOpportunity drag.ref (dragPlacement drag bounds))
                        { model | skipClick = Just drag.ref.id }

                else
                    unchanged { model | drag = Still }

            else
                unchanged model

        Measuring drag ->
            if drag.pointerId == pointerId then
                unchanged (cancelDrag model)

            else
                unchanged model

        Still ->
            unchanged model


cancelDrag : Model -> Model
cancelDrag model =
    let
        skip drag =
            if moved drag then
                Just drag.ref.id

            else
                model.skipClick
    in
    case model.drag of
        Measuring drag ->
            { model | drag = Still, skipClick = skip drag }

        Moving drag _ ->
            { model | drag = Still, skipClick = skip drag }

        Still ->
            model


moved : Drag -> Bool
moved drag =
    (drag.current.x - drag.start.x) ^ 2 + (drag.current.y - drag.start.y) ^ 2 >= dragThreshold ^ 2


dragPlacement : Drag -> Dom.Element -> Placement
dragPlacement drag bounds =
    let
        -- Both pointer coordinates and Browser.Dom coordinates use the document.
        column =
            toFloat (Domain.rating drag.original.x) - 0.5 + drag.original.dx + (drag.current.x - drag.start.x) / (bounds.element.width / 5)

        row =
            5.5 - toFloat (Domain.rating drag.original.y) + drag.original.dy + (drag.current.y - drag.start.y) / (bounds.element.height / 5)

        x =
            Domain.fromRating (floor column + 1)

        y =
            Domain.fromRating (5 - floor row)
    in
    { x = x
    , y = y
    , dx = clampOffset (column - (toFloat (Domain.rating x) - 0.5))
    , dy = clampOffset (row - (5.5 - toFloat (Domain.rating y)))
    }


clampOffset : Float -> Float
clampOffset value =
    toFloat (round (clamp -offsetLimit offsetLimit value * 10000)) / 10000


keyboardPlacement : Direction -> Step -> Placement -> Placement
keyboardPlacement direction step current =
    let
        ( horizontal, vertical ) =
            case direction of
                Left ->
                    ( -1, 0 )

                Right ->
                    ( 1, 0 )

                Up ->
                    ( 0, 1 )

                Down ->
                    ( 0, -1 )
    in
    case step of
        Cell ->
            { current
                | x = Domain.fromRating (Domain.rating current.x + horizontal)
                , y = Domain.fromRating (Domain.rating current.y + vertical)
            }

        Fine ->
            { current
                | dx = clampOffset (current.dx + toFloat horizontal * fineStep)
                , dy = clampOffset (current.dy - toFloat vertical * fineStep)
            }


view : SaveState -> User -> Board -> Maybe String -> Model -> Html Msg
view saveState user board opportunityFilter model =
    let
        state =
            if saveState == Saving || model.request /= Idle then
                Saving

            else
                Ready

        items =
            Dict.values board.opportunities
                |> List.filter (\item -> item.location == Domain.OnBoard)
                |> List.filter
                    (case model.status of
                        ActiveOnly ->
                            Domain.opportunityActive

                        CompletedOnly ->
                            Domain.opportunityComplete

                        DiscardedOnly ->
                            Domain.opportunityDiscarded

                        BoxOnly ->
                            \_ -> False
                    )

        visible =
            List.filter
                (\item ->
                    (model.category == Nothing || model.category == Just item.fields.category)
                        && (model.kind == Nothing || model.kind == Just item.fields.kind)
                )
                items
    in
    Html.section
        [ Attr.id "oportunidades"
        , Attr.class "rounded-2xl border border-stone-200 bg-white p-4 shadow-sm sm:p-6"
        , Attr.attribute "aria-labelledby" "opportunities-heading"
        , Events.custom "keydown" (keyEvent escapeDecoder)
        ]
        [ Html.div [ Attr.class "flex flex-wrap items-start justify-between gap-4" ]
            [ Html.div []
                [ Html.p [ Attr.class "text-sm font-semibold uppercase tracking-widest text-emerald-700" ] [ Html.text "Dónde enfocar tu esfuerzo" ]
                , Html.h2 [ Attr.id "opportunities-heading", Attr.class "mt-1 text-xl font-semibold text-stone-900" ] [ Html.text "Oportunidades y responsabilidades" ]
                , Html.p [ Attr.class "mt-1 text-sm text-stone-500" ]
                    [ Html.text
                        (case model.status of
                            ActiveOnly ->
                                "Más fácil y con mayor potencial, hacia arriba a la derecha."

                            CompletedOnly ->
                                "Elementos completados, del más reciente al más antiguo."

                            DiscardedOnly ->
                                "Elementos descartados, del más reciente al más antiguo."

                            BoxOnly ->
                                "Elementos en espera de esta sección."
                        )
                    ]
                ]
            , Html.button
                [ Attr.id "opportunity-add"
                , Attr.type_ "button"
                , Attr.disabled (state == Saving || not (canAdd model))
                , Attr.title "Añadir oportunidad (Ctrl+O)"
                , Attr.attribute "aria-keyshortcuts" "Control+O"
                , Attr.class (primary ++ " disabled:cursor-wait disabled:opacity-50")
                , Events.onClick Add
                ]
                [ Html.text "Añadir ", Html.u [] [ Html.text "o" ], Html.text "portunidad" ]
            ]
        , Html.div [ Attr.class "my-4 flex flex-wrap gap-3" ]
            [ filterButtons "Estado" model.status FilterStatus [ ( ActiveOnly, "Vigentes" ), ( CompletedOnly, "Completados" ), ( DiscardedOnly, "Descartados" ), ( BoxOnly, "Box" ) ]
            , filterButtons "Categoría" model.category FilterCategory [ ( Nothing, "Ambas" ), ( Just Ventex, "Ventex" ), ( Just Contractor, "Contratista" ) ]
            , filterButtons "Tipo" model.kind FilterKind [ ( Nothing, "Ambas" ), ( Just OpportunityKind, "Oportunidades" ), ( Just Responsibility, "Responsabilidades" ) ]
            ]
        , Html.p [ Attr.hidden (model.status == BoxOnly), Attr.class "mb-4 text-sm text-stone-600" ]
            [ Html.text
                (String.fromInt (List.length visible)
                    ++ (case model.status of
                            ActiveOnly ->
                                " elementos · Cercanía: verde 1–2 (hay tiempo), amarillo 3–4 (se acerca), rojo 5 (crítico) · Borde punteado: por validar"

                            CompletedOnly ->
                                " elementos completados"

                            DiscardedOnly ->
                                " elementos descartados"

                            BoxOnly ->
                                " elementos en el mapa"
                       )
                )
            ]
        , viewError model.error
        , viewUndo state board model.undo
        , case model.status of
            BoxOnly ->
                Html.map BoxAction (Box.view Box.OpportunityBox state board)

            ActiveOnly ->
                Html.div
                    [ Attr.class
                        (if model.panel == Closed then
                            "grid min-w-0 gap-6"

                         else
                            "grid min-w-0 gap-6 xl:grid-cols-[minmax(0,1fr)_20rem]"
                        )
                    ]
                    [ viewMap state user (List.sortBy (\item -> ( item.createdAt, item.id )) visible) opportunityFilter model
                    , viewPanel state user board model.panel
                    ]

            DiscardedOnly ->
                Html.div [ Attr.class "grid min-w-0 gap-6" ]
                    [ viewDiscarded state user visible
                    , viewPanel state user board model.panel
                    ]

            CompletedOnly ->
                Html.div
                    [ Attr.class
                        (if model.panel == Closed then
                            "grid min-w-0 gap-6"

                         else
                            "grid min-w-0 gap-6 xl:grid-cols-[minmax(0,1fr)_20rem]"
                        )
                    ]
                    [ viewCompleted state user visible
                    , viewPanel state user board model.panel
                    ]
        ]


viewCompleted : SaveState -> User -> List Opportunity -> Html Msg
viewCompleted state user items =
    if List.isEmpty items then
        Html.p [ Attr.class "rounded-lg bg-stone-50 p-6 text-center text-base text-stone-500" ]
            [ Html.text "No hay elementos completados en este filtro." ]

    else
        Html.ul [ Attr.class "divide-y divide-stone-200 rounded-lg border border-stone-200 px-4" ]
            (items
                |> List.sortBy (\item -> ( item.updatedAt, item.id ))
                |> List.reverse
                |> List.map
                    (\item ->
                        Html.li [ Attr.class "space-y-2 py-4" ]
                            [ Html.div [ Attr.class "flex flex-wrap items-center gap-2" ]
                                [ Html.h3 [ Attr.class "break-words font-medium text-stone-800" ] [ Html.text item.fields.title ]
                                , Html.span [ Attr.class "rounded-full bg-emerald-50 px-2 py-1 text-sm text-emerald-800" ] [ Html.text "Completado" ]
                                ]
                            , Html.p [ Attr.class "text-sm text-stone-500" ]
                                [ Html.text (Domain.kindLabel item.fields.kind ++ " · " ++ Domain.categoryLabel item.fields.category) ]
                            , Html.time [ Attr.datetime item.updatedAt, Attr.class "block text-sm text-stone-500" ]
                                [ Html.text ("Completado el " ++ (String.left 19 item.updatedAt |> String.replace "T" " ") ++ " UTC") ]
                            , Html.div [ Attr.class "flex flex-wrap gap-3" ]
                                [ button state (Select item.id) "Ver detalle" secondary
                                , if user == UserOne then
                                    button state (AskPurge (Domain.ref item)) "Borrar definitivamente" "text-base text-red-700 underline"

                                  else
                                    Html.text ""
                                ]
                            ]
                    )
            )


viewDiscarded : SaveState -> User -> List Opportunity -> Html Msg
viewDiscarded state user items =
    if List.isEmpty items then
        Html.p [ Attr.class "rounded-lg bg-stone-50 p-6 text-center text-base text-stone-500" ]
            [ Html.text "No hay elementos descartados en este filtro." ]

    else
        Html.ul [ Attr.class "divide-y divide-stone-200 rounded-lg border border-stone-200 px-4" ]
            (items
                |> List.sortBy (\item -> ( item.updatedAt, item.id ))
                |> List.reverse
                |> List.map
                    (\item ->
                        Html.li [ Attr.class "space-y-2 py-4" ]
                            [ Html.div [ Attr.class "flex flex-wrap items-center gap-2" ]
                                [ Html.h3 [ Attr.class "break-words font-medium text-stone-800" ] [ Html.text item.fields.title ]
                                , Html.span [ Attr.class "rounded-full bg-stone-100 px-2 py-1 text-sm text-stone-600" ] [ Html.text "Descartado" ]
                                ]
                            , Html.p [ Attr.class "text-sm text-stone-500" ]
                                [ Html.text (Domain.kindLabel item.fields.kind ++ " · " ++ Domain.categoryLabel item.fields.category) ]
                            , Html.time [ Attr.datetime item.updatedAt, Attr.class "block text-sm text-stone-500" ]
                                [ Html.text ("Descartado el " ++ (String.left 19 item.updatedAt |> String.replace "T" " ") ++ " UTC") ]
                            , button state (Restore (Domain.ref item)) "Volver a vigentes" secondary
                            , if user == UserOne then
                                button state (AskPurge (Domain.ref item)) "Borrar definitivamente" "text-base text-red-700 underline"

                              else
                                Html.text ""
                            ]
                    )
            )


viewMap : SaveState -> User -> List Opportunity -> Maybe String -> Model -> Html Msg
viewMap state user items opportunityFilter model =
    Html.div [ Attr.class "min-w-0" ]
        [ Html.p [ Attr.class "mb-2 text-sm text-stone-600" ] [ Html.text "Beneficio potencial ↑ · 5: mayor potencial" ]
        , Html.div [ Attr.class "overflow-x-auto pb-4" ]
            [ Html.div [ Attr.class "grid min-w-[840px] grid-cols-[1.5rem_minmax(0,1fr)]" ]
                [ Html.div [ Attr.class "grid grid-rows-5 items-center text-sm text-stone-500", Attr.style "height" (mapHeight items) ]
                    (List.map (\number -> Html.span [] [ Html.text (String.fromInt number) ]) [ 5, 4, 3, 2, 1 ])
                , Html.div
                    ([ Attr.id plotId
                     , Attr.class "relative rounded-lg bg-stone-50"
                     , Attr.style "height" (mapHeight items)
                     , Attr.attribute "role" "group"
                     , Attr.attribute "aria-label" "Mapa. Facilidad horizontal del 1 al 5; potencial vertical del 1 al 5."
                     ]
                        ++ mapEvents state
                    )
                    (Html.div [ Attr.class "pointer-events-none absolute inset-0 grid grid-cols-5 grid-rows-5 overflow-hidden rounded-lg border-l border-t border-stone-200", Attr.attribute "aria-hidden" "true" ]
                        (List.range 0 24
                            |> List.map
                                (\index ->
                                    Html.div
                                        [ Attr.class
                                            (if index < 5 && modBy 5 index >= 3 then
                                                "border-b border-r border-stone-200 bg-emerald-50"

                                             else
                                                "border-b border-r border-stone-200"
                                            )
                                        ]
                                        []
                                )
                        )
                        :: (if List.isEmpty items then
                                [ Html.p [ Attr.class "pointer-events-none absolute inset-x-6 top-44 text-center text-base text-stone-500" ] [ Html.text "No hay elementos en este filtro. Añade uno o cambia los filtros." ] ]

                            else
                                List.map (viewLabel state user items opportunityFilter model) items
                           )
                    )
                , Html.div [] []
                , Html.div [ Attr.class "mt-2 grid grid-cols-5 text-center text-sm text-stone-500", Attr.attribute "aria-hidden" "true" ]
                    (List.range 1 5 |> List.map (\number -> Html.span [] [ Html.text (String.fromInt number) ]))
                ]
            ]
        , Html.div [ Attr.class "flex justify-between gap-3 text-sm text-stone-600" ]
            [ Html.span [] [ Html.text "1: difícil / indirecta" ]
            , Html.strong [] [ Html.text "Facilidad →" ]
            , Html.span [] [ Html.text "5: fácil / simple" ]
            ]
        , Html.p [ Attr.id "opportunity-map-help", Attr.class "mt-4 border-t border-stone-100 pt-3 text-sm leading-relaxed text-stone-500" ]
            [ Html.text "Selecciona un elemento para filtrar pendientes y resaltar sus trabajos. Posición = facilidad y potencial; color = cercanía. Las etiquetas se separan dentro de cada fila sin cambiar calificaciones. Arrastra para cambiar facilidad y potencial; salir cancela. Flechas: una celda. Mayús + flechas: ajuste fino. Cambia la cercanía en Editar. En pantallas pequeñas, desplaza el mapa horizontalmente." ]
        ]



-- One lane per label in a potential row prevents overlaps, even at identical scores.


rowSize : List Opportunity -> Float
rowSize items =
    List.range 1 5
        |> List.map (\level -> List.filter (\item -> Domain.rating item.fields.z == level) items |> List.length)
        |> List.maximum
        |> Maybe.withDefault 0
        |> (\count -> max 96 (toFloat count * 48 + 24))


mapHeight : List Opportunity -> String
mapHeight items =
    String.fromFloat (rowSize items * 5) ++ "px"


labelTop : List Opportunity -> Opportunity -> Placement -> Float
labelTop items item point =
    let
        peers =
            List.filter (\other -> other.fields.z == item.fields.z) items
                |> List.sortBy (\other -> ( other.dy, Domain.rating other.fields.x, other.id ))

        index =
            peers |> List.indexedMap Tuple.pair |> List.filter (\( _, other ) -> other.id == item.id) |> List.head |> Maybe.map Tuple.first |> Maybe.withDefault 0

        lane =
            (toFloat index + 0.5) / toFloat (max 1 (List.length peers))
    in
    (5 - toFloat (Domain.rating point.y) + lane + point.dy * 12 / rowSize items) * 20


viewLabel : SaveState -> User -> List Opportunity -> Maybe String -> Model -> Opportunity -> Html Msg
viewLabel state user items opportunityFilter model item =
    let
        point =
            case model.drag of
                Moving drag bounds ->
                    if drag.ref.id == item.id && moved drag then
                        dragPlacement drag bounds

                    else
                        placement item

                _ ->
                    placement item

        description =
            item.fields.title ++ ". " ++ Domain.kindLabel item.fields.kind ++ ". " ++ Domain.categoryLabel item.fields.category ++ ". Facilidad " ++ String.fromInt (Domain.rating item.fields.x) ++ ", cercanía " ++ String.fromInt (Domain.rating item.fields.y) ++ ", potencial " ++ String.fromInt (Domain.rating item.fields.z) ++ " de 5."

        color =
            if Domain.rating item.fields.y == 5 then
                "map-critical"

            else if Domain.rating item.fields.y >= 3 then
                "map-near"

            else
                "map-time"

        selected =
            opportunityFilter == Just item.id
    in
    Html.div
        [ Attr.class "absolute z-10 -translate-x-1/2 -translate-y-1/2 hover:z-20 focus-within:z-20"
        , Attr.style "left" ("clamp(110px, " ++ percent ((toFloat (Domain.rating point.x) - 0.5 + point.dx) * 20) ++ ", calc(100% - 134px))")
        , Attr.style "top" (percent (labelTop items item point))
        , Attr.style "width" "200px"
        , Attr.style "height" "32px"
        ]
        [ Html.button
            ([ Attr.type_ "button"
             , Attr.disabled (state == Saving)
             , Attr.class
                ("relative h-full w-full cursor-grab rounded-md border-2 px-2 text-sm focus:outline-none focus:ring-4 focus:ring-emerald-200 disabled:cursor-wait "
                    ++ color
                    ++ (if selected then
                            " ring-2 ring-stone-800 ring-offset-2"

                        else
                            ""
                       )
                )
             , Attr.attribute "aria-pressed"
                (if selected then
                    "true"

                 else
                    "false"
                )
             , Attr.style "touch-action" "none"
             , Attr.style "user-select" "none"
             , Attr.style "border-style"
                (if item.fields.proposed then
                    "dashed"

                 else
                    "solid"
                )
             , Attr.title description
             , Attr.attribute "aria-label"
                (description
                    ++ (if item.fields.proposed then
                            " Por validar."

                        else
                            ""
                       )
                    ++ (if item.review == NeedsReview user then
                            " Pendiente de tu revisión."

                        else
                            ""
                       )
                )
             , Attr.attribute "aria-describedby" "opportunity-map-help"
             , Events.onClick (Select item.id)
             ]
                ++ (if state == Ready then
                        [ Events.on "pointerdown" (startDecoder item.id)
                        , Events.custom "keydown" (keyEvent (moveDecoder item.id))
                        ]

                    else
                        []
                   )
            )
            [ Html.span [ Attr.class "block truncate" ] [ Html.text item.fields.title ]
            , Html.span [ Attr.class "pointer-events-none absolute -right-1 -top-1" ]
                [ reviewBadge user item.review ]
            ]
        , completionControl state user item
        ]


completionControl : SaveState -> User -> Opportunity -> Html Msg
completionControl state user item =
    let
        label =
            if user == UserTwo then
                "Sugerir completado de «" ++ item.fields.title ++ "» a Rolo"

            else if Domain.completionSuggested item then
                "Dot sugiere completar «" ++ item.fields.title ++ "»"

            else
                "Dot aún no sugiere completar «" ++ item.fields.title ++ "»"

        controlId =
            "opportunity-completion-" ++ item.id
    in
    -- Keep the checkbox beside the button; its events never select or drag the bubble.
    Html.label
        [ Attr.for controlId
        , Attr.title label
        , Attr.class "absolute left-full top-1/2 ml-0.5 inline-flex -translate-y-1/2 items-center rounded bg-white/90 p-1"
        , Events.stopPropagationOn "pointerdown" (Decode.succeed ( Ignore, True ))
        , Events.stopPropagationOn "pointerup" (Decode.succeed ( Ignore, True ))
        , Events.stopPropagationOn "click" (Decode.succeed ( Ignore, True ))
        ]
        [ Html.input
            [ Attr.id controlId
            , Attr.type_ "checkbox"
            , Attr.checked (Domain.completionSuggested item)
            , Attr.disabled (state == Saving || user /= UserTwo)
            , Attr.class "h-[10px] w-[10px] accent-emerald-700"
            , Attr.attribute "aria-label" label
            , Events.custom "click"
                (Decode.succeed
                    { message =
                        Suggest (Domain.ref item)
                            (if Domain.completionSuggested item then
                                NoCompletionProposal

                             else
                                CompletionProposed
                            )
                    , stopPropagation = True
                    , preventDefault = True
                    }
                )
            ]
            []
        , Html.span [ Attr.class "sr-only" ] [ Html.text label ]
        ]


percent : Float -> String
percent value =
    String.fromFloat value ++ "%"


viewPanel : SaveState -> User -> Board -> Panel -> Html Msg
viewPanel state user board panel =
    case panel of
        Closed ->
            Html.text ""

        Editor target fields ->
            panelFrame state
                (case target of
                    New ->
                        "Nuevo elemento"

                    Existing _ ->
                        "Editar elemento"
                )
                [ viewEditor state fields ]

        Detail id ->
            panelFrame state "Detalle" [ viewDetail state user board id ]

        Confirmation action reference ->
            panelFrame state
                (case action of
                    Complete ->
                        "Completar elemento"

                    PermanentlyDelete ->
                        "Borrar definitivamente"
                )
                [ viewConfirmation state user board action reference ]


viewConfirmation : SaveState -> User -> Board -> Action -> Ref -> Html Msg
viewConfirmation state user board action reference =
    case Dict.get reference.id board.opportunities of
        Nothing ->
            Html.p [ Attr.class "text-base text-stone-600" ] [ Html.text "Este elemento ya no está disponible." ]

        Just item ->
            if user /= UserOne then
                Html.p [ Attr.class "text-base text-stone-600" ] [ Html.text "Solo Rolo puede completar o borrar definitivamente un elemento." ]

            else if Domain.ref item /= reference || not (actionAvailable action item) then
                Html.div [ Attr.class "space-y-3", Attr.attribute "role" "alert" ]
                    [ Html.p [ Attr.class "text-base text-stone-600" ] [ Html.text "El elemento cambió. Revisa la versión actual antes de volver a confirmar." ]
                    , button state CancelAction "Volver al detalle" secondary
                    ]

            else
                Html.div [ Attr.class "space-y-4" ]
                    [ Html.p [ Attr.class "break-words font-semibold text-stone-900" ] [ Html.text item.fields.title ]
                    , Html.p [ Attr.class "text-base text-stone-600" ]
                        [ Html.text
                            (case action of
                                Complete ->
                                    "Se retirará del mapa y quedará disponible en Completados, con todos sus datos."

                                PermanentlyDelete ->
                                    "Se eliminará definitivamente este elemento y sus datos. Esta acción no se puede deshacer."
                            )
                        ]
                    , Html.div [ Attr.class "flex flex-wrap gap-3" ]
                        [ case action of
                            Complete ->
                                button state ConfirmAction "Confirmar completado" primary

                            PermanentlyDelete ->
                                button state ConfirmAction "Borrar definitivamente" "rounded-lg bg-red-700 px-4 py-2 text-base font-medium text-white hover:bg-red-800"
                        , button state CancelAction "Cancelar" secondary
                        ]
                    ]


panelFrame : SaveState -> String -> List (Html Msg) -> Html Msg
panelFrame state title content =
    Html.aside [ Attr.class "min-w-0 rounded-xl border border-stone-200 bg-stone-50 p-4", Attr.attribute "aria-label" title ]
        (Html.div [ Attr.class "mb-4 flex items-center justify-between gap-3" ]
            [ Html.h3 [ Attr.class "font-semibold text-stone-900" ] [ Html.text title ]
            , button state Close "Cerrar" "text-sm text-stone-600 underline"
            ]
            :: content
        )


canAdd : Model -> Bool
canAdd model =
    case model.panel of
        Editor _ _ ->
            False

        Confirmation _ _ ->
            False

        _ ->
            model.drag == Still


viewEditor : SaveState -> OpportunityFields -> Html Msg
viewEditor state fields =
    Html.form [ Events.onSubmit Save, Attr.class "space-y-4" ]
        [ field "Nombre corto"
            (Html.input [ Attr.id "opportunity-title", Attr.required True, Attr.maxlength 80, Attr.value fields.title, Attr.disabled (state == Saving), Attr.class inputClass, Events.onInput (SetText Title) ] [])
        , field "Tipo"
            (choice state
                (kindValue fields.kind)
                (\value ->
                    SetKind
                        (if value == "responsibility" then
                            Responsibility

                         else
                            OpportunityKind
                        )
                )
                [ ( "opportunity", "Oportunidad" ), ( "responsibility", "Responsabilidad" ) ]
            )
        , field "Categoría"
            (choice state
                (Domain.categoryLabel fields.category)
                (\value ->
                    SetCategory
                        (if value == "Contratista" then
                            Contractor

                         else
                            Ventex
                        )
                )
                [ ( "Ventex", "Ventex" ), ( "Contratista", "Contratista" ) ]
            )
        , Html.div [ Attr.class "grid grid-cols-3 gap-2" ]
            [ ratingInput state Ease "Facilidad" fields.x
            , ratingInput state Nearness "Cercanía" fields.y
            , ratingInput state Potential "Potencial" fields.z
            ]
        , Html.label [ Attr.class "flex items-start gap-2 text-base text-stone-700" ]
            [ Html.input
                [ Attr.type_ "checkbox"
                , Attr.checked fields.proposed
                , Attr.disabled (state == Saving)
                , Events.onCheck
                    (\checked ->
                        SetValidation
                            (if checked then
                                Proposed

                             else
                                Validated
                            )
                    )
                ]
                []
            , Html.span [] [ Html.text "Por validar", Html.small [ Attr.class "block text-sm text-stone-500" ] [ Html.text "Valor sugerido; no es una comisión confirmada." ] ]
            ]
        , field "Notas (opcional)"
            (Html.textarea [ Attr.rows 4, Attr.maxlength 2000, Attr.value fields.notes, Attr.disabled (state == Saving), Attr.class inputClass, Events.onInput (SetText Notes) ] [])
        , field "Fuente o enlace (opcional)"
            (Html.input [ Attr.type_ "url", Attr.maxlength 2000, Attr.value fields.source, Attr.disabled (state == Saving), Attr.placeholder "https://…", Attr.class inputClass, Events.onInput (SetText Source) ] [])
        , Html.div [ Attr.class "flex gap-2" ]
            [ Html.button [ Attr.type_ "submit", Attr.disabled (state == Saving || String.isEmpty (String.trim fields.title)), Attr.class primary ]
                [ Html.text
                    (if state == Saving then
                        "Guardando…"

                     else
                        "Guardar"
                    )
                ]
            , button state Close "Cancelar" secondary
            ]
        ]


viewDetail : SaveState -> User -> Board -> String -> Html Msg
viewDetail state user board id =
    case Dict.get id board.opportunities of
        Nothing ->
            Html.p [ Attr.class "text-base text-stone-500" ] [ Html.text "Este elemento ya no está disponible." ]

        Just item ->
            Html.div [ Attr.class "space-y-4" ]
                [ Html.p [ Attr.class "text-sm text-stone-500" ] [ Html.text (Domain.kindLabel item.fields.kind ++ " · " ++ Domain.categoryLabel item.fields.category) ]
                , Html.h4 [ Attr.class "break-words text-lg font-semibold text-stone-900" ]
                    [ Html.text item.fields.title
                    , Html.text " "
                    , if Domain.opportunityActive item then
                        reviewBadge user item.review

                      else
                        Html.text ""
                    ]
                , Html.dl [ Attr.class "grid grid-cols-3 gap-2 rounded-lg bg-white p-3 text-center" ]
                    [ score "Facilidad" item.fields.x, score "Cercanía" item.fields.y, score "Potencial" item.fields.z ]
                , Html.p [ Attr.class "whitespace-pre-wrap break-words text-base leading-relaxed text-stone-600" ] [ Html.text item.fields.notes ]
                , sourceLink item.fields.source
                , detailActions state user item
                ]


detailActions : SaveState -> User -> Opportunity -> Html Msg
detailActions state user item =
    if item.location == Domain.InBox then
        Html.p [ Attr.class "text-base text-stone-600" ] [ Html.text "En Box. Reactiva el elemento desde Box para continuar." ]

    else if Domain.opportunityComplete item then
        Html.div [ Attr.class "space-y-3" ]
            [ Html.p [ Attr.class "font-medium text-emerald-700" ] [ Html.text "Completado" ]
            , if user == UserOne then
                button state (AskPurge (Domain.ref item)) "Borrar definitivamente" "text-base text-red-700 underline"

              else
                Html.text ""
            ]

    else if Domain.opportunityDiscarded item then
        Html.div [ Attr.class "space-y-3" ]
            [ Html.p [ Attr.class "text-base text-stone-600" ] [ Html.text "Descartado" ]
            , button state (Restore (Domain.ref item)) "Volver a vigentes" secondary
            , if user == UserOne then
                button state (AskPurge (Domain.ref item)) "Borrar definitivamente" "text-base text-red-700 underline"

              else
                Html.text ""
            ]

    else
        Html.div [ Attr.class "space-y-4" ]
            [ viewReview state user item
            , button state (Edit item.id) "Editar calificaciones y datos" (primary ++ " w-full")
            , button state (SendBox (Domain.ref item)) "▣ Mover a Box" secondary
            , if Domain.completionSuggested item then
                Html.p [ Attr.class "text-base font-medium text-emerald-700" ] [ Html.text "Dot sugiere completar este elemento." ]

              else
                Html.text ""
            , if user == UserOne then
                button state (AskComplete (Domain.ref item)) "Completar" secondary

              else
                Html.text ""
            , if item.review == NeedsReview user then
                Html.text ""

              else
                button state (Discard (Domain.ref item)) "Descartar" "text-base text-red-700 underline"
            ]


reviewBadge : User -> Review -> Html msg
reviewBadge user review =
    if review == NeedsReview user then
        Html.span
            [ Attr.class "inline-flex h-5 w-5 items-center justify-center rounded-full bg-amber-600 text-sm font-bold text-white"
            , Attr.title "Pendiente de tu revisión"
            , Attr.attribute "role" "img"
            , Attr.attribute "aria-label" "Pendiente de tu revisión"
            ]
            [ Html.text "!" ]

    else
        Html.text ""


viewReview : SaveState -> User -> Opportunity -> Html Msg
viewReview state user item =
    case item.review of
        NeedsReview reviewer ->
            if reviewer == user then
                Html.div [ Attr.class "flex flex-wrap items-center gap-3" ]
                    [ button state (Confirm (Domain.ref item)) "Confirmar elemento" primary
                    , button state (Discard (Domain.ref item)) "Descartar" "text-base text-red-700 underline"
                    ]

            else
                Html.p [ Attr.class "text-sm text-stone-600" ] [ Html.text "Pendiente de revisión del otro usuario." ]

        Reviewed ->
            if item.fields.proposed then
                button state (Validate (Domain.ref item)) "✓ Validar elemento" "w-full rounded-lg border border-emerald-300 bg-emerald-50 px-3 py-2 text-base text-emerald-800"

            else
                Html.p [ Attr.class "text-sm text-emerald-700" ] [ Html.text "Validado" ]


sourceLink : String -> Html msg
sourceLink source =
    if source == "" then
        Html.text ""

    else
        case Url.fromString source of
            Just url ->
                Html.a [ Attr.href (Url.toString url), Attr.target "_blank", Attr.rel "noopener noreferrer", Attr.class "block text-base text-emerald-800 underline" ] [ Html.text "Ver correo o fuente ↗" ]

            Nothing ->
                Html.p [ Attr.class "break-words text-base text-stone-600" ] [ Html.text source ]


score : String -> Rating -> Html msg
score label rating =
    Html.div []
        [ Html.dt [ Attr.class "text-sm text-stone-500" ] [ Html.text label ]
        , Html.dd [ Attr.class "mt-1 text-xl text-stone-800" ] [ Html.text (String.fromInt (Domain.rating rating) ++ "/5") ]
        ]


viewUndo : SaveState -> Board -> Maybe String -> Html Msg
viewUndo state board maybeId =
    case maybeId |> Maybe.andThen (\id -> Dict.get id board.opportunities) of
        Just item ->
            if Domain.opportunityDiscarded item then
                Html.div [ Attr.class "mb-4 flex flex-wrap items-center gap-3 rounded-lg bg-emerald-50 p-3 text-base text-emerald-900", Attr.attribute "role" "status" ]
                    [ Html.span [] [ Html.text ("«" ++ item.fields.title ++ "» descartado.") ]
                    , button state (Restore (Domain.ref item)) "Deshacer" "font-semibold underline"
                    , button state DismissUndo "Cerrar aviso" "ml-auto text-sm underline"
                    ]

            else
                Html.text ""

        Nothing ->
            Html.text ""


viewError : Maybe String -> Html msg
viewError error =
    case error of
        Just message ->
            Html.p [ Attr.class "mb-4 rounded-lg border border-red-200 bg-red-50 p-3 text-base text-red-800", Attr.attribute "role" "alert" ] [ Html.text message ]

        Nothing ->
            Html.text ""


filterButtons : String -> a -> (a -> Msg) -> List ( a, String ) -> Html Msg
filterButtons label selected toMsg options =
    Html.div [ Attr.class "flex flex-wrap gap-1 rounded-lg bg-stone-100 p-1", Attr.attribute "role" "group", Attr.attribute "aria-label" label ]
        (List.map
            (\( value, title ) ->
                Html.button
                    [ Attr.type_ "button"
                    , Events.onClick (toMsg value)
                    , Attr.attribute "aria-pressed"
                        (if selected == value then
                            "true"

                         else
                            "false"
                        )
                    , Attr.class
                        (if selected == value then
                            "rounded-md bg-white px-3 py-2 text-sm font-semibold text-emerald-800 shadow-sm"

                         else
                            "rounded-md px-3 py-2 text-sm text-stone-600 hover:bg-white"
                        )
                    ]
                    [ Html.text title ]
            )
            options
        )


button : SaveState -> Msg -> String -> String -> Html Msg
button state msg label classes =
    Html.button [ Attr.type_ "button", Attr.disabled (state == Saving), Events.onClick msg, Attr.class (classes ++ " disabled:cursor-wait disabled:opacity-50") ] [ Html.text label ]


field : String -> Html msg -> Html msg
field label input =
    Html.label [ Attr.class "block text-base text-stone-700" ] [ Html.span [ Attr.class "mb-1 block font-medium" ] [ Html.text label ], input ]


choice : SaveState -> String -> (String -> Msg) -> List ( String, String ) -> Html Msg
choice state current toMsg options =
    Html.select [ Attr.value current, Attr.disabled (state == Saving), Attr.class inputClass, Events.onInput toMsg ]
        (List.map (\( value, label ) -> Html.option [ Attr.value value, Attr.selected (current == value) ] [ Html.text label ]) options)


ratingInput : SaveState -> Axis -> String -> Rating -> Html Msg
ratingInput state axis label rating =
    field label
        (choice state
            (String.fromInt (Domain.rating rating))
            (\value -> SetRating axis (String.toInt value |> Maybe.withDefault 3 |> Domain.fromRating))
            (List.range 1 5 |> List.map (\number -> ( String.fromInt number, String.fromInt number )))
        )


kindValue : Kind -> String
kindValue kind =
    case kind of
        OpportunityKind ->
            "opportunity"

        Responsibility ->
            "responsibility"


inputClass : String
inputClass =
    "w-full rounded-lg border border-stone-300 bg-white px-3 py-2 text-base text-stone-900 focus:border-emerald-600 focus:outline-none focus:ring-1 focus:ring-emerald-600 disabled:opacity-60"


primary : String
primary =
    "rounded-lg bg-emerald-800 px-4 py-2 text-base font-medium text-white hover:bg-emerald-900 disabled:opacity-50"


secondary : String
secondary =
    "rounded-lg border border-stone-300 bg-white px-3 py-2 text-base text-stone-700 hover:bg-stone-100"


pointDecoder : Decode.Decoder Point
pointDecoder =
    Decode.map2 Point (Decode.field "pageX" Decode.float) (Decode.field "pageY" Decode.float)


startDecoder : String -> Decode.Decoder Msg
startDecoder id =
    Decode.field "button" Decode.int
        |> Decode.andThen
            (\buttonNumber ->
                if buttonNumber == 0 then
                    Decode.map2 (StartDrag id) (Decode.field "pointerId" Decode.int) pointDecoder

                else
                    Decode.fail "Only the primary pointer starts a drag."
            )


mapEvents : SaveState -> List (Html.Attribute Msg)
mapEvents state =
    case state of
        Saving ->
            []

        Ready ->
            [ Events.on "pointermove" (Decode.map2 MovePointer (Decode.field "pointerId" Decode.int) pointDecoder)
            , Events.on "pointerup" (Decode.map2 EndDrag (Decode.field "pointerId" Decode.int) pointDecoder)
            , Events.on "pointercancel" (Decode.succeed CancelDrag)
            , Events.on "pointerleave" (Decode.succeed CancelDrag)
            ]


keyEvent : Decode.Decoder Msg -> Decode.Decoder { message : Msg, stopPropagation : Bool, preventDefault : Bool }
keyEvent decoder =
    Decode.map (\msg -> { message = msg, stopPropagation = True, preventDefault = True }) decoder


escapeDecoder : Decode.Decoder Msg
escapeDecoder =
    Decode.field "key" Decode.string
        |> Decode.andThen
            (\key ->
                if key == "Escape" then
                    Decode.succeed Escape

                else
                    Decode.fail "Not Escape."
            )


moveDecoder : String -> Decode.Decoder Msg
moveDecoder id =
    Decode.map2 Tuple.pair (Decode.field "key" Decode.string) (Decode.field "shiftKey" Decode.bool)
        |> Decode.andThen
            (\( key, shifted ) ->
                let
                    step =
                        if shifted then
                            Fine

                        else
                            Cell

                    direction =
                        case key of
                            "ArrowLeft" ->
                                Just Left

                            "ArrowRight" ->
                                Just Right

                            "ArrowUp" ->
                                Just Up

                            "ArrowDown" ->
                                Just Down

                            _ ->
                                Nothing
                in
                case direction of
                    Just value ->
                        Decode.succeed (MoveKey id value step)

                    Nothing ->
                        Decode.fail "Not an arrow key."
            )
