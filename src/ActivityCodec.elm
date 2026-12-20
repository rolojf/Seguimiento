module ActivityCodec exposing (LegacyState, decoder, encode, legacyDecoder, modality, modalityDecoder)

import Dict exposing (Dict)
import Domain exposing (ActivityRef(..), ActivityState, DailySlot, Modalidad(..), PendingOrigin(..), Requirement)
import Json.Decode as D exposing (Decoder)
import Json.Encode as E
import WorkCodec
import WorkDate


encode : ActivityState -> E.Value
encode state =
    E.object
        [ ( "requirements", E.list edge state.requirements )
        , ( "workOrder", E.list E.string state.workOrder )
        , ( "slotsDiarios", E.dict identity dailySlot state.dailySlots )
        ]


dailySlot : DailySlot -> E.Value
dailySlot value =
    E.object
        [ ( "dia", E.string (WorkDate.iso value.day) )
        , ( "hora", E.int value.hour )
        ]


edge : Requirement -> E.Value
edge value =
    E.object
        [ ( "dependent", E.string (Domain.activityId value.dependent) )
        , ( "requirement", E.string (Domain.activityId value.requirement) )
        ]


decoder : Decoder ActivityState
decoder =
    D.map3 ActivityState
        (D.field "requirements" (D.list (edgeDecoder (D.map ActivityRef D.string))))
        (D.field "workOrder" (D.list D.string))
        (D.keyValuePairs D.value
            |> D.andThen
                (\pairs ->
                    if List.any (Tuple.first >> (==) "slotsDiarios") pairs then
                        D.field "slotsDiarios" (D.dict dailySlotDecoder)

                    else
                        D.succeed Dict.empty
                )
        )


dailySlotDecoder : Decoder DailySlot
dailySlotDecoder =
    WorkCodec.strict [ "dia", "hora" ]
        (D.map2 DailySlot
            (D.field "dia" WorkCodec.day)
            (D.field "hora"
                (D.int
                    |> D.andThen
                        (\hour ->
                            if hour >= 7 && hour <= 22 then
                                D.succeed hour

                            else
                                D.fail "La hora del slot diario debe estar entre 7 y 22."
                        )
                )
            )
        )


edgeDecoder : Decoder ActivityRef -> Decoder Requirement
edgeDecoder ref =
    D.map2 Requirement (D.field "dependent" ref) (D.field "requirement" ref)


modality : Modalidad -> E.Value
modality value =
    let
        fields kind extra =
            E.object (( "type", E.string kind ) :: extra)

        link maybeLink =
            Maybe.map WorkCodec.link maybeLink |> Maybe.withDefault E.null

        blocks list =
            ( "blocks", E.list WorkCodec.block list )
    in
    case value of
        Simple relation ->
            fields "simple" [ ( "link", link relation ) ]

        Trabajo relation list ->
            fields "work" [ ( "link", WorkCodec.link relation ), blocks list ]

        Cita relation list ->
            fields "appointment" [ ( "link", link relation ), blocks list ]

        Separador ->
            fields "separator" []


modalityDecoder : Decoder Modalidad
modalityDecoder =
    let
        optionalLink =
            D.field "link" (D.nullable WorkCodec.linkDecoder)

        blocks =
            D.field "blocks" (D.list WorkCodec.blockDecoder)
    in
    D.field "type" D.string
        |> D.andThen
            (\kind ->
                case kind of
                    "simple" ->
                        WorkCodec.strict [ "type", "link" ] (D.map Simple optionalLink)

                    "work" ->
                        WorkCodec.strict [ "type", "link", "blocks" ] (D.map2 Trabajo (D.field "link" WorkCodec.linkDecoder) blocks)

                    "appointment" ->
                        WorkCodec.strict [ "type", "link", "blocks" ] (D.map2 Cita optionalLink blocks)

                    "separator" ->
                        WorkCodec.strict [ "type" ] (D.succeed Separador)

                    _ ->
                        D.fail "Modalidad de actividad desconocida."
            )


-- V7–V8 encoded the current modality at both ends of each edge.
type alias LegacyState =
    { requirements : List Requirement
    , workOrigins : Dict String PendingOrigin
    , workOrder : List String
    }


legacyDecoder : Decoder LegacyState
legacyDecoder =
    D.map3 LegacyState
        (D.field "requirements" (D.list (edgeDecoder legacyRef)))
        (D.field "workOrigins" (D.dict (D.map2 ProcessTask (D.field "processId" D.string) (D.field "taskId" D.string))))
        (D.field "workOrder" (D.list D.string))


legacyRef : Decoder ActivityRef
legacyRef =
    D.field "type" D.string
        |> D.andThen
            (\kind ->
                if kind == "pending" || kind == "work" then
                    D.map ActivityRef (D.field "id" D.string)

                else
                    D.fail "Tipo de referencia desconocido."
            )
