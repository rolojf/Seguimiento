module Frontend exposing (app)

import Backup
import Browser
import Browser.Dom as Dom
import Browser.Navigation as Nav
import Dashboard
import Dict
import Domain exposing (SaveState(..), User(..))
import File
import File.Download
import File.Select
import Html exposing (Html)
import Html.Attributes as Attr
import Html.Events as Events
import Json.Decode as Decode
import Json.Encode as Encode
import Lamdera
import Task
import Types exposing (ActiveSession, FrontendModel, FrontendMsg(..), ImportDialog(..), ImportDraft, ImportSummary, LoginForm, LoginState(..), PrivateData, Theme(..), ToBackend(..), ToFrontend(..), Work(..))
import Url exposing (Url)
import WorkPlan


app =
    Lamdera.frontend
        { init = init
        , onUrlRequest = UrlRequested
        , onUrlChange = UrlChanged
        , update = update
        , updateFromBackend = updateFromBackend
        , subscriptions = subscriptions
        , view = view
        }


subscriptions : FrontendModel -> Sub FrontendMsg
subscriptions model =
    case model.login of
        SignedIn active ->
            Sub.map BoardMsg (Dashboard.subscriptions active.dashboard)

        _ ->
            Sub.none


init : Url -> Nav.Key -> ( FrontendModel, Cmd FrontendMsg )
init _ key =
    ( { key = key, login = CheckingSession, nextRequest = 1, theme = SystemTheme }, Cmd.none )


emptyForm : LoginForm
emptyForm =
    { username = "", password = "", error = Nothing }


update : FrontendMsg -> FrontendModel -> ( FrontendModel, Cmd FrontendMsg )
update msg model =
    case msg of
        ThemeChanged theme ->
            ( { model | theme = theme }, Cmd.none )

        UrlRequested (Browser.Internal url) ->
            ( model, Nav.pushUrl model.key (Url.toString url) )

        UrlRequested (Browser.External url) ->
            ( model, Nav.load url )

        UrlChanged _ ->
            ( model, Cmd.none )

        UsernameChanged username ->
            editForm (\form -> { form | username = username, error = Nothing }) model

        PasswordChanged password ->
            editForm (\form -> { form | password = password, error = Nothing }) model

        SignIn ->
            case model.login of
                SignedOut form ->
                    if String.isEmpty (String.trim form.username) || String.isEmpty form.password then
                        editForm (\current -> { current | error = Just "Escribe tu usuario y clave." }) model

                    else
                        ( { model | login = SigningIn form.username }
                        , Lamdera.sendToBackend (LogIn form.username form.password)
                        )

                _ ->
                    ( model, Cmd.none )

        SignOut ->
            case model.login of
                SignedIn _ ->
                    ( { model | login = SigningOut, nextRequest = model.nextRequest + 1 }, Lamdera.sendToBackend LogOut )

                _ ->
                    ( model, Cmd.none )

        _ ->
            case model.login of
                SignedIn active ->
                    updateBoard msg active model

                _ ->
                    ( model, Cmd.none )


updateBoard : FrontendMsg -> ActiveSession -> FrontendModel -> ( FrontendModel, Cmd FrontendMsg )
updateBoard msg active model =
    case msg of
        BoardMsg action ->
            if
                active.importDialog
                    /= Nothing
                    || (active.work /= Nothing && not (Dashboard.isLocal action))
                    || (Dashboard.isWaiting active.dashboard && not (Dashboard.isReview action || Dashboard.isLocal action))
            then
                ( model, Cmd.none )

            else
                let
                    ( dashboard, cmd, change ) =
                        Dashboard.update active.data.user action active.data.board active.dashboard

                    updated =
                        { active | dashboard = dashboard }
                in
                case change of
                    Just mutation ->
                        ( { model | login = SignedIn { updated | work = Just (ChangeRequest model.nextRequest) }, nextRequest = model.nextRequest + 1 }
                        , Cmd.batch [ Cmd.map BoardMsg cmd, Lamdera.sendToBackend (ChangeBoard model.nextRequest mutation) ]
                        )

                    Nothing ->
                        ( { model | login = SignedIn updated }, Cmd.map BoardMsg cmd )

        ImportBackup ->
            if active.work == Nothing && active.importDialog == Nothing && not (Dashboard.isWaiting active.dashboard) then
                ( { model | nextRequest = model.nextRequest + 1 }
                , File.Select.file [ "application/json" ] (BackupSelected model.nextRequest)
                )

            else
                ( model, Cmd.none )

        BackupSelected request file ->
            if request /= model.nextRequest - 1 || active.work /= Nothing || active.importDialog /= Nothing || Dashboard.isWaiting active.dashboard then
                ( model, Cmd.none )

            else if File.size file > maxBackupSize then
                ( { model | login = SignedIn { active | importDialog = Just (ImportFailed "El respaldo supera el límite de 5 MB.") } }
                , Task.attempt (\_ -> Noop) (Dom.focus "import-ok")
                )

            else
                ( { model | login = SignedIn { active | work = Just (ImportRequest request) } }
                , Task.perform (BackupLoaded request (File.name file)) (File.toString file)
                )

        BackupLoaded request fileName source ->
            if active.work /= Just (ImportRequest request) then
                ( model, Cmd.none )

            else if String.length source > maxBackupSize then
                ( { model | login = SignedIn { active | work = Nothing, importDialog = Just (ImportFailed "El respaldo supera el límite de 5 MB.") } }
                , Task.attempt (\_ -> Noop) (Dom.focus "import-ok")
                )

            else
                case Backup.decode source of
                    Err error ->
                        ( { model | login = SignedIn { active | work = Nothing, importDialog = Just (ImportFailed error) } }
                        , Task.attempt (\_ -> Noop) (Dom.focus "import-ok")
                        )

                    Ok ( board, _ ) ->
                        let
                            draft =
                                { fileName = fileName
                                , source = source
                                , summary = boardSummary board
                                }
                        in
                        ( { model | login = SignedIn { active | work = Nothing, importDialog = Just (ConfirmingImport draft) } }
                        , Task.attempt (\_ -> Noop) (Dom.focus "import-cancel")
                        )

        ConfirmImport ->
            case active.importDialog of
                Just (ConfirmingImport draft) ->
                    if active.work == Nothing && not (Dashboard.isWaiting active.dashboard) then
                        ( { model
                            | login = SignedIn { active | importDialog = Nothing, work = Just (ImportRequest model.nextRequest) }
                            , nextRequest = model.nextRequest + 1
                          }
                        , Lamdera.sendToBackend (ImportBoard model.nextRequest draft.source)
                        )

                    else
                        ( model, Cmd.none )

                _ ->
                    ( model, Cmd.none )

        CancelImport ->
            case active.importDialog of
                Just (ConfirmingImport _) ->
                    ( { model | login = SignedIn { active | importDialog = Nothing, dashboard = Dashboard.notice (Ok "Importación cancelada; el tablero no se modificó.") active.dashboard } }
                    , Cmd.none
                    )

                _ ->
                    ( model, Cmd.none )

        DismissImportResult ->
            case active.importDialog of
                Just (ImportSucceeded _) ->
                    ( { model | login = SignedIn { active | importDialog = Nothing } }, Cmd.none )

                Just (ImportFailed _) ->
                    ( { model | login = SignedIn { active | importDialog = Nothing } }, Cmd.none )

                _ ->
                    ( model, Cmd.none )

        FocusImport targetId ->
            ( model, Task.attempt (\_ -> Noop) (Dom.focus targetId) )

        Noop ->
            ( model, Cmd.none )

        ExportBackup ->
            if active.work == Nothing && active.importDialog == Nothing && not (Dashboard.isWaiting active.dashboard) then
                ( { model | login = SignedIn { active | work = Just (ExportRequest model.nextRequest) }, nextRequest = model.nextRequest + 1 }
                , Lamdera.sendToBackend (ExportBoard model.nextRequest)
                )

            else
                ( model, Cmd.none )

        _ ->
            ( model, Cmd.none )


maxBackupSize : Int
maxBackupSize =
    5 * 1024 * 1024


boardSummary : Domain.Board -> ImportSummary
boardSummary board =
    { opportunities = Dict.size board.opportunities
    , pending = Dict.size (Domain.pendings board)
    , processes = Dict.size board.processes
    , works = activeWorkCount board
    }


activeWorkCount : Domain.Board -> Int
activeWorkCount board =
    Dict.values (Domain.works board)
        |> List.filter (\item -> item.status /= WorkPlan.Deleted)
        |> List.length


editForm : (LoginForm -> LoginForm) -> FrontendModel -> ( FrontendModel, Cmd FrontendMsg )
editForm change model =
    case model.login of
        SignedOut form ->
            ( { model | login = SignedOut (change form) }, Cmd.none )

        _ ->
            ( model, Cmd.none )


updateFromBackend : ToFrontend -> FrontendModel -> ( FrontendModel, Cmd FrontendMsg )
updateFromBackend msg model =
    case msg of
        SessionStatus Nothing ->
            case model.login of
                SignedOut _ ->
                    ( model, Cmd.none )

                _ ->
                    ( { model | login = SignedOut emptyForm, nextRequest = model.nextRequest + 1 }, Cmd.none )

        SessionStatus (Just data) ->
            case model.login of
                SigningOut ->
                    ( model, Lamdera.sendToBackend LogOut )

                SignedIn active ->
                    let
                        dashboard =
                            if active.data.user /= data.user then
                                Dashboard.init

                            else if active.work /= Nothing then
                                Dashboard.settle (Err "Conexión restablecida. Revisa los datos antes de repetir el cambio.") active.dashboard

                            else
                                active.dashboard
                    in
                    ( { model | login = SignedIn { data = data, dashboard = Dashboard.reconcile data.board dashboard, work = Nothing, importDialog = Nothing } }, Cmd.map BoardMsg Dashboard.initCmd )

                _ ->
                    ( { model | login = SignedIn { data = data, dashboard = Dashboard.init, work = Nothing, importDialog = Nothing } }, Cmd.map BoardMsg Dashboard.initCmd )

        LoginRejected ->
            case model.login of
                SigningIn username ->
                    ( { model | login = SignedOut { emptyForm | username = username, error = Just "Usuario o clave incorrectos." } }, Cmd.none )

                _ ->
                    ( model, Cmd.none )

        BoardChanged board ->
            case model.login of
                SignedIn active ->
                    ( { model | login = SignedIn (receiveBoard board active) }, Cmd.none )

                _ ->
                    ( model, Cmd.none )

        ChangeResult request result ->
            case model.login of
                SignedIn active ->
                    if active.work == Just (ChangeRequest request) || active.work == Just (ImportRequest request) then
                        let
                            received =
                                Result.map (\board -> receiveBoard board active) result |> Result.withDefault active

                            isImport =
                                active.work == Just (ImportRequest request)

                            dashboard =
                                if isImport then
                                    case result of
                                        Ok _ ->
                                            Dashboard.init

                                        Err _ ->
                                            active.dashboard

                                else
                                    Dashboard.settle (Result.map (\_ -> ()) result) active.dashboard

                            nextImportDialog =
                                if isImport then
                                    case result of
                                        Ok board ->
                                            Just (ImportSucceeded (boardSummary board))

                                        Err error ->
                                            Just (ImportFailed error)

                                else
                                    active.importDialog

                            focusCmd =
                                if isImport then
                                    Task.attempt (\_ -> Noop) (Dom.focus "import-ok")

                                else
                                    Cmd.none
                        in
                        ( { model | login = SignedIn { received | work = Nothing, importDialog = nextImportDialog, dashboard = Dashboard.reconcile received.data.board dashboard } }
                        , focusCmd
                        )

                    else
                        ( model, Cmd.none )

                _ ->
                    ( model, Cmd.none )

        ExportReady request source ->
            case model.login of
                SignedIn active ->
                    if active.work == Just (ExportRequest request) then
                        ( { model | login = SignedIn { active | work = Nothing, dashboard = Dashboard.notice (Ok "Respaldo preparado") active.dashboard } }
                        , File.Download.string "seguimiento-data.json" "application/json" source
                        )

                    else
                        ( model, Cmd.none )

                _ ->
                    ( model, Cmd.none )


receiveBoard : Domain.Board -> ActiveSession -> ActiveSession
receiveBoard board active =
    let
        data =
            active.data
    in
    -- A late acknowledgement must not replace a newer shared snapshot.
    if board.revision >= data.board.revision then
        { active | data = { data | board = board }, dashboard = Dashboard.reconcile board active.dashboard }

    else
        active


view : FrontendModel -> Browser.Document FrontendMsg
view model =
    { title = "Seguimiento · Lamdera"
    , body =
        [ Html.div [ Attr.class "app-shell min-h-screen", Attr.attribute "data-theme" (themeValue model.theme) ]
            [ Html.div
                [ Attr.property "inert"
                    (Encode.bool
                        (case model.login of
                            SignedIn active ->
                                Dashboard.isModal active.dashboard || active.importDialog /= Nothing

                            _ ->
                                False
                        )
                    )
                ]
                [ themeControl model.theme ]
            , case model.login of
                CheckingSession ->
                    viewStatus "Comprobando sesión…"

                SignedOut form ->
                    viewSignIn form

                SigningIn _ ->
                    viewStatus "Iniciando sesión…"

                SignedIn active ->
                    viewDashboard active

                SigningOut ->
                    viewStatus "Cerrando sesión…"
            ]
        ]
    }


themeControl : Theme -> Html FrontendMsg
themeControl theme =
    Html.div [ Attr.class "mx-auto flex max-w-[90rem] justify-end px-2 py-1 sm:px-3" ]
        [ Html.label [ Attr.class "flex items-center gap-1.5 text-xs text-slate-600" ]
            [ Html.text "Apariencia:"
            , Html.select
                [ Attr.class "rounded-sm border border-slate-300 bg-white px-1.5 py-0.5 text-xs text-slate-900"
                , Attr.value (themeValue theme)
                , Events.onInput
                    (\selected ->
                        ThemeChanged
                            (case selected of
                                "light" ->
                                    LightTheme

                                "dark" ->
                                    DarkTheme

                                _ ->
                                    SystemTheme
                            )
                    )
                ]
                [ Html.option [ Attr.value "system" ] [ Html.text "Sistema" ]
                , Html.option [ Attr.value "light" ] [ Html.text "Claro" ]
                , Html.option [ Attr.value "dark" ] [ Html.text "Oscuro" ]
                ]
            ]
        ]


themeValue : Theme -> String
themeValue theme =
    case theme of
        SystemTheme ->
            "system"

        LightTheme ->
            "light"

        DarkTheme ->
            "dark"


viewStatus : String -> Html msg
viewStatus message =
    Html.p [ Attr.attribute "role" "status", Attr.class "py-2 text-center text-xs text-gray-700" ]
        [ Html.text message ]


viewSignIn : LoginForm -> Html FrontendMsg
viewSignIn form =
    Html.main_ [ Attr.class "flex min-h-full flex-col justify-center px-3 py-8 sm:px-4" ]
        [ Html.h1 [ Attr.class "text-center text-xl font-bold tracking-tight text-gray-900" ]
            [ Html.text "Seguimiento" ]
        , Html.div [ Attr.class "mt-4 w-full sm:mx-auto sm:max-w-sm" ]
            [ Html.form
                [ Events.onSubmit SignIn
                , Attr.class "space-y-3 rounded-sm border border-slate-300 bg-white p-4"
                ]
                [ Html.div []
                    [ Html.label [ Attr.for "username", Attr.class "block text-sm font-medium text-gray-900" ]
                        [ Html.text "Usuario" ]
                    , Html.input
                        [ Attr.id "username"
                        , Attr.name "username"
                        , Attr.type_ "text"
                        , Attr.attribute "autocomplete" "username"
                        , Attr.attribute "autocapitalize" "none"
                        , Attr.spellcheck False
                        , Attr.required True
                        , Attr.maxlength 64
                        , Attr.value form.username
                        , Attr.class inputClass
                        , Events.onInput UsernameChanged
                        ]
                        []
                    ]
                , Html.div []
                    [ Html.label [ Attr.for "password", Attr.class "block text-sm font-medium text-gray-900" ]
                        [ Html.text "Clave de acceso" ]
                    , Html.input
                        [ Attr.id "password"
                        , Attr.name "password"
                        , Attr.type_ "password"
                        , Attr.attribute "autocomplete" "current-password"
                        , Attr.required True
                        , Attr.maxlength 43
                        , Attr.value form.password
                        , Attr.class inputClass
                        , Events.onInput PasswordChanged
                        ]
                        []
                    ]
                , case form.error of
                    Just error ->
                        Html.p [ Attr.attribute "role" "alert", Attr.class "text-sm text-red-700" ]
                            [ Html.text error ]

                    Nothing ->
                        Html.text ""
                , Html.button
                    [ Attr.type_ "submit"
                    , Attr.class "w-full rounded-sm bg-gray-900 px-3 py-1.5 text-sm font-semibold text-white hover:bg-gray-700 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-gray-900"
                    ]
                    [ Html.text "Entrar" ]
                ]
            ]
        ]


inputClass : String
inputClass =
    "mt-1 block w-full rounded-sm border border-gray-300 px-2 py-1 text-sm text-gray-900 focus:border-gray-900 focus:outline-none focus:ring-1 focus:ring-gray-900"


viewDashboard : ActiveSession -> Html FrontendMsg
viewDashboard active =
    let
        state =
            if active.work == Nothing then
                Ready

            else
                Saving

        hasImportModal =
            active.importDialog /= Nothing

        headerInert =
            Dashboard.isModal active.dashboard || Dashboard.isWaiting active.dashboard || hasImportModal
    in
    Html.div [ Attr.class "min-h-screen bg-slate-50 text-slate-900" ]
        [ Html.header [ Attr.class "border-y border-slate-200 bg-white", Attr.property "inert" (Encode.bool headerInert) ]
            [ Html.div [ Attr.class "mx-auto flex max-w-[90rem] flex-wrap items-center justify-between gap-x-4 gap-y-1.5 px-2 py-1.5 sm:px-3" ]
                [ Html.div [ Attr.class "flex flex-wrap items-center gap-x-4 gap-y-1" ]
                    [ Html.h1 [ Attr.class "text-base font-bold tracking-tight text-slate-900" ] [ Html.text "Seguimiento" ]
                    , Html.nav [ Attr.attribute "aria-label" "Secciones del tablero", Attr.class "flex flex-wrap items-center gap-x-3 gap-y-0.5 text-xs font-medium text-blue-700" ]
                        [ Html.a [ Attr.href "#section-work-heading", Attr.class "hover:underline", Events.onClick (BoardMsg (Dashboard.open Dashboard.WorkSection)) ] [ Html.text "Trabajo Profundo" ]
                        , Html.a [ Attr.href "#section-process-heading", Attr.class "hover:underline", Events.onClick (BoardMsg (Dashboard.open Dashboard.ProcessSection)) ] [ Html.text "Procesos" ]
                        , Html.a [ Attr.href "#section-pending-heading", Attr.class "hover:underline", Events.onClick (BoardMsg (Dashboard.open Dashboard.PendingSection)) ] [ Html.text "Pendientes" ]
                        , Html.a [ Attr.href "#section-map-heading", Attr.class "hover:underline", Events.onClick (BoardMsg (Dashboard.open Dashboard.MapSection)) ] [ Html.text "Oportunidades" ]
                        ]
                    ]
                , Html.div [ Attr.class "flex flex-wrap items-center gap-1.5 text-xs" ]
                    [ Html.button
                        [ Attr.type_ "button"
                        , Events.onClick ImportBackup
                        , Attr.disabled (state == Saving || hasImportModal || Dashboard.isWaiting active.dashboard)
                        , Attr.title "Importar un respaldo JSON para reemplazar todo el tablero"
                        , Attr.class toolbarClass
                        ]
                        [ Html.text "Importar" ]
                    , Html.button
                        [ Attr.type_ "button"
                        , Events.onClick ExportBackup
                        , Attr.disabled (state == Saving || hasImportModal || Dashboard.isWaiting active.dashboard)
                        , Attr.title "Descargar respaldo JSON"
                        , Attr.class toolbarClass
                        ]
                        [ Html.text "Descargar" ]
                    , Html.span [ Attr.class "px-1 text-slate-600" ] [ Html.text ("[" ++ userLabel active.data.user ++ "]") ]
                    , Html.button [ Attr.type_ "button", Events.onClick SignOut, Attr.class toolbarClass ] [ Html.text "Salir" ]
                    ]
                ]
            ]
        , if active.work /= Nothing then
            viewStatus "Guardando o preparando datos…"

          else
            Html.text ""
        , Html.div [ Attr.property "inert" (Encode.bool hasImportModal) ]
            [ Html.map BoardMsg (Dashboard.view state active.data.user active.data.board active.dashboard) ]
        , case active.importDialog of
            Just (ConfirmingImport draft) ->
                viewImportConfirmation active.data.board draft

            Just (ImportSucceeded summary) ->
                viewImportResult (Ok summary)

            Just (ImportFailed error) ->
                viewImportResult (Err error)

            Nothing ->
                Html.text ""
        ]


viewImportResult : Result String ImportSummary -> Html FrontendMsg
viewImportResult outcome =
    Html.div [ Attr.class "fixed inset-0 z-50 flex items-center justify-center bg-black/40 p-3" ]
        [ Html.div
            [ Attr.class "max-h-[90vh] w-full max-w-md space-y-3 overflow-auto rounded-sm border border-slate-300 bg-white p-4 text-slate-900 shadow-lg"
            , Attr.attribute "role" "dialog"
            , Attr.attribute "aria-modal" "true"
            , Attr.attribute "aria-labelledby" "import-result-title"
            , Events.on "keydown"
                (Decode.field "key" Decode.string
                    |> Decode.andThen
                        (\key ->
                            if key == "Escape" then
                                Decode.succeed DismissImportResult

                            else
                                Decode.fail "Otra tecla"
                        )
                )
            ]
            (case outcome of
                Ok summary ->
                    [ Html.h2 [ Attr.id "import-result-title", Attr.class "text-base font-semibold text-emerald-800" ]
                        [ Html.text "Respaldo importado correctamente" ]
                    , Html.div [ Attr.class "rounded-sm border border-emerald-300 bg-emerald-50 p-2.5 text-xs text-emerald-900" ]
                        [ Html.p [ Attr.class "mb-1 font-semibold" ] [ Html.text "Registros cargados en el tablero:" ]
                        , Html.ul [ Attr.class "space-y-0.5" ]
                            [ Html.li [] [ Html.text ("Oportunidades y responsabilidades: " ++ String.fromInt summary.opportunities) ]
                            , Html.li [] [ Html.text ("Procesos: " ++ String.fromInt summary.processes) ]
                            , Html.li [] [ Html.text ("Pendientes: " ++ String.fromInt summary.pending) ]
                            , Html.li [] [ Html.text ("Trabajos profundos: " ++ String.fromInt summary.works) ]
                            ]
                        ]
                    , Html.div [ Attr.class "flex justify-end pt-1" ]
                        [ Html.button
                            [ Attr.id "import-ok"
                            , Attr.type_ "button"
                            , Events.onClick DismissImportResult
                            , Attr.class "rounded-sm bg-emerald-800 px-3 py-1 text-xs font-semibold text-white hover:bg-emerald-900"
                            ]
                            [ Html.text "OK" ]
                        ]
                    ]

                Err error ->
                    [ Html.h2 [ Attr.id "import-result-title", Attr.class "text-base font-semibold text-red-800" ]
                        [ Html.text "No se pudo importar el respaldo" ]
                    , Html.div [ Attr.attribute "role" "alert", Attr.class "font-prose rounded-sm border border-red-300 bg-red-50 p-2.5 text-sm text-red-900" ]
                        [ Html.text error ]
                    , Html.p [ Attr.class "text-xs text-slate-600" ]
                        [ Html.text "El tablero actual no se modificó." ]
                    , Html.div [ Attr.class "flex justify-end pt-1" ]
                        [ Html.button
                            [ Attr.id "import-ok"
                            , Attr.type_ "button"
                            , Events.onClick DismissImportResult
                            , Attr.class "rounded-sm border border-slate-300 bg-white px-3 py-1 text-xs font-semibold text-slate-800 hover:bg-slate-50"
                            ]
                            [ Html.text "OK" ]
                        ]
                    ]
            )
        ]


viewImportConfirmation : Domain.Board -> ImportDraft -> Html FrontendMsg
viewImportConfirmation current draft =
    let
        currentCount =
            Dict.size current.opportunities
                + Dict.size current.activities
                + Dict.size current.processes
    in
    Html.div [ Attr.class "fixed inset-0 z-50 flex items-center justify-center bg-black/40 p-3" ]
        [ Html.div
            [ Attr.class "max-h-[90vh] w-full max-w-lg space-y-2.5 overflow-auto rounded-sm border border-slate-300 bg-white p-4 text-slate-900 shadow-lg"
            , Attr.attribute "role" "dialog"
            , Attr.attribute "aria-modal" "true"
            , Attr.attribute "aria-labelledby" "import-confirm-title"
            , Events.on "keydown"
                (Decode.field "key" Decode.string
                    |> Decode.andThen
                        (\key ->
                            if key == "Escape" then
                                Decode.succeed CancelImport

                            else
                                Decode.fail "Otra tecla"
                        )
                )
            ]
            [ Html.button [ Attr.class "sr-only", Events.onFocus (FocusImport "import-confirm") ] [ Html.text "Ir al final del diálogo" ]
            , Html.h2 [ Attr.id "import-confirm-title", Attr.class "text-base font-semibold text-slate-900" ]
                [ Html.text "Confirmar reemplazo del tablero" ]
            , Html.p [ Attr.class "text-xs text-slate-600" ]
                [ Html.text ("Archivo validado: " ++ draft.fileName) ]
            , Html.div [ Attr.class "font-prose rounded-sm border border-amber-300 bg-amber-50 p-2.5 text-sm text-amber-900" ]
                [ Html.text
                    (if currentCount > 0 then
                        "Esta operación reemplazará por completo todos los registros actuales del tablero (incluidos historial, bloqueos y notas) por el contenido del respaldo. Todos los registros actuales ausentes del archivo JSON serán retirados."

                     else
                        "Esta operación cargará el respaldo como estado completo del tablero (reemplazando cualquier historial o bloqueo previo)."
                    )
                ]
            , Html.div [ Attr.class "space-y-1 text-xs" ]
                [ Html.p [ Attr.class "font-semibold text-slate-800" ] [ Html.text "Contenido del respaldo:" ]
                , Html.ul [ Attr.class "grid grid-cols-2 gap-x-4 gap-y-0.5 text-slate-700" ]
                    [ Html.li [] [ Html.text ("Oportunidades y resp.: " ++ String.fromInt draft.summary.opportunities) ]
                    , Html.li [] [ Html.text ("Procesos: " ++ String.fromInt draft.summary.processes) ]
                    , Html.li [] [ Html.text ("Pendientes: " ++ String.fromInt draft.summary.pending) ]
                    , Html.li [] [ Html.text ("Trabajos profundos: " ++ String.fromInt draft.summary.works) ]
                    ]
                ]
            , if currentCount > 0 then
                Html.div [ Attr.class "space-y-1 border-t border-slate-200 pt-2 text-xs text-slate-600" ]
                    [ Html.p [ Attr.class "font-semibold text-slate-700" ] [ Html.text "Tablero actual que será reemplazado:" ]
                    , Html.ul [ Attr.class "grid grid-cols-2 gap-x-4 gap-y-0.5" ]
                        [ Html.li [] [ Html.text ("Oportunidades y resp.: " ++ String.fromInt (Dict.size current.opportunities)) ]
                        , Html.li [] [ Html.text ("Procesos: " ++ String.fromInt (Dict.size current.processes)) ]
                        , Html.li [] [ Html.text ("Pendientes: " ++ String.fromInt (Dict.size (Domain.pendings current))) ]
                        , Html.li [] [ Html.text ("Trabajos profundos: " ++ String.fromInt (activeWorkCount current)) ]
                        ]
                    ]

              else
                Html.text ""
            , Html.div [ Attr.class "flex flex-wrap justify-end gap-2 pt-2" ]
                [ Html.button
                    [ Attr.id "import-cancel"
                    , Attr.type_ "button"
                    , Events.onClick CancelImport
                    , Attr.class "rounded-sm border border-slate-300 px-2.5 py-1 text-xs font-medium text-slate-800 hover:bg-slate-50"
                    ]
                    [ Html.text "Cancelar" ]
                , Html.button
                    [ Attr.id "import-confirm"
                    , Attr.type_ "button"
                    , Events.onClick ConfirmImport
                    , Attr.class "rounded-sm bg-red-700 px-2.5 py-1 text-xs font-medium text-white hover:bg-red-800"
                    ]
                    [ Html.text "Reemplazar tablero" ]
                ]
            , Html.button [ Attr.class "sr-only", Events.onFocus (FocusImport "import-cancel") ] [ Html.text "Volver al inicio del diálogo" ]
            ]
        ]


toolbarClass : String
toolbarClass =
    "rounded-sm border border-slate-300 px-2 py-0.5 text-xs hover:bg-slate-50 disabled:cursor-not-allowed disabled:opacity-40"


userLabel : User -> String
userLabel user =
    case user of
        UserOne ->
            "Rolo"

        UserTwo ->
            "Dot"
