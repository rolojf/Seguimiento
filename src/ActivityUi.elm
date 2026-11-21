module ActivityUi exposing (Model, Msg(..), init, isModal, review, row, update, view, zones)

import Activity
import Dict
import Domain exposing (ActivityRef(..), ActivityTarget(..), Board, Change(..), Impact, Ref, User(..))
import Html exposing (Html)
import Html.Attributes as A
import Html.Events as E
import Json.Decode as Decode
import WorkPlan as W


type alias Model =
    { dialog : Dialog, drag : Maybe ( ActivityRef, Int ), error : Maybe String }


type Dialog
    = Closed
    | Requirements ActivityTarget (List ActivityRef)
    | Conversion Ref String String String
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
    | Title String
    | Relation String
    | Count String
    | Confirm
    | Cancel
    | Noop
    | Focus String


init : Model
init =
    { dialog = Closed, drag = Nothing, error = Nothing }


isModal : Model -> Bool
isModal model =
    model.dialog /= Closed


review : Int -> Change -> Impact -> Model -> Model
review revision change impact model =
    { model | dialog = Review revision change impact, error = Nothing, drag = Nothing }


targetRef : ActivityTarget -> ActivityRef
targetRef value =
    case value of
        PendingTarget ref ->
            PendingRef ref.id

        WorkTarget ref ->
            WorkRef ref.id


target : Board -> ActivityRef -> Maybe ActivityTarget
target board ref =
    case ref of
        PendingRef id ->
            Dict.get id board.pending |> Maybe.map (Domain.ref >> PendingTarget)

        WorkRef id ->
            Dict.get id board.workPlan.works |> Maybe.map (Domain.ref >> WorkTarget)


relation : Board -> ActivityRef -> Maybe W.Link
relation board ref =
    case ref of
        PendingRef id ->
            Dict.get id board.pending |> Maybe.andThen (Domain.pendingLink board)

        WorkRef id ->
            Dict.get id board.workPlan.works |> Maybe.map .link


update : User -> Domain.ActivityFilter -> Msg -> Board -> Model -> ( Model, Maybe Change )
update user selected msg board model =
    let
        local updated =
            ( updated, Nothing )

        send change =
            ( init, Just change )

        convert ref =
            case ref of
                PendingRef id ->
                    case Dict.get id board.pending of
                        Just pending ->
                            local { model | dialog = Conversion (Domain.ref pending) (Domain.pendingTitle pending.fields.content) (Domain.pendingLink board pending |> Maybe.map W.linkId |> Maybe.withDefault "") "1", drag = Nothing }

                        Nothing ->
                            local init

                WorkRef id ->
                    case Dict.get id board.workPlan.works of
                        Just work ->
                            send (ConvertToPending board.revision (Domain.ref work))

                        Nothing ->
                            local init
    in
    case msg of
        Open ref ->
            local { model | dialog = target board ref |> Maybe.map (\value -> Requirements value (Activity.prerequisites ref board)) |> Maybe.withDefault Closed, error = Nothing }

        BeginDrag ref ->
            local { model | drag = Just ( ref, board.revision ) }

        EndDrag ->
            local { model | drag = Nothing }

        DropOn destination ->
            case ( selected, model.drag ) of
                ( Domain.OpportunityFilter id, Just ( source, revision ) ) ->
                    if source /= destination && relation board source == Just (W.OpportunityLink id) && relation board destination == Just (W.OpportunityLink id) then
                        case target board source of
                            Just value ->
                                send (SetRequirements revision value (destination :: Activity.prerequisites source board))

                            Nothing ->
                                local init

                    else
                        local { model | drag = Nothing }

                ( Domain.AllActivities, Just ( WorkRef source, revision ) ) ->
                    case destination of
                        WorkRef destinationId ->
                            let
                                ids =
                                    Activity.orderedWorks board |> List.filter (\work -> work.status == W.Open) |> List.map .id

                                index id =
                                    ids |> List.indexedMap Tuple.pair |> List.filter (Tuple.second >> (==) id) |> List.head |> Maybe.map Tuple.first |> Maybe.withDefault 0
                            in
                            case Dict.get source board.workPlan.works of
                                Just work ->
                                    send (MoveWork revision (Domain.ref work) (index destinationId - index source))

                                Nothing ->
                                    local init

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

                Conversion ref title link count ->
                    case ( Domain.workLinks board |> List.filter (\item -> W.linkId item.link == link) |> List.head, String.toInt count ) of
                        ( Just snapshot, Just quantity ) ->
                            send (ConvertToWork board.revision ref (W.Fields title snapshot.link quantity))

                        _ ->
                            local { model | error = Just "Elige una relación y un número de bloques válido." }

                _ ->
                    local model

        ToWork ->
            case model.dialog of
                Requirements (PendingTarget ref) _ ->
                    convert (PendingRef ref.id)

                _ ->
                    case model.drag of
                        Just ( PendingRef id, revision ) ->
                            if revision == board.revision then
                                convert (PendingRef id)

                            else
                                local { model | drag = Nothing, error = Just "El tablero cambió durante el arrastre. Vuelve a intentarlo." }

                        _ ->
                            local model

        ToPending ->
            case model.dialog of
                Requirements (WorkTarget ref) _ ->
                    convert (WorkRef ref.id)

                _ ->
                    case model.drag of
                        Just ( WorkRef id, revision ) ->
                            if revision == board.revision then
                                convert (WorkRef id)

                            else
                                local { model | drag = Nothing, error = Just "El tablero cambió durante el arrastre. Vuelve a intentarlo." }

                        _ ->
                            local model

        Title value ->
            case model.dialog of
                Conversion ref _ link count ->
                    local { model | dialog = Conversion ref value link count }

                _ ->
                    local model

        Relation value ->
            case model.dialog of
                Conversion ref title _ count ->
                    local { model | dialog = Conversion ref title value count }

                _ ->
                    local model

        Count value ->
            case model.dialog of
                Conversion ref title link _ ->
                    local { model | dialog = Conversion ref title link value }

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


row : User -> Board -> ActivityRef -> Html Msg
row user board ref =
    let
        missing =
            Activity.unfinished ref board

        waiting =
            Activity.dependents ref board
    in
    Html.div [ A.class "space-y-1 text-sm" ]
        [ if List.isEmpty missing then
            Html.text ""

          else
            Html.p [ A.class "text-amber-700" ] [ Html.text ("Bloqueado: " ++ String.join ", " (List.map (Activity.title board) missing)) ]
        , if List.isEmpty waiting then
            Html.text ""

          else
            Html.p [ A.class "text-slate-500" ] [ Html.text ("Esperan: " ++ String.join ", " (List.map (Activity.title board) waiting)) ]
        , case ref of
            WorkRef _ ->
                if user == UserOne then
                    button (Open ref) "Requisitos / convertir"

                else
                    Html.text ""

            PendingRef _ ->
                button (Open ref) "Requisitos / convertir"
        ]


zones : User -> Html Msg
zones user =
    if user /= UserOne then
        Html.text ""

    else
        Html.div [ A.class "my-3 grid grid-cols-2 gap-3" ]
            (List.map
                (\( msg, label ) ->
                    Html.div
                        [ A.class "rounded-lg border-2 border-dashed border-violet-300 p-3 text-center text-sm text-violet-800"
                        , E.preventDefaultOn "dragover" (Decode.succeed ( Noop, True ))
                        , E.preventDefaultOn "drop" (Decode.succeed ( msg, True ))
                        ]
                        [ Html.text label, Html.p [ A.class "text-xs" ] [ Html.text "Arrastra aquí o usa «Requisitos / convertir»." ] ]
                )
                [ ( ToWork, "Convertir en trabajo" ), ( ToPending, "Convertir en pendiente" ) ]
            )


button : Msg -> String -> Html Msg
button msg label =
    Html.button [ A.type_ "button", E.onClick msg, A.class "rounded border border-slate-300 px-3 py-2 text-sm focus-visible:outline focus-visible:outline-2 focus-visible:outline-violet-700" ] [ Html.text label ]


choiceLabel : Board -> ActivityRef -> String
choiceLabel board ref =
    case ref of
        PendingRef id ->
            "Pendiente · " ++ Activity.title board ref ++ " · " ++ id

        WorkRef id ->
            "Trabajo · " ++ Activity.title board ref ++ " · " ++ id


view : User -> Board -> Model -> Html Msg
view user board model =
    let
        candidates =
            (Dict.values board.pending |> List.filter (\item -> not item.deleted && Domain.pendingCompletion item.fields.content /= Nothing) |> List.map (\item -> PendingRef item.id))
                ++ (Dict.values board.workPlan.works |> List.filter (\item -> item.status /= W.Deleted) |> List.map (\item -> WorkRef item.id))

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

                            WorkTarget _ ->
                                button ToPending "Convertir en pendiente"

                      else
                        Html.text ""
                    ]

                Conversion _ title link count ->
                    [ Html.h3 [ A.id "activity-title", A.class "text-lg font-semibold" ] [ Html.text "Convertir en trabajo sin agendar" ]
                    , Html.label [ A.class "block" ] [ Html.text "Título del trabajo (hasta 30 caracteres)", Html.input [ A.class "block w-full rounded border p-2", A.value title, A.maxlength W.maxTitleLength, E.onInput Title ] [] ]
                    , Html.label [ A.class "block" ] [ Html.text "Relación", Html.select [ A.class "block w-full rounded border p-2", A.value link, E.onInput Relation ] (Html.option [ A.value "" ] [ Html.text "Selecciona…" ] :: List.map (\item -> Html.option [ A.value (W.linkId item.link), A.selected (W.linkId item.link == link) ] [ Html.text item.title ]) (Domain.workLinks board)) ]
                    , Html.label [ A.class "block" ] [ Html.text "Bloques previstos", Html.input [ A.class "block rounded border p-2", A.type_ "number", A.min "1", A.max "1000", A.value count, E.onInput Count ] [] ]
                    , button Save "Convertir"
                    ]

                Review _ _ impact ->
                    [ Html.h3 [ A.id "activity-title", A.class "text-lg font-semibold" ] [ Html.text "Confirmar impacto" ]
                    , Html.p [] [ Html.text "Cancelar conserva todos los datos y horarios. Confirmar aplica el cambio y libera únicamente estas reservas:" ]
                    , Html.ul [] (List.map (\reservation -> Html.li [] [ Html.text (Activity.title board (WorkRef reservation.workId) ++ " · " ++ W.slotKey reservation.slot ++ " · " ++ W.slotLabel reservation.slot.index) ]) impact.releases)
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
        Html.div [ A.class "fixed inset-0 z-50 flex items-center justify-center bg-black/40 p-4" ]
            [ Html.div
                [ A.class "max-h-[90vh] w-full max-w-xl space-y-4 overflow-auto rounded-xl bg-white p-5 text-slate-900 shadow-xl"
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
                 , Html.button [ A.id "activity-first", A.type_ "button", E.onClick Cancel, A.class "rounded border px-3 py-2" ] [ Html.text "Cerrar sin guardar" ]
                 ]
                    ++ content
                    ++ [ model.error |> Maybe.map (\error -> Html.p [ A.attribute "role" "alert" ] [ Html.text error ]) |> Maybe.withDefault (Html.text ""), Html.button [ A.id "activity-cancel", A.type_ "button", E.onClick Cancel, A.class "rounded border px-3 py-2" ] [ Html.text "Cancelar" ], Html.button [ A.class "sr-only", E.onFocus (Focus "activity-first") ] [ Html.text "Volver al inicio del diálogo" ] ]
                )
            ]
