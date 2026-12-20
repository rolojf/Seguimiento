module RPC exposing (lamdera_handleEndpoints)

import Access
import BoardApi
import Dict
import Domain
import Json.Decode as Decode
import Json.Encode as Encode
import LamderaRPC exposing (HttpBody(..), StatusCode(..))
import Task
import Time
import Types


type Route
    = ReadRoute BoardApi.Endpoint
    | WriteRoute BoardApi.WriteEndpoint


type ApiError
    = Unauthorized
    | Forbidden
    | UnknownEndpoint
    | UnsupportedBody
    | InvalidBody
    | QueryRejected BoardApi.QueryError
    | WriteRejected BoardApi.WriteError


lamdera_handleEndpoints : Encode.Value -> LamderaRPC.HttpRequest -> Types.BackendModel -> ( LamderaRPC.RPCResult, Types.BackendModel, Cmd Types.BackendMsg )
lamdera_handleEndpoints _ request model =
    case authenticate request.headers |> Result.andThen (\access -> dispatch access request model.clock model.board) of
        Ok ( status, body, command ) ->
            -- ResultRaw discards model changes; only Backend applies queued writes.
            ( toResponse status body, model, command )

        Err error ->
            ( toResponse (errorStatus error) (errorBody error), model, Cmd.none )


authenticate : LamderaRPC.Headers -> Result ApiError Access.ReadAccess
authenticate headers =
    bearerToken headers
        |> Result.andThen
            (\token ->
                Access.verifyReadKey token
                    |> Result.fromMaybe Unauthorized
            )


bearerToken : LamderaRPC.Headers -> Result ApiError String
bearerToken headers =
    case headerValues "authorization" headers of
        [ authorization ] ->
            case String.split " " authorization |> List.filter ((/=) "") of
                [ scheme, token ] ->
                    if String.toLower scheme == "bearer" then
                        Ok token

                    else
                        Err Unauthorized

                _ ->
                    Err Unauthorized

        _ ->
            Err Unauthorized


headerValues : String -> LamderaRPC.Headers -> List String
headerValues name headers =
    headers
        |> Dict.toList
        |> List.filter (\( key, _ ) -> String.toLower key == String.toLower name)
        |> List.map Tuple.second


dispatch : Access.ReadAccess -> LamderaRPC.HttpRequest -> Maybe Int -> Domain.Board -> Result ApiError ( StatusCode, Encode.Value, Cmd Types.BackendMsg )
dispatch _ request clock board =
    route request.endpoint
        |> Result.andThen
            (\endpoint ->
                case endpoint of
                    ReadRoute readEndpoint ->
                        jsonBody request
                            |> Result.andThen (BoardApi.decode readEndpoint >> Result.mapError QueryRejected)
                            |> Result.andThen (\query -> BoardApi.run clock query board |> Result.mapError QueryRejected)
                            |> Result.map (\value -> ( StatusOK, value, Cmd.none ))

                    WriteRoute writeEndpoint ->
                        writeAccess request.headers
                            |> Result.andThen
                                (\access ->
                                    jsonBody request
                                        |> Result.andThen (BoardApi.decodeWrite writeEndpoint >> Result.mapError WriteRejected)
                                        |> Result.andThen
                                            (\write ->
                                                BoardApi.checkWrite write board
                                                    |> Result.mapError WriteRejected
                                                    |> Result.map
                                                        (\_ ->
                                                            ( StatusAccepted
                                                            , BoardApi.receivedWrite write
                                                            , Task.perform (Types.ApplyApiWrite (Access.writeHash access) write) Time.now
                                                            )
                                                        )
                                            )
                                )
            )


writeAccess : LamderaRPC.Headers -> Result ApiError Access.WriteAccess
writeAccess headers =
    bearerToken headers
        |> Result.andThen (Access.verifyWriteKey >> Result.fromMaybe Forbidden)


route : String -> Result ApiError Route
route endpoint =
    case endpoint of
        "pendientes" ->
            Ok (ReadRoute BoardApi.PendingEndpoint)

        "procesos" ->
            Ok (ReadRoute BoardApi.ProcessEndpoint)

        "oportunidades" ->
            Ok (ReadRoute BoardApi.OpportunityEndpoint)

        "trabajo-profundo" ->
            Ok (ReadRoute BoardApi.WorkEndpoint)

        "gestionar-agenda" ->
            Ok (WriteRoute BoardApi.ManageAgendaEndpoint)

        "crear-pendiente" ->
            Ok (WriteRoute BoardApi.NewPendingEndpoint)

        "editar-pendiente" ->
            Ok (WriteRoute BoardApi.EditPendingEndpoint)

        "completar-pendiente" ->
            Ok (WriteRoute BoardApi.DonePendingEndpoint)

        "mover-pendiente" ->
            Ok (WriteRoute BoardApi.MovePendingEndpoint)

        "crear-separador" ->
            Ok (WriteRoute BoardApi.NewSeparatorEndpoint)

        "editar-separador" ->
            Ok (WriteRoute BoardApi.EditSeparatorEndpoint)

        "borrar-separador" ->
            Ok (WriteRoute BoardApi.DeleteSeparatorEndpoint)

        "convertir-a-trabajo" ->
            Ok (WriteRoute BoardApi.ConvertToWorkEndpoint)

        "convertir-a-pendiente" ->
            Ok (WriteRoute BoardApi.ConvertToPendingEndpoint)

        "mover-a-box" ->
            Ok (WriteRoute BoardApi.BoxEndpoint)

        "reactivar-box" ->
            Ok (WriteRoute BoardApi.ReactivateBoxEndpoint)

        "crear-proceso" ->
            Ok (WriteRoute BoardApi.NewProcessEndpoint)

        "crear-oportunidad" ->
            Ok (WriteRoute BoardApi.NewOpportunityEndpoint)

        "editar-oportunidad" ->
            Ok (WriteRoute BoardApi.EditOpportunityEndpoint)

        "sugerir-completado" ->
            Ok (WriteRoute BoardApi.SuggestDoneEndpoint)

        _ ->
            Err UnknownEndpoint


jsonBody : LamderaRPC.HttpRequest -> Result ApiError Encode.Value
jsonBody request =
    case headerValues "content-type" request.headers of
        [ contentType ] ->
            if
                (contentType
                    |> String.split ";"
                    |> List.head
                    |> Maybe.map (String.trim >> String.toLower)
                )
                    == Just "application/json"
            then
                case request.body of
                    BodyJson value ->
                        Ok value

                    BodyString body ->
                        Decode.decodeString Decode.value body
                            |> Result.mapError (\_ -> InvalidBody)

                    BodyBytes _ ->
                        Err InvalidBody

            else
                Err UnsupportedBody

        _ ->
            Err UnsupportedBody


toResponse : StatusCode -> Encode.Value -> LamderaRPC.RPCResult
toResponse status body =
    LamderaRPC.resultWith status
        [ ( "Content-Type", "application/json" )
        , ( "Cache-Control", "no-store" )
        ]
        (BodyJson body)


errorStatus : ApiError -> LamderaRPC.StatusCode
errorStatus error =
    case error of
        Unauthorized ->
            StatusUnauthorized

        Forbidden ->
            StatusForbidden

        UnknownEndpoint ->
            StatusNotFound

        UnsupportedBody ->
            StatusUnsupportedMediaType

        InvalidBody ->
            StatusBadRequest

        QueryRejected (BoardApi.InvalidQuery _) ->
            StatusBadRequest

        QueryRejected (BoardApi.StalePage _) ->
            StatusConflict

        WriteRejected BoardApi.InvalidWrite ->
            StatusBadRequest

        WriteRejected (BoardApi.RejectedWrite _) ->
            StatusBadRequest

        WriteRejected BoardApi.MissingRecord ->
            StatusNotFound

        WriteRejected (BoardApi.StaleBoard _) ->
            StatusConflict

        WriteRejected BoardApi.StaleRecord ->
            StatusConflict


errorBody : ApiError -> Encode.Value
errorBody error =
    let
        ( code, message ) =
            case error of
                Unauthorized ->
                    ( "no_autorizado", "Se requiere una credencial de lectura válida." )

                Forbidden ->
                    ( "escritura_no_permitida", "Se requiere una credencial de escritura válida." )

                UnknownEndpoint ->
                    ( "endpoint_desconocido", "La ruta de consulta no existe." )

                UnsupportedBody ->
                    ( "contenido_no_admitido", "Se requiere Content-Type: application/json." )

                InvalidBody ->
                    ( "json_invalido", "El cuerpo debe contener JSON válido." )

                QueryRejected (BoardApi.InvalidQuery _) ->
                    ( "consulta_invalida", "Los filtros o la paginación no son válidos." )

                QueryRejected (BoardApi.StalePage _) ->
                    ( "pagina_obsoleta", "La revisión cambió; reinicia desde la primera página." )

                WriteRejected BoardApi.InvalidWrite ->
                    ( "escritura_invalida", "Los campos de la escritura no son válidos." )

                WriteRejected (BoardApi.RejectedWrite reason) ->
                    ( "validacion_rechazada", reason )

                WriteRejected BoardApi.MissingRecord ->
                    ( "registro_inexistente", "El registro no existe." )

                WriteRejected (BoardApi.StaleBoard _) ->
                    ( "revision_obsoleta", "La revisión del tablero cambió; consulta el estado antes de decidir otra escritura." )

                WriteRejected BoardApi.StaleRecord ->
                    ( "version_obsoleta", "La versión del registro cambió; consulta su estado antes de decidir otra escritura." )
    in
    Encode.object
        [ ( "error", Encode.string code )
        , ( "mensaje", Encode.string message )
        ]
