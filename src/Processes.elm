module Processes exposing (Model, Msg, add, askComplete, init, isAdd, isEditing, isLocal, isModal, select, selection, settle, subscriptions, update, view, visibleIds)

import BoardStore
import Browser.Dom
import Browser.Events
import Dict
import Domain exposing (Board, Change(..), Owner(..), Process, ProcessFields, ProcessStatus(..), ProcessTemplate, ProcessTemplateFields, Ref, SaveState(..), Target(..), TemplateTask, User(..))
import Html exposing (Html, button, div, form, h2, h3, input, label, li, option, p, section, span, strong, text, textarea, ul)
import Html.Attributes as Attr exposing (attribute, checked, class, classList, disabled, for, id, maxlength, placeholder, required, rows, selected, tabindex, type_, value)
import Html.Events exposing (onCheck, onClick, onInput, onSubmit, preventDefaultOn)
import Html.Keyed as Keyed
import Json.Decode as Decode
import Json.Encode as Encode
import Task


type Model
    = Model
        { editor : Editor
        , error : String
        , filter : ProcessStatus
        , focus : Maybe String
        }



-- One closed editor state keeps process creation, templates and dialogs mutually exclusive.


type Editor
    = Browsing
    | Creating ProcessDraft
    | Templates TemplateView
    | Completing Ref String
    | Purging Ref String


type TemplateView
    = ListingTemplates
    | EditingTemplate TemplateDraft
    | DeletingTemplate Ref String


type alias ProcessDraft =
    { client : String
    , templateId : String
    , startDate : String
    , context : String
    }


type ProcessField
    = ClientField
    | TemplateField
    | StartDateField
    | ContextField


type alias TemplateDraft =
    { target : Target
    , name : String
    , tasks : List TemplateTask
    , nextStep : Int
    }


type Msg
    = AddProcess
    | Cancel
    | EditProcess ProcessField String
    | Create
    | SelectFilter ProcessStatus
    | SelectProcess String
    | AskComplete Ref String
    | AskPurge Ref String
    | OpenTemplates
    | CloseTemplates
    | AddTemplate
    | EditTemplate ProcessTemplate
    | BackToTemplates
    | TemplateName String
    | AddTemplateTask
    | RemoveTemplateTask String
    | MoveTemplateTask String Int
    | TemplateTaskTitle String String
    | TemplateTaskOwner String Owner
    | ToggleTemplateReq String String Bool
    | SaveTemplate
    | AskDeleteTemplate Ref String
    | ConfirmAction
    | CloseDialog
    | FocusAt String
    | FocusNext
    | FocusedElement


add : Msg
add =
    AddProcess


select : String -> Msg
select =
    SelectProcess


selection : Msg -> Model -> Maybe String
selection msg (Model state) =
    case ( msg, state.editor ) of
        ( SelectProcess processId, Browsing ) ->
            Just processId

        _ ->
            Nothing


askComplete : User -> Board -> String -> Maybe Msg
askComplete user board processId =
    if user /= UserOne then
        Nothing

    else
        Dict.get processId board.processes
            |> Maybe.andThen
                (\process ->
                    if process.status == ActiveProcess then
                        Just (AskComplete (Domain.ref process) process.fields.client)

                    else
                        Nothing
                )


isAdd : Msg -> Bool
isAdd msg =
    msg == AddProcess


isEditing : Model -> Bool
isEditing (Model state) =
    state.editor /= Browsing


isModal : Model -> Bool
isModal (Model state) =
    case state.editor of
        Completing _ _ ->
            True

        Purging _ _ ->
            True

        Templates (DeletingTemplate _ _) ->
            True

        _ ->
            False


isLocal : Msg -> Bool
isLocal msg =
    case msg of
        FocusedElement ->
            True

        FocusNext ->
            True

        FocusAt _ ->
            True

        SelectProcess _ ->
            True

        _ ->
            False


visibleIds : Board -> Model -> List String
visibleIds board (Model state) =
    sortedProcesses board state.filter |> List.map .id


sortedProcesses : Board -> ProcessStatus -> List Process
sortedProcesses board status =
    Dict.values board.processes
        |> List.filter (\process -> process.status == status)
        |> List.sortBy (\process -> ( process.fields.startDate, process.createdAt, process.id ))
        |> List.reverse


sortedTemplates : Board -> List ProcessTemplate
sortedTemplates board =
    Dict.values board.processTemplates
        |> List.sortBy (\template -> ( String.toLower template.name, template.id ))


init : Model
init =
    Model { editor = Browsing, error = "", filter = ActiveProcess, focus = Nothing }


subscriptions : Model -> Sub Msg
subscriptions ((Model state) as model) =
    Sub.batch
        [ if isModal model then
            Browser.Events.onKeyDown (escapeKey CloseDialog)

          else
            Sub.none
        , case state.focus of
            Just _ ->
                Browser.Events.onAnimationFrame (\_ -> FocusNext)

            Nothing ->
                Sub.none
        ]


update : User -> Msg -> Board -> Model -> ( Model, Cmd Msg, Maybe Change )
update user msg board ((Model state) as model) =
    case ( msg, state.editor ) of
        ( AddProcess, Browsing ) ->
            let
                defaultTemplateId =
                    sortedTemplates board |> List.head |> Maybe.map .id |> Maybe.withDefault ""
            in
            ( Model { state | editor = Creating { client = "", templateId = defaultTemplateId, startDate = "", context = "" }, error = "", filter = ActiveProcess, focus = Nothing }
            , focusOn "process-client"
            , Nothing
            )

        ( Cancel, Creating _ ) ->
            ( Model { state | editor = Browsing, error = "", focus = Nothing }, focusOn "process-add", Nothing )

        ( EditProcess field inputValue, Creating draft ) ->
            ( Model { state | editor = Creating (editProcessDraft field inputValue draft), error = "" }, Cmd.none, Nothing )

        ( Create, Creating draft ) ->
            case processFields draft of
                Ok fields ->
                    ( Model { state | error = "" }, Cmd.none, Just (CreateProcess fields) )

                Err message ->
                    ( Model { state | error = message }, Cmd.none, Nothing )

        ( SelectFilter filter, Browsing ) ->
            ( Model { state | filter = filter, error = "", focus = Nothing }, Cmd.none, Nothing )

        ( SelectProcess _, Browsing ) ->
            ( model, Cmd.none, Nothing )

        ( AskComplete processRef client, Browsing ) ->
            if user == UserOne then
                ( Model { state | editor = Completing processRef client, error = "", focus = Nothing }, focusOn "process-dialog-cancel", Nothing )

            else
                ( model, Cmd.none, Nothing )

        ( AskPurge processRef client, Browsing ) ->
            if user == UserOne then
                ( Model { state | editor = Purging processRef client, error = "", focus = Nothing }, focusOn "process-dialog-cancel", Nothing )

            else
                ( model, Cmd.none, Nothing )

        ( OpenTemplates, Browsing ) ->
            ( Model { state | editor = Templates ListingTemplates, error = "", focus = Nothing }, Cmd.none, Nothing )

        ( CloseTemplates, Templates ListingTemplates ) ->
            ( Model { state | editor = Browsing, error = "", focus = Nothing }, focusOn "process-templates", Nothing )

        ( AddTemplate, Templates ListingTemplates ) ->
            if user == UserOne then
                let
                    draft =
                        { target = New
                        , name = ""
                        , tasks = [ { id = "paso-1", title = "", owner = Rolando, requires = [] } ]
                        , nextStep = 2
                        }
                in
                ( Model { state | editor = Templates (EditingTemplate draft), error = "", focus = Nothing }, focusOn "template-name", Nothing )

            else
                ( model, Cmd.none, Nothing )

        ( EditTemplate template, Templates ListingTemplates ) ->
            if user == UserOne then
                let
                    draft =
                        { target = Existing (Domain.ref template)
                        , name = template.name
                        , tasks = template.tasks
                        , nextStep = List.length template.tasks + 1
                        }
                in
                ( Model { state | editor = Templates (EditingTemplate draft), error = "", focus = Nothing }, focusOn "template-name", Nothing )

            else
                ( model, Cmd.none, Nothing )

        ( BackToTemplates, Templates (EditingTemplate _) ) ->
            ( Model { state | editor = Templates ListingTemplates, error = "", focus = Nothing }, Cmd.none, Nothing )

        ( TemplateName value, Templates (EditingTemplate draft) ) ->
            ( Model { state | editor = Templates (EditingTemplate { draft | name = value }), error = "" }, Cmd.none, Nothing )

        ( AddTemplateTask, Templates (EditingTemplate draft) ) ->
            let
                ( stepId, nextStep ) =
                    freshStepId draft.nextStep draft.tasks

                newTask =
                    { id = stepId, title = "", owner = Rolando, requires = [] }

                updated =
                    { draft | tasks = draft.tasks ++ [ newTask ], nextStep = nextStep }
            in
            ( Model { state | editor = Templates (EditingTemplate updated), error = "" }, focusOn ("template-task-" ++ stepId), Nothing )

        ( RemoveTemplateTask taskId, Templates (EditingTemplate draft) ) ->
            let
                remaining =
                    draft.tasks
                        |> List.filter (\task -> task.id /= taskId)
                        |> List.map (\task -> { task | requires = List.filter ((/=) taskId) task.requires })
            in
            ( Model { state | editor = Templates (EditingTemplate { draft | tasks = remaining }), error = "" }, Cmd.none, Nothing )

        ( MoveTemplateTask taskId delta, Templates (EditingTemplate draft) ) ->
            ( Model { state | editor = Templates (EditingTemplate { draft | tasks = moveTask taskId delta draft.tasks }), error = "" }, Cmd.none, Nothing )

        ( TemplateTaskTitle taskId title, Templates (EditingTemplate draft) ) ->
            ( Model { state | editor = Templates (EditingTemplate { draft | tasks = mapTask taskId (\task -> { task | title = title }) draft.tasks }), error = "" }, Cmd.none, Nothing )

        ( TemplateTaskOwner taskId owner, Templates (EditingTemplate draft) ) ->
            ( Model { state | editor = Templates (EditingTemplate { draft | tasks = mapTask taskId (\task -> { task | owner = owner }) draft.tasks }), error = "" }, Cmd.none, Nothing )

        ( ToggleTemplateReq taskId reqId checkedVal, Templates (EditingTemplate draft) ) ->
            let
                updateReqs task =
                    { task
                        | requires =
                            if checkedVal then
                                if List.member reqId task.requires then
                                    task.requires

                                else
                                    task.requires ++ [ reqId ]

                            else
                                List.filter ((/=) reqId) task.requires
                    }
            in
            ( Model { state | editor = Templates (EditingTemplate { draft | tasks = mapTask taskId updateReqs draft.tasks }), error = "" }, Cmd.none, Nothing )

        ( SaveTemplate, Templates (EditingTemplate draft) ) ->
            let
                fields =
                    { name = String.trim draft.name, tasks = draft.tasks }
            in
            case BoardStore.validateTemplate fields of
                Ok () ->
                    ( Model { state | error = "" }, Cmd.none, Just (SaveProcessTemplate draft.target fields) )

                Err message ->
                    ( Model { state | error = message }, Cmd.none, Nothing )

        ( AskDeleteTemplate templateRef name, Templates ListingTemplates ) ->
            if user == UserOne then
                ( Model { state | editor = Templates (DeletingTemplate templateRef name), error = "", focus = Nothing }, focusOn "process-dialog-cancel", Nothing )

            else
                ( model, Cmd.none, Nothing )

        ( ConfirmAction, Completing processRef _ ) ->
            ( Model { state | error = "" }, focusOn "process-dialog", Just (CompleteProcess processRef) )

        ( ConfirmAction, Purging processRef _ ) ->
            ( Model { state | error = "" }, focusOn "process-dialog", Just (PurgeProcess processRef) )

        ( ConfirmAction, Templates (DeletingTemplate templateRef _) ) ->
            ( Model { state | error = "" }, focusOn "process-dialog", Just (DeleteProcessTemplate templateRef) )

        ( CloseDialog, _ ) ->
            case state.editor of
                Templates (DeletingTemplate _ _) ->
                    ( Model { state | editor = Templates ListingTemplates, error = "", focus = Nothing }, Cmd.none, Nothing )

                _ ->
                    if isModal model then
                        ( Model { state | editor = Browsing, error = "", focus = Nothing }, focusOn (returnFocus state.editor state.filter), Nothing )

                    else
                        ( model, Cmd.none, Nothing )

        ( FocusAt target, _ ) ->
            ( Model { state | focus = Nothing }, focusOn target, Nothing )

        ( FocusNext, _ ) ->
            ( Model { state | focus = Nothing }, Maybe.map focusOn state.focus |> Maybe.withDefault Cmd.none, Nothing )

        _ ->
            ( model, Cmd.none, Nothing )


settle : Result String () -> Model -> Model
settle result ((Model state) as model) =
    case result of
        Ok () ->
            case state.editor of
                Templates _ ->
                    Model { state | editor = Templates ListingTemplates, error = "", focus = Nothing }

                Completing _ _ ->
                    Model { state | editor = Browsing, error = "", filter = CompletedProcess, focus = Just (filterId CompletedProcess) }

                Purging _ _ ->
                    Model { state | editor = Browsing, error = "", focus = Just (filterId CompletedProcess) }

                Creating _ ->
                    Model { state | editor = Browsing, error = "", focus = Just "process-add" }

                Browsing ->
                    Model { state | error = "", focus = Nothing }

        Err error ->
            Model
                { state
                    | error = error
                    , focus =
                        if isModal model then
                            Just "process-dialog"

                        else
                            Nothing
                }


freshStepId : Int -> List TemplateTask -> ( String, Int )
freshStepId candidate existing =
    let
        stepId =
            "paso-" ++ String.fromInt candidate
    in
    if List.any (\task -> task.id == stepId) existing then
        freshStepId (candidate + 1) existing

    else
        ( stepId, candidate + 1 )


mapTask : String -> (TemplateTask -> TemplateTask) -> List TemplateTask -> List TemplateTask
mapTask taskId transform items =
    List.map
        (\task ->
            if task.id == taskId then
                transform task

            else
                task
        )
        items


moveTask : String -> Int -> List TemplateTask -> List TemplateTask
moveTask taskId delta items =
    let
        indexed =
            List.indexedMap Tuple.pair items

        currentIndex =
            indexed |> List.filter (\( _, task ) -> task.id == taskId) |> List.head |> Maybe.map Tuple.first
    in
    case currentIndex of
        Nothing ->
            items

        Just index ->
            let
                destination =
                    clamp 0 (List.length items - 1) (index + delta)

                targetTask =
                    items |> List.drop index |> List.head

                rest =
                    List.filter (\task -> task.id /= taskId) items
            in
            case targetTask of
                Nothing ->
                    items

                Just task ->
                    List.take destination rest ++ [ task ] ++ List.drop destination rest


focusOn : String -> Cmd Msg
focusOn target =
    Browser.Dom.focus target
        |> Task.onError (\_ -> Browser.Dom.focus "process-add")
        |> Task.attempt (\_ -> FocusedElement)


returnFocus : Editor -> ProcessStatus -> String
returnFocus editor filter =
    case editor of
        Completing processRef _ ->
            actionId processRef.id

        Purging processRef _ ->
            actionId processRef.id

        Creating _ ->
            "process-add"

        Templates _ ->
            "process-templates"

        Browsing ->
            filterId filter


editProcessDraft : ProcessField -> String -> ProcessDraft -> ProcessDraft
editProcessDraft field newValue draft =
    case field of
        ClientField ->
            { draft | client = newValue }

        TemplateField ->
            { draft | templateId = newValue }

        StartDateField ->
            { draft | startDate = newValue }

        ContextField ->
            { draft | context = newValue }


processFields : ProcessDraft -> Result String ProcessFields
processFields draft =
    let
        fields =
            { client = String.trim draft.client
            , templateId = String.trim draft.templateId
            , startDate = draft.startDate
            , context = String.trim draft.context
            }
    in
    BoardStore.validateProcess fields |> Result.map (\_ -> fields)


view : SaveState -> User -> Board -> Maybe String -> Maybe String -> Model -> Html Msg
view saving user board selectedProcess focusedItem ((Model state) as model) =
    let
        processes =
            sortedProcesses board state.filter

        locked =
            saving == Saving || state.editor /= Browsing
    in
    section [ id "procesos", attribute "aria-labelledby" "processes-title" ]
        [ div [ class "space-y-2.5", Attr.property "inert" (Encode.bool (isModal model)) ]
            [ div [ class "flex flex-wrap items-center justify-between gap-2" ]
                [ div [ class "flex flex-wrap items-baseline gap-2" ]
                    [ h2 [ id "processes-title", class "text-base font-semibold text-slate-900" ] [ text "Procesos" ]
                    , p [ class "text-xs text-slate-600" ] [ text "Selecciona un proceso para filtrar Pendientes y Trabajo Profundo." ]
                    ]
                , div [ class "flex flex-wrap gap-1.5" ]
                    [ button [ id "process-templates", type_ "button", class secondaryButton, disabled locked, onClick OpenTemplates ]
                        [ text ("Plantillas (" ++ String.fromInt (Dict.size board.processTemplates) ++ ")") ]
                    , button [ id "process-add", type_ "button", class primaryButton, disabled locked, Attr.title "Añadir proceso (Ctrl+R)", attribute "aria-keyshortcuts" "Control+R", onClick AddProcess ]
                        [ text "+ Agregar p", Html.u [] [ text "r" ], text "oceso" ]
                    ]
                ]
            , errorView state.error
            , case state.editor of
                Templates templateView ->
                    templatesPanel saving user board templateView

                _ ->
                    div [ class "space-y-2.5" ]
                        [ div [ class "flex flex-wrap items-center justify-between gap-2" ]
                            [ div [ class "flex flex-wrap gap-1.5", attribute "aria-label" "Filtrar procesos" ]
                                [ filterButton saving model ActiveProcess "Activos"
                                , filterButton saving model CompletedProcess "Completados"
                                ]
                            , p [ class "text-xs text-slate-600" ]
                                [ text (String.fromInt (List.length processes) ++ " procesos · más recientes primero") ]
                            ]
                        , case state.editor of
                            Creating draft ->
                                createForm saving board draft

                            _ ->
                                text ""
                        , if List.isEmpty processes then
                            p [ class "rounded-sm border border-dashed border-slate-300 p-4 text-center text-sm text-slate-600" ]
                                [ text
                                    (if state.filter == ActiveProcess then
                                        "No hay procesos activos. Agrega uno a partir de una plantilla."

                                     else
                                        "No hay procesos completados."
                                    )
                                ]

                          else
                            Keyed.node "ul"
                                [ class "space-y-1.5" ]
                                (List.map
                                    (\process ->
                                        ( process.id
                                        , processRow saving user board (selectedProcess == Just process.id) (focusedItem == Just process.id) state.editor process
                                        )
                                    )
                                    processes
                                )
                        ]
            ]
        , dialogView saving model
        ]


processRow : SaveState -> User -> Board -> Bool -> Bool -> Editor -> Process -> Html Msg
processRow saving user board isSelected isFocused editor process =
    let
        counts =
            Domain.processProgress board process.id

        busy =
            saving == Saving || editor /= Browsing
    in
    li
        [ id ("kbd-item-" ++ process.id)
        , tabindex -1
        , classList
            [ ( "rounded-sm border bg-white px-2.5 py-2 transition-colors", True )
            , ( "border-indigo-400 bg-indigo-50/40 ring-1 ring-indigo-300", isSelected )
            , ( "border-slate-200 hover:border-slate-300", not isSelected )
            , ( "kbd-item-focused", isFocused )
            ]
        ]
        [ div [ class "flex flex-wrap items-center justify-between gap-2" ]
            [ button
                [ type_ "button"
                , disabled busy
                , onClick (SelectProcess process.id)
                , attribute "aria-pressed"
                    (if isSelected then
                        "true"

                     else
                        "false"
                    )
                , class "flex min-w-0 flex-1 flex-wrap items-baseline gap-x-2.5 gap-y-0.5 text-left focus-visible:outline focus-visible:outline-2 focus-visible:outline-indigo-600"
                ]
                [ strong [ class "break-words text-sm font-semibold text-slate-900", Attr.style "overflow-wrap" "anywhere" ] [ text process.fields.client ]
                , span [ class "rounded-sm border border-indigo-200 bg-indigo-50 px-1.5 py-0 text-xs text-indigo-800" ] [ text process.templateName ]
                , span [ class "text-xs text-slate-600" ] [ text ("Inicio: " ++ process.fields.startDate) ]
                , span [ class "text-xs font-medium text-slate-700" ]
                    [ text ("(" ++ String.fromInt counts.done ++ "/" ++ String.fromInt counts.total ++ ")") ]
                ]
            , if user == UserOne then
                case process.status of
                    ActiveProcess ->
                        button
                            [ id (actionId process.id)
                            , type_ "button"
                            , class secondaryButton
                            , disabled busy
                            , onClick (AskComplete (Domain.ref process) process.fields.client)
                            ]
                            [ text "Completar" ]

                    CompletedProcess ->
                        button
                            [ id (actionId process.id)
                            , type_ "button"
                            , class dangerButton
                            , disabled busy
                            , onClick (AskPurge (Domain.ref process) process.fields.client)
                            ]
                            [ text "Borrar" ]

              else
                text ""
            ]
        , if String.isEmpty process.fields.context then
            text ""

          else
            p [ class "font-prose mt-1 break-words text-xs text-slate-600", Attr.style "overflow-wrap" "anywhere" ] [ text process.fields.context ]
        ]


createForm : SaveState -> Board -> ProcessDraft -> Html Msg
createForm saving board draft =
    let
        busy =
            saving == Saving

        templates =
            sortedTemplates board
    in
    form [ class "space-y-3 rounded-sm border border-indigo-200 bg-indigo-50/50 p-3", onSubmit Create ]
        [ h3 [ class "text-sm font-semibold text-slate-900" ] [ text "Agregar proceso" ]
        , p [ class "text-xs text-slate-600" ]
            [ text "Al crear el proceso se generarán los pendientes vinculados de la plantilla elegida con sus responsables y requisitos previos." ]
        , if List.isEmpty templates then
            p [ class "text-xs text-amber-800" ] [ text "No hay plantillas disponibles. Crea una desde Plantillas antes de iniciar un proceso." ]

          else
            div [ class "grid gap-2.5 md:grid-cols-3" ]
                [ formField "process-client"
                    "OTI-Cliente"
                    (input [ id "process-client", class fieldClass, value draft.client, onInput (EditProcess ClientField), disabled busy, maxlength 90, required True, placeholder "OTI y nombre del cliente" ] [])
                , formField "process-template"
                    "Plantilla"
                    (Html.select [ id "process-template", class fieldClass, disabled busy, required True, value draft.templateId, onInput (EditProcess TemplateField) ]
                        (option [ value "", selected (String.isEmpty draft.templateId) ] [ text "Selecciona una plantilla" ]
                            :: List.map
                                (\template ->
                                    option [ value template.id, selected (draft.templateId == template.id) ]
                                        [ text (template.name ++ " · " ++ String.fromInt (List.length template.tasks) ++ " pendientes") ]
                                )
                                templates
                        )
                    )
                , formField "process-start"
                    "Fecha real de inicio"
                    (input [ id "process-start", class fieldClass, type_ "date", value draft.startDate, onInput (EditProcess StartDateField), disabled busy, required True ] [])
                ]
        , formField "process-context"
            "Contexto (opcional)"
            (textarea [ id "process-context", class fieldClass, rows 2, maxlength 240, value draft.context, disabled busy, onInput (EditProcess ContextField), placeholder "OTI, producto o referencia útil" ] [])
        , div [ class "flex flex-wrap gap-2" ]
            [ button [ type_ "submit", class primaryButton, disabled (busy || List.isEmpty templates) ]
                [ text
                    (if busy then
                        "Creando…"

                     else
                        "Crear proceso"
                    )
                ]
            , button [ type_ "button", class secondaryButton, disabled busy, onClick Cancel ] [ text "Cancelar" ]
            ]
        ]


templatesPanel : SaveState -> User -> Board -> TemplateView -> Html Msg
templatesPanel saving user board templateView =
    let
        busy =
            saving == Saving
    in
    case templateView of
        EditingTemplate draft ->
            templateForm saving draft

        _ ->
            let
                templates =
                    sortedTemplates board
            in
            div [ class "space-y-2.5 rounded-sm border border-indigo-200 bg-slate-50 p-3" ]
                [ div [ class "flex flex-wrap items-center justify-between gap-2" ]
                    [ div []
                        [ h3 [ class "text-sm font-semibold text-slate-900" ] [ text "Plantillas de procesos" ]
                        , p [ class "text-xs text-slate-600" ]
                            [ text "Editar o borrar una plantilla afecta solo a procesos futuros; los procesos existentes conservan sus pendientes." ]
                        ]
                    , div [ class "flex flex-wrap gap-1.5" ]
                        [ if user == UserOne then
                            button [ type_ "button", class primaryButton, disabled busy, onClick AddTemplate ] [ text "+ Nueva plantilla" ]

                          else
                            text ""
                        , button [ type_ "button", class secondaryButton, disabled busy, onClick CloseTemplates ] [ text "Volver a procesos" ]
                        ]
                    ]
                , if List.isEmpty templates then
                    p [ class "rounded-sm border border-dashed border-slate-300 bg-white p-3 text-center text-xs text-slate-600" ]
                        [ text "No hay plantillas guardadas." ]

                  else
                    ul [ class "space-y-1.5" ]
                        (List.map (templateSummaryRow busy user) templates)
                ]


templateSummaryRow : Bool -> User -> ProcessTemplate -> Html Msg
templateSummaryRow busy user template =
    let
        countFor owner =
            List.filter (\task -> task.owner == owner) template.tasks |> List.length

        reqCount =
            List.map (.requires >> List.length) template.tasks |> List.sum
    in
    li [ class "flex flex-wrap items-center justify-between gap-2 rounded-sm border border-slate-200 bg-white px-2.5 py-2" ]
        [ div [ class "min-w-0 flex-1 space-y-0.5" ]
            [ strong [ class "block text-sm font-semibold text-slate-900" ] [ text template.name ]
            , p [ class "text-xs text-slate-600" ]
                [ text
                    (String.fromInt (List.length template.tasks)
                        ++ " pendientes · Rolo: "
                        ++ String.fromInt (countFor Rolando)
                        ++ " · Dot: "
                        ++ String.fromInt (countFor Dot)
                        ++ " · Otros: "
                        ++ String.fromInt (countFor Others)
                        ++ " · "
                        ++ String.fromInt reqCount
                        ++ " requisitos"
                    )
                ]
            ]
        , if user == UserOne then
            div [ class "flex flex-wrap gap-1.5" ]
                [ button [ type_ "button", class secondaryButton, disabled busy, onClick (EditTemplate template) ] [ text "Editar" ]
                , button [ type_ "button", class dangerButton, disabled busy, onClick (AskDeleteTemplate (Domain.ref template) template.name) ] [ text "Borrar" ]
                ]

          else
            text ""
        ]


templateForm : SaveState -> TemplateDraft -> Html Msg
templateForm saving draft =
    let
        busy =
            saving == Saving

        indexed =
            List.indexedMap (\i task -> ( i + 1, task )) draft.tasks

        total =
            List.length draft.tasks
    in
    form [ class "space-y-3 rounded-sm border border-indigo-200 bg-white p-3", onSubmit SaveTemplate ]
        [ div [ class "flex flex-wrap items-center justify-between gap-2" ]
            [ h3 [ class "text-sm font-semibold text-slate-900" ]
                [ text
                    (case draft.target of
                        New ->
                            "Nueva plantilla"

                        Existing _ ->
                            "Editar plantilla"
                    )
                ]
            , button [ type_ "button", class secondaryButton, disabled busy, onClick BackToTemplates ] [ text "Volver a plantillas" ]
            ]
        , formField "template-name"
            "Nombre de la plantilla"
            (input [ id "template-name", class fieldClass, value draft.name, onInput TemplateName, disabled busy, maxlength 90, required True, placeholder "Ej. Nueva OTI" ] [])
        , div [ class "space-y-2" ]
            [ div [ class "flex flex-wrap items-center justify-between gap-2" ]
                [ span [ class "text-xs font-semibold uppercase tracking-wide text-slate-700" ]
                    [ text ("Pendientes de la plantilla (" ++ String.fromInt total ++ ")") ]
                , button [ type_ "button", class secondaryButton, disabled busy, onClick AddTemplateTask ] [ text "+ Agregar pendiente" ]
                ]
            , if List.isEmpty indexed then
                p [ class "text-xs text-slate-600" ] [ text "Agrega al menos un pendiente a la plantilla." ]

              else
                Keyed.node "ul"
                    [ class "space-y-1.5" ]
                    (List.map (\( number, task ) -> ( task.id, templateTaskRow busy number total indexed task )) indexed)
            ]
        , div [ class "flex flex-wrap gap-2" ]
            [ button [ type_ "submit", class primaryButton, disabled busy ]
                [ text
                    (if busy then
                        "Guardando…"

                     else
                        "Guardar plantilla"
                    )
                ]
            , button [ type_ "button", class secondaryButton, disabled busy, onClick BackToTemplates ] [ text "Cancelar" ]
            ]
        ]


templateTaskRow : Bool -> Int -> Int -> List ( Int, TemplateTask ) -> TemplateTask -> Html Msg
templateTaskRow busy number total allTasks task =
    let
        others =
            List.filter (\( _, other ) -> other.id /= task.id) allTasks

        ownerSelect =
            Html.select
                [ class "rounded-sm border border-slate-300 bg-white px-1.5 py-1 text-xs text-slate-900"
                , disabled busy
                , value (Domain.ownerLabel task.owner)
                , onInput (\val -> TemplateTaskOwner task.id (parseOwner val))
                ]
                [ option [ value "Rolo", selected (task.owner == Rolando) ] [ text "Rolo" ]
                , option [ value "Dot", selected (task.owner == Dot) ] [ text "Dot" ]
                , option [ value "Otros", selected (task.owner == Others) ] [ text "Otros" ]
                ]
    in
    li [ class "space-y-1.5 rounded-sm border border-slate-200 bg-slate-50 p-2" ]
        [ div [ class "flex flex-wrap items-center gap-1.5" ]
            [ span [ class "w-6 shrink-0 text-xs font-semibold text-slate-500" ] [ text ("#" ++ String.fromInt number) ]
            , input
                [ id ("template-task-" ++ task.id)
                , class "min-w-0 flex-1 rounded-sm border border-slate-300 bg-white px-2 py-1 text-sm text-slate-900"
                , value task.title
                , maxlength 90
                , required True
                , disabled busy
                , placeholder "Texto del pendiente"
                , onInput (TemplateTaskTitle task.id)
                ]
                []
            , ownerSelect
            , button
                [ type_ "button"
                , class iconButton
                , disabled (busy || number <= 1)
                , Attr.title "Subir"
                , attribute "aria-label" ("Subir pendiente " ++ String.fromInt number)
                , onClick (MoveTemplateTask task.id -1)
                ]
                [ text "↑" ]
            , button
                [ type_ "button"
                , class iconButton
                , disabled (busy || number >= total)
                , Attr.title "Bajar"
                , attribute "aria-label" ("Bajar pendiente " ++ String.fromInt number)
                , onClick (MoveTemplateTask task.id 1)
                ]
                [ text "↓" ]
            , button
                [ type_ "button"
                , class iconButton
                , disabled (busy || total <= 1)
                , Attr.title "Eliminar pendiente"
                , attribute "aria-label" ("Eliminar pendiente " ++ String.fromInt number)
                , onClick (RemoveTemplateTask task.id)
                ]
                [ text "✕" ]
            ]
        , if List.isEmpty others then
            text ""

          else
            div [ class "flex flex-wrap items-center gap-x-3 gap-y-1 pl-7 text-xs text-slate-600" ]
                (span [ class "font-medium text-slate-700" ] [ text "Depende de:" ]
                    :: List.map
                        (\( otherNumber, other ) ->
                            let
                                otherLabel =
                                    if String.isEmpty (String.trim other.title) then
                                        "#" ++ String.fromInt otherNumber

                                    else
                                        "#" ++ String.fromInt otherNumber ++ " " ++ String.left 28 (String.trim other.title)
                            in
                            label [ class "inline-flex items-center gap-1" ]
                                [ input
                                    [ type_ "checkbox"
                                    , checked (List.member other.id task.requires)
                                    , disabled busy
                                    , onCheck (ToggleTemplateReq task.id other.id)
                                    ]
                                    []
                                , span [] [ text otherLabel ]
                                ]
                        )
                        others
                )
        ]


parseOwner : String -> Owner
parseOwner labelText =
    case labelText of
        "Dot" ->
            Dot

        "Otros" ->
            Others

        _ ->
            Rolando


filterButton : SaveState -> Model -> ProcessStatus -> String -> Html Msg
filterButton saving (Model state) filter title =
    button
        [ id (filterId filter)
        , type_ "button"
        , class
            (if state.filter == filter then
                primaryButton

             else
                secondaryButton
            )
        , disabled (saving == Saving || state.editor /= Browsing)
        , attribute "aria-pressed"
            (if state.filter == filter then
                "true"

             else
                "false"
            )
        , onClick (SelectFilter filter)
        ]
        [ text title ]


filterId : ProcessStatus -> String
filterId filter =
    case filter of
        ActiveProcess ->
            "process-filter-active"

        CompletedProcess ->
            "process-filter-completed"


actionId : String -> String
actionId processId =
    "process-action-" ++ processId


errorView : String -> Html Msg
errorView error =
    if String.isEmpty error then
        text ""

    else
        p [ class "rounded-sm border border-red-200 bg-red-50 px-2.5 py-1.5 text-sm text-red-800", attribute "role" "alert" ] [ text error ]


formField : String -> String -> Html Msg -> Html Msg
formField controlId title control =
    div [ class "space-y-0.5" ]
        [ label [ for controlId, class "block text-xs font-medium text-slate-700" ] [ text title ]
        , control
        ]


dialogView : SaveState -> Model -> Html Msg
dialogView saving ((Model state) as model) =
    if isModal model then
        div [ class "fixed inset-0 z-50 flex items-start justify-center overflow-y-auto bg-slate-900/60 p-3 sm:p-6" ]
            [ div
                [ id "process-dialog"
                , attribute "role" "dialog"
                , attribute "aria-modal" "true"
                , attribute "aria-labelledby" "process-dialog-title"
                , tabindex -1
                , class "my-auto w-full max-w-lg space-y-3 rounded-sm border border-slate-300 bg-white p-4 text-slate-900 shadow-xl"
                , preventDefaultOn "keydown" (dialogKeys saving)
                ]
                [ h3 [ id "process-dialog-title", class "text-base font-semibold" ] [ text (dialogTitle state.editor) ]
                , errorView state.error
                , case state.editor of
                    Completing _ client ->
                        confirmView saving
                            ("¿Completar el proceso de " ++ client ++ "? Pasará a Completados para consulta. Todos sus pendientes y trabajos vinculados deben estar terminados o descartados.")
                            "Completar proceso"

                    Purging _ client ->
                        confirmView saving
                            ("¿Borrar definitivamente el proceso de " ++ client ++ "? Se eliminarán también todos sus pendientes y trabajos vinculados (completados o descartados). Esta acción no se puede deshacer.")
                            "Borrar definitivamente"

                    Templates (DeletingTemplate _ name) ->
                        confirmView saving
                            ("¿Borrar la plantilla «" ++ name ++ "»? Los procesos ya creados conservan su nombre y pendientes.")
                            "Borrar plantilla"

                    _ ->
                        text ""
                , if saving == Saving then
                    p [ class "text-xs text-slate-600", attribute "role" "status" ] [ text "Guardando…" ]

                  else
                    text ""
                ]
            ]

    else
        text ""


dialogTitle : Editor -> String
dialogTitle editor =
    case editor of
        Completing _ _ ->
            "Completar proceso"

        Purging _ _ ->
            "Borrar proceso"

        Templates (DeletingTemplate _ _) ->
            "Borrar plantilla"

        _ ->
            "Proceso"


confirmView : SaveState -> String -> String -> Html Msg
confirmView saving explanation action =
    div [ class "space-y-3" ]
        [ p [ class "break-words text-sm", Attr.style "overflow-wrap" "anywhere" ] [ text explanation ]
        , div [ class "flex flex-wrap gap-2" ]
            [ button [ id "process-dialog-cancel", type_ "button", class secondaryButton, disabled (saving == Saving), onClick CloseDialog ] [ text "Cancelar" ]
            , button [ id "process-dialog-confirm", type_ "button", class primaryButton, disabled (saving == Saving), onClick ConfirmAction ] [ text action ]
            ]
        ]


type Direction
    = Forward
    | Backward


dialogKeys : SaveState -> Decode.Decoder ( Msg, Bool )
dialogKeys saving =
    Decode.map3
        (\key shift target -> ( key, shift, target ))
        (Decode.field "key" Decode.string)
        (Decode.field "shiftKey" Decode.bool)
        (Decode.at [ "target", "id" ] Decode.string)
        |> Decode.andThen
            (\( key, shift, target ) ->
                if key == "Tab" then
                    let
                        targets =
                            if saving == Saving then
                                [ "process-dialog" ]

                            else
                                [ "process-dialog-cancel", "process-dialog-confirm" ]
                    in
                    Decode.succeed
                        ( FocusAt
                            (nextFocus targets
                                target
                                (if shift then
                                    Backward

                                 else
                                    Forward
                                )
                            )
                        , True
                        )

                else
                    Decode.fail "Other key"
            )


nextFocus : List String -> String -> Direction -> String
nextFocus targets current direction =
    let
        position =
            List.indexedMap Tuple.pair targets
                |> List.filter (\( _, target ) -> target == current)
                |> List.head
                |> Maybe.map Tuple.first

        index =
            case position of
                Just found ->
                    case direction of
                        Forward ->
                            modBy (List.length targets) (found + 1)

                        Backward ->
                            modBy (List.length targets) (found - 1 + List.length targets)

                Nothing ->
                    0
    in
    targets |> List.drop index |> List.head |> Maybe.withDefault "process-dialog"


escapeKey : Msg -> Decode.Decoder Msg
escapeKey msg =
    Decode.field "key" Decode.string
        |> Decode.andThen
            (\key ->
                if key == "Escape" then
                    Decode.succeed msg

                else
                    Decode.fail "Other key"
            )


fieldClass : String
fieldClass =
    "block w-full rounded-sm border border-slate-300 bg-white px-2 py-1 text-sm text-slate-900 disabled:opacity-60"


primaryButton : String
primaryButton =
    "rounded-sm bg-slate-900 px-2.5 py-1 text-xs font-semibold text-white hover:bg-slate-800 disabled:opacity-50"


secondaryButton : String
secondaryButton =
    "rounded-sm border border-slate-300 bg-white px-2.5 py-1 text-xs font-medium text-slate-700 hover:bg-slate-50 disabled:opacity-50"


dangerButton : String
dangerButton =
    "rounded-sm border border-red-300 bg-white px-2.5 py-1 text-xs font-medium text-red-700 hover:bg-red-50 disabled:opacity-50"


iconButton : String
iconButton =
    "inline-flex h-6 w-6 items-center justify-center rounded-sm border border-slate-300 bg-white text-xs font-semibold text-slate-700 hover:bg-slate-50 disabled:opacity-40"
