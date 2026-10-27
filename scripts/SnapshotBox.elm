port module SnapshotBox exposing (main)

import Dict exposing (Dict)
import Domain
import Evergreen.Migrate.V3 as Migration
import Evergreen.V2.Types as Old
import Evergreen.V3.Types as New
import Json.Encode as E
import Lamdera exposing (ClientId, SessionId)
import Lamdera.Migrations exposing (ModelMigration(..))
import Lamdera.Wire3 as Wire
import Platform
import Types


port result : E.Value -> Cmd msg


type Msg
    = NoOp


type alias PriorOpportunity =
    { id : String, fields : Domain.OpportunityFields, dx : Float, dy : Float, status : Domain.OpportunityStatus, version : Int, createdAt : String, updatedAt : String, review : Domain.Review }


type alias PriorPending =
    { id : String, fields : Domain.PendingFields, deleted : Bool, version : Int, createdAt : String, updatedAt : String, position : Int, origin : Domain.PendingOrigin }


type alias PriorBoard =
    { opportunities : Dict String PriorOpportunity, pending : Dict String PriorPending, processes : Dict String Domain.Process, nextId : Int, revision : Int, pendingOrderRevision : Int }


type alias PriorModel =
    { board : PriorBoard, archive : Domain.Archive, sessions : Dict SessionId Types.Session, clients : Dict ClientId SessionId }


main : Program (List Int) () Msg
main =
    Platform.worker
        { init = \bytes -> ( (), result (convert bytes) )
        , update = \_ model -> ( model, Cmd.none )
        , subscriptions = \_ -> Sub.none
        }


convert : List Int -> E.Value
convert bytes =
    case Wire.bytesDecode Old.w3_decode_BackendModel (Wire.intListToBytes bytes) of
        Nothing ->
            failure "El snapshot no decodifica con el modelo V2."

        Just old ->
            case Migration.backendModel old of
                ModelMigrated ( migrated, _ ) ->
                    let
                        encoded =
                            Wire.bytesEncode (New.w3_encode_BackendModel migrated)
                    in
                    case Wire.bytesDecode Types.w3_decode_BackendModel encoded of
                        Nothing ->
                            failure "El resultado no decodifica con el modelo actual."

                        Just current ->
                            let
                                before =
                                    Debug.toString old

                                after =
                                    Debug.toString (withoutLocation current)

                                visible =
                                    List.all (\item -> item.location == Domain.OnBoard) (Dict.values current.board.opportunities)
                                        && List.all (\item -> item.location == Domain.OnBoard) (Dict.values current.board.pending)
                            in
                            if before /= after || not visible || Debug.toString migrated /= Debug.toString current then
                                failure "La comparación completa de campos falló; no se emitió una copia convertida."

                            else
                                E.object
                                    [ ( "ok", E.bool True )
                                    , ( "before", E.string before )
                                    , ( "after", E.string after )
                                    , ( "sourceRoundtrip", E.list E.int (Wire.intListFromBytes (Wire.bytesEncode (Old.w3_encode_BackendModel old))) )
                                    , ( "converted", E.list E.int (Wire.intListFromBytes encoded) )
                                    , ( "targetRoundtrip", E.list E.int (Wire.intListFromBytes (Wire.bytesEncode (Types.w3_encode_BackendModel current))) )
                                    , ( "beforeCounts"
                                      , E.object
                                            [ ( "opportunities", E.int (Dict.size old.board.opportunities) )
                                            , ( "pending", E.int (Dict.size old.board.pending) )
                                            , ( "processes", E.int (Dict.size old.board.processes) )
                                            , ( "sessions", E.int (Dict.size old.sessions) )
                                            , ( "clients", E.int (Dict.size old.clients) )
                                            ]
                                      )
                                    , ( "counts", counts current )
                                    , ( "opportunityIds", E.list E.string (Dict.keys current.board.opportunities) )
                                    , ( "pendingIds", E.list E.string (Dict.keys current.board.pending) )
                                    , ( "processIds", E.list E.string (Dict.keys current.board.processes) )
                                    ]

                _ ->
                    failure "La migración debe devolver ModelMigrated; no se permite reiniciar el modelo."


failure : String -> E.Value
failure message =
    E.object [ ( "ok", E.bool False ), ( "error", E.string message ) ]


counts : Types.BackendModel -> E.Value
counts model =
    E.object
        [ ( "opportunities", E.int (Dict.size model.board.opportunities) )
        , ( "pending", E.int (Dict.size model.board.pending) )
        , ( "processes", E.int (Dict.size model.board.processes) )
        , ( "sessions", E.int (Dict.size model.sessions) )
        , ( "clients", E.int (Dict.size model.clients) )
        ]



-- Remove only the new location field. Debug.toString canonically represents
-- every remaining value, including nested ADTs, reviews, archive and sessions.


withoutLocation : Types.BackendModel -> PriorModel
withoutLocation model =
    { board =
        { opportunities = Dict.map (\_ item -> { id = item.id, fields = item.fields, dx = item.dx, dy = item.dy, status = item.status, version = item.version, createdAt = item.createdAt, updatedAt = item.updatedAt, review = item.review }) model.board.opportunities
        , pending = Dict.map (\_ item -> { id = item.id, fields = item.fields, deleted = item.deleted, version = item.version, createdAt = item.createdAt, updatedAt = item.updatedAt, position = item.position, origin = item.origin }) model.board.pending
        , processes = model.board.processes
        , nextId = model.board.nextId
        , revision = model.board.revision
        , pendingOrderRevision = model.board.pendingOrderRevision
        }
    , archive = model.archive
    , sessions = model.sessions
    , clients = model.clients
    }
