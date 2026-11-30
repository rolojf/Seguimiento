# Ronda 3 · Mapa unificado, categoría Personal y administración directa de agenda por Dot

Guía técnica detallada para ejecutar las Etapas 8 a 13 de [PLAN.md](../../PLAN.md). Está redactada para ejecutarse en secuencia estricta sin retrabajos ni migraciones duplicadas.

## Reglas operativas obligatorias

- **Worktree aislado:** trabajar exclusivamente en `../seguimiento-dev` (rama de desarrollo), nunca en `seguimiento-lamdera` (`main`, datos reales).
- **Puerto auxiliar `8001`:** detener cualquier `lamdera live` de producción local antes de arrancar `npm start` en `seguimiento-dev`.
- **Elm primero:** no añadir JavaScript en la aplicación (`src/`). La única excepción ya autorizada es el script de herramientas local en `scripts/setup-dev-api.mjs` (Node.js como `scripts/setup-access.mjs`).
- **Sin suites de pruebas automatizadas:** comprobar cada etapa con el compilador (`ELM_HOME="$PWD/node_modules/.cache/elm" lamdera make src/Frontend.elm src/Backend.elm src/RPC.elm --output=/dev/null` y `npm run build:css`), más revisión visual en Playwright y smoke test HTTP al final.
- **Higiene de Git y secretos:** nunca commitear `src/Env.elm` con hashes de desarrollo ni `seguimiento-data.json`; nunca leer ni imprimir archivos `api-*.header` ni tocar `~/.config/seguimiento/`.
- **Orden anti-retrabajo:**
  1. **Etapa 8** prepara credenciales API desechables en dev para probar después sin ensuciar Git.
  2. **Etapa 9** concentra **todos** los cambios de tipos persistidos, reglas de dominio y respaldo (`Backup` v10) en una sola pasada para evitar retrabajo en compilación y migración.
  3. **Etapa 10** aplica en una sola pasada los 7 ajustes de `src/Opportunities.elm`.
  4. **Etapa 11** aplica en una sola pasada las vistas y estilos de `ActivityUi`, `Pending`, `DeepWork` y `styles.css`.
  5. **Etapa 12** actualiza el contrato HTTP de la API (`RPC`, `BoardApi`, `WorkApi`, `WorkCodec`) y la documentación (`docs/API_LLM.md`, `docs/DOT_INSTRUCTIVO.md`).
  6. **Etapa 13** hace una sola verificación visual/HTTP y una sola migración Evergreen + `lamdera check`.

---

## Decisión confirmada sobre «Borrar» en Box (Etapas 9 y 10)

Confirmado por Rolo: en el estado **Box** del mapa de Oportunidades y responsabilidades, el botón «Borrar» **elimina definitivamente** el elemento (`PurgeOpportunity`), con las mismas guardas que en Completados y Descartados:

- **En `src/BoardStore.elm` (`purgeOpportunity`, líneas 1502–1520):** permitir purgar cuando `item.location == InBox || (item.location == OnBoard && (opportunityComplete item || opportunityDiscarded item))`, conservando la restricción `actor == UserOne` y el rechazo si `linkedUnfinished (WorkPlan.OpportunityLink item.id) board`.
- **En `src/Opportunities.elm` (`actionAvailable` y `detailActions`):**
  - En `actionAvailable PermanentlyDelete`: devolver `True` si `item.location == Domain.InBox || (item.location == Domain.OnBoard && (Domain.opportunityComplete item || Domain.opportunityDiscarded item))`.
  - En `detailActions` para `item.location == Domain.InBox`: ofrecer «Volver a vigentes» (`BoxAction (Box.Opportunity (Domain.ref item))`) y, si `user == UserOne`, «Borrar definitivamente» (`AskPurge (Domain.ref item)` con el diálogo de confirmación existente).

---

## Etapa 8 · Credenciales API separadas para desarrollo local

### Objetivo
Permitir habilitar y limpiar credenciales API desechables en `seguimiento-dev` sin reutilizar `~/.config/seguimiento/` ni commitear hashes en `src/Env.elm`.

### Archivos a crear/editar
1. **Crear `scripts/setup-dev-api.mjs`** (siguiendo el estilo y medidas de seguridad de `scripts/setup-access.mjs` usando solo `node:crypto`, `node:fs/promises`, `node:child_process`):
   - **Guarda de rama obligatoria:** leer la rama actual (`git rev-parse --abbrev-ref HEAD`). Si es `main` (o no es un repo Git), abortar con error claro para impedir sobrescribir `src/Env.elm` en producción local.
   - **Opciones CLI:**
     - Sin flags: falla si ya existen `.local/api-read.header`, `.local/api-write.header` o hashes no vacíos en `src/Env.elm` (sugiere `--replace`).
     - `--replace`: genera dos claves aleatorias de 32 bytes (`base64url`, 43 caracteres), escribe `.local/api-read.header` y `.local/api-write.header` en modo `0600` (directorio `.local/` en modo `0700`, rechazando symlinks como hace `setup-access.mjs`) con una sola línea `Authorization: Bearer <clave>`, y escribe sus hashes SHA256 en `src/Env.elm` conservando `userOneKeyHash` y `userTwoKeyHash`.
     - `--clear`: deja `apiReadKeyHash = ""` y `apiWriteKeyHash = ""` en `src/Env.elm` conservando `userOneKeyHash` y `userTwoKeyHash`, listo para verificar `git diff src/Env.elm` limpio antes de commitear.
     - `--help`: imprime ayuda clara.
   - Nunca imprimir las claves por stdout/stderr; imprimir únicamente las rutas creadas (`.local/api-read.header`, `.local/api-write.header`).
2. **Actualizar `AGENTS.md`** (sección `Flujo de desarrollo`) y **`docs/API_LLM.md`** (nota de entorno local) indicando cómo usar `node scripts/setup-dev-api.mjs` y `--clear` antes de commits.

### Comprobación de cierre
- `node scripts/setup-dev-api.mjs --help` sale con código `0`.
- Probar en `seguimiento-dev` (rama no `main`): generar, verificar permisos `0600`, limpiar con `--clear` y verificar `git diff -- src/Env.elm` vacío (o solo claves de navegador si aplica).

---

## Etapa 9 · Modelo de dominio, motor de agenda, reloj de backend y respaldo v10

> **Clave anti-retrabajo:** todos los cambios a `Domain`, `WorkPlan`, `BoardStore`, `Types`, `Backend` y `Backup` entran aquí juntos. No tocar `src/Evergreen/` en esta etapa (se genera una sola vez en Etapa 13).

### 9.1 Categoría `Personal` en dominio y agenda
- **`src/Domain.elm`**:
  - Ampliar `type Category = Ventex | Contractor | Personal`.
  - Actualizar `categoryLabel`: añadir `Personal -> "Personal"`.
  - Actualizar `workLinks` (alrededor de las líneas 845–866): mapear `( Personal, OpportunityKind ) -> W.PersonalOpportunity` y `( Personal, Responsibility ) -> W.PersonalResponsibility`.
- **`src/WorkPlan.elm`**:
  - Ampliar `type Color`: añadir `| PersonalOpportunity | PersonalResponsibility`.

### 9.2 Agenda directa para Dot con marca `!` y retiro de `proposals`
- **`src/WorkPlan.elm`**:
  - Definir `type Notice = Clear | DotChanged` y exponer `Notice(..)`.
  - Añadir `notice : Notice` al `type alias Work`:
    ```elm
    type alias Work =
        { id : String
        , title : String
        , relation : Relation
        , status : Status
        , blocks : List Block
        , version : Int
        , notice : Notice
        }
    ```
  - Añadir `ConfirmWork Ref` a `type Command` (exclusivo de `Rolo`: busca el trabajo abierto o borrado con `reference`, verifica versión, cambia `notice = Clear` e incrementa `version`).
  - **Retirar el mecanismo de propuestas:** eliminar `Proposal`, `Propose`, `Accept`, `Reject`, el campo `proposals : Dict String Proposal` de `Agenda` y `Model`, `preview`, `proposalSlots`, `validatePreview` y `proposalTargets`. Mantener `emptyAgenda = { unavailable = Dict.empty, lunch = Dict.empty, nextId = 1 }`.
  - **Habilitar comandos directos para `Dot` en `apply`:**
    - Permitir que tanto `Rolo` como `Dot` ejecuten:
      - `Apply edit` (`Create`, `CreateAt`, `Update`, `Schedule`, `Move`, `MoveToDate`, `Unschedule`, `Delete`)
      - `CreateAppointment AppointmentFields (Maybe Slot)`
      - `UpdateAppointment Ref String (Maybe Link)`
      - `ScheduleNext Ref Int`
      - `Unplan Ref`
    - **Quitar el bloqueo de citas para `Dot`** (antes en `WorkPlan.elm:791` `if context.actor == Dot && isAppointment work`). Permitir a `Dot` crear, editar, agendar, mover, desagendar y borrar citas igual que trabajos.
    - **Regla de marca `notice`:**
      - Si `context.actor == Dot`: toda creación o modificación exitosa marca `notice = DotChanged` en el `Work` resultante.
      - Si `context.actor == Rolo`: toda creación, edición, agenda o confirmación exitosa marca `notice = Clear`.
    - **Validación estricta de agenda:** todo comando directo de `Dot` pasa por `validateFinal context` (rechaza superposición con otros bloques agendados, horas bloqueadas o comida, y nunca altera bloques `Realized` ni `Started`).
    - **Comandos exclusivos de `Rolo`** (seguir rechazando si `context.actor /= Rolo`): `Realize`, `Finish`, `DeleteBlock`, `Reactivate`, `Purge`, `Extend`, `SetUnavailable`, `SetAvailability`, `SetLunch`, `ConfirmWork`.
    - **Lotes atómicos para la API:** añadir `ApplyBatch (List DirectOp)` o exponer en `WorkPlan` un comando `ApplyOperations (List Operation)` que ejecute de 1 a 100 operaciones directas en secuencia sobre el mismo `Model` y valide `validateFinal context` al final (si cualquiera falla, devuelve `Err` y conserva todo el estado anterior). Operaciones admitidas en lote: `OpEdit Edit`, `OpCreateAppointment AppointmentFields (Maybe Slot)`, `OpUpdateAppointment Ref String (Maybe Link)`, `OpScheduleNext Ref Int`, `OpUnplan Ref`.

- **`src/Domain.elm`**:
  - No añadir campos nuevos a `Actividad`: reutilizar `Actividad.status : PendingStatus` para persistir `notice` en `Trabajo` y `Cita`:
    - En `asWork`: calcular `notice = if item.status == AwaitingApproval UserOne then W.DotChanged else W.Clear`.
    - En `putWork`:
      - Si `work.status == W.Open`: `status = if work.notice == W.DotChanged then AwaitingApproval UserOne else Approved`.
      - Si `work.status == W.Finished`: `status = CompletedBy UserOne Reviewed`.
      - Si `work.status == W.Deleted`: `status = if work.notice == W.DotChanged then AwaitingApproval UserOne else entry.status`.
    - Verificar `setAgenda`: como compara `previous == work`, el cambio de `notice` dispara `putWork` automáticamente.

- **`src/BoardStore.elm`**:
  - **`convertToWork`** (líneas 439–466):
    - Permitir `actor == UserOne || actor == UserTwo` sobre pendientes de `Rolando` con `item.status == Approved` (mantener la restricción de que `previous /= Nothing && previous /= Just link` se rechaza y que `link` exista en `workLinks board`).
    - Si `actor == UserTwo`, asignar `status = AwaitingApproval UserOne` al registro convertido para que aparezca con `!` en «Trabajos y citas». Si `actor == UserOne`, mantener `Approved`.
  - **`convertToPending`** (líneas 469–491):
    - Permitir `actor == UserOne || actor == UserTwo` sobre `Trabajo link blocks` cuando `item.status == Approved || item.status == AwaitingApproval UserOne`.
    - Si `actor == UserTwo`, rechazar si algún bloque en `blocks` está en estado `Started` o `Realized` (para no perder historial sin confirmación visual), y asignar `status = AwaitingApproval UserOne` al pendiente resultante para que aparezca con `!` en Pendientes de Rolo.
  - **`saveOpportunity`** (líneas 548–580):
    - Cuando `target` es `Existing _` y `actor == UserTwo` (Dot): establecer `nextReview = NeedsReview UserOne` (en vez de conservar `item.review`), para que toda edición hecha por Dot sobre una oportunidad/responsabilidad ya validada muestre el aviso `!` a Rolo, sin borrar ni alterar el `id` ni vínculos.
  - **`editPendingFields` / `savePending`**:
    - Cuando `actor == UserTwo` edita un pendiente existente (`Existing _`), asegurar que el resultado quede con `AwaitingApproval UserOne` (marca `!`) para que Rolo revise la edición (si se cambió título, responsable o relación).
  - **`MoveOpportunity`** (líneas 286–301):
    - Cambiar `changeOpportunity` por una búsqueda con `current reference board.opportunities` (sin exigir `opportunityActive`), de modo que se puedan acomodar elementos en **Vigentes, Box, Descartados y Completados** conservando la validación `validOffset`.
  - **`purgeOpportunity` en Box (`src/BoardStore.elm`, líneas 1502–1520):** ampliar la guarda para aceptar `item.location == InBox` (manteniendo `actor == UserOne` y `not (linkedUnfinished ...)`).

### 9.3 Reloj en `BackendModel` para disponibilidad sin horas pasadas
- **`src/Types.elm`**:
  - Añadir `clock : Maybe Int` a `BackendModel` (milisegundos POSIX UTC).
  - Añadir `SyncClock Time.Posix` a `BackendMsg`.
- **`src/Backend.elm`**:
  - En `init`: inicializar `clock = Nothing` y disparar `Task.perform SyncClock Time.now`.
  - En `subscriptions`: añadir `Time.every (60 * 1000) SyncClock` junto a `onConnect` y `onDisconnect`.
  - En `update`:
    - `SyncClock now -> ( { model | clock = Just (Time.posixToMillis now) }, Cmd.none )`.
    - En `ApplyChange`, `ApplyApiWrite` y `PrepareExport` (que ya reciben `now : Time.Posix`), actualizar también `clock = Just (Time.posixToMillis now)`.

### 9.4 Respaldo v10 retrocompatible (`src/Backup.elm`)
- Subir `formatVersion = 10`.
- Actualizar `categoryDecoder` / codificador de categoría para soportar `"Personal"` (`Personal`) junto a `"Ventex"` y `"Contratista"`.
- Actualizar `WorkCodec.colorName` / `historyDecoder` con `"personal-oportunidad"` (`W.PersonalOpportunity`) y `"personal-responsabilidad"` (`W.PersonalResponsibility`).
- En `WorkCodec.agenda` / `agendaDecoder`:
  - Exportar v10 sin `"propuestas"` (o ignorar el campo `"propuestas"` al decodificar respaldos v6–v9 para que importen limpiamente descartando propuestas obsoletas).
- Asegurar que `backupDecoder` acepta `version == 10` (`formatVersion`) y `version == 9` con `readBackup unifiedTables`, además de v1–v8 existentes.

### Comprobación de cierre de Etapa 9
- Si el código de `Opportunities.elm`, `Pending.elm`, `DeepWork.elm`, `BoardApi.elm`, `WorkApi.elm` y `RPC.elm` aún no se ha actualizado, documentar/hacer stubs mínimos solo si se compila al final, o bien pasar inmediatamente a Etapas 10–12 y verificar compilación limpia al cierre de cada bloque (en Etapa 9 es normal tener errores de patrones exhaustivos en `Opportunities`/`DeepWork`/`BoardApi` hasta completar Etapas 10–12; alternativamente, compilar `Domain`, `WorkPlan`, `BoardStore`, `Backup` aislados con `lamdera make src/BoardStore.elm src/Backup.elm --output=/dev/null`).

---

## Etapa 10 · Refactorización única de «Oportunidades y responsabilidades» (`src/Opportunities.elm`)

> **Clave anti-retrabajo:** realizar los 7 cambios de `src/Opportunities.elm` en una sola edición coordinada.

1. **Un solo mapa para los cuatro estados (`Vigentes`, `Box`, `Descartados`, `Completados`):**
   - Crear un helper único `selectItems : Board -> Model -> List Opportunity` usado tanto por `view` como por `visibleIds`:
     - `ActiveOnly` → `item.location == Domain.OnBoard && Domain.opportunityActive item`
     - `CompletedOnly` → `item.location == Domain.OnBoard && Domain.opportunityComplete item`
     - `DiscardedOnly` → `item.location == Domain.OnBoard && Domain.opportunityDiscarded item`
     - `BoxOnly` → `item.location == Domain.InBox`
     - En **todos** los estados aplicar los filtros `model.category` y `model.kind`.
   - En `view`: sustituir el `case model.status of ...` que llamaba a `Box.view`, `viewDiscarded` y `viewCompleted` por una única vista con `viewMap` + `viewPanel` (conservando el grid `xl:grid-cols-[minmax(0,1fr)_19rem]` cuando `model.panel /= Closed`).
   - En `BoxOnly`, si existen elementos en Box, mostrar opcionalmente un botón discreto «Reactivar todos» (`BoxAction (Box.All Box.OpportunityBox board.revision)`) arriba del mapa o junto a los filtros si se desea conservar la reactivación masiva; eliminar `viewCompleted` y `viewDiscarded`.
   - Permitir arrastrar y mover con teclado en los 4 estados: en `startDrag` y `MoveKey`, sustituir `active id board` por `Dict.get id board.opportunities` (manteniendo `Edit` restringido a `active id board` para no editar completados/descartados/Box sin reactivar, salvo que el estado lo permita).
   - En `detailActions`:
     - `InBox`: mostrar etiqueta «En Box», botón «Volver a vigentes» (`BoxAction (Box.Opportunity (Domain.ref item))`) y, para `UserOne`, botón «Borrar definitivamente» (`AskPurge (Domain.ref item)`).
     - `Completed`: conservar «Borrar definitivamente» (`AskPurge`, solo `UserOne`).
     - `Discarded`: conservar «Volver a vigentes» (`Restore`) y «Borrar definitivamente» (`AskPurge`, solo `UserOne`).
     - `Active`: conservar acciones vigentes (`viewReview`, Editar, Mover a Box, Completar, Descartar).
   - En `viewLabel`: mostrar `confirmControl` y `completionControl` solo cuando `Domain.opportunityActive item` (en Box/Completados/Descartados no mostrar casilla de sugerir completado).
2. **Categoría `Personal`:**
   - En `filterButtons "Categoría"`: cambiar `"Ambas"` por `"Todas"` y añadir `( Just Personal, "Personal" )`.
   - En `viewEditor`: añadir `( "Personal", "Personal" )` en el selector `Categoría` y mapear `"Personal" -> Personal`.
   - Verificar `Add`: `category = Maybe.withDefault Ventex model.category` ya preselecciona `Personal` al filtrar por `Personal`.
3. **Etiqueta dinámica del botón `+ Añadir`:**
   - Calcular `addLabel` desde `model.kind`:
     - `Just OpportunityKind -> "+ Añadir oportunidad"`
     - `Just Responsibility -> "+ Añadir responsabilidad"`
     - `Nothing -> "+ Añadir oportunidad o responsabilidad"`
   - Usar `addLabel` tanto en `Html.text addLabel` como en `Attr.title addLabel` (sin ancho fijo que lo recorte; usar `whitespace-nowrap` solo si cabe o permitir envolver suavemente sin truncar).
4. **Ajustar las leyendas del mapa:**
   - Arriba de los filtros (`view`, líneas 714–733): retirar el `<h2>` interno «Oportunidades y responsabilidades» y el `<p>` subtítulo («Más fácil y mayor potencial…»). Dejar `Attr.attribute "aria-label" "Oportunidades y responsabilidades"` en `<section>` (en lugar de `aria-labelledby "opportunities-heading"` que ya no existe) y colocar los filtros junto al botón `+ Añadir`.
   - Debajo de los filtros (líneas 749–766): retirar por completo el `<p>` con el conteo y la leyenda de cercanía/borde punteado.
   - En `viewMap` (línea 905): cambiar `"Beneficio potencial ↑ · 5: mayor potencial"` a `"Beneficio potencial ↑ · 5: mayor potencial/beneficio"`. Conservar el número `5` de la primera fila.
   - Al pie de `viewMap` (líneas 926–928): retirar el párrafo `#opportunity-map-help` y quitar `Attr.attribute "aria-describedby" "opportunity-map-help"` de `viewLabel`.
5. **Retirar «Fuente o enlace (opcional)»:**
   - En `viewEditor`: eliminar el bloque `field "Fuente o enlace (opcional)" ...` (líneas 1297–1298).
   - En `viewDetail`: eliminar `sourceLink item.fields.source` (línea 1335) y la función no usada `sourceLink` (líneas 1428–1440) y `Source` de `TextField`.
   - En `Save`: conservar `fields.source` sin borrarlo (`source = String.trim fields.source`) y retirar la validación client-side de `clean.source` en `Opportunities.elm` (el backend y la API siguen validándolo para escrituras API y conservando fuentes existentes).
6. **Botón «Guardar» superior en «Editar elemento»:**
   - En `viewEditor`: asignar `Attr.id "opportunity-editor-form"` al `<form>` (línea 1240).
   - En `panelFrame`: añadir parámetro `headerActions : List (Html Msg)` (antes del botón «Cerrar»).
   - En `viewPanel`: solo cuando `panel` sea `Editor (Existing _) fields`, pasar en `headerActions` un botón `<button type="submit" form="opportunity-editor-form">` con el mismo `disabled (state == Saving || String.isEmpty (String.trim fields.title))`, clase `primary` y texto `"Guardando…"` / `"Guardar"`. Conservar el botón inferior en `viewEditor`.
7. **Recuperar el botón circular `!` al volver a «Por validar»:**
   - En `confirmControl` (líneas 1074–1088): alinear con `viewReview`:
     - Si `user == UserOne && item.review /= Reviewed`: botón `!` que dispara `Confirm (Domain.ref item)`, título `"Confirmar «" ++ item.fields.title ++ "»"`.
     - Si `user == UserOne && item.review == Reviewed && item.fields.proposed`: botón `!` que dispara `Validate (Domain.ref item)`, título `"Validar «" ++ item.fields.title ++ "»"`.
     - En otro caso: `Html.text ""`.
   - En `reviewBadge` (o `viewDetail`): mostrar también el badge `!` si `user == UserOne && (item.review /= Reviewed || item.fields.proposed)`.

### Comprobación de cierre de Etapa 10
- `ELM_HOME="$PWD/node_modules/.cache/elm" lamdera make src/Opportunities.elm --output=/dev/null` debe compilar con **0 errores**.

---

## Etapa 11 · Vistas de Pendientes, Trabajo Profundo y estilos

### 11.1 Categoría `Personal` en altas rápidas y colores del calendario
- **`src/Pending.elm`** (alrededor de las líneas 1995–2015): añadir opción `"personal"` / `"Personal"` en el `<select>` de categoría al crear oportunidad/responsabilidad desde Pendientes, mapeando `"personal" -> Domain.Personal`.
- **`src/DeepWork.elm`**:
  - En el alta rápida de oportunidad/responsabilidad (alrededor de las líneas 1235–1255): añadir opción `"personal"` / `"Personal"` (`"personal" -> Personal`).
  - En `colorClass` (líneas 2535–2555): añadir `W.PersonalOpportunity -> "work-color-6"` y `W.PersonalResponsibility -> "work-color-7"`.
  - En `colorLabel` (líneas 2557–2575): añadir `"Oportunidad Personal"` y `"Responsabilidad Personal"`.
  - En la leyenda y marcas mensuales (líneas 2353 y 2530): incluir `W.PersonalOpportunity` y `W.PersonalResponsibility` en la lista de colores.
- **`src/styles.css`** (junto a `.work-color-1`..`.work-color-5`, líneas 690–695):
  - Añadir dos colores con buen contraste en modo claro y oscuro, distintos a los 6 existentes (`#10b981`, `#0ea5e9`, `#f59e0b`, `#f43f5e`, `#a78bfa`, `#d946ef`):
    - `.work-color-6 { --work-color: #14b8a6; }` (Oportunidad Personal — teal)
    - `.work-color-7 { --work-color: #6366f1; }` (Responsabilidad Personal — índigo)

### 11.2 Tooltip con vínculo y bloqueos (`src/ActivityUi.elm`, `src/Pending.elm`, `src/DeepWork.elm`)
- **`src/ActivityUi.elm`**:
  - Exponer `activityTip : Board -> Domain.ActivityRef -> String` (junto a `blockedTip`).
  - Componer la primera línea resolviendo `Domain.activityLink`:
    - `Just (W.OpportunityLink id)` → buscar en `board.opportunities`: `Domain.kindLabel opp.fields.kind ++ ": " ++ opp.fields.title` (p. ej. `Responsabilidad: Administración`, `Oportunidad: VentZoltec`).
    - `Just (W.ProcessLink id)` → buscar en `board.processes`: `"Proceso: " ++ proc.fields.client` (o el nombre del proceso).
    - `Nothing` → `"Sin relación"`.
  - Consultar `blocked = blockedTip board ref`. Si `String.isEmpty blocked`, devolver solo la primera línea; si no, devolver `relationLine ++ "\n" ++ blocked`.
- **`src/Pending.elm`** (`activeRow`, líneas 1307–1325):
  - Reemplazar `tip` por `ActivityUi.activityTip board (Domain.ActivityRef item.id)` para pendientes (no separadores) y asignar `[ A.title tip ]` siempre que `tip /= ""`.
  - Verificar que `waiting` sigue calculándose con `not (List.isEmpty missing)` (no con `tip /= ""`).
- **`src/DeepWork.elm`** (`workCard`, líneas 1351–1379):
  - Calcular `blocked = active && not (List.isEmpty (Activity.unfinished ref board))`.
  - Usar `blocked` para la clase `"pending-waiting"` (NO `not (String.isEmpty tip)`, porque `tip` ahora siempre tendrá al menos la relación o `"Sin relación"`).
  - Usar `ActivityUi.activityTip board ref` como `A.title`.

### 11.3 Retirar «Propuestas de Dot» y mostrar aviso `!` en filas y calendario (`src/DeepWork.elm`, `src/styles.css`)
- **Retirar «Propuestas de Dot» en `src/DeepWork.elm`:**
  - Eliminar la llamada a `proposals` del `view` de Trabajo Profundo.
  - Eliminar `proposals`, `reviewPanel`, `Review`, `ReviewProposal`, `ReviewWork`, `ReviewBlock`, `ClearResolutions`, `Accept`, `Reject`, `proposalUnrelated`, `editLabel`, `reviewPlan` y el campo `review` de `Model`, además del renderizado de `proposed` en `slotView` y `GridData.proposed`.
  - Limpiar estilos huérfanos `.work-proposals`, `.work-proposal-card`, `.work-review`, `.work-proposed` en `src/styles.css` si ya no se usan.
- **Aviso `!` de cambio reciente de Dot en `workCard` (`src/DeepWork.elm`):**
  - Cuando `work.notice == W.DotChanged`:
    - Si `user == UserOne` (Rolo): mostrar junto al título el botón circular ámbar `!` (mismo estilo compacto que en `Opportunities`/`Pending`: `h-4 w-4 rounded-full bg-amber-600 text-xs font-bold text-white hover:bg-amber-700`) con `Events.stopPropagationOn "click"` disparando `Do (W.ConfirmWork (refOf work))`, `A.title "Cambio reciente de Dot · Confirmar"` y `A.attribute "aria-label" ("Confirmar cambio de Dot en «" ++ work.title ++ "»")`.
    - Si `user == UserTwo` (Dot): mostrar insignia no interactiva `!` con `A.title "Pendiente de confirmación por Rolo"`.
    - Mostrar este botón/insignia tanto en trabajos/citas `Open` como en `Deleted` (en Descartados) si `work.notice == W.DotChanged`.
- **Aviso `!` en celdas del calendario (`blockCard` en `src/DeepWork.elm`):**
  - Cuando `work.notice == W.DotChanged`, renderizar en la tarjeta del bloque (preferentemente en el primer bloque del tramo consecutivo o junto al título, sin tapar el triangulito de acciones):
    - Para `UserOne`: botón circular compacto `!` (`stopPropagation` + `preventDefault` para no abrir el menú ni iniciar arrastre) que dispara `Do (W.ConfirmWork (refOf work))`, `A.title "Cambio reciente de Dot · Confirmar"`.
    - Para `UserTwo`: badge visual `!`.
- **Cuando `UserTwo` usa la UI de Trabajo Profundo:**
  - Como `Propose` ya no existe, cualquier operación que `UserTwo` haga en `DeepWork.elm` (si entra al navegador como Dot) debe enviar el comando directo correspondiente (`Do (W.Apply ...)`, `Do (W.CreateAppointment ...)`, etc.) en lugar de `W.Propose [...]`, quedando igualmente marcado con `!` para Rolo.

### 11.4 Agrandar ligeramente los círculos de agendado (`src/styles.css`)
- En `src/styles.css` (línea 699), ajustar `.work-agenda-mark` para darle mayor legibilidad sin romper la fila de una sola línea:
  ```css
  .work-agenda-mark { flex: 0 0 auto; color: var(--info-ink); font-size: 1.05rem; line-height: 1; }
  ```
  (Ajustar entre `1rem` y `1.1rem` si hiciera falta en la revisión visual de Etapa 13).

### Comprobación de cierre de Etapa 11
- `npm run build:css` y `ELM_HOME="$PWD/node_modules/.cache/elm" lamdera make src/Frontend.elm --output=/dev/null` deben compilar con **0 errores**.

---

## Etapa 12 · API HTTP completa para Dot y documentación

> **Restricción Lamdera RPC:** todas las rutas nuevas bajo `/_r/` deben tener **un solo segmento**, recibir `POST` con `Content-Type: application/json; charset=utf-8`, exigir `Authorization: Bearer ...` con credencial de escritura, validar `revisionEsperada` y devolver `HTTP 202` con aplicación diferida vía `ApplyApiWrite` + verificación por lectura.

### 12.1 Consultas actualizadas (`src/RPC.elm`, `src/BoardApi.elm`, `src/WorkApi.elm`, `src/WorkCodec.elm`)
- **`POST /_r/oportunidades` (`BoardApi.elm`):**
  - Aceptar `"personal"` en el filtro `categoria` (`"ventex"`, `"contratista"`, `"personal"`, `"todas"`).
  - Codificar `Domain.Personal` como `"personal"` en `encodeOpportunity`.
- **`POST /_r/crear-oportunidad` (`BoardApi.elm`):**
  - Aceptar `"personal"` en `categoria`.
- **`POST /_r/trabajo-profundo` (`RPC.elm`, `BoardApi.elm`, `WorkApi.elm`, `WorkCodec.elm`):**
  - Pasar `model.clock` (`Maybe Int`) desde `RPC.dispatch` → `BoardApi.run clock query board` → `WorkApi.run clock query board`.
  - En `WorkApi.availability`: recibir `clock : Maybe Int` y excluir de `libres` cualquier celda que sea pasada en UTC−06:00 usando la misma fórmula exacta que `DeepWork.pastSlot`:
    ```elm
    isPast clock slot =
        case clock of
            Just millis ->
                let
                    today =
                        WorkDate.today millis
                in
                WorkDate.iso slot.day < WorkDate.iso today
                    || (slot.day == today && 7 * 60 + slot.index * 30 < WorkDate.minute millis)

            Nothing ->
                False
    ```
  - En `WorkCodec.work`: añadir campo `( "avisoDot", E.bool (value.notice == W.DotChanged) )` y soportar `"personal-oportunidad"` / `"personal-responsabilidad"` en `colorName` / `historyDecoder`.
  - En `WorkApi.run`: retirar el campo `"propuestas"` de la respuesta raíz y de cada día en `disponibilidad` (al haberse retirado `agenda.proposals`).

### 12.2 Rutas de escritura nuevas y reemplazo de `proponer-trabajo` (`src/RPC.elm`, `src/BoardApi.elm`, `src/WorkCodec.elm`)

1. **Reemplazar `POST /_r/proponer-trabajo` por `POST /_r/gestionar-agenda`:**
   - En `RPC.route`: sustituir `"proponer-trabajo"` por `"gestionar-agenda"` (`BoardApi.ManageAgendaEndpoint`).
   - Cuerpo: `{"revisionEsperada": Int, "cambios": [ ... ]}` (1 a 100 cambios aplicados atómicamente mediante `WorkPlan.ApplyOperations`; si uno falla, no se aplica ninguno; todos dejan `avisoDot: true` / `!`).
   - Tipos admitidos en `cambios` (campos estrictos, se rechazan campos desconocidos):
     - `{"tipo":"crear-trabajo", "titulo":String, "relacion":Link, "bloquesPrevistos":Int, "horario"?:Slot}`
     - `{"tipo":"crear-cita", "titulo":String, "relacion":Link|null, "bloquesPrevistos":Int, "horario"?:Slot}`
     - `{"tipo":"editar", "id":String, "version":Int, "titulo":String, "relacion":Link|null}` (en trabajos `relacion` no puede ser `null`; en citas puede ser `Link` o `null`)
     - `{"tipo":"agendar", "id":String, "version":Int, "horario":Slot}`
     - `{"tipo":"agendar-siguientes", "id":String, "version":Int, "cantidad":Int}` (`cantidad >= 1`, usa `ScheduleNext`)
     - `{"tipo":"mover", "id":String, "version":Int, "bloqueId":String, "horario":Slot}`
     - `{"tipo":"mover-fecha", "id":String, "version":Int, "bloqueId":String, "fecha":Day}`
     - `{"tipo":"desagendar", "id":String, "version":Int, "bloqueId":String}`
     - `{"tipo":"desagendar-todo", "id":String, "version":Int}` (usa `Unplan`)
     - `{"tipo":"borrar", "id":String, "version":Int}` (borrado recuperable)
   - En `checkWrite`: validar `revisionEsperada` y longitud `1..100` (y opcionalmente existencia/versión básica de referencias).
   - Acuse `202`: `operacion: "gestionar-agenda"`, `recurso: "trabajo-profundo"`, `id: null`.

2. **Añadir `POST /_r/editar-oportunidad`:**
   - Cuerpo estricto: `revisionEsperada`, `id`, `version`, más uno o más campos opcionales: `titulo`, `categoria` (`ventex`|`contratista`|`personal`), `tipo` (`oportunidad`|`responsabilidad`), `facilidad`, `cercania`, `potencial`, `notas`, `fuente`.
   - Rechazar con `400` si no se envió ningún campo editable.
   - En `applyWrite`: leer el registro vigente por `(id, version)`, combinar solo los campos enviados conservando intactos todos los omitidos (incluidos `source`, `dx`, `dy`, `id` y vínculos) y aplicar `Domain.SaveOpportunity (Domain.Existing ref) mergedFields` como `UserTwo` (lo cual fija `review = NeedsReview UserOne` → `!` en el mapa).
   - Acuse `202`: `operacion: "editar-oportunidad"`, `recurso: "oportunidades"`, `id: reference.id`.

3. **Añadir `POST /_r/editar-pendiente`:**
   - Cuerpo estricto: `revisionEsperada`, `id`, `version`, más uno o más campos opcionales: `titulo`, `responsable` (`rolo`|`dot`|`otros`), `relacion` (`Link | null`).
   - Rechazar con `400` si no se envió ningún campo editable.
   - En `applyWrite`: leer el pendiente vigente (rechazar separadores, descartados o en Box), combinar los campos enviados conservando el resto (posición, origen) y aplicar `Domain.SaveLinkedPending (Domain.Existing ref) mergedFields Domain.KeepPosition Domain.KeepCompletion mergedRelation` como `UserTwo` (dejando `AwaitingApproval UserOne` → `!` para Rolo).
   - Acuse `202`: `operacion: "editar-pendiente"`, `recurso: "pendientes"`, `id: reference.id`.

4. **Añadir `POST /_r/convertir-a-trabajo`:**
   - Cuerpo estricto: `revisionEsperada`, `id`, `version`, `relacion` (`Link`), `bloquesPrevistos` (entero `1..1000`).
   - En `checkWrite`: verificar `revisionEsperada`, registro existente en `Domain.pendings board` con `version` coincidente y que `relacion` exista en `Domain.workLinks board`.
   - En `applyWrite`: ejecutar `Domain.ConvertToWork revision ref link count` como `UserTwo` (conserva `id` estable y deja `avisoDot: true` / `!`).
   - Acuse `202`: `operacion: "convertir-a-trabajo"`, `recurso: "trabajo-profundo"`, `id: reference.id`.

5. **Añadir `POST /_r/convertir-a-pendiente`:**
   - Cuerpo estricto: `revisionEsperada`, `id`, `version`.
   - En `checkWrite`: verificar `revisionEsperada` y registro existente en `Domain.works board` con `version` coincidente y modalidad `trabajo` abierto (no cita).
   - En `applyWrite`: ejecutar `Domain.ConvertToPending revision ref` como `UserTwo` (conserva `id` estable y relación, deja `AwaitingApproval UserOne` / `!`).
   - Acuse `202`: `operacion: "convertir-a-pendiente"`, `recurso: "pendientes"`, `id: reference.id`.

### 12.3 Documentación
- Actualizar **`docs/API_LLM.md`**:
  - Tabla completa de rutas (4 consultas + 10 escrituras).
  - Documentar `categoria: "personal"`, filtrado de horas pasadas en `disponibilidad`, campo `avisoDot`, retiro de `proponer-trabajo` / `propuestas`, contrato de `gestionar-agenda`, `editar-oportunidad`, `editar-pendiente`, `convertir-a-trabajo` y `convertir-a-pendiente`, ejemplos JSON/curl ficticios y cómo comprobar cada resultado por lectura (`revision`, `version`, `avisoDot`, `revision.estado`, `estado.tipo`).
- Revisar **`docs/DOT_INSTRUCTIVO.md`**: confirmar que las referencias de endpoints coinciden con los nombres finales.

### Comprobación de cierre de Etapa 12
- `ELM_HOME="$PWD/node_modules/.cache/elm" lamdera make src/Frontend.elm src/Backend.elm src/RPC.elm --output=/dev/null` → `Success!`.

---

## Etapa 13 · Verificación integral en `seguimiento-dev`, Evergreen único y cierre

### 13.1 Smoke test de la API viva en `seguimiento-dev`
1. Detener producción local (`seguimiento-lamdera`), habilitar claves desechables en `seguimiento-dev` con `node scripts/setup-dev-api.mjs --replace` y arrancar `npm start` en `seguimiento-dev`.
2. Verificar con `curl` usando `-H @.local/api-read.header` / `-H @.local/api-write.header` (nunca imprimir secretos):
   - `POST /_r/trabajo-profundo` con fecha de hoy: confirmar que `disponibilidad[].libres` omite horas ya pasadas en UTC−06:00 y no devuelve `propuestas`.
   - `POST /_r/crear-oportunidad` con `categoria: "personal"` y luego `POST /_r/editar-oportunidad` cambiando solo `titulo`: comprobar conservación de `id`, demás campos y `revision: {estado: "pendiente", usuario: "rolo"}`.
   - `POST /_r/editar-pendiente` cambiando solo `titulo`: comprobar `estado.tipo == "pendiente-aprobacion"`.
   - `POST /_r/convertir-a-trabajo` y `POST /_r/convertir-a-pendiente`: comprobar mismo `id` estable y aviso `!` (`avisoDot: true` / `pendiente-aprobacion`).
   - `POST /_r/gestionar-agenda`: probar `crear-trabajo`, `crear-cita` (con y sin relación), `agendar`, `mover`, `desagendar` y `desagendar-todo`; confirmar que choques con horarios ocupados o bloqueados se rechazan y que cada cambio válido marca `avisoDot: true`.

### 13.2 Revisión visual con Playwright (WSL Chromium)
- Abrir `http://127.0.0.1:8000` en modo claro y modo oscuro, capturar y verificar:
  - Oportunidades: mapa 5×5 visible en Vigentes, Box, Descartados y Completados con filtros de Categoría (`Todas`/`Ventex`/`Contratista`/`Personal`) y Tipo; etiqueta dinámica de `+ Añadir`; leyendas retiradas y eje vertical con «/beneficio»; sin «Fuente o enlace»; botón «Guardar» superior al editar; botón `!` reapareciendo al volver a «Por validar».
  - Pendientes y Trabajo Profundo: tooltip con relación y bloqueos; ausencia total de «Propuestas de Dot»; botón `!` visible en filas de «Trabajos y citas» y en celdas del calendario para cambios de Dot, desapareciendo al pulsar `!`; círculos `.work-agenda-mark` ligeramente más grandes y alineados en una sola línea; colores de Personal legibles en claro y oscuro.

### 13.3 Limpieza previa y promoción Evergreen (absorbe antigua Etapa 7.4)
- Ejecutar `node scripts/setup-dev-api.mjs --clear` y confirmar `git diff -- src/Env.elm` limpio.
- Revisar con Rolo en `seguimiento-dev`.
- Para promoción a nube: consultar `https://seguimiento.lamdera.app/_i`, generar **una sola migración Evergreen** desde la versión publicada al esquema final (conservando `Ventex`/`Contractor`, descartando `proposals` legadas, inicializando `clock = Nothing`), comprobar `lamdera check` con salida `0` en copia desechable y actualizar `README.md`, sin commits ni despliegue hasta autorización de Rolo.
