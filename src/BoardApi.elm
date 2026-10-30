module BoardApi exposing (Endpoint(..), Query, QueryError(..), WriteEndpoint(..), WriteError(..), WriteRequest, applyWrite, checkWrite, decode, decodeWrite, receivedWrite, run)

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
    , tipo : Maybe Domain.ProcessKind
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
    | DonePendingEndpoint
    | NewProcessEndpoint
    | NewOpportunityEndpoint
    | SuggestDoneEndpoint
    | ProposeWorkEndpoint


type WriteRequest
    = WriteRequest Int WriteOperation


type WriteOperation
    = NewPending Domain.PendingFields (Maybe WorkPlan.Link)
    | DonePending Domain.Ref
    | NewProcess Domain.ProcessFields
    | NewOpportunity Domain.OpportunityFields
    | SuggestDone Domain.Ref
    | ProposeWork (List WorkPlan.Edit)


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
    strictObject [ "id", "tipo", "estado", "pagina" ]
        (Decode.map4 ProcessOptions
            (optionalField "id" Nothing (Decode.map Just identifierDecoder))
            (optionalField "tipo"
                Nothing
                (choice
                    [ ( "nueva-oti", Just Domain.NewOti )
                    , ( "entregas", Just Domain.Deliveries )
                    , ( "todos", Nothing )
                    ]
                )
            )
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

                DonePendingEndpoint ->
                    ( [ "id", "version" ], Decode.map DonePending referenceDecoder )

                NewProcessEndpoint ->
                    ( [ "cliente", "tipo", "fechaInicio", "contexto" ], Decode.map NewProcess processFieldsDecoder )

                NewOpportunityEndpoint ->
                    ( [ "titulo", "categoria", "tipo", "facilidad", "cercania", "potencial", "notas", "fuente", "propuesta" ]
                    , Decode.map NewOpportunity opportunityInput
                    )

                SuggestDoneEndpoint ->
                    ( [ "id", "version" ], Decode.map SuggestDone referenceDecoder )

                ProposeWorkEndpoint ->
                    ( [ "cambios" ], Decode.map ProposeWork (Decode.field "cambios" (Decode.list WorkCodec.editDecoder)) )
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


pendingFieldsDecoder : Decode.Decoder Domain.PendingFields
pendingFieldsDecoder =
    Decode.map2
        (\titulo responsable ->
            { content = Domain.PendingTask titulo Domain.Approved, owner = responsable }
        )
        (Decode.field "titulo" Decode.string)
        (Decode.field "responsable"
            (choice
                [ ( "rolo", Domain.Rolando )
                , ( "dot", Domain.Dot )
                , ( "otros", Domain.Others )
                ]
            )
        )


processFieldsDecoder : Decode.Decoder Domain.ProcessFields
processFieldsDecoder =
    Decode.map4 Domain.ProcessFields
        (Decode.field "cliente" Decode.string)
        (Decode.field "tipo" (choice [ ( "nueva-oti", Domain.NewOti ), ( "entregas", Domain.Deliveries ) ]))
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
        (Decode.field "categoria" (choice [ ( "ventex", Domain.Ventex ), ( "contratista", Domain.Contractor ) ]))
        (Decode.field "tipo" (choice [ ( "oportunidad", Domain.OpportunityKind ), ( "responsabilidad", Domain.Responsibility ) ]))
        (Decode.map3 (\x y z -> ( x, y, z ))
            (Decode.field "facilidad" ratingDecoder)
            (Decode.field "cercania" ratingDecoder)
            (Decode.field "potencial" ratingDecoder)
        )
        (optionalField "notas" "" Decode.string)
        (optionalField "fuente" "" Decode.string)
        (optionalField "propuesta" False Decode.bool)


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

            DonePending reference ->
                writeRecord reference board.pending |> Result.map (\_ -> ())

            NewProcess fields ->
                BoardStore.validateProcess fields |> Result.mapError RejectedWrite

            NewOpportunity fields ->
                BoardStore.validateOpportunity fields |> Result.mapError RejectedWrite

            SuggestDone reference ->
                writeRecord reference board.opportunities |> Result.map (\_ -> ())

            ProposeWork edits ->
                if List.isEmpty edits || List.length edits > 100 then
                    Err (RejectedWrite "La propuesta requiere de 1 a 100 cambios.")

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

                            DonePending reference ->
                                -- Los campos vigentes no provienen del cliente ni del acuse de recepción.
                                writeRecord reference board.pending
                                    |> Result.map
                                        (\item ->
                                            Domain.SavePending (Domain.Existing reference) item.fields Domain.KeepPosition (Domain.ChangeCompletion Domain.Done)
                                        )

                            NewProcess fields ->
                                Ok (Domain.CreateProcess fields)

                            NewOpportunity fields ->
                                Ok (Domain.SaveOpportunity Domain.New fields)

                            SuggestDone reference ->
                                Ok (Domain.SuggestCompletion reference Domain.CompletionProposed)

                            ProposeWork edits ->
                                Ok (Domain.WorkChange (WorkPlan.Propose edits))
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

                DonePending reference ->
                    ( "completar-pendiente", "pendientes", Just reference.id )

                NewProcess _ ->
                    ( "crear-proceso", "procesos", Nothing )

                NewOpportunity _ ->
                    ( "crear-oportunidad", "oportunidades", Nothing )

                SuggestDone reference ->
                    ( "sugerir-completado", "oportunidades", Just reference.id )

                ProposeWork _ ->
                    ( "proponer-trabajo", "trabajo-profundo", Nothing )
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


run : Query -> Domain.Board -> Result QueryError Encode.Value
run query board =
    case query of
        PendingQuery opciones ->
            -- Los separadores no consumen posiciones ni cuentan en el total de la API.
            selectPending opciones board
                |> List.filterMap (encodePending board)
                |> paginate opciones.pagina board.revision
                |> Result.map (encodePage PendingEndpoint identity)

        ProcessQuery opciones ->
            selectProcesses opciones board
                |> paginate opciones.pagina board.revision
                |> Result.map (encodePage ProcessEndpoint (encodeProcess board))

        OpportunityQuery opciones ->
            selectOpportunities opciones board
                |> paginate opciones.pagina board.revision
                |> Result.map (encodePage OpportunityEndpoint encodeOpportunity)

        WorkQuery options ->
            WorkApi.run options board |> Result.mapError InvalidQuery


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
                    Dict.values board.pending
                        |> List.filter (\item -> item.deleted && item.location == Domain.OnBoard && List.member item.fields.owner responsables)
                        |> List.sortBy (\item -> ( item.updatedAt, item.id ))
                        |> List.reverse
    in
    seleccion
        |> List.filter
            (\item ->
                matches opciones.identificador item.id
                    && (case item.fields.content of
                            Domain.PendingTask _ _ ->
                                True

                            Domain.Separator _ ->
                                False
                       )
            )


selectProcesses : ProcessOptions -> Domain.Board -> List Domain.Process
selectProcesses opciones board =
    Dict.values board.processes
        |> List.filter
            (\item ->
                matches opciones.identificador item.id
                    && matches opciones.tipo item.fields.kind
                    && matches opciones.estado item.status
            )
        |> List.sortBy (\item -> ( item.fields.startDate, item.id ))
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


encodePage : Endpoint -> (a -> Encode.Value) -> Page a -> Encode.Value
encodePage endpoint encodeItem pagina =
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
    in
    Encode.object
        [ ( "version", Encode.int apiVersion )
        , ( "recurso", Encode.string recurso )
        , ( "revision", Encode.int pagina.revision )
        , ( "total", Encode.int pagina.total )
        , ( "desplazamiento", Encode.int pagina.desplazamiento )
        , ( "limite", Encode.int (pageSizeValue pagina.limite) )
        , ( "items", Encode.list encodeItem pagina.items )
        , ( "siguiente", encodeMaybe encodeCursor pagina.siguiente )
        ]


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


encodePending : Domain.Board -> Domain.Pending -> Maybe Encode.Value
encodePending board item =
    case item.fields.content of
        Domain.Separator _ ->
            Nothing

        Domain.PendingTask titulo estado ->
            Just
                (Encode.object
                    [ ( "id", Encode.string item.id )
                    , ( "version", Encode.int item.version )
                    , ( "titulo", Encode.string titulo )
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
                )


encodeProcess : Domain.Board -> Domain.Process -> Encode.Value
encodeProcess board proceso =
    let
        avance =
            Domain.progress proceso

        cierre =
            case proceso.closure of
                Domain.Open ->
                    Encode.object [ ( "estado", Encode.string "abierto" ) ]

                Domain.PersonallyClosed motivo ->
                    Encode.object
                        [ ( "estado", Encode.string "cerrado-personalmente" )
                        , ( "motivo", Encode.string motivo )
                        ]
    in
    Encode.object
        [ ( "id", Encode.string proceso.id )
        , ( "version", Encode.int proceso.version )
        , ( "cliente", Encode.string proceso.fields.client )
        , ( "tipo", encodeProcessKind proceso.fields.kind )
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
        , ( "cierre", cierre )
        , ( "resumenHistorico", Encode.string proceso.legacySummary )
        , ( "versionPlantilla", Encode.int proceso.templateVersion )
        , ( "avance"
          , Encode.object
                [ ( "completadas", Encode.int avance.done )
                , ( "aplicables", Encode.int avance.applicable )
                , ( "excluidas", Encode.int avance.excluded )
                ]
          )
        , ( "actividades", Encode.list (encodeTask board proceso) (Domain.tasks proceso.fields.kind) )
        , ( "creadoEn", Encode.string proceso.createdAt )
        , ( "actualizadoEn", Encode.string proceso.updatedAt )
        ]


encodeTask : Domain.Board -> Domain.Process -> Domain.Task -> Encode.Value
encodeTask board proceso actividad =
    let
        estado =
            Domain.taskState actividad.id proceso

        responsables =
            Domain.taskOwners actividad

        vinculados =
            responsables
                |> List.filterMap (\responsable -> Domain.linkedPending proceso.id actividad.id responsable board)
                |> List.filterMap (encodePending board)
    in
    Encode.object
        [ ( "id", Encode.string actividad.id )
        , ( "titulo", Encode.string actividad.label )
        , ( "descripcion", Encode.string actividad.detail )
        , ( "permiteNoAplicar", Encode.bool actividad.allowNotApplicable )
        , ( "condicion", Encode.string actividad.condition )
        , ( "aplicabilidad"
          , Encode.string
                (case estado.applicability of
                    Domain.Applicable ->
                        "aplica"

                    Domain.NotApplicable ->
                        "no-aplica"
                )
          )
        , ( "revisionAplicabilidad", encodeReview estado.applicabilityReview )
        , ( "responsables", Encode.list (\responsable -> encodeOwnerState (Domain.ownerState responsable estado)) responsables )
        , ( "evidencia", encodeMaybe Encode.string estado.evidence )
        , ( "notas", Encode.string estado.notes )
        , ( "pendientesVinculados", Encode.list identity vinculados )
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


encodeOwnerState : Domain.OwnerState -> Encode.Value
encodeOwnerState estado =
    Encode.object
        [ ( "responsable", encodeOwner estado.owner )
        , ( "cumplimiento"
          , Encode.string
                (case estado.completion of
                    Domain.Todo ->
                        "pendiente"

                    Domain.Done ->
                        "cumplido"
                )
          )
        , ( "revision", encodeReview estado.review )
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


encodeProcessKind : Domain.ProcessKind -> Encode.Value
encodeProcessKind tipo =
    Encode.string
        (case tipo of
            Domain.NewOti ->
                "nueva-oti"

            Domain.Deliveries ->
                "entregas"
        )


encodeMaybe : (a -> Encode.Value) -> Maybe a -> Encode.Value
encodeMaybe encoder valor =
    Maybe.map encoder valor |> Maybe.withDefault Encode.null
