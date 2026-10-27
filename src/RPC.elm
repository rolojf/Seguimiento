module RPC exposing (lamdera_handleEndpoints)

import Access
import BoardApi
import Dict
import Domain
import Json.Decode as Decode
import Json.Encode as Encode
import LamderaRPC exposing (HttpBody(..), StatusCode(..))
import Types


type ApiError
    = Unauthorized
    | UnknownEndpoint
    | UnsupportedBody
    | InvalidBody
    | QueryRejected BoardApi.QueryError


lamdera_handleEndpoints : Encode.Value -> LamderaRPC.HttpRequest -> Types.BackendModel -> ( LamderaRPC.RPCResult, Types.BackendModel, Cmd Types.BackendMsg )
lamdera_handleEndpoints _ request model =
    ( authenticate request.headers
        |> Result.andThen (\access -> dispatch access request model.board)
        |> toResponse
    , model
    , Cmd.none
    )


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


dispatch : Access.ReadAccess -> LamderaRPC.HttpRequest -> Domain.Board -> Result ApiError Encode.Value
dispatch _ request board =
    route request.endpoint
        |> Result.andThen
            (\endpoint ->
                jsonBody request
                    |> Result.andThen
                        (BoardApi.decode endpoint
                            >> Result.mapError QueryRejected
                        )
            )
        |> Result.andThen
            (\query ->
                BoardApi.run query board
                    |> Result.mapError QueryRejected
            )


route : String -> Result ApiError BoardApi.Endpoint
route endpoint =
    case endpoint of
        "pendientes" ->
            Ok BoardApi.PendingEndpoint

        "procesos" ->
            Ok BoardApi.ProcessEndpoint

        "oportunidades" ->
            Ok BoardApi.OpportunityEndpoint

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


toResponse : Result ApiError Encode.Value -> LamderaRPC.RPCResult
toResponse result =
    let
        ( status, body ) =
            case result of
                Ok value ->
                    ( StatusOK, value )

                Err error ->
                    ( errorStatus error, errorBody error )
    in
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


errorBody : ApiError -> Encode.Value
errorBody error =
    let
        ( code, message ) =
            case error of
                Unauthorized ->
                    ( "no_autorizado", "Se requiere una credencial de lectura válida." )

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
    in
    Encode.object
        [ ( "error", Encode.string code )
        , ( "mensaje", Encode.string message )
        ]
