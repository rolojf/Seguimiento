module WorkApi exposing (Query, decoder, run)

import Date
import Dict
import Domain
import Json.Decode as D
import Json.Encode as E
import WorkCodec
import WorkDate
import WorkPlan as W


type alias Query =
    { id : Maybe String
    , modality : Maybe String
    , start : Maybe WorkDate.Day
    , end : Maybe WorkDate.Day
    , state : String
    , location : String
    , offset : Int
    , limit : Int
    , revision : Maybe Int
    }


andMap : D.Decoder a -> D.Decoder (a -> b) -> D.Decoder b
andMap =
    D.map2 (|>)


decoder : D.Decoder Query
decoder =
    D.keyValuePairs D.value
        |> D.andThen
            (\fields ->
                if List.all (\( key, _ ) -> List.member key [ "id", "modalidad", "desde", "hasta", "estado", "ubicacion", "desplazamiento", "limite", "revision" ]) fields then
                    D.succeed Query
                        |> andMap (optional "id" Nothing (D.map Just D.string))
                        |> andMap (optional "modalidad" Nothing (D.map Just D.string))
                        |> andMap (optional "desde" Nothing (D.map Just WorkCodec.day))
                        |> andMap (optional "hasta" Nothing (D.map Just WorkCodec.day))
                        |> andMap (optional "estado" "abiertos" D.string)
                        |> andMap (optional "ubicacion" "tablero" D.string)
                        |> andMap (optional "desplazamiento" 0 D.int)
                        |> andMap (optional "limite" 50 D.int)
                        |> andMap (optional "revision" Nothing (D.map Just D.int))

                else
                    D.fail "Campos de consulta desconocidos."
            )


optional : String -> a -> D.Decoder a -> D.Decoder a
optional key fallback decode =
    D.keyValuePairs D.value
        |> D.andThen
            (\fields ->
                if List.any (Tuple.first >> (==) key) fields then
                    D.field key decode

                else
                    D.succeed fallback
            )


run : Maybe Int -> Query -> Domain.Board -> Result String E.Value
run clock query board =
    if not (List.member query.modality [ Nothing, Just "trabajo", Just "cita" ]) then
        Err "Modalidad inválida; usa trabajo o cita."

    else if not (List.member query.location [ "tablero", "box", "todas" ]) then
        Err "Ubicación inválida; usa tablero, box o todas."

    else if query.offset < 0 || query.limit < 1 || query.limit > 200 || not (List.member query.state [ "abiertos", "terminados", "borrados", "todos" ]) then
        Err "Filtros de trabajo inválidos."

    else if (query.offset > 0 && query.revision == Nothing) || (query.revision /= Nothing && query.revision /= Just board.revision) then
        Err "La revisión cambió; vuelve a consultar desde el inicio."

    else
        dateRange query.start query.end
            |> Result.map
                (\dates ->
                    let
                        works =
                            Dict.values (Domain.works board)
                                |> List.filter
                                    (\item ->
                                        (query.id == Nothing || query.id == Just item.id)
                                            && (case query.modality of
                                                    Just "trabajo" ->
                                                        not (W.isAppointment item)

                                                    Just "cita" ->
                                                        W.isAppointment item

                                                    _ ->
                                                        True
                                               )
                                            && (case query.state of
                                                    "abiertos" ->
                                                        item.status == W.Open

                                                    "terminados" ->
                                                        item.status == W.Finished

                                                    "borrados" ->
                                                        item.status == W.Deleted

                                                    _ ->
                                                        True
                                               )
                                            && (case query.location of
                                                    "tablero" ->
                                                        not item.inBox

                                                    "box" ->
                                                        item.inBox

                                                    _ ->
                                                        True
                                               )
                                    )

                        selected =
                            works |> List.drop query.offset |> List.take query.limit

                        next =
                            query.offset + List.length selected
                    in
                    E.object
                        [ ( "version", E.int 1 )
                        , ( "revision", E.int board.revision )
                        , ( "responsable", E.string "rolo" )
                        , ( "minutosTrabajo", E.int 20 )
                        , ( "minutosDescanso", E.int 10 )
                        , ( "total", E.int (List.length works) )
                        , ( "desplazamiento", E.int query.offset )
                        , ( "siguiente"
                          , if next < List.length works then
                                E.int next

                            else
                                E.null
                          )
                        , ( "trabajos", E.list WorkCodec.work selected )
                        , ( "relaciones", E.list WorkCodec.snapshot (Domain.workLinks board) )
                        , ( "disponibilidad", E.list (availability clock (Domain.agenda board)) dates )
                        ]
                )


dateRange : Maybe WorkDate.Day -> Maybe WorkDate.Day -> Result String (List WorkDate.Day)
dateRange start end =
    case ( start, end ) of
        ( Nothing, Nothing ) ->
            Ok []

        ( Just first, Just last ) ->
            let
                parsed =
                    Maybe.map2 (Date.diff Date.Days)
                        (Date.fromIsoString (WorkDate.iso first) |> Result.toMaybe)
                        (Date.fromIsoString (WorkDate.iso last) |> Result.toMaybe)
            in
            case parsed of
                Just count ->
                    if count >= 0 && count < 366 then
                        Ok (List.range 0 count |> List.map (\n -> WorkDate.shift n first))

                    else
                        Err "El rango debe abarcar entre 1 y 366 días."

                Nothing ->
                    Err "Rango inválido."

        _ ->
            Err "Indica desde y hasta juntos."


isPast : Maybe Int -> W.Slot -> Bool
isPast clock slot =
    case clock of
        Just millis ->
            let
                today =
                    WorkDate.today millis
            in
            WorkDate.iso slot.day
                < WorkDate.iso today
                || (slot.day == today && 7 * 60 + slot.index * 30 < WorkDate.minute millis)

        Nothing ->
            False


availability : Maybe Int -> W.Model -> WorkDate.Day -> E.Value
availability clock model day =
    let
        free index =
            let
                time =
                    W.Slot day index
            in
            W.isFree model time && not (isPast clock time)
    in
    E.object
        [ ( "fecha", E.string (WorkDate.iso day) )
        , ( "bloqueados", E.list (W.slotLabel >> E.string) (W.blocked model day) )
        , ( "libres", E.list (W.slotLabel >> E.string) (List.range 1 30 |> List.filter free) )
        ]
