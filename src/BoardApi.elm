module BoardApi exposing (Endpoint(..), Query, QueryError(..), WriteEndpoint(..), WriteError(..), WriteRequest, applyWrite, checkWrite, decode, decodeWrite, receivedWrite, run)

import Activity
import BoardStore
import Dict
import Domain
import Json.Decode as Decode
import Json.Encode as Encode
import WorkApi
import WorkCodec
import WorkPlan


type Endpoint
    = PendingEndpoint
    | ProcessEndpoint
    | OpportunityEndpoint
    | WorkEndpoint


type Query
    = PendingQuery PendingOptions
    | ProcessQuery ProcessOptions
    | OpportunityQuery OpportunityOptions
    | WorkQuery WorkApi.Query


type alias PendingOptions =
    { identificador : Maybe String
    , responsable : Maybe Domain.Owner
    , vista : PendingView
    , pagina : PageRequest
    }


type PendingView
    = PendingOnBoard
    | PendingInBox
    | PendingCompleted
    | PendingDiscarded


type alias ProcessOptions =
    { identificador : Maybe String
    , plantillaId : Maybe String
    , estado : Maybe Domain.ProcessStatus
    , pagina : PageRequest
    }


type alias OpportunityOptions =
    { identificador : Maybe String
    , categoria : Maybe Domain.Category
    , tipo : Maybe Domain.Kind
    , vista : OpportunityView
    , pagina : PageRequest
    }


type OpportunityView
    = OpportunitiesOnBoard
    | OpportunitiesInBox
    | OpportunitiesCompleted
    | OpportunitiesDiscarded


type QueryError
    = InvalidQuery String
    | StalePage { expected : Int, actual : Int }


type WriteEndpoint
    = NewPendingEndpoint
    | EditPendingEndpoint
    | DonePendingEndpoint
    | MovePendingEndpoint
    | NewSeparatorEndpoint
    | EditSeparatorEndpoint
    | DeleteSeparatorEndpoint
    | ConvertToWorkEndpoint
    | ConvertToPendingEndpoint
    | BoxEndpoint
    | ReactivateBoxEndpoint
    | NewProcessEndpoint
    | NewOpportunityEndpoint
    | EditOpportunityEndpoint
    | SuggestDoneEndpoint
    | ManageAgendaEndpoint


type BoxKind
    = BoxPendingKind
    | BoxWorkKind
    | BoxOpportunityKind


type WriteRequest
    = WriteRequest Int WriteOperation


type alias OpportunityPatch =
    { title : Maybe String
    , category : Maybe Domain.Category
    , kind : Maybe Domain.Kind
    , x : Maybe Domain.Rating
    , y : Maybe Domain.Rating
    , z : Maybe Domain.Rating
    , notes : Maybe String
    , source : Maybe String
    }


type alias PendingPatch =
    { title : Maybe String
    , owner : Maybe Domain.Owner
    , relation : Maybe (Maybe WorkPlan.Link)
    }


type WriteOperation
    = NewPending Domain.PendingFields (Maybe WorkPlan.Link)
    | EditPending Domain.Ref PendingPatch
    | DonePending Domain.Ref
    | MovePending Domain.Ref Int Int
    | NewSeparator String Domain.Owner
    | EditSeparator Domain.Ref String (Maybe Domain.Owner)
    | DeleteSeparator Domain.Ref
    | ConvertToWork Domain.Ref WorkPlan.Link Int
    | ConvertToPending Domain.Ref
    | MoveToBox BoxKind Domain.Ref
    | ReactivateFromBox BoxKind Domain.Ref
    | NewProcess Domain.ProcessFields
    | NewOpportunity Domain.OpportunityFields
    | EditOpportunity Domain.Ref OpportunityPatch
    | SuggestDone Domain.Ref
    | ManageAgenda (List WorkPlan.Operation)


type WriteError
    = InvalidWrite
    | StaleBoard { expected : Int, actual : Int }
    | StaleRecord
    | MissingRecord
    | RejectedWrite String


type PageSize
    = PageSize Int


type PageRequest
    = FirstPage PageSize
    | NextPage PageCursor


type alias PageCursor =
    { revision : Int
    , desplazamiento : Int
    , limite : PageSize
    }


type alias Page a =
    { revision : Int
    , total : Int
    , desplazamiento : Int
    , limite : PageSize
    , items : List a
    , siguiente : Maybe PageCursor
    }


apiVersion : Int
apiVersion =
    1


defaultPageSize : PageSize
defaultPageSize =
    PageSize 50


maxPageSize : Int
maxPageSize =
    200


decode : Endpoint -> Encode.Value -> Result QueryError Query
decode endpoint value =
    let
        decoder =
            case endpoint of
                PendingEndpoint ->
                    Decode.map PendingQuery pendingDecoder

                ProcessEndpoint ->
                    Decode.map ProcessQuery processDecoder

                OpportunityEndpoint ->
                    Decode.map OpportunityQuery opportunityDecoder

                WorkEndpoint ->
                    Decode.map WorkQuery WorkApi.decoder
    in
    Decode.decodeValue decoder value
        |> Result.mapError (\_ -> InvalidQuery "Consulta inválida: revise los campos, filtros y la paginación del recurso.")


pendingDecoder : Decode.Decoder PendingOptions
pendingDecoder =
    strictObject [ "id", "responsable", "ubicacion", "estado", "pagina" ]
        (Decode.map4 PendingOptions
            (optionalField "id" Nothing (Decode.map Just identifierDecoder))
            (optionalField "responsable"
                Nothing
                (choice
                    [ ( "dot", Just Domain.Dot )
                    , ( "rolo", Just Domain.Rolando )
                    , ( "otros", Just Domain.Others )
                    , ( "todos", Nothing )
                    ]
                )
            )
            pendingViewDecoder
            (optionalField "pagina" (FirstPage defaultPageSize) pageDecoder)
        )


processDecoder : Decode.Decoder ProcessOptions
processDecoder =
    strictObject [ "id", "tipo", "plantillaId", "estado", "pagina" ]
        (Decode.map5
            (\identificador tipo plantilla estado pagina ->
                ProcessOptions identificador (Maybe.map Just plantilla |> Maybe.withDefault tipo) estado pagina
            )
            (optionalField "id" Nothing (Decode.map Just identifierDecoder))
            (optionalField "tipo" Nothing templateFilterDecoder)
            (optionalField "plantillaId" Nothing (Decode.map Just identifierDecoder))
            (optionalField "estado"
                (Just Domain.ActiveProcess)
                (choice
                    [ ( "activos", Just Domain.ActiveProcess )
                    , ( "completados", Just Domain.CompletedProcess )
                    , ( "todos", Nothing )
                    ]
                )
            )
            (optionalField "pagina" (FirstPage defaultPageSize) pageDecoder)
        )


templateFilterDecoder : Decode.Decoder (Maybe String)
templateFilterDecoder =
    Decode.string
        |> Decode.andThen
            (\valor ->
                case valor of
                    "todos" ->
                        Decode.succeed Nothing

                    "nueva-oti" ->
                        Decode.succeed (Just Domain.newOtiTemplateId)

                    "entregas" ->
                        Decode.succeed (Just Domain.deliveriesTemplateId)

                    _ ->
                        if String.isEmpty (String.trim valor) then
                            Decode.fail "Valor no admitido."

                        else
                            Decode.succeed (Just valor)
            )


opportunityDecoder : Decode.Decoder OpportunityOptions
opportunityDecoder =
    strictObject [ "id", "categoria", "tipo", "ubicacion", "estado", "pagina" ]
        (Decode.map5 OpportunityOptions
            (optionalField "id" Nothing (Decode.map Just identifierDecoder))
            (optionalField "categoria"
                Nothing
                (choice
                    [ ( "ventex", Just Domain.Ventex )
                    , ( "contratista", Just Domain.Contractor )
                    , ( "personal", Just Domain.Personal )
                    , ( "todas", Nothing )
                    ]
                )
            )
            (optionalField "tipo"
                Nothing
                (choice
                    [ ( "oportunidad", Just Domain.OpportunityKind )
                    , ( "responsabilidad", Just Domain.Responsibility )
                    , ( "todos", Nothing )
                    ]
                )
            )
            opportunityViewDecoder
            (optionalField "pagina" (FirstPage defaultPageSize) pageDecoder)
        )


pendingViewDecoder : Decode.Decoder PendingView
pendingViewDecoder =
    Decode.map2 Tuple.pair
        (optionalField "estado"
            PendingOnBoard
            (choice
                [ ( "activos", PendingOnBoard )
                , ( "completados", PendingCompleted )
                , ( "descartados", PendingDiscarded )
                ]
            )
        )
        (optionalField "ubicacion" Domain.OnBoard locationDecoder)
        |> Decode.andThen
            (\( vista, ubicacion ) ->
                case ( vista, ubicacion ) of
                    ( PendingOnBoard, Domain.InBox ) ->
                        Decode.succeed PendingInBox

                    ( _, Domain.OnBoard ) ->
                        Decode.succeed vista

                    _ ->
                        Decode.fail "Box solo admite activos."
            )


opportunityViewDecoder : Decode.Decoder OpportunityView
opportunityViewDecoder =
    Decode.map2 Tuple.pair
        (optionalField "estado"
            OpportunitiesOnBoard
            (choice
                [ ( "activos", OpportunitiesOnBoard )
                , ( "completados", OpportunitiesCompleted )
                , ( "descartados", OpportunitiesDiscarded )
                ]
            )
        )
        (optionalField "ubicacion" Domain.OnBoard locationDecoder)
        |> Decode.andThen
            (\( vista, ubicacion ) ->
                case ( vista, ubicacion ) of
                    ( OpportunitiesOnBoard, Domain.InBox ) ->
                        Decode.succeed OpportunitiesInBox

                    ( _, Domain.OnBoard ) ->
                        Decode.succeed vista

                    _ ->
                        Decode.fail "Box solo admite activos."
            )


locationDecoder : Decode.Decoder Domain.Location
locationDecoder =
    choice [ ( "tablero", Domain.OnBoard ), ( "box", Domain.InBox ) ]


identifierDecoder : Decode.Decoder String
identifierDecoder =
    Decode.string
        |> Decode.andThen
            (\identificador ->
                if String.isEmpty (String.trim identificador) then
                    Decode.fail "El id no puede estar vacío."

                else
                    Decode.succeed identificador
            )


pageDecoder : Decode.Decoder PageRequest
pageDecoder =
    strictObject [ "limite", "desplazamiento", "revision" ]
        (Decode.keyValuePairs Decode.value
            |> Decode.andThen
                (\campos ->
                    if List.any (\( nombre, _ ) -> nombre == "desplazamiento" || nombre == "revision") campos then
                        Decode.map NextPage cursorDecoder

                    else
                        Decode.map FirstPage (Decode.field "limite" pageSizeDecoder)
                )
        )


cursorDecoder : Decode.Decoder PageCursor
cursorDecoder =
    strictObject [ "revision", "desplazamiento", "limite" ]
        (Decode.map3 PageCursor
            (Decode.field "revision" (boundedInt 0))
            (Decode.field "desplazamiento" (boundedInt 1))
            (Decode.field "limite" pageSizeDecoder)
        )


pageSizeDecoder : Decode.Decoder PageSize
pageSizeDecoder =
    boundedInt 1
        |> Decode.andThen
            (\limite ->
                if limite <= maxPageSize then
                    Decode.succeed (PageSize limite)

                else
                    Decode.fail "El límite supera el máximo permitido."
            )


boundedInt : Int -> Decode.Decoder Int
boundedInt minimo =
    Decode.int
        |> Decode.andThen
            (\valor ->
                if valor >= minimo then
                    Decode.succeed valor

                else
                    Decode.fail "Entero fuera de rango."
            )


optionalField : String -> a -> Decode.Decoder a -> Decode.Decoder a
optionalField nombre defecto decoder =
    Decode.keyValuePairs Decode.value
        |> Decode.andThen
            (\campos ->
                if List.any (\( clave, _ ) -> clave == nombre) campos then
                    Decode.field nombre decoder

                else
                    Decode.succeed defecto
            )


strictObject : List String -> Decode.Decoder a -> Decode.Decoder a
strictObject permitidos decoder =
    Decode.keyValuePairs Decode.value
        |> Decode.andThen
            (\campos ->
                if List.all (\( nombre, _ ) -> List.member nombre permitidos) campos then
                    decoder

                else
                    Decode.fail "El objeto contiene campos desconocidos."
            )


choice : List ( String, a ) -> Decode.Decoder a
choice opciones =
    Decode.string
        |> Decode.andThen
            (\valor ->
                opciones
                    |> List.filter (\( nombre, _ ) -> nombre == valor)
                    |> List.head
                    |> Maybe.map (Tuple.second >> Decode.succeed)
                    |> Maybe.withDefault (Decode.fail "Valor no admitido.")
            )


decodeWrite : WriteEndpoint -> Encode.Value -> Result WriteError WriteRequest
decodeWrite endpoint value =
    let
        ( campos, decoder ) =
            case endpoint of
                NewPendingEndpoint ->
                    ( [ "titulo", "responsable", "relacion" ], Decode.map2 NewPending pendingFieldsDecoder (optionalField "relacion" Nothing (Decode.nullable WorkCodec.linkDecoder)) )

                EditPendingEndpoint ->
                    ( [ "id", "version", "titulo", "responsable", "relacion" ], Decode.map2 EditPending referenceDecoder pendingPatchDecoder )

                DonePendingEndpoint ->
                    ( [ "id", "version" ], Decode.map DonePending referenceDecoder )

                MovePendingEndpoint ->
                    ( [ "revisionOrden", "id", "version", "posicion" ]
                    , Decode.map3 MovePending
                        referenceDecoder
                        (Decode.field "revisionOrden" (boundedInt 0))
                        (Decode.field "posicion" (boundedInt 0))
                    )

                NewSeparatorEndpoint ->
                    ( [ "titulo", "responsable" ]
                    , Decode.map2 NewSeparator
                        (Decode.field "titulo" Decode.string)
                        (Decode.field "responsable" ownerDecoder)
                    )

                EditSeparatorEndpoint ->
                    ( [ "id", "version", "titulo", "responsable" ]
                    , Decode.map3 EditSeparator
                        referenceDecoder
                        (Decode.field "titulo" Decode.string)
                        (optionalField "responsable" Nothing (Decode.map Just ownerDecoder))
                    )

                DeleteSeparatorEndpoint ->
                    ( [ "id", "version" ], Decode.map DeleteSeparator referenceDecoder )

                ConvertToWorkEndpoint ->
                    ( [ "id", "version", "relacion", "bloquesPrevistos" ]
                    , Decode.map3 ConvertToWork
                        referenceDecoder
                        (Decode.field "relacion" WorkCodec.linkDecoder)
                        (Decode.field "bloquesPrevistos" (boundedInt 1))
                    )

                ConvertToPendingEndpoint ->
                    ( [ "id", "version" ], Decode.map ConvertToPending referenceDecoder )

                BoxEndpoint ->
                    ( [ "tipo", "id", "version" ]
                    , Decode.map2 MoveToBox (Decode.field "tipo" boxKindDecoder) referenceDecoder
                    )

                ReactivateBoxEndpoint ->
                    ( [ "tipo", "id", "version" ]
                    , Decode.map2 ReactivateFromBox (Decode.field "tipo" boxKindDecoder) referenceDecoder
                    )

                NewProcessEndpoint ->
                    ( [ "cliente", "tipo", "plantillaId", "fechaInicio", "contexto" ], Decode.map NewProcess processFieldsDecoder )

                NewOpportunityEndpoint ->
                    ( [ "titulo", "categoria", "tipo", "facilidad", "cercania", "potencial", "notas", "fuente", "propuesta" ]
                    , Decode.map NewOpportunity opportunityInput
                    )

                EditOpportunityEndpoint ->
                    ( [ "id", "version", "titulo", "categoria", "tipo", "facilidad", "cercania", "potencial", "notas", "fuente" ]
                    , Decode.map2 EditOpportunity referenceDecoder opportunityPatchDecoder
                    )

                SuggestDoneEndpoint ->
                    ( [ "id", "version" ], Decode.map SuggestDone referenceDecoder )

                ManageAgendaEndpoint ->
                    ( [ "cambios" ], Decode.map ManageAgenda (Decode.field "cambios" (Decode.list WorkCodec.operationDecoder)) )
    in
    Decode.decodeValue
        (strictObject ("revisionEsperada" :: campos)
            (Decode.map2 WriteRequest
                (Decode.field "revisionEsperada" (boundedInt 0))
                decoder
            )
        )
        value
        |> Result.mapError (\_ -> InvalidWrite)


ownerDecoder : Decode.Decoder Domain.Owner
ownerDecoder =
    choice
        [ ( "rolo", Domain.Rolando )
        , ( "dot", Domain.Dot )
        , ( "otros", Domain.Others )
        ]


boxKindDecoder : Decode.Decoder BoxKind
boxKindDecoder =
    choice
        [ ( "pendiente", BoxPendingKind )
        , ( "trabajo", BoxWorkKind )
        , ( "cita", BoxWorkKind )
        , ( "oportunidad", BoxOpportunityKind )
        , ( "responsabilidad", BoxOpportunityKind )
        ]


pendingFieldsDecoder : Decode.Decoder Domain.PendingFields
pendingFieldsDecoder =
    Decode.map2
        (\titulo responsable ->
            { content = Domain.PendingTask titulo Domain.Approved, owner = responsable }
        )
        (Decode.field "titulo" Decode.string)
        (Decode.field "responsable" ownerDecoder)


processFieldsDecoder : Decode.Decoder Domain.ProcessFields
processFieldsDecoder =
    Decode.map4 Domain.ProcessFields
        (Decode.field "cliente" Decode.string)
        (Decode.oneOf
            [ Decode.field "plantillaId" identifierDecoder
            , Decode.field "tipo"
                (Decode.string
                    |> Decode.andThen
                        (\valor ->
                            case valor of
                                "nueva-oti" ->
                                    Decode.succeed Domain.newOtiTemplateId

                                "entregas" ->
                                    Decode.succeed Domain.deliveriesTemplateId

                                _ ->
                                    if String.isEmpty (String.trim valor) then
                                        Decode.fail "Plantilla no válida."

                                    else
                                        Decode.succeed valor
                        )
                )
            ]
        )
        (Decode.field "fechaInicio" Decode.string)
        (optionalField "contexto" "" Decode.string)


opportunityInput : Decode.Decoder Domain.OpportunityFields
opportunityInput =
    Decode.map7
        (\titulo categoria tipo ( facilidad, cercania, potencial ) notas fuente propuesta ->
            { title = titulo
            , category = categoria
            , kind = tipo
            , x = facilidad
            , y = cercania
            , z = potencial
            , notes = notas
            , source = fuente
            , proposed = propuesta
            }
        )
        (Decode.field "titulo" Decode.string)
        (Decode.field "categoria" (choice [ ( "ventex", Domain.Ventex ), ( "contratista", Domain.Contractor ), ( "personal", Domain.Personal ) ]))
        (Decode.field "tipo" (choice [ ( "oportunidad", Domain.OpportunityKind ), ( "responsabilidad", Domain.Responsibility ) ]))
        (Decode.map3 (\x y z -> ( x, y, z ))
            (Decode.field "facilidad" ratingDecoder)
            (Decode.field "cercania" ratingDecoder)
            (Decode.field "potencial" ratingDecoder)
        )
        (optionalField "notas" "" Decode.string)
        (optionalField "fuente" "" Decode.string)
        (optionalField "propuesta" True Decode.bool)


ratingDecoder : Decode.Decoder Domain.Rating
ratingDecoder =
    Decode.int
        |> Decode.andThen
            (\valor ->
                case valor of
                    1 ->
                        Decode.succeed Domain.One

                    2 ->
                        Decode.succeed Domain.Two

                    3 ->
                        Decode.succeed Domain.Three

                    4 ->
                        Decode.succeed Domain.Four

                    5 ->
                        Decode.succeed Domain.Five

                    _ ->
                        Decode.fail "La puntuación debe ser un entero entre 1 y 5."
            )


referenceDecoder : Decode.Decoder Domain.Ref
referenceDecoder =
    Decode.map2 Domain.Ref
        (Decode.field "id" identifierDecoder)
        (Decode.field "version" (boundedInt 0))


opportunityPatchDecoder : Decode.Decoder OpportunityPatch
opportunityPatchDecoder =
    Decode.map8 OpportunityPatch
        (optionalField "titulo" Nothing (Decode.map Just Decode.string))
        (optionalField "categoria" Nothing (Decode.map Just (choice [ ( "ventex", Domain.Ventex ), ( "contratista", Domain.Contractor ), ( "personal", Domain.Personal ) ])))
        (optionalField "tipo" Nothing (Decode.map Just (choice [ ( "oportunidad", Domain.OpportunityKind ), ( "responsabilidad", Domain.Responsibility ) ])))
        (optionalField "facilidad" Nothing (Decode.map Just ratingDecoder))
        (optionalField "cercania" Nothing (Decode.map Just ratingDecoder))
        (optionalField "potencial" Nothing (Decode.map Just ratingDecoder))
        (optionalField "notas" Nothing (Decode.map Just Decode.string))
        (optionalField "fuente" Nothing (Decode.map Just Decode.string))
        |> Decode.andThen
            (\patch ->
                if
                    patch.title
                        == Nothing
                        && patch.category
                        == Nothing
                        && patch.kind
                        == Nothing
                        && patch.x
                        == Nothing
                        && patch.y
                        == Nothing
                        && patch.z
                        == Nothing
                        && patch.notes
                        == Nothing
                        && patch.source
                        == Nothing
                then
                    Decode.fail "Debes enviar al menos un campo editable."

                else
                    Decode.succeed patch
            )


pendingPatchDecoder : Decode.Decoder PendingPatch
pendingPatchDecoder =
    Decode.map3 PendingPatch
        (optionalField "titulo" Nothing (Decode.map Just Decode.string))
        (optionalField "responsable"
            Nothing
            (Decode.map Just ownerDecoder)
        )
        (optionalField "relacion" Nothing (Decode.map Just (Decode.nullable WorkCodec.linkDecoder)))
        |> Decode.andThen
            (\patch ->
                if patch.title == Nothing && patch.owner == Nothing && patch.relation == Nothing then
                    Decode.fail "Debes enviar al menos un campo editable."

                else
                    Decode.succeed patch
            )


mergeOpportunityPatch : OpportunityPatch -> Domain.OpportunityFields -> Domain.OpportunityFields
mergeOpportunityPatch patch fields =
    { fields
        | title = Maybe.withDefault fields.title patch.title
        , category = Maybe.withDefault fields.category patch.category
        , kind = Maybe.withDefault fields.kind patch.kind
        , x = Maybe.withDefault fields.x patch.x
        , y = Maybe.withDefault fields.y patch.y
        , z = Maybe.withDefault fields.z patch.z
        , notes = Maybe.withDefault fields.notes patch.notes
        , source = Maybe.withDefault fields.source patch.source
    }


mergePendingPatch : PendingPatch -> Domain.Pending -> Result WriteError Domain.PendingFields
mergePendingPatch patch item =
    if item.deleted || item.location /= Domain.OnBoard then
        Err (RejectedWrite "Solo se pueden editar pendientes vigentes en el tablero.")

    else
        case item.fields.content of
            Domain.Separator _ ->
                Err (RejectedWrite "Un separador no se puede editar desde esta ruta.")

            Domain.PendingTask currentTitle status ->
                Ok
                    { content = Domain.PendingTask (Maybe.withDefault currentTitle patch.title) status
                    , owner = Maybe.withDefault item.fields.owner patch.owner
                    }


checkBoardPending : Domain.Ref -> Domain.Board -> Result WriteError Domain.Pending
checkBoardPending reference board =
    writeRecord reference (Domain.pendings board)
        |> Result.andThen
            (\item ->
                if item.deleted then
                    Err (RejectedWrite "El registro está eliminado.")

                else if item.location /= Domain.OnBoard then
                    Err (RejectedWrite "Reactiva el registro desde Box antes de modificarlo.")

                else
                    Ok item
            )


checkWrite : WriteRequest -> Domain.Board -> Result WriteError ()
checkWrite (WriteRequest revision operacion) board =
    if revision /= board.revision then
        Err (StaleBoard { expected = revision, actual = board.revision })

    else
        case operacion of
            NewPending fields relation ->
                BoardStore.validatePending fields
                    |> Result.mapError RejectedWrite
                    |> Result.andThen
                        (\_ ->
                            if relation == Nothing || List.any (\target -> Just target.link == relation) (Domain.workLinks board) then
                                Ok ()

                            else
                                Err (RejectedWrite "La relación no existe.")
                        )

            EditPending reference patch ->
                writeRecord reference (Domain.pendings board)
                    |> Result.andThen (mergePendingPatch patch)
                    |> Result.andThen (BoardStore.validatePending >> Result.mapError RejectedWrite)
                    |> Result.andThen
                        (\_ ->
                            case patch.relation of
                                Just (Just link) ->
                                    if List.any (\target -> target.link == link) (Domain.workLinks board) then
                                        Ok ()

                                    else
                                        Err (RejectedWrite "La relación no existe.")

                                _ ->
                                    Ok ()
                        )

            DonePending reference ->
                checkBoardPending reference board
                    |> Result.andThen
                        (\item ->
                            case item.fields.content of
                                Domain.Separator _ ->
                                    Err (RejectedWrite "Un separador no tiene estado de completado.")

                                Domain.PendingTask _ status ->
                                    if status /= Domain.Approved then
                                        Err
                                            (RejectedWrite
                                                (case status of
                                                    Domain.AwaitingApproval _ ->
                                                        "Primero debe aprobarse el pendiente antes de completarlo."

                                                    _ ->
                                                        "El pendiente ya está completado."
                                                )
                                            )

                                    else
                                        case Activity.unfinished (Domain.ActivityRef item.id) board of
                                            [] ->
                                                Ok ()

                                            missing ->
                                                Err (RejectedWrite ("No se puede completar todavía. Completa primero: " ++ String.join ", " (List.map (Activity.title board) missing)))
                        )

            MovePending reference expectedOrderRevision _ ->
                if expectedOrderRevision /= board.pendingOrderRevision then
                    Err (RejectedWrite "El orden de pendientes cambió. Recarga antes de mover.")

                else
                    checkBoardPending reference board
                        |> Result.andThen
                            (\item ->
                                if Domain.pendingIsComplete item.fields.content then
                                    Err (RejectedWrite "Reabre el pendiente completado antes de moverlo.")

                                else
                                    Ok ()
                            )

            NewSeparator title owner ->
                BoardStore.validatePending { content = Domain.Separator title, owner = owner }
                    |> Result.mapError RejectedWrite

            EditSeparator reference title maybeOwner ->
                checkBoardPending reference board
                    |> Result.andThen
                        (\item ->
                            case item.fields.content of
                                Domain.Separator _ ->
                                    BoardStore.validatePending
                                        { content = Domain.Separator title
                                        , owner = Maybe.withDefault item.fields.owner maybeOwner
                                        }
                                        |> Result.mapError RejectedWrite

                                Domain.PendingTask _ _ ->
                                    Err (RejectedWrite "Solo se pueden editar separadores desde esta ruta.")
                        )

            DeleteSeparator reference ->
                writeRecord reference (Domain.pendings board)
                    |> Result.andThen
                        (\item ->
                            if item.location /= Domain.OnBoard then
                                Err (RejectedWrite "Reactiva el registro desde Box antes de modificarlo.")

                            else
                                case item.fields.content of
                                    Domain.Separator _ ->
                                        Ok ()

                                    Domain.PendingTask _ _ ->
                                        Err (RejectedWrite "Esta acción solo puede borrar separadores.")
                        )

            ConvertToWork reference link count ->
                writeRecord reference (Domain.pendings board)
                    |> Result.andThen
                        (\_ ->
                            if count < 1 || count > 1000 then
                                Err (RejectedWrite "La actividad requiere entre 1 y 1000 bloques.")

                            else if List.any (\target -> target.link == link) (Domain.workLinks board) then
                                Ok ()

                            else
                                Err (RejectedWrite "La relación no existe.")
                        )

            ConvertToPending reference ->
                writeRecord reference (Domain.works board)
                    |> Result.andThen
                        (\work ->
                            if WorkPlan.isAppointment work || work.status /= WorkPlan.Open then
                                Err (RejectedWrite "Solo un trabajo abierto puede convertirse en pendiente.")

                            else if work.inBox then
                                Err (RejectedWrite "Reactiva el registro desde Box antes de modificarlo.")

                            else if Domain.workHasRealized work then
                                Err (RejectedWrite "Un trabajo con bloques realizados no puede convertirse en pendiente.")

                            else
                                Ok ()
                        )

            MoveToBox kind reference ->
                case kind of
                    BoxPendingKind ->
                        writeRecord reference (Domain.pendings board)
                            |> Result.andThen
                                (\item ->
                                    if item.deleted then
                                        Err (RejectedWrite "El registro está eliminado.")

                                    else if item.location /= Domain.OnBoard then
                                        Err (RejectedWrite "El elemento ya está en Box.")

                                    else if Domain.pendingCompletion item.fields.content == Nothing || Domain.pendingIsComplete item.fields.content then
                                        Err (RejectedWrite "Solo se pueden enviar tareas pendientes a Box.")

                                    else
                                        Ok ()
                                )

                    BoxWorkKind ->
                        writeRecord reference (Domain.works board)
                            |> Result.andThen
                                (\work ->
                                    if work.status == WorkPlan.Deleted then
                                        Err (RejectedWrite "El registro está eliminado.")

                                    else if work.status == WorkPlan.Finished then
                                        Err (RejectedWrite "No se puede enviar a Box un trabajo o cita terminado.")

                                    else if work.inBox then
                                        Err (RejectedWrite "El elemento ya está en Box.")

                                    else
                                        Ok ()
                                )

                    BoxOpportunityKind ->
                        writeRecord reference board.opportunities
                            |> Result.andThen
                                (\item ->
                                    if item.location /= Domain.OnBoard then
                                        Err (RejectedWrite "El elemento ya está en Box.")

                                    else if not (Domain.opportunityActive item) then
                                        Err (RejectedWrite "La oportunidad ya no está activa.")

                                    else
                                        Ok ()
                                )

            ReactivateFromBox kind reference ->
                case kind of
                    BoxPendingKind ->
                        writeRecord reference (Domain.pendings board)
                            |> Result.andThen
                                (\item ->
                                    if item.deleted then
                                        Err (RejectedWrite "El registro está eliminado.")

                                    else if item.location /= Domain.InBox then
                                        Err (RejectedWrite "El elemento ya no está en Box.")

                                    else
                                        Ok ()
                                )

                    BoxWorkKind ->
                        writeRecord reference (Domain.works board)
                            |> Result.andThen
                                (\work ->
                                    if work.status == WorkPlan.Deleted then
                                        Err (RejectedWrite "El registro está eliminado.")

                                    else if not work.inBox then
                                        Err (RejectedWrite "El elemento ya no está en Box.")

                                    else
                                        Ok ()
                                )

                    BoxOpportunityKind ->
                        writeRecord reference board.opportunities
                            |> Result.andThen
                                (\item ->
                                    if item.location /= Domain.InBox then
                                        Err (RejectedWrite "El elemento ya no está en Box.")

                                    else
                                        Ok ()
                                )

            NewProcess fields ->
                BoardStore.validateProcess fields
                    |> Result.mapError RejectedWrite
                    |> Result.andThen
                        (\_ ->
                            if Dict.member fields.templateId board.processTemplates then
                                Ok ()

                            else
                                Err (RejectedWrite "La plantilla seleccionada no existe.")
                        )

            NewOpportunity fields ->
                BoardStore.validateOpportunity fields |> Result.mapError RejectedWrite

            EditOpportunity reference patch ->
                writeRecord reference board.opportunities
                    |> Result.andThen (\item -> BoardStore.validateOpportunity (mergeOpportunityPatch patch item.fields) |> Result.mapError RejectedWrite)

            SuggestDone reference ->
                writeRecord reference board.opportunities |> Result.map (\_ -> ())

            ManageAgenda ops ->
                if List.isEmpty ops || List.length ops > 100 then
                    Err (RejectedWrite "La solicitud requiere de 1 a 100 cambios.")

                else
                    Ok ()


writeRecord : Domain.Ref -> Dict.Dict String { a | version : Int } -> Result WriteError { a | version : Int }
writeRecord reference items =
    case Dict.get reference.id items of
        Nothing ->
            Err MissingRecord

        Just item ->
            if reference.version == item.version then
                Ok item

            else
                Err StaleRecord


applyWrite : String -> WriteRequest -> Domain.Board -> Result WriteError Domain.Board
applyWrite now ((WriteRequest _ operacion) as request) board =
    checkWrite request board
        |> Result.andThen
            (\_ ->
                let
                    change =
                        case operacion of
                            NewPending fields relation ->
                                Ok (Domain.SaveLinkedPending Domain.New fields Domain.KeepPosition Domain.KeepCompletion relation)

                            EditPending reference patch ->
                                writeRecord reference (Domain.pendings board)
                                    |> Result.andThen
                                        (\item ->
                                            mergePendingPatch patch item
                                                |> Result.map
                                                    (\mergedFields ->
                                                        let
                                                            mergedRelation =
                                                                Maybe.withDefault (Domain.pendingLink board item) patch.relation
                                                        in
                                                        Domain.SaveLinkedPending (Domain.Existing reference) mergedFields Domain.KeepPosition Domain.KeepCompletion mergedRelation
                                                    )
                                        )

                            DonePending reference ->
                                -- Los campos vigentes no provienen del cliente ni del acuse de recepción.
                                writeRecord reference (Domain.pendings board)
                                    |> Result.map
                                        (\item ->
                                            Domain.SavePending (Domain.Existing reference) item.fields Domain.KeepPosition (Domain.ChangeCompletion Domain.Done)
                                        )

                            MovePending reference expectedOrderRevision targetPos ->
                                Ok (Domain.MovePendingToPosition reference expectedOrderRevision targetPos)

                            NewSeparator title owner ->
                                Ok (Domain.SavePending Domain.New (Domain.PendingFields (Domain.Separator title) owner) Domain.KeepPosition Domain.KeepCompletion)

                            EditSeparator reference title maybeOwner ->
                                writeRecord reference (Domain.pendings board)
                                    |> Result.map
                                        (\item ->
                                            Domain.SavePending
                                                (Domain.Existing reference)
                                                (Domain.PendingFields (Domain.Separator title) (Maybe.withDefault item.fields.owner maybeOwner))
                                                Domain.KeepPosition
                                                Domain.KeepCompletion
                                        )

                            DeleteSeparator reference ->
                                Ok (Domain.PurgeSeparator reference)

                            ConvertToWork reference link count ->
                                Ok (Domain.ConvertToWork board.revision reference link count)

                            ConvertToPending reference ->
                                Ok (Domain.ConvertToPending board.revision reference)

                            MoveToBox kind reference ->
                                Ok
                                    (case kind of
                                        BoxPendingKind ->
                                            Domain.BoxPending reference

                                        BoxWorkKind ->
                                            Domain.BoxWork reference

                                        BoxOpportunityKind ->
                                            Domain.BoxOpportunity reference
                                    )

                            ReactivateFromBox kind reference ->
                                Ok
                                    (case kind of
                                        BoxPendingKind ->
                                            Domain.ReactivatePending reference

                                        BoxWorkKind ->
                                            Domain.ReactivateWork reference

                                        BoxOpportunityKind ->
                                            Domain.ReactivateOpportunity reference
                                    )

                            NewProcess fields ->
                                Ok (Domain.CreateProcess fields)

                            NewOpportunity fields ->
                                Ok (Domain.SaveOpportunity Domain.New fields)

                            EditOpportunity reference patch ->
                                writeRecord reference board.opportunities
                                    |> Result.map (\item -> Domain.SaveOpportunity (Domain.Existing reference) (mergeOpportunityPatch patch item.fields))

                            SuggestDone reference ->
                                Ok (Domain.SuggestCompletion reference Domain.CompletionProposed)

                            ManageAgenda ops ->
                                Ok (Domain.WorkChange (WorkPlan.ApplyOperations ops))
                in
                change
                    |> Result.andThen
                        (\command ->
                            BoardStore.apply Domain.UserTwo now command board
                                |> Result.mapError RejectedWrite
                        )
            )


receivedWrite : WriteRequest -> Encode.Value
receivedWrite (WriteRequest revision operacion) =
    let
        ( nombre, recurso, identificador ) =
            case operacion of
                NewPending _ _ ->
                    ( "crear-pendiente", "pendientes", Nothing )

                EditPending reference _ ->
                    ( "editar-pendiente", "pendientes", Just reference.id )

                DonePending reference ->
                    ( "completar-pendiente", "pendientes", Just reference.id )

                MovePending reference _ _ ->
                    ( "mover-pendiente", "pendientes", Just reference.id )

                NewSeparator _ _ ->
                    ( "crear-separador", "pendientes", Nothing )

                EditSeparator reference _ _ ->
                    ( "editar-separador", "pendientes", Just reference.id )

                DeleteSeparator reference ->
                    ( "borrar-separador", "pendientes", Just reference.id )

                ConvertToWork reference _ _ ->
                    ( "convertir-a-trabajo", "trabajo-profundo", Just reference.id )

                ConvertToPending reference ->
                    ( "convertir-a-pendiente", "pendientes", Just reference.id )

                MoveToBox kind reference ->
                    ( "mover-a-box", boxResource kind, Just reference.id )

                ReactivateFromBox kind reference ->
                    ( "reactivar-box", boxResource kind, Just reference.id )

                NewProcess _ ->
                    ( "crear-proceso", "procesos", Nothing )

                NewOpportunity _ ->
                    ( "crear-oportunidad", "oportunidades", Nothing )

                EditOpportunity reference _ ->
                    ( "editar-oportunidad", "oportunidades", Just reference.id )

                SuggestDone reference ->
                    ( "sugerir-completado", "oportunidades", Just reference.id )

                ManageAgenda _ ->
                    ( "gestionar-agenda", "trabajo-profundo", Nothing )
    in
    Encode.object
        [ ( "version", Encode.int apiVersion )
        , ( "estado", Encode.string "recibida" )
        , ( "operacion", Encode.string nombre )
        , ( "recurso", Encode.string recurso )
        , ( "revisionEsperada", Encode.int revision )
        , ( "id", encodeMaybe Encode.string identificador )
        , ( "mensaje", Encode.string "Recibir la solicitud no confirma que se haya aplicado. Consulta el tablero para comprobar el resultado." )
        ]


boxResource : BoxKind -> String
boxResource kind =
    case kind of
        BoxPendingKind ->
            "pendientes"

        BoxWorkKind ->
            "trabajo-profundo"

        BoxOpportunityKind ->
            "oportunidades"


run : Maybe Int -> Query -> Domain.Board -> Result QueryError Encode.Value
run clock query board =
    case query of
        PendingQuery opciones ->
            selectPending opciones board
                |> List.map (encodePending board)
                |> paginate opciones.pagina board.revision
                |> Result.map (encodePage PendingEndpoint (Just board.pendingOrderRevision) identity)

        ProcessQuery opciones ->
            selectProcesses opciones board
                |> paginate opciones.pagina board.revision
                |> Result.map (encodePage ProcessEndpoint Nothing (encodeProcess board))

        OpportunityQuery opciones ->
            selectOpportunities opciones board
                |> paginate opciones.pagina board.revision
                |> Result.map (encodePage OpportunityEndpoint Nothing encodeOpportunity)

        WorkQuery options ->
            WorkApi.run clock options board |> Result.mapError InvalidQuery


selectPending : PendingOptions -> Domain.Board -> List Domain.Pending
selectPending opciones board =
    let
        responsables =
            case opciones.responsable of
                Just responsable ->
                    [ responsable ]

                Nothing ->
                    [ Domain.Rolando, Domain.Dot, Domain.Others ]

        seleccion =
            case opciones.vista of
                PendingOnBoard ->
                    List.concatMap (\responsable -> Domain.visiblePending responsable board) responsables

                PendingInBox ->
                    List.concatMap (\responsable -> Domain.orderedPending responsable board) responsables
                        |> List.filter (\item -> item.location == Domain.InBox)

                PendingCompleted ->
                    List.concatMap (\responsable -> Domain.completedPending responsable board) responsables

                PendingDiscarded ->
                    Dict.values (Domain.pendings board)
                        |> List.filter (\item -> item.deleted && item.location == Domain.OnBoard && List.member item.fields.owner responsables)
                        |> List.sortBy (\item -> ( item.updatedAt, item.id ))
                        |> List.reverse
    in
    seleccion
        |> List.filter (\item -> matches opciones.identificador item.id)


selectProcesses : ProcessOptions -> Domain.Board -> List Domain.Process
selectProcesses opciones board =
    Dict.values board.processes
        |> List.filter
            (\item ->
                matches opciones.identificador item.id
                    && matches opciones.plantillaId item.fields.templateId
                    && matches opciones.estado item.status
            )
        |> List.sortBy (\item -> ( item.fields.startDate, item.createdAt, item.id ))
        |> List.reverse


selectOpportunities : OpportunityOptions -> Domain.Board -> List Domain.Opportunity
selectOpportunities opciones board =
    let
        seleccion =
            Dict.values board.opportunities
                |> List.filter
                    (\item ->
                        matches opciones.identificador item.id
                            && matches opciones.categoria item.fields.category
                            && matches opciones.tipo item.fields.kind
                            && (case opciones.vista of
                                    OpportunitiesOnBoard ->
                                        Domain.opportunityActive item

                                    OpportunitiesInBox ->
                                        item.location
                                            == Domain.InBox
                                            && not (Domain.opportunityDiscarded item)
                                            && not (Domain.opportunityComplete item)

                                    OpportunitiesCompleted ->
                                        item.location == Domain.OnBoard && Domain.opportunityComplete item

                                    OpportunitiesDiscarded ->
                                        item.location == Domain.OnBoard && Domain.opportunityDiscarded item
                               )
                    )
    in
    case opciones.vista of
        OpportunitiesCompleted ->
            seleccion |> List.sortBy (\item -> ( item.updatedAt, item.id )) |> List.reverse

        OpportunitiesDiscarded ->
            seleccion |> List.sortBy (\item -> ( item.updatedAt, item.id )) |> List.reverse

        _ ->
            seleccion |> List.sortBy (\item -> ( item.createdAt, item.id ))


matches : Maybe a -> a -> Bool
matches filtro valor =
    case filtro of
        Nothing ->
            True

        Just esperado ->
            esperado == valor


paginate : PageRequest -> Int -> List a -> Result QueryError (Page a)
paginate solicitud revision items =
    let
        cursor =
            case solicitud of
                FirstPage limite ->
                    PageCursor revision 0 limite

                NextPage continuacion ->
                    continuacion

        total =
            List.length items

        seleccion =
            items |> List.drop cursor.desplazamiento |> List.take (pageSizeValue cursor.limite)

        siguiente =
            cursor.desplazamiento + List.length seleccion
    in
    if cursor.revision /= revision then
        Err (StalePage { expected = cursor.revision, actual = revision })

    else
        Ok
            { revision = revision
            , total = total
            , desplazamiento = cursor.desplazamiento
            , limite = cursor.limite
            , items = seleccion
            , siguiente =
                if siguiente < total then
                    Just { cursor | desplazamiento = siguiente }

                else
                    Nothing
            }


encodePage : Endpoint -> Maybe Int -> (a -> Encode.Value) -> Page a -> Encode.Value
encodePage endpoint orderRevision encodeItem pagina =
    let
        recurso =
            case endpoint of
                PendingEndpoint ->
                    "pendientes"

                ProcessEndpoint ->
                    "procesos"

                OpportunityEndpoint ->
                    "oportunidades"

                WorkEndpoint ->
                    "trabajo-profundo"

        extraFields =
            case ( endpoint, orderRevision ) of
                ( PendingEndpoint, Just rev ) ->
                    [ ( "revisionOrden", Encode.int rev ) ]

                _ ->
                    []
    in
    Encode.object
        ([ ( "version", Encode.int apiVersion )
         , ( "recurso", Encode.string recurso )
         , ( "revision", Encode.int pagina.revision )
         ]
            ++ extraFields
            ++ [ ( "total", Encode.int pagina.total )
               , ( "desplazamiento", Encode.int pagina.desplazamiento )
               , ( "limite", Encode.int (pageSizeValue pagina.limite) )
               , ( "items", Encode.list encodeItem pagina.items )
               , ( "siguiente", encodeMaybe encodeCursor pagina.siguiente )
               ]
        )


encodeCursor : PageCursor -> Encode.Value
encodeCursor cursor =
    Encode.object
        [ ( "limite", Encode.int (pageSizeValue cursor.limite) )
        , ( "desplazamiento", Encode.int cursor.desplazamiento )
        , ( "revision", Encode.int cursor.revision )
        ]


pageSizeValue : PageSize -> Int
pageSizeValue (PageSize limite) =
    limite


encodePending : Domain.Board -> Domain.Pending -> Encode.Value
encodePending board item =
    case item.fields.content of
        Domain.Separator titulo ->
            Encode.object
                [ ( "id", Encode.string item.id )
                , ( "version", Encode.int item.version )
                , ( "tipo", Encode.string "separador" )
                , ( "titulo", Encode.string titulo )
                , ( "responsable", encodeOwner item.fields.owner )
                , ( "posicion", Encode.int item.position )
                , ( "ubicacion", encodeLocation item.location )
                , ( "eliminado", Encode.bool item.deleted )
                , ( "creadoEn", Encode.string item.createdAt )
                , ( "actualizadoEn", Encode.string item.updatedAt )
                ]

        Domain.PendingTask titulo estado ->
            Encode.object
                [ ( "id", Encode.string item.id )
                , ( "version", Encode.int item.version )
                , ( "tipo", Encode.string "pendiente" )
                , ( "titulo", Encode.string titulo )
                , ( "modalidad", Encode.string "simple" )
                , ( "responsable", encodeOwner item.fields.owner )
                , ( "posicion", Encode.int item.position )
                , ( "ubicacion", encodeLocation item.location )
                , ( "descartado", Encode.bool item.deleted )
                , ( "estado", encodePendingStatus estado )
                , ( "origen", encodeOrigin item.origin )
                , ( "relacion", encodeMaybe WorkCodec.link (Domain.pendingLink board item) )
                , ( "creadoEn", Encode.string item.createdAt )
                , ( "actualizadoEn", Encode.string item.updatedAt )
                ]


encodeProcess : Domain.Board -> Domain.Process -> Encode.Value
encodeProcess board proceso =
    let
        avance =
            Domain.processProgress board proceso.id

        vinculados =
            Dict.values (Domain.pendings board)
                |> List.filter (\item -> Domain.pendingLink board item == Just (WorkPlan.ProcessLink proceso.id))
                |> List.map (encodePending board)

        actividades =
            Domain.linkedActivities (WorkPlan.ProcessLink proceso.id) board
                |> List.filterMap
                    (\item ->
                        case Domain.asPending item of
                            Just pending ->
                                Just (encodePending board pending)

                            Nothing ->
                                Domain.asWork item |> Maybe.map WorkCodec.work
                    )
    in
    Encode.object
        [ ( "id", Encode.string proceso.id )
        , ( "version", Encode.int proceso.version )
        , ( "cliente", Encode.string proceso.fields.client )
        , ( "plantillaId", Encode.string proceso.fields.templateId )
        , ( "plantillaNombre", Encode.string proceso.templateName )
        , ( "fechaInicio", Encode.string proceso.fields.startDate )
        , ( "contexto", Encode.string proceso.fields.context )
        , ( "estado"
          , Encode.string
                (case proceso.status of
                    Domain.ActiveProcess ->
                        "activo"

                    Domain.CompletedProcess ->
                        "completado"
                )
          )
        , ( "avance"
          , Encode.object
                [ ( "completadas", Encode.int avance.done )
                , ( "total", Encode.int avance.total )
                ]
          )
        , ( "pendientesVinculados", Encode.list identity vinculados )
        , ( "actividadesVinculadas", Encode.list identity actividades )
        , ( "creadoEn", Encode.string proceso.createdAt )
        , ( "actualizadoEn", Encode.string proceso.updatedAt )
        ]


encodeOpportunity : Domain.Opportunity -> Encode.Value
encodeOpportunity item =
    -- Label offsets stay in the model, outside this API (Lamdera 1.4.0 RPC limit).
    Encode.object
        [ ( "id", Encode.string item.id )
        , ( "version", Encode.int item.version )
        , ( "titulo", Encode.string item.fields.title )
        , ( "tipo"
          , Encode.string
                (case item.fields.kind of
                    Domain.OpportunityKind ->
                        "oportunidad"

                    Domain.Responsibility ->
                        "responsabilidad"
                )
          )
        , ( "categoria"
          , Encode.string
                (case item.fields.category of
                    Domain.Ventex ->
                        "ventex"

                    Domain.Contractor ->
                        "contratista"

                    Domain.Personal ->
                        "personal"
                )
          )
        , ( "facilidad", Encode.int (Domain.rating item.fields.x) )
        , ( "cercania", Encode.int (Domain.rating item.fields.y) )
        , ( "potencial", Encode.int (Domain.rating item.fields.z) )
        , ( "notas", Encode.string item.fields.notes )
        , ( "fuente", Encode.string item.fields.source )
        , ( "propuesta", Encode.bool item.fields.proposed )
        , ( "estado", encodeOpportunityStatus item.status )
        , ( "revision", encodeReview item.review )
        , ( "ubicacion", encodeLocation item.location )
        , ( "creadoEn", Encode.string item.createdAt )
        , ( "actualizadoEn", Encode.string item.updatedAt )
        ]


encodePendingStatus : Domain.PendingStatus -> Encode.Value
encodePendingStatus estado =
    case estado of
        Domain.AwaitingApproval usuario ->
            Encode.object
                [ ( "tipo", Encode.string "pendiente-aprobacion" )
                , ( "aprobacionPor", encodeUser usuario )
                ]

        Domain.Approved ->
            Encode.object [ ( "tipo", Encode.string "aprobado" ) ]

        Domain.CompletedBy usuario revision ->
            Encode.object
                [ ( "tipo"
                  , Encode.string
                        (case revision of
                            Domain.Reviewed ->
                                "cumplimiento-confirmado"

                            Domain.NeedsReview _ ->
                                "cumplimiento-pendiente-revision"
                        )
                  )
                , ( "completadoPor", encodeUser usuario )
                , ( "revision", encodeReview revision )
                ]

        Domain.LegacyCompleted ->
            Encode.object [ ( "tipo", Encode.string "completado-historico" ) ]


encodeOpportunityStatus : Domain.OpportunityStatus -> Encode.Value
encodeOpportunityStatus estado =
    let
        ( tipo, sugerido ) =
            case estado of
                Domain.ActiveOpportunity propuesta ->
                    ( "activo", propuesta == Domain.CompletionProposed )

                Domain.DiscardedOpportunity ->
                    ( "descartado", False )

                Domain.CompletedOpportunity ->
                    ( "completado", False )
    in
    Encode.object
        [ ( "tipo", Encode.string tipo )
        , ( "completadoSugerido", Encode.bool sugerido )
        ]


encodeReview : Domain.Review -> Encode.Value
encodeReview revision =
    case revision of
        Domain.Reviewed ->
            Encode.object [ ( "estado", Encode.string "revisado" ) ]

        Domain.NeedsReview usuario ->
            Encode.object
                [ ( "estado", Encode.string "pendiente" )
                , ( "usuario", encodeUser usuario )
                ]


encodeOrigin : Domain.PendingOrigin -> Encode.Value
encodeOrigin origen =
    case origen of
        Domain.Standalone ->
            Encode.object [ ( "tipo", Encode.string "independiente" ) ]

        Domain.ProcessTask procesoId actividadId ->
            Encode.object
                [ ( "tipo", Encode.string "actividad-proceso" )
                , ( "procesoId", Encode.string procesoId )
                , ( "actividadId", Encode.string actividadId )
                ]


encodeOwner : Domain.Owner -> Encode.Value
encodeOwner responsable =
    Encode.string
        (case responsable of
            Domain.Rolando ->
                "rolo"

            Domain.Dot ->
                "dot"

            Domain.Others ->
                "otros"
        )


encodeUser : Domain.User -> Encode.Value
encodeUser usuario =
    Encode.string
        (case usuario of
            Domain.UserOne ->
                "rolo"

            Domain.UserTwo ->
                "dot"
        )


encodeLocation : Domain.Location -> Encode.Value
encodeLocation ubicacion =
    Encode.string
        (case ubicacion of
            Domain.OnBoard ->
                "tablero"

            Domain.InBox ->
                "box"
        )


encodeMaybe : (a -> Encode.Value) -> Maybe a -> Encode.Value
encodeMaybe encoder valor =
    Maybe.map encoder valor |> Maybe.withDefault Encode.null
