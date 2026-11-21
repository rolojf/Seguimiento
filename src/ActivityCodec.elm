module ActivityCodec exposing (decoder, encode)

import Domain exposing (ActivityRef(..), ActivityState, PendingOrigin(..), Requirement)
import Json.Decode as D exposing (Decoder)
import Json.Encode as E



-- Kept outside WorkCodec: backup metadata must not grant new API writes.


encode : ActivityState -> E.Value
encode state =
    E.object
        [ ( "requirements", E.list edge state.requirements )
        , ( "workOrigins", E.dict identity origin state.workOrigins )
        , ( "workOrder", E.list E.string state.workOrder )
        ]


edge : Requirement -> E.Value
edge value =
    E.object [ ( "dependent", reference value.dependent ), ( "requirement", reference value.requirement ) ]


reference : ActivityRef -> E.Value
reference ref =
    let
        ( kind, id ) =
            case ref of
                PendingRef value ->
                    ( "pending", value )

                WorkRef value ->
                    ( "work", value )
    in
    E.object [ ( "type", E.string kind ), ( "id", E.string id ) ]


refDecoder : Decoder ActivityRef
refDecoder =
    D.field "type" D.string
        |> D.andThen
            (\kind ->
                case kind of
                    "pending" ->
                        D.map PendingRef (D.field "id" D.string)

                    "work" ->
                        D.map WorkRef (D.field "id" D.string)

                    _ ->
                        D.fail "Tipo de referencia desconocido."
            )


origin : PendingOrigin -> E.Value
origin value =
    case value of
        ProcessTask processId taskId ->
            E.object [ ( "processId", E.string processId ), ( "taskId", E.string taskId ) ]

        Standalone ->
            E.null


originDecoder : Decoder PendingOrigin
originDecoder =
    D.map2 ProcessTask (D.field "processId" D.string) (D.field "taskId" D.string)


decoder : Decoder ActivityState
decoder =
    D.map3 ActivityState
        (D.field "requirements" (D.list (D.map2 Requirement (D.field "dependent" refDecoder) (D.field "requirement" refDecoder))))
        (D.field "workOrigins" (D.dict originDecoder))
        (D.field "workOrder" (D.list D.string))
