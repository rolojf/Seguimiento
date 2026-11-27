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
    { id : Maybe String, modality : Maybe String, start : Maybe WorkDate.Day, end : Maybe WorkDate.Day, state : String, offset : Int, limit : Int, revision : Maybe Int }


decoder : D.Decoder Query
decoder =
    D.keyValuePairs D.value
        |> D.andThen
            (\fields ->
                if List.all (\( key, _ ) -> List.member key [ "id", "modalidad", "desde", "hasta", "estado", "desplazamiento", "limite", "revision" ]) fields then
                    D.map8 Query
                        (optional "id" Nothing (D.map Just D.string))
                        (optional "modalidad" Nothing (D.map Just D.string))
                        (optional "desde" Nothing (D.map Just WorkCodec.day))
                        (optional "hasta" Nothing (D.map Just WorkCodec.day))
                        (optional "estado" "abiertos" D.string)
                        (optional "desplazamiento" 0 D.int)
                        (optional "limite" 50 D.int)
                        (optional "revision" Nothing (D.map Just D.int))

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


run : Query -> Domain.Board -> Result String E.Value
run query board =
    if not (List.member query.modality [ Nothing, Just "trabajo", Just "cita" ]) then
        Err "Modalidad inválida; usa trabajo o cita."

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
                        , ( "propuestas", E.list WorkCodec.proposal (Dict.values (Domain.agenda board).proposals) )
                        , ( "relaciones", E.list WorkCodec.snapshot (Domain.workLinks board) )
                        , ( "disponibilidad", E.list (availability (Domain.agenda board)) dates )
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


availability : W.Model -> WorkDate.Day -> E.Value
availability model day =
    let
        proposals =
            W.proposalSlots model

        free index =
            let
                time =
                    W.Slot day index
            in
            W.isFree model time && not (List.any (\( _, _, proposed ) -> proposed == time) proposals)
    in
    E.object
        [ ( "fecha", E.string (WorkDate.iso day) )
        , ( "bloqueados", E.list (W.slotLabel >> E.string) (W.blocked model day) )
        , ( "libres", E.list (W.slotLabel >> E.string) (List.range 0 31 |> List.filter free) )
        , ( "propuestas"
          , E.list
                (\( id, title, time ) -> E.object [ ( "id", E.string id ), ( "titulo", E.string title ), ( "horario", WorkCodec.slot time ) ])
                (proposals |> List.filter (\( _, _, time ) -> time.day == day))
          )
        ]
