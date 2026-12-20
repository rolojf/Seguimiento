module WorkCodec exposing (agenda, agendaDecoder, block, blockDecoder, day, edit, editDecoder, link, linkDecoder, modelDecoder, operationDecoder, slot, slotDecoder, snapshot, strict, work)

import Dict
import Json.Decode as D exposing (Decoder)
import Json.Encode as E
import WorkDate
import WorkPlan as W



-- The API and backups share one explicit format; only proposal edits decode here.


link : W.Link -> E.Value
link value =
    case value of
        W.OpportunityLink id ->
            E.object [ ( "tipo", E.string "oportunidad" ), ( "id", E.string id ) ]

        W.ProcessLink id ->
            E.object [ ( "tipo", E.string "proceso" ), ( "id", E.string id ) ]


linkDecoder : Decoder W.Link
linkDecoder =
    D.field "tipo" D.string
        |> D.andThen
            (\kind ->
                case kind of
                    "oportunidad" ->
                        D.map W.OpportunityLink (D.field "id" identifier)

                    "proceso" ->
                        D.map W.ProcessLink (D.field "id" identifier)

                    _ ->
                        D.fail "Relación inválida."
            )
        |> strict [ "tipo", "id" ]


day : Decoder WorkDate.Day
day =
    D.string |> D.andThen (WorkDate.parse >> Maybe.map D.succeed >> Maybe.withDefault (D.fail "Fecha inválida."))


slot : W.Slot -> E.Value
slot value =
    E.object [ ( "fecha", E.string (WorkDate.iso value.day) ), ( "hora", E.string (W.slotLabel value.index) ) ]


slotDecoder : Decoder W.Slot
slotDecoder =
    strict [ "fecha", "hora" ] <|
        D.map2 W.Slot
            (D.field "fecha" day)
            (D.field "hora" D.string
                |> D.andThen
                    (\label ->
                        List.range 0 31
                            |> List.filter (\index -> W.slotLabel index == label)
                            |> List.head
                            |> Maybe.map D.succeed
                            |> Maybe.withDefault (D.fail "Horario inválido: 07:00–22:30, cada media hora.")
                    )
            )


snapshot : W.Snapshot -> E.Value
snapshot value =
    E.object [ ( "relacion", link value.link ), ( "titulo", E.string value.title ), ( "color", E.string (colorName value.color) ) ]


historyValue : W.History -> E.Value
historyValue value =
    E.object
        [ ( "relacion", Maybe.map link value.link |> Maybe.withDefault E.null )
        , ( "titulo", E.string value.title )
        , ( "color", E.string (colorName value.color) )
        ]


colorName : W.Color -> String
colorName value =
    case value of
        W.AppointmentColor ->
            "cita"

        W.VentexOpportunity ->
            "ventex-oportunidad"

        W.VentexResponsibility ->
            "ventex-responsabilidad"

        W.ContractorOpportunity ->
            "contratista-oportunidad"

        W.ContractorResponsibility ->
            "contratista-responsabilidad"

        W.PersonalOpportunity ->
            "personal-oportunidad"

        W.PersonalResponsibility ->
            "personal-responsabilidad"

        W.ProcessColor ->
            "proceso"


historyDecoder : Decoder W.History
historyDecoder =
    D.map3 W.History
        (D.field "relacion" (D.nullable linkDecoder))
        (D.field "titulo" identifier)
        (D.field "color" D.string
            |> D.andThen
                (\name ->
                    [ W.AppointmentColor, W.VentexOpportunity, W.VentexResponsibility, W.ContractorOpportunity, W.ContractorResponsibility, W.PersonalOpportunity, W.PersonalResponsibility, W.ProcessColor ]
                        |> List.filter (\color -> colorName color == name)
                        |> List.head
                        |> Maybe.map D.succeed
                        |> Maybe.withDefault (D.fail "Color inválido.")
                )
        )


block : W.Block -> E.Value
block value =
    let
        fields =
            case value.state of
                W.Unscheduled ->
                    [ ( "estado", E.string "por-agendar" ) ]

                W.Scheduled time ->
                    [ ( "estado", E.string "agendado" ), ( "horario", slot time ) ]

                W.Started time history ->
                    [ ( "estado", E.string "realizado" ), ( "horario", slot time ), ( "historial", historyValue history ) ]

                W.Realized time history ->
                    [ ( "estado", E.string "realizado" ), ( "horario", slot time ), ( "historial", historyValue history ) ]
    in
    E.object (( "id", E.string value.id ) :: fields)


blockDecoder : Decoder W.Block
blockDecoder =
    D.map2 W.Block
        (D.field "id" identifier)
        (D.field "estado" D.string
            |> D.andThen
                (\state ->
                    case state of
                        "por-agendar" ->
                            D.succeed W.Unscheduled

                        "agendado" ->
                            D.map W.Scheduled (D.field "horario" slotDecoder)

                        "iniciado" ->
                            D.map2 W.Realized (D.field "horario" slotDecoder) (D.field "historial" historyDecoder)

                        "realizado" ->
                            D.map2 W.Realized (D.field "horario" slotDecoder) (D.field "historial" historyDecoder)

                        _ ->
                            D.fail "Estado de bloque inválido."
                )
        )


work : W.Work -> E.Value
work value =
    E.object
        [ ( "id", E.string value.id )
        , ( "titulo", E.string value.title )
        , ( "modalidad", E.string (if W.isAppointment value then "cita" else "trabajo") )
        , ( "relacion", W.workLink value |> Maybe.map link |> Maybe.withDefault E.null )
        , ( "version", E.int value.version )
        , ( "estado", E.string (statusName value.status) )
        , ( "ubicacion", E.string (if value.inBox then "box" else "tablero") )
        , ( "avisoDot", E.bool (value.notice == W.DotChanged) )
        , ( "bloques", E.list block value.blocks )
        , ( "porAgendar", E.int (W.remaining value) )
        ]


statusName : W.Status -> String
statusName value =
    case value of
        W.Open ->
            "abierto"

        W.Finished ->
            "terminado"

        W.Deleted ->
            "borrado"


workDecoder : Decoder W.Work
workDecoder =
    D.map6 (\id title relation status blocks version -> W.Work id title relation status blocks version W.Clear False)
        (D.field "id" identifier)
        (D.field "titulo" identifier)
        (D.field "relacion" (D.map W.WorkRelation linkDecoder))
        (D.field "estado" D.string
            |> D.andThen
                (\state ->
                    case state of
                        "abierto" ->
                            D.succeed W.Open

                        "terminado" ->
                            D.succeed W.Finished

                        "borrado" ->
                            D.succeed W.Deleted

                        _ ->
                            D.fail "Estado de trabajo inválido."
                )
        )
        (D.field "bloques" (D.list blockDecoder))
        (D.field "version" (integer 0))


reference : W.Ref -> List ( String, E.Value )
reference value =
    [ ( "id", E.string value.id ), ( "version", E.int value.version ) ]


refDecoder : Decoder W.Ref
refDecoder =
    D.map2 W.Ref (D.field "id" identifier) (D.field "version" (integer 0))


edit : W.Edit -> E.Value
edit value =
    let
        ( kind, fields ) =
            case value of
                W.Create fields_ ->
                    ( "crear", [ ( "titulo", E.string fields_.title ), ( "relacion", link fields_.link ), ( "bloquesPrevistos", E.int fields_.count ) ] )

                W.CreateAt fields_ time ->
                    ( "crear", [ ( "titulo", E.string fields_.title ), ( "relacion", link fields_.link ), ( "bloquesPrevistos", E.int fields_.count ), ( "horario", slot time ) ] )

                W.Update ref title relation ->
                    ( "editar", reference ref ++ [ ( "titulo", E.string title ), ( "relacion", link relation ) ] )

                W.Schedule ref time ->
                    ( "agendar", reference ref ++ [ ( "horario", slot time ) ] )

                W.Move ref blockId time ->
                    ( "mover", reference ref ++ [ ( "bloqueId", E.string blockId ), ( "horario", slot time ) ] )

                W.MoveToDate ref blockId date ->
                    ( "mover-fecha", reference ref ++ [ ( "bloqueId", E.string blockId ), ( "fecha", E.string (WorkDate.iso date) ) ] )

                W.Unschedule ref blockId ->
                    ( "desagendar", reference ref ++ [ ( "bloqueId", E.string blockId ) ] )

                W.Delete ref ->
                    ( "borrar", reference ref )
    in
    E.object (( "tipo", E.string kind ) :: fields)


editDecoder : Decoder W.Edit
editDecoder =
    D.field "tipo" D.string
        |> D.andThen
            (\kind ->
                let
                    withRef fields =
                        strict ("tipo" :: "id" :: "version" :: fields)
                in
                case kind of
                    "crear" ->
                        strict [ "tipo", "titulo", "relacion", "bloquesPrevistos", "horario" ] <|
                            D.map4
                                (\title relation count time ->
                                    case time of
                                        Nothing ->
                                            W.Create (W.Fields title relation count)

                                        Just start ->
                                            W.CreateAt (W.Fields title relation count) start
                                )
                                (D.field "titulo" identifier)
                                (D.field "relacion" linkDecoder)
                                (D.field "bloquesPrevistos" (integer 1))
                                (D.keyValuePairs D.value
                                    |> D.andThen
                                        (\pairs ->
                                            if List.any (Tuple.first >> (==) "horario") pairs then
                                                D.map Just (D.field "horario" slotDecoder)

                                            else
                                                D.succeed Nothing
                                        )
                                )

                    "editar" ->
                        withRef [ "titulo", "relacion" ] <|
                            D.map3 W.Update refDecoder (D.field "titulo" identifier) (D.field "relacion" linkDecoder)

                    "agendar" ->
                        withRef [ "horario" ] <| D.map2 W.Schedule refDecoder (D.field "horario" slotDecoder)

                    "mover" ->
                        withRef [ "bloqueId", "horario" ] <|
                            D.map3 W.Move refDecoder (D.field "bloqueId" identifier) (D.field "horario" slotDecoder)

                    "mover-fecha" ->
                        withRef [ "bloqueId", "fecha" ] <|
                            D.map3 W.MoveToDate refDecoder (D.field "bloqueId" identifier) (D.field "fecha" day)

                    "desagendar" ->
                        withRef [ "bloqueId" ] <| D.map2 W.Unschedule refDecoder (D.field "bloqueId" identifier)

                    "borrar" ->
                        withRef [] <| D.map W.Delete refDecoder

                    _ ->
                        D.fail "Operación no permitida para Dot."
            )


optionalSlotDecoder : Decoder (Maybe W.Slot)
optionalSlotDecoder =
    D.keyValuePairs D.value
        |> D.andThen
            (\pairs ->
                if List.any (Tuple.first >> (==) "horario") pairs then
                    D.map Just (D.field "horario" slotDecoder)

                else
                    D.succeed Nothing
            )


operationDecoder : Decoder W.Operation
operationDecoder =
    D.field "tipo" D.string
        |> D.andThen
            (\kind ->
                let
                    withRef fields =
                        strict ("tipo" :: "id" :: "version" :: fields)
                in
                case kind of
                    "crear-trabajo" ->
                        strict [ "tipo", "titulo", "relacion", "bloquesPrevistos", "horario" ] <|
                            D.map4
                                (\title relation count time ->
                                    case time of
                                        Nothing ->
                                            W.OpEdit (W.Create (W.Fields title relation count))

                                        Just start ->
                                            W.OpEdit (W.CreateAt (W.Fields title relation count) start)
                                )
                                (D.field "titulo" identifier)
                                (D.field "relacion" linkDecoder)
                                (D.field "bloquesPrevistos" (integer 1))
                                optionalSlotDecoder

                    "crear-cita" ->
                        strict [ "tipo", "titulo", "relacion", "bloquesPrevistos", "horario" ] <|
                            D.map4
                                (\title relation count time ->
                                    W.OpCreateAppointment (W.AppointmentFields title relation count) time
                                )
                                (D.field "titulo" identifier)
                                (D.field "relacion" (D.nullable linkDecoder))
                                (D.field "bloquesPrevistos" (integer 1))
                                optionalSlotDecoder

                    "editar" ->
                        withRef [ "titulo", "relacion" ] <|
                            D.map3 W.OpUpdate refDecoder (D.field "titulo" identifier) (D.field "relacion" (D.nullable linkDecoder))

                    "agendar" ->
                        withRef [ "horario" ] <| D.map2 (\r s -> W.OpEdit (W.Schedule r s)) refDecoder (D.field "horario" slotDecoder)

                    "agendar-siguientes" ->
                        withRef [ "cantidad" ] <| D.map2 W.OpScheduleNext refDecoder (D.field "cantidad" (integer 1))

                    "mover" ->
                        withRef [ "bloqueId", "horario" ] <|
                            D.map3 (\r b s -> W.OpEdit (W.Move r b s)) refDecoder (D.field "bloqueId" identifier) (D.field "horario" slotDecoder)

                    "mover-fecha" ->
                        withRef [ "bloqueId", "fecha" ] <|
                            D.map3 (\r b d -> W.OpEdit (W.MoveToDate r b d)) refDecoder (D.field "bloqueId" identifier) (D.field "fecha" day)

                    "desagendar" ->
                        withRef [ "bloqueId" ] <| D.map2 (\r b -> W.OpEdit (W.Unschedule r b)) refDecoder (D.field "bloqueId" identifier)

                    "desagendar-todo" ->
                        withRef [] <| D.map W.OpUnplan refDecoder

                    "borrar" ->
                        withRef [] <| D.map (W.OpEdit << W.Delete) refDecoder

                    "terminar" ->
                        withRef [] <| D.map W.OpFinish refDecoder

                    _ ->
                        D.fail "Operación de agenda no permitida."
            )


agenda : W.Agenda -> E.Value
agenda value =
    E.object
        [ ( "noDisponibles", E.dict identity (E.list E.int) value.unavailable )
        , ( "comida", E.dict identity (E.list E.int) value.lunch )
        , ( "nextId", E.int value.nextId )
        ]


agendaDecoder : Decoder W.Agenda
agendaDecoder =
    -- Legacy backups (v6-v9) may include "propuestas"; accept and discard them cleanly.
    strict [ "noDisponibles", "comida", "propuestas", "nextId" ] agendaFields


agendaFields : Decoder W.Agenda
agendaFields =
    D.map3 W.Agenda
        (D.field "noDisponibles" (D.dict (D.list (integer 0))))
        (D.field "comida" (D.dict (D.list (integer 0))))
        (D.field "nextId" (integer 1))


modelDecoder : Decoder W.Model
modelDecoder =
    D.map2 W.withWorks
        (D.field "trabajos" (unique workDecoder))
        agendaFields
        |> D.andThen
            (\value ->
                let
                    allBlocks =
                        Dict.values value.works |> List.concatMap .blocks

                    ids =
                        List.map .id allBlocks

                    unavailableOk =
                        Dict.toList value.unavailable |> List.all (\( date, slots ) -> WorkDate.parse date /= Nothing && List.all (\n -> n < 32) slots)

                    occupied =
                        allBlocks
                            |> List.filterMap
                                (\b ->
                                    case b.state of
                                        W.Unscheduled ->
                                            Nothing

                                        W.Scheduled time ->
                                            Just (W.slotKey time)

                                        W.Started time _ ->
                                            Just (W.slotKey time)

                                        W.Realized time _ ->
                                            Just (W.slotKey time)
                                )

                    uniqueStrings strings =
                        List.length strings == Dict.size (Dict.fromList (List.map (\key -> ( key, () )) strings))
                in
                if unavailableOk && uniqueStrings ids && uniqueStrings occupied then
                    D.succeed value

                else
                    D.fail "La agenda contiene identificadores, horarios o bloqueos inválidos."
            )


unique : Decoder { a | id : String } -> Decoder (Dict.Dict String { a | id : String })
unique decoder =
    D.list decoder
        |> D.andThen
            (\items ->
                let
                    result =
                        Dict.fromList (List.map (\item -> ( item.id, item )) items)
                in
                if Dict.size result == List.length items then
                    D.succeed result

                else
                    D.fail "Identificadores duplicados."
            )


integer : Int -> Decoder Int
integer minimum =
    D.int
        |> D.andThen
            (\n ->
                if n >= minimum then
                    D.succeed n

                else
                    D.fail "Entero fuera de rango."
            )


identifier : Decoder String
identifier =
    D.string
        |> D.andThen
            (\value ->
                if String.isEmpty (String.trim value) then
                    D.fail "Texto vacío."

                else
                    D.succeed value
            )


strict : List String -> Decoder a -> Decoder a
strict fields decoder =
    D.keyValuePairs D.value
        |> D.andThen
            (\pairs ->
                if List.all (\( key, _ ) -> List.member key fields) pairs then
                    decoder

                else
                    D.fail "Campos desconocidos."
            )
