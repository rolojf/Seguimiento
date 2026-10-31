module Dashboard exposing (Model, Msg, Section(..), init, initCmd, isLocal, isModal, isReview, isWaiting, notice, open, reconcile, settle, subscriptions, update, view)

import DeepWork
import Dict
import Domain exposing (Board, Change, SaveState(..), User)
import Html exposing (Html)
import Html.Attributes as A
import Html.Events as E
import Json.Encode as Encode
import Opportunities
import Pending
import Processes


type Section
    = MapSection
    | ProcessSection
    | PendingSection
    | WorkSection


type alias Model =
    { opportunities : Opportunities.Model
    , processes : Processes.Model
    , pending : Pending.Model
    , active : Maybe Section
    , message : Maybe (Result String String)
    , openSection : Maybe Section
    , deepWork : DeepWork.Model
    , opportunityFilter : Maybe String
    }


type Msg
    = OpportunityMsg Opportunities.Msg
    | ProcessMsg Processes.Msg
    | PendingMsg Pending.Msg
    | WorkMsg DeepWork.Msg
    | ToggleSection Section
    | OpenSection Section
    | ClearFilters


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
    , openSection = Nothing
    , deepWork = DeepWork.init
    , opportunityFilter = Nothing
    }


initCmd : Cmd Msg
initCmd =
    Cmd.map WorkMsg DeepWork.initCmd


isModal : Model -> Bool
isModal model =
    Processes.isModal model.processes || DeepWork.isModal model.deepWork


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

        _ ->
            False


subscriptions : Model -> Sub Msg
subscriptions model =
    Sub.batch
        [ Sub.map ProcessMsg (Processes.subscriptions model.processes)
        , Sub.map PendingMsg (Pending.subscriptions model.pending)
        , Sub.map WorkMsg (DeepWork.subscriptions model.deepWork)
        ]


update : User -> Msg -> Board -> Model -> ( Model, Cmd Msg, Maybe Change )
update user msg board model =
    case msg of
        ClearFilters ->
            ( { model | opportunityFilter = Nothing }, Cmd.none, Nothing )

        OpenSection section ->
            ( { model | openSection = Just section }, Cmd.none, Nothing )

        ToggleSection section ->
            ( { model
                | openSection =
                    if model.openSection == Just section then
                        Nothing

                    else
                        Just section
              }
            , Cmd.none
            , Nothing
            )

        WorkMsg action ->
            let
                ( section, cmd, change ) =
                    DeepWork.update user action board model.deepWork
            in
            ( markActive WorkSection change { model | deepWork = section }
            , Cmd.map WorkMsg cmd
            , change
            )

        OpportunityMsg action ->
            let
                ( section, cmd, change ) =
                    Opportunities.update action board model.opportunities

                selected =
                    Opportunities.selection action model.opportunities
                        |> Maybe.andThen (\id -> Dict.get id board.opportunities)

                opportunityFilter =
                    case selected of
                        Just item ->
                            Just item.id

                        Nothing ->
                            model.opportunityFilter
            in
            ( markActive MapSection change (openFor MapSection (Opportunities.isAdd action) { model | opportunities = section, opportunityFilter = opportunityFilter })
            , Cmd.map OpportunityMsg cmd
            , change
            )

        ProcessMsg action ->
            let
                ( section, cmd, change ) =
                    Processes.update action board model.processes
            in
            ( markActive ProcessSection change (openFor ProcessSection (Processes.isAdd action) { model | processes = section }), Cmd.map ProcessMsg cmd, change )

        PendingMsg action ->
            let
                ( section, cmd, change ) =
                    Pending.update user action board model.pending
            in
            ( markActive PendingSection change (openFor PendingSection (Pending.isAdd action) { model | pending = section }), Cmd.map PendingMsg cmd, change )



-- Shared snapshots may delete the selected item without a local interaction.


reconcile : Board -> Model -> Model
reconcile board model =
    { model
        | opportunityFilter =
            model.opportunityFilter
                |> Maybe.andThen (\id -> Dict.get id board.opportunities)
                |> Maybe.map .id
    }


openFor : Section -> Bool -> Model -> Model
openFor section adding model =
    if adding then
        { model | openSection = Just section }

    else
        model


markActive : Section -> Maybe Change -> Model -> Model
markActive section change model =
    case change of
        Just _ ->
            { model | active = Just section, message = Just (Ok "Guardando…") }

        Nothing ->
            model


settle : Result String () -> Model -> Model
settle result model =
    let
        updated =
            case model.active of
                Just MapSection ->
                    { model | opportunities = Opportunities.settle result model.opportunities }

                Just ProcessSection ->
                    { model | processes = Processes.settle result model.processes }

                Just PendingSection ->
                    { model | pending = Pending.settle result model.pending }

                Just WorkSection ->
                    { model | deepWork = DeepWork.settle result model.deepWork }

                Nothing ->
                    model
    in
    { updated | active = Nothing, message = Just (Result.map (\_ -> "Cambio guardado") result) }


notice : Result String String -> Model -> Model
notice message model =
    { model | message = Just message }


view : SaveState -> User -> Board -> Model -> Html Msg
view state user board model =
    let
        opportunityFilter =
            (reconcile board model).opportunityFilter

        sectionState =
            if isWaiting model then
                Saving

            else
                state
    in
    Html.main_
        [ A.class "mx-auto space-y-7 py-7"
        , A.classList
            [ ( "max-w-7xl px-4 sm:px-6", model.openSection /= Just WorkSection )
            , ( "px-2 sm:px-4", model.openSection == Just WorkSection )
            ]
        ]
        [ case model.message of
            Just (Err error) ->
                Html.p [ A.attribute "role" "alert", A.class "rounded-lg border border-red-200 bg-red-50 px-4 py-3 text-base text-red-800" ] [ Html.text error ]

            Just (Ok message) ->
                Html.p [ A.attribute "role" "status", A.class "text-base text-slate-600" ] [ Html.text message ]

            Nothing ->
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
        , viewFilter board opportunityFilter
        , accordion model
            MapSection
            "map"
            "Oportunidades y responsabilidades"
            "text-emerald-700"
            (isModal model)
            (Html.map OpportunityMsg (Opportunities.view sectionState user board opportunityFilter model.opportunities))
        , accordion model
            ProcessSection
            "process"
            "Procesos"
            "text-indigo-700"
            (DeepWork.isModal model.deepWork)
            (Html.map ProcessMsg (Processes.view sectionState user board model.processes))
        , accordion model
            PendingSection
            "pending"
            "Tareas y pendientes"
            "text-blue-700"
            (isModal model)
            (Html.map PendingMsg (Pending.view state user board opportunityFilter model.pending))
        , accordion model
            WorkSection
            "work"
            "Trabajo Profundo"
            "text-violet-700"
            (Processes.isModal model.processes)
            (Html.map WorkMsg (DeepWork.view sectionState user board opportunityFilter model.deepWork))
        , Html.footer [ A.class "pb-6 text-center text-base text-slate-500" ]
            [ Html.text "Los cambios se guardan en Lamdera y se comparten entre los dos usuarios." ]
        ]



-- Keep the active filter reachable when its source accordion is collapsed.


viewFilter : Board -> Maybe String -> Html Msg
viewFilter board opportunityFilter =
    case opportunityFilter |> Maybe.andThen (\id -> Dict.get id board.opportunities) of
        Just item ->
            Html.div [ A.class "flex flex-wrap items-center justify-between gap-3 rounded-xl border border-emerald-200 bg-emerald-50 px-4 py-3" ]
                [ Html.p [ A.class "min-w-0 break-words text-base text-emerald-900", A.attribute "role" "status" ]
                    [ Html.text "Filtro: "
                    , Html.strong [] [ Html.text item.fields.title ]
                    ]
                , Html.button
                    [ A.type_ "button"
                    , A.class "rounded-lg border border-emerald-300 bg-white px-3 py-2 text-base font-medium text-emerald-800 hover:bg-emerald-100 focus-visible:outline focus-visible:outline-2 focus-visible:outline-emerald-700"
                    , E.onClick ClearFilters
                    ]
                    [ Html.text "Quitar filtros" ]
                ]

        Nothing ->
            Html.text ""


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
    Html.section [ A.class "rounded-xl border border-slate-200 bg-white", A.property "inert" (Encode.bool inert) ]
        [ Html.h2 []
            [ Html.button
                [ A.id headingId
                , A.type_ "button"
                , A.disabled (isModal model)
                , A.class ("flex w-full items-center justify-between gap-3 p-5 text-left text-xl font-semibold " ++ color)
                , A.attribute "aria-expanded"
                    (if expanded then
                        "true"

                     else
                        "false"
                    )
                , A.attribute "aria-controls" contentId
                , E.onClick (ToggleSection section)
                ]
                [ Html.text title
                , Html.span [ A.attribute "aria-hidden" "true" ]
                    [ Html.text
                        (if expanded then
                            "−"

                         else
                            "+"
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
                    "px-1 pb-1 sm:px-2 sm:pb-2"

                 else
                    "p-3 pt-0 sm:p-5 sm:pt-0"
                )
            ]
            [ content ]
        ]



-- Shortcut entry points remain available when their section or draft is hidden.


shortcut : SaveState -> String -> Msg -> Html Msg
shortcut state key msg =
    Html.button [ A.id key, A.type_ "button", A.disabled (state == Saving), E.onClick msg ] []
