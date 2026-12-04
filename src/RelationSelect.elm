module RelationSelect exposing
    ( Config
    , Model
    , Msg
    , Option
    , close
    , init
    , isOpen
    , matchesSubsequence
    , optionsFromBoard
    , subscriptions
    , update
    , view
    )

import Browser.Dom as Dom
import Browser.Events
import Dict
import Domain exposing (Board, Category(..), Kind(..))
import Html exposing (Html)
import Html.Attributes as A
import Html.Events as E
import Json.Decode as Decode
import Task


type alias Option =
    { value : String, label : String, sortKey : String }


type alias Config msg =
    { id : String
    , toMsg : Msg -> msg
    , selected : String
    , placeholder : String
    , disabled : Bool
    , options : List Option
    , specialOptions : List Option
    }


type alias Model =
    { open : Bool, query : String, highlighted : Int, pendingFocus : Maybe String }


type Msg
    = Toggle String
    | Input String String
    | KeyDown String String
    | Choose String String
    | Hover Int
    | Close String
    | Blurred
    | FocusInput String
    | Focused


init : Model
init =
    { open = False, query = "", highlighted = 0, pendingFocus = Nothing }


subscriptions : Model -> Sub Msg
subscriptions model =
    case model.pendingFocus of
        Just targetId ->
            Browser.Events.onAnimationFrame (\_ -> FocusInput targetId)

        Nothing ->
            Sub.none


close : Model -> Model
close _ =
    init


isOpen : Model -> Bool
isOpen =
    .open


optionsFromBoard : Board -> Maybe String -> List Option
optionsFromBoard board selected =
    let
        opportunities =
            Dict.values board.opportunities
                |> List.filter (\item -> Domain.opportunityActive item || selected == Just ("opportunity:" ++ item.id))
                |> List.map
                    (\item ->
                        let
                            kind =
                                case item.fields.kind of
                                    OpportunityKind ->
                                        "Op"

                                    Responsibility ->
                                        "Resp"

                            category =
                                case item.fields.category of
                                    Ventex ->
                                        "Vtx"

                                    Contractor ->
                                        "Cont"

                                    Personal ->
                                        "Pers"
                        in
                        { value = "opportunity:" ++ item.id
                        , label = item.fields.title ++ " · " ++ kind ++ " · " ++ category
                        , sortKey = item.fields.title
                        }
                    )

        processes =
            Dict.values board.processes
                |> List.filter (\item -> item.status == Domain.ActiveProcess || selected == Just ("process:" ++ item.id))
                |> List.map
                    (\item ->
                        { value = "process:" ++ item.id
                        , label = item.fields.client ++ " · Proc"
                        , sortKey = item.fields.client
                        }
                    )
    in
    List.sortBy (\item -> ( normalize item.sortKey, normalize item.label, item.value )) (opportunities ++ processes)


normalize : String -> String
normalize value =
    String.trim value
        |> String.toLower
        |> String.map
            (\letter ->
                case letter of
                    'á' ->
                        'a'

                    'é' ->
                        'e'

                    'í' ->
                        'i'

                    'ó' ->
                        'o'

                    'ú' ->
                        'u'

                    'ü' ->
                        'u'

                    'ñ' ->
                        'n'

                    _ ->
                        letter
            )


matchesSubsequence : String -> String -> Bool
matchesSubsequence query candidate =
    let
        match wanted available =
            case ( wanted, available ) of
                ( [], _ ) ->
                    True

                ( _, [] ) ->
                    False

                ( letter :: remaining, next :: rest ) ->
                    match
                        (if letter == next then
                            remaining

                         else
                            wanted
                        )
                        rest
    in
    match (String.toList (normalize query)) (String.toList (normalize candidate))


visibleOptions : Model -> List Option -> List Option
visibleOptions model options =
    if model.query == "" then
        options

    else
        List.filter (\option -> option.sortKey /= "" && matchesSubsequence model.query option.label) options


update : List Option -> Msg -> Model -> ( Model, Cmd Msg, Maybe String )
update options msg model =
    let
        visible =
            visibleOptions model options

        local next =
            ( next, Cmd.none, Nothing )

        move id delta =
            let
                index =
                    clamp 0 (max 0 (List.length visible - 1)) (model.highlighted + delta)
            in
            ( { model | highlighted = index }, reveal id index, Nothing )

        select id value =
            ( close model, focus id, Just value )
    in
    case msg of
        Toggle id ->
            if model.open then
                local (close model)

            else
                -- Wait for the next animation frame so the filter input exists in the DOM before focusing.
                local { init | open = True, pendingFocus = Just (inputId id) }

        Input id query ->
            ( { model | query = query, highlighted = 0 }, reveal id 0, Nothing )

        KeyDown id key ->
            case key of
                "ArrowDown" ->
                    move id 1

                "ArrowUp" ->
                    move id -1

                "Enter" ->
                    case List.head (List.drop model.highlighted visible) of
                        Just option ->
                            select id option.value

                        Nothing ->
                            local model

                "Escape" ->
                    if model.query == "" then
                        ( close model, focus id, Nothing )

                    else
                        ( { model | query = "", highlighted = 0 }, reveal id 0, Nothing )

                _ ->
                    local model

        Choose id value ->
            select id value

        Hover index ->
            local { model | highlighted = index }

        Close id ->
            ( close model, focus id, Nothing )

        Blurred ->
            local (close model)

        FocusInput targetId ->
            ( { model | pendingFocus = Nothing }, focus targetId, Nothing )

        Focused ->
            local model


focus : String -> Cmd Msg
focus id =
    Dom.focus id |> Task.attempt (\_ -> Focused)


inputId : String -> String
inputId id =
    id ++ "-filter"


listId : String -> String
listId id =
    id ++ "-options"


optionId : String -> Int -> String
optionId id index =
    id ++ "-option-" ++ String.fromInt index


reveal : String -> Int -> Cmd Msg
reveal id index =
    let
        list =
            listId id
    in
    Task.map3
        (\scroll bounds item ->
            let
                top =
                    item.element.y - bounds.element.y + scroll.viewport.y

                bottom =
                    top + item.element.height
            in
            clamp (bottom - scroll.viewport.height) top scroll.viewport.y
        )
        (Dom.getViewportOf list)
        (Dom.getElement list)
        (Dom.getElement (optionId id index))
        |> Task.andThen (Dom.setViewportOf list 0)
        |> Task.attempt (\_ -> Focused)


view : Config msg -> Model -> Html msg
view config model =
    let
        options =
            config.specialOptions ++ config.options

        selected =
            options |> List.filter (\option -> option.value == config.selected) |> List.head

        visible =
            visibleOptions model options

        opened =
            model.open && not config.disabled

        bool value =
            if value then
                "true"

            else
                "false"

        keepFocus =
            E.preventDefaultOn "mousedown" (Decode.succeed ( config.toMsg Focused, True ))

        optionView index option =
            let
                highlighted =
                    index == model.highlighted
            in
            Html.li
                [ A.id (optionId config.id index)
                , A.attribute "role" "option"
                , A.attribute "aria-selected" (bool highlighted)
                , A.classList [ ( "is-highlighted", highlighted ) ]
                , E.onMouseOver (config.toMsg (Hover index))
                , keepFocus
                , E.onClick (config.toMsg (Choose config.id option.value))
                ]
                [ Html.text option.label ]
    in
    Html.div [ A.class "rel-select" ]
        (Html.button
            [ A.id config.id
            , A.class "rel-select-trigger"
            , A.type_ "button"
            , A.disabled config.disabled
            , A.attribute "aria-expanded" (bool opened)
            , A.attribute "aria-haspopup" "listbox"
            , E.onClick (config.toMsg (Toggle config.id))
            ]
            [ Html.span [] [ Html.text (Maybe.withDefault config.placeholder (Maybe.map .label selected)) ]
            , Html.span [ A.attribute "aria-hidden" "true" ] [ Html.text "▾" ]
            ]
            :: (if opened then
                    [ Html.div
                        [ A.class "rel-select-backdrop"
                        , keepFocus
                        , E.stopPropagationOn "click" (Decode.succeed ( config.toMsg (Close config.id), True ))
                        ]
                        []
                    , Html.div [ A.class "rel-select-popover" ]
                        [ Html.input
                            ([ A.id (inputId config.id)
                             , A.class "rel-select-input"
                             , A.type_ "text"
                             , A.attribute "role" "combobox"
                             , A.attribute "aria-label" "Filtrar relaciones"
                             , A.attribute "aria-autocomplete" "list"
                             , A.attribute "aria-expanded" "true"
                             , A.attribute "aria-controls" (listId config.id)
                             , A.placeholder "Filtrar (Esc limpia)…"
                             , A.value model.query
                             , E.onBlur (config.toMsg Blurred)
                             , E.onInput (config.toMsg << Input config.id)
                             , E.custom "keydown"
                                (Decode.field "key" Decode.string
                                    |> Decode.andThen
                                        (\key ->
                                            if List.member key [ "ArrowDown", "ArrowUp", "Enter", "Escape" ] then
                                                Decode.succeed
                                                    { message = config.toMsg (KeyDown config.id key)
                                                    , stopPropagation = True
                                                    , preventDefault = True
                                                    }

                                            else
                                                Decode.fail "Tecla de escritura"
                                        )
                                )
                             ]
                                ++ (if List.isEmpty visible then
                                        []

                                    else
                                        [ A.attribute "aria-activedescendant" (optionId config.id model.highlighted) ]
                                   )
                            )
                            []
                        , Html.ul [ A.id (listId config.id), A.attribute "role" "listbox", A.attribute "aria-label" "Relaciones", A.class "rel-select-list" ]
                            (List.indexedMap optionView visible)
                        , if List.isEmpty visible then
                            Html.p [ A.class "rel-select-empty", A.attribute "role" "status" ] [ Html.text "Sin coincidencias" ]

                          else
                            Html.text ""
                        ]
                    ]

                else
                    []
               )
        )
