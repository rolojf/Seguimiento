# Contrato de escrituras como Dot

Segunda entrega de [PLAN.md](../../PLAN.md). Los decodificadores, capacidades e
integración HTTP están implementados y compilaron; pasó la comprobación aislada
acordada. No hay publicación ni credenciales reales configuradas.
Las decisiones y límites del transporte están en [acceso-llm.md](acceso-llm.md).
La guía operativa será `docs/API_LLM.md` cuando se compruebe la integración.

## Recorrido acordado

```text
POST autenticado
  → JSON estricto y comprobaciones iniciales
  → HTTP 202: recibida, todavía no confirmada
  → Time.now → BackendMsg
  → revalidar credencial, revisión y versión contra el modelo vigente
  → BoardStore.apply UserTwo
  → tablero actualizado y aviso a navegadores autenticados
```

HTTP 202 solo reconoce recepción. La ejecución puede rechazarse posteriormente;
no hay otra respuesta para esa misma petición ni historial de solicitudes.
El agente consulta el tablero. Si repite una petición, conserva exactamente
la revisión y versión originales; no las renueva para forzar una creación dudosa.
Una consulta ambigua exige avisar a Rolo, no inventar una confirmación.

## Rutas y cuerpos

Todas son POST con JSON y una credencial de escritura independiente. La clave
de escritura también permite consultas; la de lectura nunca permite escrituras.
El hash de escritura debe diferir de los hashes de lectura y navegador.

| Ruta bajo `/_r/` | Campos obligatorios además de `revisionEsperada` | Opcionales |
| --- | --- | --- |
| `crear-pendiente` | `titulo`, `responsable` (`rolo`, `dot`, `otros`) | Ninguno. |
| `completar-pendiente` | `id`, `version` | Ninguno. |
| `crear-proceso` | `cliente`, `tipo` (`nueva-oti`, `entregas`), `fechaInicio` | `contexto`, por defecto vacío. |
| `crear-oportunidad` | `titulo`, `categoria` (`ventex`, `contratista`), `tipo` (`oportunidad`, `responsabilidad`), `facilidad`, `cercania`, `potencial` | `notas` y `fuente` vacías; `propuesta` false. |
| `sugerir-completado` | `id`, `version` | Ninguno. |

- `revisionEsperada` procede del sobre de una consulta del tablero; es un entero
  no negativo. No confundirlo con el objeto de revisión humana de una oportunidad.
- `version` es la versión observada del registro, entera no negativa. El ID debe
  ser un string no vacío. No se aceptan identificadores enviados para las altas.
- Las valoraciones son enteros de 1 a 5, sin redondear ni limitar silenciosamente.
- Omitir un opcional aplica el valor por defecto; `null` y campos desconocidos se
  rechazan. No se aceptan actor, claves en el cuerpo, fechas de modificación,
  estados iniciales, separadores, origen o IDs de actividad.
- Los validadores existentes de `BoardStore` conservan límites de texto, URL y
  fecha de inicio. La fecha de inicio es un dato del proceso; no es el reloj con
  el que el backend fecha la creación.
- El alta de pendiente es independiente y requiere aprobación de Rolo, cualquiera
  sea el responsable. Completar un pendiente aprobado como Dot deja revisión de
  cumplimiento para Rolo; no confirma esa revisión. Los vínculos existentes se
  conservan. No se expone `SendToPending` ni una operación para retirar sugerencias.

Acuse implementado para un alta:

```json
{
  "version": 1,
  "estado": "recibida",
  "operacion": "crear-pendiente",
  "recurso": "pendientes",
  "revisionEsperada": 42,
  "id": null,
  "mensaje": "Recibir la solicitud no confirma que se haya aplicado. Consulta el tablero para comprobar el resultado."
}
```

`id` es null en altas: no se predice ni reserva uno antes de aplicar. Completar y
sugerir devuelven el ID que ya existe, no un identificador de solicitud.
`revisionEsperada` no es una revisión posterior ni demuestra ejecución.

Las respuestas del adaptador mantienen JSON y `Cache-Control: no-store`.
El contrato HTTP implementado distingue 400 de entrada, 401 de credencial inválida,
403 de clave solo de lectura en escritura, 404 de ruta o registro inexistente,
409 de revisión o versión obsoleta y 415 de tipo de contenido. Esos errores solo
pueden devolverse mientras se atiende la petición; 202 no garantiza que todas
las reglas de negocio vayan a aceptar la operación cuando se ejecute.

## Interfaz nueva de BoardApi

Las consultas existentes y `Query` conservan su interfaz. `WriteRequest` es opaca;
solo el decodificador puede construirla. Contiene revisión y una operación cerrada,
no un `Domain.Change` arbitrario ni una identidad elegida por el cliente.

```elm
type WriteEndpoint
    = NewPendingEndpoint
    | DonePendingEndpoint
    | NewProcessEndpoint
    | NewOpportunityEndpoint
    | SuggestDoneEndpoint


type WriteError
    = InvalidWrite
    | StaleBoard { expected : Int, actual : Int }
    | StaleRecord
    | MissingRecord
    | RejectedWrite String


decodeWrite : WriteEndpoint -> Encode.Value -> Result WriteError WriteRequest
checkWrite : WriteRequest -> Domain.Board -> Result WriteError ()
applyWrite : String -> WriteRequest -> Domain.Board -> Result WriteError Domain.Board
receivedWrite : WriteRequest -> Encode.Value
```

`checkWrite` comprueba revisión, existencia, versión y validadores compartidos de
campos; no simula una transición con hora inventada ni duplica sus reglas.
`applyWrite` repite las precondiciones sobre el tablero vigente y delega en
`BoardStore.apply UserTwo` con la hora recibida. Para completar usa los campos
actuales del pendiente y `ChangeCompletion Done`, nunca un toggle.

## Capacidades de Access

```elm
verifyWriteKey : String -> Maybe WriteAccess
writeHash : WriteAccess -> String
writeCurrent : String -> Bool
```

`WriteAccess` es opaca. El hash validado permite revalidar una credencial cuando
se ejecute el comando; no es una clave en claro ni un identificador de solicitud.
`verifyReadKey` mantiene su firma y también acepta una clave de escritura válida.
`Env.apiWriteKeyHash` empieza vacío. El generador de claves del navegador conserva
ambos hashes API, pero no genera ni rota esas credenciales.

## Backend y Evergreen

El mensaje interno implementado es:

```elm
ApplyApiWrite String BoardApi.WriteRequest Time.Posix
```

El String contiene el hash validado de escritura. Antes de aplicar, Backend
comprueba `Access.writeCurrent`; después llama a `BoardApi.applyWrite`. Solo un
resultado aceptado actualiza `model.board` y avisa a clientes autenticados.
Un rechazo conserva el modelo, sin fabricar una confirmación HTTP tardía.

No se añaden campos a `BackendModel`. Sí cambia el tipo de mensajes y aparecen
los tipos de la operación: la instantánea de destino de V3 debe reflejarlos.
Rolo aún no hizo push a Lamdera. Conservar todas las funciones de migración,
sus conversiones de datos y snapshots históricos; no asumir que V3 está publicada,
no sustituir por `ModelReset` y no aplicar migraciones sobre datos reales.

## Comprobación realizada y límites

Compilaron aplicación y migración en modo normal y optimizado. Pasó el recorrido
breve aislado: lectura, cinco escrituras, 202 sin falsa confirmación, aprobación y
revisión, reintento y concurrencia sin duplicados, conflictos, rechazo de la clave
de lectura para escribir y actualización del tablero. Las respuestas omiten solo
los desplazamientos visuales, por decisión de Rolo, para evitar el fallo numérico
del RPC local 1.4.0; esos campos se conservan en el modelo y migraciones.

No se añadió una suite ni se instalaron dependencias. La revocación durante la
espera se revisó en código, no con una rotación HTTP en tránsito. Los snapshots
reales y las funciones de migración conservaron sus huellas. La comprobación local
no acredita producción: configurar secretos, lamdera check completo y publicar
siguen separados. La evidencia está resumida en [acceso-llm.md](acceso-llm.md).
