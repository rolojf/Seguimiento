# Tipos y funciones del avance de lectura

Diseño del avance de lectura entregado en `64e436e`. Sus firmas originales se
conservan en el [historial del plan](../PLAN_LOG.md). Este documento refleja esa
etapa, no las posteriores ampliaciones privadas de RPC, autenticación y comandos.
Para el estado actual, consultar [API_LLM.md](../API_LLM.md), el código y el
[contrato de escrituras](api-escritura-firmas.md). Las tareas pendientes están en
[PLAN.md](../../PLAN.md).

Este documento solo desarrolla las consultas. No define firmas de escritura,
no cambia permisos y no añade campos a `Domain.Board` o `Types.BackendModel`.
El alcance general y las decisiones de Rolo permanecen en
[acceso-llm.md](acceso-llm.md).

## Separación de responsabilidades

```text
Petición HTTP
    │
    ▼
RPC.authenticate ──► capacidad de lectura de Dot
    │
    ▼
RPC.dispatch: endpoint + cuerpo JSON
    │
    ▼
BoardApi.decode ──► Query válida y opaca
    │
    ▼
BoardApi.run: seleccionar → paginar → codificar
    │
    ▼
RPC.toResponse ──► JSON HTTP, sin caché
```

Solo `RPC.lamdera_handleEndpoints` recibe el modelo completo por exigencia de
Lamdera. Las consultas reciben exclusivamente `Domain.Board`, nunca sesiones,
clientes, secretos ni archivo histórico. Todas las rutas del handler devuelven
exactamente el modelo de entrada y `Cmd.none`, también ante errores.

Los nombres `Decode` y `Encode` en las firmas significan `Json.Decode` y
`Json.Encode`. Los nombres `Domain`, `Types`, `Access` y `LamderaRPC` son módulos.
Las firmas genéricas con `a` no requieren crear una librería ni una abstracción
adicional: se reutilizan entre las tres consultas.

## `src/BoardApi.elm`

### Interfaz pública

```elm
module BoardApi exposing
    ( Endpoint(..)
    , Query
    , QueryError(..)
    , decode
    , run
    )
```

`RPC` puede elegir un endpoint y examinar errores, pero no fabricar consultas
con filtros o límites inválidos. Los constructores de `Query`, sus opciones,
los tipos de paginación y todas las demás funciones quedan privados.

### Tipos de consulta

```elm
type Endpoint
    = PendingEndpoint
    | ProcessEndpoint
    | OpportunityEndpoint


type Query
    = PendingQuery PendingOptions
    | ProcessQuery ProcessOptions
    | OpportunityQuery OpportunityOptions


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
```

- En los filtros `Maybe`, `Nothing` significa no restringir por ese campo; no
  significa valor desconocido ni permiso adicional. `id` permite releer un
  registro concreto antes de una futura escritura, sin añadir otra ruta HTTP.
- `responsable` solo existe en pendientes. En procesos no se inventa un responsable
  único y en oportunidades no se añade un responsable inexistente.
- Las vistas combinan ubicación y estado, evitando construir combinaciones como
  «completados en Box». `PendingOnBoard` incluye cumplimientos todavía pendientes
  de revisión, conforme a `Domain.visiblePending` y `Domain.pendingIsComplete`.
- Las consultas de Box excluyen descartados y completados finales. Las vistas
  de descartados y completados son explícitas, no parte de los activos.
- El contrato v1 implementado usa activos en tablero por defecto; responsables,
  categorías y tipos sin restricción; procesos activos por defecto. La guía
  operativa detalla nombres externos y cómo difieren de los tipos internos.

### Tipos de paginación

```elm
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
```

La paginación implementada no añade estado persistido. Los decodificadores solo construyen tamaños
positivos dentro del máximo y continuaciones con desplazamiento positivo y
revisión no negativa. `FirstPage` no necesita una revisión previa; una
continuación sí. Los tipos son privados y no se aceptan registros Elm arbitrarios
desde el transporte.

`paginate` compara la revisión solicitada con `board.revision`. Si cambió,
devuelve `StalePage` en lugar de mezclar páginas de dos revisiones. Si el cliente
recibe ese error debe reiniciar desde la primera página. Al continuar repite
los mismos filtros; cambiar filtros significa empezar una consulta nueva.
El cursor no concede acceso y toda página vuelve a autenticarse.

La lista se filtra y ordena antes de paginar. `total` cuenta los elementos del
resultado completo y `siguiente = Nothing` indica que no quedan más. No hay truncado
silencioso ni promesa de conservar una instantánea antigua del tablero.

Los valores privados son `apiVersion : Int` (1), `defaultPageSize : PageSize`
(50) y `maxPageSize : Int` (200); los límites no están repartidos entre los
decodificadores y la respuesta.

### Responsabilidades de las funciones del plan

**Entrada y decodificación**

- `decode` selecciona el decodificador según `Endpoint` y devuelve una `Query`
  opaca. Traduce fallos a `InvalidQuery` con un mensaje seguro, sin volcar la
  petición mediante `Decode.errorToString` ni reflejar posibles secretos.
- `pendingDecoder`, `processDecoder` y `opportunityDecoder` leen únicamente los
  filtros válidos para su sección. Rechazan claves desconocidas, incluido un
  supuesto usuario o actor enviado por el cliente.
- `pendingViewDecoder` y `opportunityViewDecoder` leen conjuntamente estado y
  ubicación del objeto y rechazan combinaciones incoherentes.
- `pageDecoder`, `cursorDecoder` y `pageSizeDecoder` comprueban los límites y la
  forma de la paginación. No aceptan una continuación sin revisión.
- `optionalField` usa el valor por defecto solo si el campo está ausente; un
  campo presente con tipo o valor incorrecto debe fallar, no convertirse en el
  valor por defecto. `strictObject` rechaza claves no admitidas.
- `choice` decodifica enumeraciones mediante correspondencias explícitas entre
  cadenas del contrato y valores Elm. Se utiliza para responsables, categorías,
  tipos y estados, sin introducir decodificadores públicos por cada enum.

**Consulta**

- `run` ejecuta la consulta tipada y produce el JSON de éxito o un error de
  consulta. No recibe ni devuelve `BackendModel`, `Cmd` ni un tablero actualizado.
- `selectPending` reutiliza `Domain.visiblePending`, `Domain.orderedPending`,
  `Domain.completedPending` y las reglas de descarte según la vista. Mantiene
  un orden estable, también al reunir Dot, Rolo y Otros, y omite separadores.
- `selectProcesses` filtra por ID, tipo y estado; `selectOpportunities` por ID,
  categoría, tipo y vista. Ambos fijan orden estable con ID como desempate.
  No dependen del orden accidental de serialización de un diccionario.
- `paginate` opera sobre la selección ordenada. `pageSizeValue` extrae el entero
  validado de `PageSize`; no permite construir tamaños nuevos.

**Codificación**

- `encodePage` produce el sobre común: versión del contrato, recurso, revisión,
  total, elementos y continuación. Recibe un codificador de elementos para
  reutilizarlo sin convertir cada consulta en un tipo JSON propio.
- `encodeCursor` codifica la siguiente página; los campos no son secretos.
- `encodePending` devuelve `Nothing` para separadores y `Just` para tareas. En
  esta rama, `run` aplica `List.filterMap encodePending` **antes de paginar**:
  el total y los desplazamientos cuentan tareas reales, no filas omitidas.
- `encodePendingStatus` conserva autor, aprobación y revisión; no resume todo
  a un booleano. `encodeOrigin` distingue tarea independiente de vínculo a un
  proceso y actividad.
- `encodeProcess` incluye campos, estado, cierre personal, versión de plantilla,
  actividades y avance. Reutiliza `Domain.tasks`, `Domain.progress` y las reglas
  del tablero; el avance no decide por sí solo el estado final del proceso.
- `encodeTask` recibe una actividad de la plantilla y su proceso; usa
  `Domain.taskState`, `Domain.taskOwners` y `Domain.ownerState`, incluyendo
  descripción, aplicabilidad, evidencia, notas, revisiones y vínculos. Recibir
  `Board` permite consultar vínculos sin copiar ni persistir índices nuevos.
- `encodeOwnerState` conserva el cumplimiento y revisión de cada responsable.
  No fusiona a Dot, Rolo y Otros en una sola casilla.
- `encodeOpportunity` incluye valores con significado explícito: facilidad `x`,
  cercanía `y`, potencial `z`, además de tipo, categoría, notas, fuente, estado,
  revisión y ubicación. No obliga al agente a interpretar posiciones gráficas.
- `encodeOpportunityStatus`, `encodeReview`, `encodeOwner`, `encodeUser` y
  `encodeLocation` dan nombres estables del contrato, no textos dependientes de
  las etiquetas visuales. `User` y `Owner` siguen separados: «Otros» no es una
  identidad que pueda autenticarse.

## `src/RPC.elm`

### Interfaz pública y tipos propios

```elm
module RPC exposing (lamdera_handleEndpoints)


type ApiError
    = Unauthorized
    | UnknownEndpoint
    | UnsupportedBody
    | InvalidBody
    | QueryRejected BoardApi.QueryError
```

`ApiError` y el resto de funciones de RPC son privados. Las rutas de lectura
son `pendientes`, `procesos` y `oportunidades`; Lamdera añade el prefijo `/_r/`.
No existe un endpoint de escritura genérico ni una identidad elegible por JSON.

### Interfaz de autenticación implementada

`Access` expone esta interfaz para la credencial independiente:

```elm
verifyReadKey : String -> Maybe ReadAccess
```

`ReadAccess` es un tipo opaco de capacidad de lectura asociada exclusivamente
a Dot; solo `Access` lo construye tras verificar la clave independiente y
su hash configurado. Se exponen el nombre del tipo y `verifyReadKey`, no su
constructor. No es `Domain.User`, una sesión del navegador ni un booleano que
RPC pueda transformar en privilegios de Rolo.

La función y su integración con RPC ya compilaron. `Env.apiReadKeyHash` está
vacío en el checkout, por lo que el acceso sigue deshabilitado hasta configuración
autorizada. El generador de claves del navegador conserva ese hash independiente.

### Responsabilidades de las funciones del plan

- `lamdera_handleEndpoints` adapta la firma exigida por Lamdera. Ignora el JSON
  crudo como fuente de identidad; autentica `req.headers`, pasa solo `model.board`
  a `dispatch` y devuelve `( respuesta, model, Cmd.none )` en todos los casos.
- `authenticate` extrae y valida el Bearer mediante `Access.verifyReadKey`.
  Su éxito devuelve la capacidad opaca exigida por `dispatch`. No crea sesiones.
- `bearerToken` rechaza ausencia, formato inválido o cabeceras de autorización
  ambiguas. `headerValues` busca nombres de cabecera sin distinguir mayúsculas
  y conserva todos los coincidentes para poder detectar ambigüedad.
- `dispatch` solo se invoca con una capacidad validada; compone `route`,
  `jsonBody`, `BoardApi.decode` y `BoardApi.run`. Ninguna de esas operaciones
  cambia el modelo o reconoce revisiones.
- `route` convierte el nombre exacto del endpoint a `BoardApi.Endpoint`.
  `jsonBody` exige JSON y distingue cuerpo inválido de tipo de contenido no
  admitido usando `HttpRequest.body` y las cabeceras.
- `toResponse` genera respuestas JSON, tanto para éxito como para error, con
  `Cache-Control: no-store`. Usa `LamderaRPC.resultWith` con `BodyJson`; no
  confunde `RPCResult` con `Result Http.Error Encode.Value`.
- `errorStatus` asigna los constructores `StatusCode` oficiales: 401 para
  autenticación, 404 para ruta desconocida, 415 para contenido no admitido,
  400 para cuerpo/filtros inválidos y 409 para revisión de página obsoleta.
- `errorBody` devuelve código estable y explicación segura. No expone claves,
  hashes, cabeceras, sesiones ni la petición original. Una lista vacía válida
  sigue siendo un éxito, no un error de autenticación.

### Firmas externas verificadas

Las firmas del adaptador usan los tipos de la
[librería oficial enlazada por Lamdera](https://gist.github.com/supermario/94de87fc4f79c379f3bbc3a9bdb31f99),
revisada para este desglose:

```elm
type alias Headers =
    Dict String String


type alias HttpRequest =
    { sessionId : String
    , endpoint : String
    , requestId : String
    , headers : Dict String String
    , body : HttpBody
    }


type HttpBody
    = BodyBytes (List Int)
    | BodyJson Encode.Value
    | BodyString String


type RPCResult
    = ResultBytes (List Int)
    | ResultJson Encode.Value
    | ResultString String
    | ResultRaw Int String (List HttpHeader) HttpBody


resultWith : StatusCode -> List HttpHeader -> HttpBody -> RPCResult
```

El fragmento abrevia el tipo JSON con el alias `Encode`; no propone reimplementar
ni copiar estos tipos dentro de RPC. `SessionId` recibido por HTTP no equivale a
haber iniciado sesión en Seguimiento y no reemplaza la credencial API.

La [guía de Lamdera](https://dashboard.lamdera.app/docs/http-post-rpc) exige que
`lamdera_handleEndpoints` reciba JSON crudo, `HttpRequest` y `BackendModel`, y
retorne `RPCResult`, el modelo y `Cmd BackendMsg`. La compilación y la prueba HTTP aislada pasaron con Lamdera 1.4.0. Sigue
pendiente verificar una futura publicación autorizada: RPC continúa en Labs y
estos archivos auxiliares pueden cambiar en producción. La guía operativa recoge
la limitación observada con JSON malformado y la cabecera sin charset.
