module ActivityUi exposing (Model, Msg(..), action, activityTip, blockedTip, init, isModal, openConversion, review, subscriptions, update, view, zones)

import Activity
import Dict
import Domain exposing (ActivityRef(..), ActivityTarget(..), Board, Change(..), Impact, Ref, User(..))
import Html exposing (Html)
import Html.Attributes as A
import Html.Events as E
import Json.Decode as Decode
import RelationSelect
import WorkPlan as W


type alias Model =
    { dialog : Dialog, drag : Maybe ( ActivityRef, Int ), error : Maybe String, relationSelect : RelationSelect.Model }


type Dialog
    = Closed
    | Requirements ActivityTarget (List ActivityRef)
    | Conversion Ref String String
    | Review Int Change Impact


type Msg
    = Open ActivityRef
    | Toggle ActivityRef Bool
    | Save
    | BeginDrag ActivityRef
    | EndDrag
    | DropOn ActivityRef
    | ToWork
    | ToPending
    | RelationSelectMsg RelationSelect.Msg
    | Count String
    | Confirm
    | Cancel
    | Noop
    | Focus String


init : Model
init =
    { dialog = Closed, drag = Nothing, error = Nothing, relationSelect = RelationSelect.init }


subscriptions : Model -> Sub Msg
subscriptions model =
    Sub.map RelationSelectMsg (RelationSelect.subscriptions model.relationSelect)


isModal : Model -> Bool
isModal model =
    model.dialog /= Closed


review : Int -> Change -> Impact -> Model -> Model
review revision change impact model =
    { model | dialog = Review revision change impact, error = Nothing, drag = Nothing }


openConversion : Ref -> String -> Model -> Model
openConversion ref link model =
    { model
        | dialog = Conversion ref link "1"
        , drag = Nothing
        , error = Nothing
        , relationSelect = RelationSelect.init
    }


workHasRealized : Board -> Ref -> Bool
workHasRealized board ref =
    Dict.get ref.id board.activities
        |> Maybe.map Domain.activityHasRealized
        |> Maybe.withDefault False


targetRef : ActivityTarget -> ActivityRef
targetRef value =
    case value of
        PendingTarget ref ->
            ActivityRef ref.id

        WorkTarget ref ->
            ActivityRef ref.id


target : Board -> ActivityRef -> Maybe ActivityTarget
target board (ActivityRef id) =
    Dict.get id board.activities
        |> Maybe.andThen
            (\item ->
                case item.modalidad of
                    Domain.Simple _ ->
                        Just (PendingTarget (Domain.ref item))

                    Domain.Trabajo _ _ ->
                        Just (WorkTarget (Domain.ref item))

                    Domain.Cita _ _ ->
                        Nothing

                    Domain.Separador ->
                        Nothing
            )


relation : Board -> ActivityRef -> Maybe W.Link
relation board (ActivityRef id) =
    Dict.get id board.activities |> Maybe.andThen Domain.activityLink


update : User -> Domain.ActivityFilter -> Msg -> Board -> Model -> ( Model, Cmd Msg, Maybe Change )
update user selected msg board model =
    let
        local updated =
            ( updated, Cmd.none, Nothing )

        send change =
            ( init, Cmd.none, Just change )

        toWork reference =
            local { model | dialog = Conversion reference (relation board (ActivityRef reference.id) |> Maybe.map W.linkId |> Maybe.withDefault "") "1", drag = Nothing, relationSelect = RelationSelect.init }

        dropped accept =
            case model.drag of
                Just ( ref, revision ) ->
                    if revision == board.revision then
                        target board ref |> Maybe.map accept |> Maybe.withDefault (local init)

                    else
                        local { model | drag = Nothing, error = Just "El tablero cambió durante el arrastre. Vuelve a intentarlo." }

                Nothing ->
                    local model
    in
    case msg of
        Open ref ->
            local { model | dialog = target board ref |> Maybe.map (\value -> Requirements value (Activity.prerequisites ref board)) |> Maybe.withDefault Closed, error = Nothing }

        BeginDrag ref ->
            local { model | drag = Just ( ref, board.revision ) }

        EndDrag ->
            local { model | drag = Nothing }

        DropOn destination ->
            let
                filteredLink =
                    case selected of
                        Domain.OpportunityFilter id ->
                            Just (W.OpportunityLink id)

                        Domain.ProcessFilter id ->
                            Just (W.ProcessLink id)

                        _ ->
                            Nothing
            in
            case ( filteredLink, selected, model.drag ) of
                ( Just targetLink, _, Just ( source, revision ) ) ->
                    if source /= destination && relation board source == Just targetLink && relation board destination == Just targetLink then
                        case target board source of
                            Just value ->
                                send (SetRequirements revision value (destination :: Activity.prerequisites source board))

                            Nothing ->
                                local init

                    else
                        local { model | drag = Nothing }

                ( Nothing, Domain.AllActivities, Just ( ActivityRef source, revision ) ) ->
                    let
                        ids =
                            Activity.orderedWorks board |> List.filter (\work -> work.status == W.Open) |> List.map .id

                        index id =
                            ids |> List.indexedMap Tuple.pair |> List.filter (Tuple.second >> (==) id) |> List.head |> Maybe.map Tuple.first
                    in
                    case ( target board (ActivityRef source), index source, index (Domain.activityId destination) ) of
                        ( Just (WorkTarget reference), Just before, Just after ) ->
                            send (MoveWork revision reference (after - before))

                        _ ->
                            local { model | drag = Nothing }

                _ ->
                    local { model | drag = Nothing }

        Toggle ref checked ->
            case model.dialog of
                Requirements value refs ->
                    local
                        { model
                            | dialog =
                                Requirements value
                                    (if checked then
                                        refs ++ [ ref ]

                                     else
                                        List.filter ((/=) ref) refs
                                    )
                        }

                _ ->
                    local model

        Save ->
            case model.dialog of
                Requirements value refs ->
                    send (SetRequirements board.revision value refs)

                Conversion ref link count ->
                    case ( Domain.workLinks board |> List.filter (\item -> W.linkId item.link == link) |> List.head, String.toInt count ) of
                        ( Just snapshot, Just quantity ) ->
                            send (ConvertToWork board.revision ref snapshot.link quantity)

                        _ ->
                            local { model | error = Just "Elige una relación y un número de bloques válido." }

                _ ->
                    local model

        ToWork ->
            case model.dialog of
                Requirements (PendingTarget ref) _ ->
                    toWork ref

                _ ->
                    dropped
                        (\value ->
                            case value of
                                PendingTarget ref ->
                                    toWork ref

                                _ ->
                                    local init
                        )

        ToPending ->
            let
                toPending reference =
                    if workHasRealized board reference then
                        local { model | error = Just "No se puede convertir a pendiente porque ya tiene bloques realizados." }

                    else
                        send (ConvertToPending board.revision reference)
            in
            case model.dialog of
                Requirements (WorkTarget ref) _ ->
                    toPending ref

                _ ->
                    dropped
                        (\value ->
                            case value of
                                WorkTarget ref ->
                                    toPending ref

                                _ ->
                                    local init
                        )

        RelationSelectMsg pickerMsg ->
            case model.dialog of
                Conversion ref link count ->
                    let
                        ( picker, cmd, value ) =
                            RelationSelect.update (RelationSelect.optionsFromBoard board (Just link)) pickerMsg model.relationSelect
                    in
                    ( { model | dialog = Conversion ref (Maybe.withDefault link value) count, relationSelect = picker }
                    , Cmd.map RelationSelectMsg cmd
                    , Nothing
                    )

                _ ->
                    local model

        Count value ->
            case model.dialog of
                Conversion ref link _ ->
                    local { model | dialog = Conversion ref link value }

                _ ->
                    local model

        Confirm ->
            case model.dialog of
                Review revision change impact ->
                    if user == UserOne then
                        send (ConfirmImpact revision impact change)

                    else
                        local { model | error = Just "Solo Rolo puede confirmar este impacto." }

                _ ->
                    local model

        Cancel ->
            local init

        Noop ->
            local model

        Focus _ ->
            local model


action : User -> Board -> String -> ActivityRef -> Html Msg
action user board label ref =
    let
        control =
            Html.button
                [ A.type_ "button", A.class "activity-action", A.title "Requisitos / convertir"
                , A.attribute "aria-label" "Requisitos / convertir", E.onClick (Open ref)
                ]
                [ Html.text label ]
    in
    case target board ref of
        Just (WorkTarget _) ->
            if user == UserOne then control else Html.text ""

        Just (PendingTarget _) ->
            control

        Nothing ->
            Html.text ""


blockedTip : Board -> ActivityRef -> String
blockedTip board ref =
    case Activity.unfinished ref board of
        [] ->
            ""

        missing ->
            "Bloqueado por: " ++ String.join ", " (List.map (Activity.title board) missing)


activityTip : Board -> ActivityRef -> String
activityTip board ref =
    let
        relationLine =
            case relation board ref of
                Just (W.OpportunityLink id) ->
                    case Dict.get id board.opportunities of
                        Just opp ->
                            Domain.kindLabel opp.fields.kind ++ ": " ++ opp.fields.title

                        Nothing ->
                            "Sin relación"

                Just (W.ProcessLink id) ->
                    case Dict.get id board.processes of
                        Just proc ->
                            "Proceso: " ++ proc.fields.client

                        Nothing ->
                            "Sin relación"

                Nothing ->
                    "Sin relación"

        blocked =
            blockedTip board ref
    in
    if String.isEmpty blocked then
        relationLine

    else
        relationLine ++ "\n" ++ blocked


zones : User -> Html Msg
zones user =
    if user /= UserOne then
        Html.text ""

    else
        Html.div [ A.class "grid grid-cols-2 gap-2" ]
            (List.map
                (\( msg, label ) ->
                    Html.div
                        [ A.class "rounded-sm border border-dashed border-violet-300 px-2 py-1 text-center text-xs text-violet-800"
                        , E.preventDefaultOn "dragover" (Decode.succeed ( Noop, True ))
                        , E.preventDefaultOn "drop" (Decode.succeed ( msg, True ))
                        ]
                        [ Html.span [ A.class "font-medium" ] [ Html.text label ]
                        , Html.span [ A.class "ml-1.5 opacity-75" ] [ Html.text "(arrastra aquí)" ]
                        ]
                )
                [ ( ToWork, "→ Trabajo" ), ( ToPending, "→ Pendiente" ) ]
            )


button : Msg -> String -> Html Msg
button msg label =
    Html.button [ A.type_ "button", E.onClick msg, A.class "rounded-sm border border-slate-300 px-1.5 py-0.5 text-xs hover:bg-slate-50 focus-visible:outline focus-visible:outline-2 focus-visible:outline-violet-700" ] [ Html.text label ]


choiceLabel : Board -> ActivityRef -> String
choiceLabel board ref =
    let
        kind =
            case target board ref of
                Just (WorkTarget _) ->
                    "Trabajo"

                _ ->
                    "Pendiente"
    in
    kind ++ " · " ++ Activity.title board ref ++ " · " ++ Domain.activityId ref


view : User -> Board -> Model -> Html Msg
view user board model =
    let
        candidates =
            Dict.values board.activities
                |> List.filter (\item -> not item.deleted && item.modalidad /= Domain.Separador)
                |> List.map (.id >> ActivityRef)

        content =
            case model.dialog of
                Closed ->
                    []

                Requirements value refs ->
                    [ Html.h3 [ A.id "activity-title", A.class "text-lg font-semibold" ] [ Html.text (Activity.title board (targetRef value)) ]
                    , Html.fieldset [ A.class "max-h-72 space-y-2 overflow-auto" ]
                        (Html.legend [] [ Html.text "Requisitos (pueden pertenecer a otra relación)" ]
                            :: (candidates |> List.filter ((/=) (targetRef value)) |> List.map (\ref -> Html.label [ A.class "flex gap-2" ] [ Html.input [ A.type_ "checkbox", A.checked (List.member ref refs), E.onCheck (Toggle ref) ] [], Html.text (choiceLabel board ref) ]))
                        )
                    , button Save "Guardar requisitos"
                    , if user == UserOne then
                        case value of
                            PendingTarget _ ->
                                button ToWork "Convertir en trabajo"

                            WorkTarget ref ->
                                if workHasRealized board ref then
                                    Html.p [ A.class "text-xs text-slate-600" ]
                                        [ Html.text "No se puede convertir a pendiente porque ya tiene bloques realizados." ]

                                else
                                    button ToPending "Convertir en pendiente"

                      else
                        Html.text ""
                    ]

                Conversion ref link count ->
                    [ Html.h3 [ A.id "activity-title", A.class "text-lg font-semibold" ] [ Html.text "Convertir en trabajo sin agendar" ]
                    , Html.p [] [ Html.text (Activity.title board (ActivityRef ref.id)) ]
                    , Html.div []
                        [ Html.label [ A.for "activity-relation" ] [ Html.text "Relación" ]
                        , RelationSelect.view
                            { id = "activity-relation"
                            , toMsg = RelationSelectMsg
                            , selected = link
                            , placeholder = "Selecciona…"
                            , disabled = False
                            , options = RelationSelect.optionsFromBoard board (Just link)
                            , specialOptions = []
                            }
                            model.relationSelect
                        ]
                    , Html.label [ A.class "block" ] [ Html.text "Bloques previstos", Html.input [ A.class "block rounded border p-2", A.type_ "number", A.min "1", A.max "1000", A.value count, E.onInput Count ] [] ]
                    , button Save "Convertir"
                    ]

                Review _ _ impact ->
                    [ Html.h3 [ A.id "activity-title", A.class "text-lg font-semibold" ] [ Html.text "Confirmar impacto" ]
                    , Html.p [] [ Html.text "Cancelar conserva todos los datos y horarios. Confirmar aplica el cambio y libera únicamente estas reservas:" ]
                    , Html.ul [] (List.map (\reservation -> Html.li [] [ Html.text (Activity.title board (ActivityRef reservation.workId) ++ " · " ++ W.slotKey reservation.slot ++ " · " ++ W.slotLabel reservation.slot.index) ]) impact.releases)
                    , Html.p [] [ Html.text "Se retirarán estos vínculos de requisitos:" ]
                    , Html.ul [] (List.map (\edge -> Html.li [] [ Html.text (Activity.title board edge.dependent ++ " espera a " ++ Activity.title board edge.requirement) ]) impact.removed)
                    , if user == UserOne then
                        button Confirm "Confirmar cambio"

                      else
                        Html.p [ A.attribute "role" "alert" ] [ Html.text "Solo Rolo puede confirmar este impacto. No se guardó ningún cambio." ]
                    ]
    in
    if model.dialog == Closed then
        Html.text ""

    else
        Html.div [ A.class "fixed inset-0 z-50 flex items-center justify-center bg-black/40 p-3" ]
            [ Html.div
                [ A.class "activity-dialog max-h-[90vh] w-full max-w-lg space-y-2.5 overflow-auto rounded-sm border border-slate-300 bg-white p-3.5 text-sm text-slate-900 shadow-lg"
                , A.attribute "role" "dialog"
                , A.attribute "aria-modal" "true"
                , A.attribute "aria-labelledby" "activity-title"
                , E.on "keydown"
                    (Decode.field "key" Decode.string
                        |> Decode.andThen
                            (\key ->
                                if key == "Escape" then
                                    Decode.succeed Cancel

                                else
                                    Decode.fail "Otra tecla"
                            )
                    )
                ]
                ([ Html.button [ A.class "sr-only", E.onFocus (Focus "activity-cancel") ] [ Html.text "Volver al final del diálogo" ]
                 , Html.button [ A.id "activity-first", A.type_ "button", E.onClick Cancel, A.class "rounded-sm border border-slate-300 px-2 py-0.5 text-xs" ] [ Html.text "Cerrar sin guardar" ]
                 ]
                    ++ content
                    ++ [ model.error |> Maybe.map (\error -> Html.p [ A.attribute "role" "alert", A.class "text-xs text-red-700" ] [ Html.text error ]) |> Maybe.withDefault (Html.text ""), Html.button [ A.id "activity-cancel", A.type_ "button", E.onClick Cancel, A.class "rounded-sm border border-slate-300 px-2 py-0.5 text-xs" ] [ Html.text "Cancelar" ], Html.button [ A.class "sr-only", E.onFocus (Focus "activity-first") ] [ Html.text "Volver al inicio del diálogo" ] ]
                )
            ]
