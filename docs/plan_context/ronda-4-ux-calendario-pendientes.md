# Ronda 4 · Selector filtrable de relaciones, UX de Pendientes y mejoras del calendario

Guía técnica detallada para ejecutar las Etapas 14 a 19 de [PLAN.md](../../PLAN.md). Está diseñada en orden estricto para ejecutarse sin retrabajos, evitando cambios destructivos en `BackendModel` y entregando especificaciones exactas por archivo y función.

## Reglas operativas obligatorias

- **Worktree aislado:** trabajar exclusivamente en `../seguimiento-dev` (sobre una rama nueva desde `main`, p. ej. `ronda-4`), nunca en `seguimiento-lamdera` (`main`, producción local con datos reales).
- **Puerto auxiliar `8001`:** detener cualquier `lamdera live` de producción local antes de arrancar `npm start` en `seguimiento-dev`.
- **Elm primero:** todo el comportamiento (incluido el selector filtrable por teclado, el drag-and-drop y las notificaciones temporales) se implementa en **Elm puro + CSS**. No añadir JavaScript.
- **Sin suites de pruebas automatizadas:** comprobar cada etapa con el compilador (`ELM_HOME="$PWD/node_modules/.cache/elm" lamdera make src/Frontend.elm src/Backend.elm src/RPC.elm --output=/dev/null` y `npm run build:css`), y realizar la comprobación visual e interactiva con Playwright CLI (WSL Chromium) en la Etapa 19.
- **Higiene de Git y secretos:** no tocar ni commitear `src/Env.elm` ni archivos `seguimiento-data*.json`; no tocar `~/.config/seguimiento/`. No hacer `git push` ni despliegues.
- **No tocar `src/Evergreen/`** hasta la Etapa 19.
- **Orden anti-retrabajo:**
  1. **Etapa 14** resuelve primero las dos reglas puras de dominio (`Finish` marcando bloques actuales/anteriores como `Realized` y purgado individual/masivo de completados en `Domain`/`BoardStore`).
  2. **Etapa 15** construye **una sola vez** el componente reutilizable `src/RelationSelect.elm` antes de tocar ninguno de los tres módulos que lo consumen (`Pending`, `ActivityUi`, `DeepWork`).
  3. **Etapa 16** añade las notificaciones temporales globales (toast) en `src/Dashboard.elm` para cubrir automáticamente todas las acciones existentes y las nuevas de las Etapas 17 y 18.
  4. **Etapa 17** aplica en una sola pasada todos los cambios de `src/Pending.elm` y `src/ActivityUi.elm`.
  5. **Etapa 18** aplica en una sola pasada todos los cambios de `src/Calendar.elm`, `src/DeepWork.elm` y `src/styles.css`.
  6. **Etapa 19** hace la verificación integral con Playwright, revisión con Rolo y migración Evergreen única.

---

## Etapa 14 · Dominio y reglas puras (`Domain.elm`, `WorkPlan.elm`, `BoardStore.elm`, `WorkCodec.elm`, `docs/API_LLM.md`)

> **Estrategia sin rotura de `BackendModel`:** conservar el constructor `Started Slot History` en `WorkPlan.BlockState` para mantener 100% compatibles los snapshots locales y evitar un `ModelReset`, pero dejar de producir `Started` y tratar/normalizar cualquier bloque `Started` previo como `Realized`.

### 14.1 Marcar bloques actuales y anteriores como `Realized` al terminar un trabajo
- **`src/WorkPlan.elm`** (`applyRolo`, rama `Finish reference`, líneas 445–479):
  - Cambiar la transformación de `work.blocks`:
    ```elm
    case block.state of
        Unscheduled ->
            Nothing

        Scheduled slot ->
            if future context slot then
                Nothing

            else
                Just { block | state = Realized slot snapshot }

        Started slot history_ ->
            Just { block | state = Realized slot history_ }

        Realized _ _ ->
            Just block
    ```
  - En `WorkPlan.realized` (y donde se cuenten bloques realizados): contar tanto `Realized _ _` como cualquier `Started _ _` legado para mantener consistencia en datos previos no tocados aún.
- **`src/WorkCodec.elm`**:
  - En `block` (codificación): codificar tanto `W.Realized time history` como cualquier `W.Started time history` legado con `"estado": "realizado"` (sin emitir `"iniciado"`).
  - En `blockDecoder` (decodificación de respaldos antiguos): aceptar `"iniciado"` y decodificarlo directamente como `W.Realized` para que los respaldos previos se importen sin errores y sin arrastrar el estado confuso.
- **`docs/API_LLM.md`**: actualizar la nota sobre `Finish` / bloques realizados indicando que al terminar un trabajo los bloques actuales y anteriores pasan a `realizado` y los futuros se eliminan.

### 14.2 Purgado libre individual y purgado masivo de completados
- **`src/Domain.elm`**:
  - Añadir a `type Change`:
    ```elm
    | PurgeAllCompleted Owner (List Ref)
    ```
- **`src/BoardStore.elm`**:
  - En `apply`: añadir rama:
    ```elm
    PurgeAllCompleted owner references ->
        purgeAllCompleted owner references board
    ```
  - En **`purgeCompleted`** (líneas 1059–1072): **eliminar** la guarda `else if (completedPending owner board |> List.reverse |> List.head |> Maybe.map .id) /= Just item.id then Err ...`, de modo que permita borrar definitivamente **cualquier** pendiente completado de ese `owner` (manteniendo `active reference (pendings board)` y `item.fields.owner /= owner || not (pendingIsComplete item.fields.content)`).
  - Implementar **`purgeAllCompleted : Owner -> List Ref -> Board -> Result String Board`**:
    - Si `List.isEmpty references`: `Err "No hay completados para borrar."`.
    - Validar atómicamente cada `ref` en `references` (usando `List.foldl` sobre `Result String Board`): comprobar que exista en `pendings`, coincida `version`, no esté borrado, pertenezca a `owner` y cumpla `pendingIsComplete item.fields.content`; si todos son válidos, eliminarlos con `removePendingItem` (si falla cualquiera por concurrencia, devuelve `Err` sin eliminar ninguno).

### Comprobación de cierre de Etapa 14
- `ELM_HOME="$PWD/node_modules/.cache/elm" lamdera make src/BoardStore.elm src/Backup.elm --output=/dev/null` → `Success!`.

---

## Etapa 15 · Componente reutilizable `src/RelationSelect.elm`

### Objetivo
Crear un único desplegable filtrable por teclado en Elm puro para reutilizar en `Pending.elm`, `ActivityUi.elm` y `DeepWork.elm`, sin repetir lógica.

### Especificación exacta de `src/RelationSelect.elm`

1. **Tipos públicos a exponer:**
   ```elm
   module RelationSelect exposing
       ( Config
       , Model
       , Msg
       , Option
       , close
       , init
       , isOpen
       , matchesSubsequence
       , optionsFromBoard
       , update
       , view
       )
   ```
   - `type alias Option = { value : String, label : String, sortKey : String }`
   - `type alias Model = { open : Bool, query : String, highlighted : Int }`
   - `init : Model` → `{ open = False, query = "", highlighted = 0 }`
   - `close : Model -> Model` → `{ model | open = False, query = "", highlighted = 0 }`
   - `isOpen : Model -> Bool` → `.open`

2. **Formato y orden de opciones (`optionsFromBoard : Board -> Maybe String -> List Option`):**
   - `selectedValue : Maybe String` permite conservar en la lista una relación ya asignada aunque la oportunidad o proceso ya no estén activos.
   - **Formato corto obligatorio (Nombre primero · Tipo · Categoría):**
     - Oportunidad/Responsabilidad (`value = "opportunity:" ++ item.id`):
       - Tipo abreviado: `OpportunityKind -> "Op"`, `Responsibility -> "Resp"`.
       - Categoría abreviada: `Ventex -> "Vtx"`, `Contractor -> "Cont"`, `Personal -> "Pers"`.
       - `label = item.fields.title ++ " · " ++ kindShort ++ " · " ++ catShort`
       - Ejemplo: `"VentZoltec · Op · Vtx"`, `"Administración · Resp · Cont"`, `"Salud · Resp · Pers"`.
     - Proceso (`value = "process:" ++ proc.id`):
       - `label = proc.fields.client ++ " · Proc"`
   - **Orden alfabético estricto:** ordenar todas las opciones por `( normalize name, normalize label, value )` donde `normalize : String -> String` pasa a minúsculas y reemplaza vocales acentuadas y `ñ`/`ü` (`á->a`, `é->e`, `í->i`, `ó->o`, `ú->u`, `ü->u`, `ñ->n`).
   - Las opciones especiales pasadas en `Config.specialOptions : List Option` (por ejemplo `[ { value = "", label = "Sin relación", sortKey = "" }, { value = "new", label = "Crear nueva…", sortKey = "" } ]`) aparecen al inicio cuando `query == ""`; cuando el usuario escribe letras (`query /= ""`), se muestran únicamente las coincidencias filtradas de `options` (o también de `specialOptions` si coinciden), garantizando que si queda una relación filtrada, `Enter` la elija directamente!

3. **Filtrado ordenado por subsecuencia (`matchesSubsequence : String -> String -> Bool`):**
   - Normalizar tanto `query` como `candidate` (minúsculas, sin diacríticos, sin espacios sobrantes en los extremos).
   - Si `cleanQuery == ""`, devuelve `True`.
   - Recorrer `String.toList cleanQuery` y `String.toList cleanCandidate`:
     - Si la lista de letras de la consulta está vacía → `True`.
     - Si la lista de letras del candidato está vacía → `False`.
     - Si las cabezas coinciden → avanzar ambas listas.
     - Si no coinciden → avanzar solo la lista del candidato.
   - Ejemplo: `"zlt"` coincide con `"ventzoltec · op · vtx"`; `"fr3"` coincide con `"franco3 · op · cont"`; `"opv"` coincide con `"ventzoltec · op · vtx"`.

4. **Interacción por teclado y ratón en `update : List Option -> Msg -> Model -> ( Model, Cmd Msg, Maybe String )`:**
   - El tercer elemento de la tupla (`Maybe String`) entrega el `value` elegido al módulo padre cuando el usuario selecciona una opción.
   - `Toggle`: si está cerrado, abre (`open = True, query = "", highlighted = 0`) y devuelve `Browser.Dom.focus (inputId config.id) |> Task.attempt (\_ -> Focused)`; si está abierto, cierra.
   - `Input text`: actualiza `query = text` y reinicia `highlighted = 0`.
   - `KeyDown key` (conectado con `E.preventDefaultOn "keydown"` en el `<input>` de búsqueda; solo intercepta `ArrowDown`, `ArrowUp`, `Enter` y `Escape`, dejando pasar teclas normales para escribir):
     - `"ArrowDown"`: si hay elementos en `filtered`, avanza `highlighted = min (List.length filtered - 1) (model.highlighted + 1)` (o cíclico `modBy count (highlighted + 1)`).
     - `"ArrowUp"`: retrocede `highlighted = max 0 (model.highlighted - 1)`.
     - `"Enter"`: toma el elemento en `highlighted` de `filtered`; si existe, devuelve `( close model, Cmd.none, Just option.value )` con `preventDefault = True` y `stopPropagation = True` (para que NO envíe prematuramente el `<form>` padre!).
     - `"Escape"`: con `preventDefault = True` y `stopPropagation = True`:
       - Si `model.query /= ""`: **solo borra el filtro** (`{ model | query = "", highlighted = 0 }`, dejando el desplegable abierto!).
       - Si `model.query == ""`: cierra el desplegable (`close model`).
   - `Choose value`: devuelve `( close model, Cmd.none, Just value )`.
   - `Hover index`: `{ model | highlighted = index }`.
   - `Close`: devuelve `( close model, Cmd.none, Nothing )`.
   - **Importante para `Dashboard.elm` (atajos globales):** el `<input>` de búsqueda ya es un campo de texto (`inField = True`), por lo que el listener global de `Dashboard.elm` no le robará teclas ni letras. Además, al usar `preventDefaultOn "keydown"` con `stopPropagation` en `Escape`/`Enter`/`ArrowUp`/`ArrowDown` (usando `E.custom "keydown"` con `{ message = ..., stopPropagation = True, preventDefault = True }`), `Escape` no cerrará un modal padre mientras borra el filtro!

5. **Vista y estilos (`src/styles.css`):**
   - `view : Config msg -> Model -> Html msg`:
     - Contenedor `.rel-select` (`position: relative;`).
     - Botón disparador `.rel-select-trigger` (`type="button"`, muestra la etiqueta actual o placeholder, flechita `▾`, `aria-expanded`, `aria-haspopup="listbox"`, `disabled`).
     - Cuando `model.open`:
       - Backdrop invisible `.rel-select-backdrop` (`position: fixed; inset: 0; z-index: 40; background: transparent;`) con `E.stopPropagationOn "click" (Decode.succeed ( toMsg Close, True ))`.
       - Panel `.rel-select-popover` (`position: absolute; left: 0; right: 0; top: calc(100% + 2px); z-index: 41; max-height: 15rem; display: flex; flex-direction: column; border: 1px solid var(--line); border-radius: .25rem; background: var(--surface); box-shadow: 0 6px 20px #0003;`):
         - `<input type="text">` (`.rel-select-input`, placeholder `"Filtrar (Esc limpia)…"`, `value model.query`, `onInput`, `custom "keydown"`).
         - `<ul role="listbox" class="rel-select-list">` (`overflow-y: auto;`): cada opción con `role="option"`, clase `.is-highlighted` cuando `index == model.highlighted`, `aria-selected`, y `E.onClick (toMsg (Choose option.value))`. Si `filtered == []`, mostrar `"Sin coincidencias"`.
   - Verificar que el popover no quede recortado dentro de `.work-cell-editor` ni `.work-editor` (usar `overflow: visible` o `min-height` suficiente cuando esté abierto).

### Comprobación de cierre de Etapa 15
- `ELM_HOME="$PWD/node_modules/.cache/elm" lamdera make src/RelationSelect.elm --output=/dev/null` → `Success!`.

---

## Etapa 16 · Notificaciones temporales globales (toast) en `src/Dashboard.elm` y `src/styles.css`

### Objetivo
Mostrar durante unos segundos un aviso visible y claro cada vez que el usuario realiza una acción (borrar, borrar todos, reactivar, mover a Box, completar, guardar, confirmar, etc.), sin cambiar las firmas públicas de `Dashboard.settle` ni `Dashboard.notice` (para no tocar `Frontend.elm`).

### Cambios exactos
1. **`src/Dashboard.elm`:**
   - Añadir tipo interno:
     ```elm
     type alias Toast =
         { result : Result String String
         , ticks : Int
         }
     ```
   - Añadir a `Model`:
     - `pendingAction : Maybe String` (inicializado a `Nothing`)
     - `toast : Maybe Toast` (inicializado a `Nothing`)
   - Añadir a `Msg`: `ToastTick` y `DismissToast`.
   - Implementar helper puro `changeLabel : Change -> String` cubriendo todos los constructores de `Domain.Change` con textos breves y claros:
     - `SaveOpportunity New _` → `"Elemento creado"`
     - `SaveOpportunity (Existing _) _` → `"Elemento actualizado"`
     - `MoveOpportunity _ _` → `"Posición actualizada"`
     - `ValidateOpportunity _` → `"Elemento validado"`
     - `ConfirmOpportunity _` → `"Elemento confirmado"`
     - `RemoveOpportunity _` → `"Elemento descartado"`
     - `RestoreOpportunity _` → `"Elemento reactivado"`
     - `SuggestCompletion _ _` → `"Sugerencia actualizada"`
     - `CompleteOpportunity _` → `"Elemento completado"`
     - `PurgeOpportunity _` → `"Elemento borrado definitivamente"`
     - `BoxOpportunity _` → `"Elemento movido a Box"`
     - `ReactivateOpportunity _` → `"Elemento reactivado desde Box"`
     - `ReactivateOpportunityBox _` → `"Elementos de Box reactivados"`
     - `SavePending New _ _ _` / `SaveLinkedPending New _ _ _ _` / `SaveRelatedPending New _ _ _ _` → `"Pendiente creado"`
     - `SavePending (Existing _) _ _ _` / `SaveLinkedPending (Existing _) _ _ _ _` / `SaveRelatedPending (Existing _) _ _ _ _` → `"Pendiente guardado"`
     - `MovePending _ _` → `"Orden de pendientes actualizado"`
     - `TogglePending _` → `"Estado del pendiente actualizado"`
     - `RejectPendingCompletion _` → `"Pendiente devuelto a activos"`
     - `ConfirmPending _` → `"Pendiente confirmado"`
     - `RemovePending _` → `"Pendiente descartado"`
     - `RestorePending _` → `"Pendiente reactivado"`
     - `PurgePending _` / `PurgeCompleted _ _` / `PurgeSeparator _` → `"Eliminado definitivamente"`
     - `PurgeAllCompleted _ _` → `"Completados eliminados definitivamente"`
     - `BoxPending _` → `"Pendiente movido a Box"`
     - `ReactivatePending _` → `"Pendiente reactivado desde Box"`
     - `ReactivatePendingBox _` / `ReactivateAll _` → `"Elementos de Box reactivados"`
     - `CreateProcess _` → `"Proceso creado"`
     - `CompleteProcess _` → `"Proceso completado"`
     - `PurgeProcess _` → `"Proceso eliminado definitivamente"`
     - `SaveProcessTemplate _ _` → `"Plantilla guardada"`
     - `DeleteProcessTemplate _` → `"Plantilla eliminada"`
     - `SetPendingLink _ _` → `"Relación actualizada"`
     - `SetRequirements _ _ _` → `"Requisitos actualizados"`
     - `ConvertToWork _ _ _ _` → `"Convertido a trabajo"`
     - `ConvertToPending _ _` → `"Convertido a pendiente"`
     - `MoveWork _ _ _` → `"Orden de trabajos actualizado"`
     - `ConfirmImpact _ _ inner` → `changeLabel inner`
     - `WorkChange cmd` → mapear según comando (`Apply (Create _)` / `Apply (CreateAt _ _)` → `"Trabajo creado"`, `CreateAppointment _ _` → `"Cita creada"`, `Apply (Update _ _ _)` / `UpdateAppointment _ _ _` → `"Actividad actualizada"`, `Apply (Schedule _ _)` / `ScheduleNext _ _` → `"Trabajo agendado"`, `Apply (Move _ _ _)` / `Apply (MoveToDate _ _ _)` → `"Bloque movido"`, `Apply (Unschedule _ _)` / `Unplan _` → `"Regresado a Por agendar"`, `Apply (Delete _)` → `"Actividad descartada"`, `Realize _ _` → `"Bloque marcado realizado"`, `Finish _` → `"Trabajo terminado"`, `DeleteBlock _ _` → `"Bloque eliminado"`, `Reactivate _` → `"Actividad reactivada"`, `Purge _` → `"Eliminado definitivamente"`, `Extend _ _` → `"Bloque añadido"`, `ConfirmWork _` → `"Cambio de Dot confirmado"`, `SetUnavailable _ _` / `SetAvailability _ _ _` / `SetLunch _ _ _` → `"Disponibilidad actualizada"`, resto → `"Agenda actualizada"`).
   - En `markActive section change model`: si `change == Just c`, guardar `pendingAction = Just (changeLabel c)` y `message = Just (Ok "Guardando…")`.
   - En `settle result model`:
     - Calcular `text = Result.map (\_ -> Maybe.withDefault "Cambio guardado" model.pendingAction) result`.
     - Fijar `toast = Just { result = text, ticks = if Result.toMaybe result /= Nothing then 4 else 6 }`, `pendingAction = Nothing`, `message = Nothing`.
   - En `notice msg model`: fijar `toast = Just { result = msg, ticks = if Result.toMaybe msg /= Nothing then 4 else 6 }` y `message = Nothing`.
   - En `subscriptions model`: incluir en `Sub.batch` (junto a los existentes):
     ```elm
     if model.toast /= Nothing then
         Time.every 1000 (\_ -> ToastTick)
     else
         Sub.none
     ```
   - En `update`:
     - `ToastTick`: si `toast` tiene `ticks <= 1`, poner `toast = Nothing`; si no, decrementar `ticks = t.ticks - 1`.
     - `DismissToast`: poner `toast = Nothing`.
   - En `view`: renderizar el toast flotante `.app-toast` (con `.app-toast-ok` o `.app-toast-err`, `role="status"` / `role="alert"`, texto y botón `✕` con `DismissToast`), manteniendo el aviso discreto `"Guardando…"` solo mientras `model.active /= Nothing`.
2. **`src/styles.css`**:
   - Añadir estilos `.app-toast`, `.app-toast-ok`, `.app-toast-err`, `.app-toast-close` (`position: fixed; bottom: 1rem; right: 1rem; z-index: 60; max-width: 24rem;`) usando variables del tema (`--surface`, `--positive-soft`, `--positive-line`, `--positive-ink`, `--danger-soft`, `--danger-line`, `--danger-ink`, `--shadow` / `box-shadow: 0 8px 24px #0004;`) para buen contraste en modo claro y oscuro.

### Comprobación de cierre de Etapa 16
- `ELM_HOME="$PWD/node_modules/.cache/elm" lamdera make src/Dashboard.elm --output=/dev/null` → `Success!`.

---

## Etapa 17 · Mejoras integrales en «Pendientes» y «Conversión/Requisitos» (`src/Pending.elm`, `src/ActivityUi.elm`, `src/Dashboard.elm`, `src/styles.css`)

> **Clave anti-retrabajo:** realizar todos los ajustes de `src/Pending.elm` en una sola pasada coordinada.

### 17.1 Completar solo al pulsar la casilla (`Pending.contentView`, líneas 1459–1463)
- Sustituir:
  ```elm
  Html.label
      [ A.for ("pending-complete-" ++ item.id)
      , A.classList [ ( "activity-title", True ), ( "text-slate-400 line-through", complete ) ]
      ]
      [ Html.text title ]
  ```
  por:
  ```elm
  Html.span
      [ A.classList [ ( "activity-title", True ), ( "text-slate-400 line-through", complete ) ] ]
      [ Html.text title ]
  ```
- Conservar `A.attribute "aria-label" description` en el `<input type="checkbox">` para mantener accesibilidad completa.

### 17.2 Mover el botón de Box a la derecha (junto a `R/C`) con doble borde exterior
- En `Pending.contentView` (líneas 1448–1452): **retirar** `locationButton state ui item` del grupo izquierdo junto al checkbox (dejar solo el checkbox de completar y el aviso `!` si aplica; para `Separator` en Box, también puede mostrarse en la derecha de la fila).
- En `Pending.activeRow` (líneas 1368–1381): renderizar `locationButton locked model.ui item` en el lado derecho, **justo al lado del botón `R/C`** (cuando `item.location == Domain.InBox || (not item.deleted && not (Domain.pendingIsComplete item.fields.content))`).
- En `Pending.locationButton` (líneas 1489–1508) y `src/styles.css`:
  - Reemplazar las clases planas por `.box-toggle-btn` (p. ej. `box-toggle-btn` + `box-toggle-btn-in-box` si está en Box).
  - En `src/styles.css`: diseñar `.box-toggle-btn` como un recuadro nítido con **doble línea exterior** (p. ej. `width: 0.9rem; height: 0.9rem; border: 1.5px solid var(--text-muted); outline: 1.5px solid var(--text-muted); outline-offset: 1.5px; border-radius: 0.15rem; background: var(--surface); margin-inline: 2px;` con `:hover` usando `var(--focus)`), claramente distinto de la casilla simple de completar tanto en modo claro como en modo oscuro.

### 17.3 Vista de Completados: borrar todos con confirmación, `✕` rápido por fila y quitar «Editar»
- **Quitar «Editar» en `completedGroup` (`src/Pending.elm:1247`):** eliminar `editButton state item`.
- **`✕` rápido junto a la palomita en cada línea completada (`completedGroup`, líneas 1237–1255):**
  - En cada fila de `completedGroup`, colocar un botón compacto `✕` (p. ej. `reviewButton state (PurgeOne owner (Domain.ref item)) ("Borrar definitivamente: " ++ itemLabel item) "✕"`, despachando `Just (PurgeCompleted owner reference)`) **inmediatamente junto a la casilla/palomita** (a la derecha de la casilla, antes del texto — o en `contentView` solo cuando `complete && not item.deleted` pasando un parámetro o callback opcional, así queda literalmente pegado al lado de la palomita!).
- **Botón `✕` de cabecera «Borrar todos los completados» con confirmación:**
  - En `Pending.Ui`: añadir `ConfirmingPurgeAll Owner (List Ref)`.
  - En `Pending.Msg`: reemplazar `PurgeLast Owner Ref` por `AskPurgeAll Owner (List Ref)`, `ConfirmPurgeAll`, `CancelPurgeAll` y `PurgeOne Owner Ref`.
  - Sustituir `purgeLastButton` por `purgeAllButton state board selected owner`: cuando haya al menos 1 completado visible para `(owner, selected)`, muestra la `✕` en la cabecera con `title="Borrar todos los completados de <Responsable>"` disparando `AskPurgeAll owner (List.map Domain.ref visibleCompleted)`.
  - Cuando `model.ui == ConfirmingPurgeAll targetOwner refs`: mostrar encima de las columnas (o en un recuadro de alerta visible) la confirmación: `"¿Borrar definitivamente los " ++ String.fromInt (List.length refs) ++ " completados de " ++ Domain.ownerLabel targetOwner ++ "? Esta acción no se puede deshacer."` con botones `Confirmar` (`ConfirmPurgeAll` → envía `Just (PurgeAllCompleted targetOwner refs)`) y `Cancelar` (`CancelPurgeAll`).

### 17.4 Formulario «Nuevo trabajo» en línea dentro de Pendientes + `RelationSelect`
- En `src/Pending.elm`:
  - Añadir a `Ui`: `EditingWork WorkDraft`, donde:
    ```elm
    type alias WorkDraft =
        { kind : WorkKind -- InlineWork | InlineAppointment
        , title : String
        , relation : Relation -- reutilizando NoRelation | ExistingRelation Link | NewRelation OpportunityFields
        , count : String
        , relationSelect : RelationSelect.Model
        , error : Maybe String
        , parentBefore : Maybe (List String)
        }
    ```
  - Añadir a `Pending.Draft` (pendientes normales): campo `relationSelect : RelationSelect.Model` para usar `RelationSelect` en `relationField`.
  - Añadir a `Pending.Msg`: `AddWork`, `WorkKindChanged String`, `WorkTitleChanged String`, `WorkCountChanged String`, `WorkRelationSelectMsg RelationSelect.Msg`, `SaveWork`, `CreateWorkParent`, `RelationSelectMsg RelationSelect.Msg`.
  - Al pulsar `AddWork` («Nuevo trabajo»): abrir `EditingWork` en línea (justo donde se renderiza `editorView` encima de las columnas), prellenando `relation` desde el filtro activo `selected` si hay uno (`OpportunityFilter`/`ProcessFilter`), `count = "1"`, `kind = InlineWork`, y disparando foco diferido (`Browser.Events.onAnimationFrame`) sobre `#pending-work-title`.
  - Formulario `workEditorView`: mismo estilo compacto (`mb-3 space-y-2.5 rounded-sm border border-slate-200 p-2.5`) que `editorView`:
    - Título (`maxlength WorkPlan.maxTitleLength` = 30, `#pending-work-title`)
    - Modalidad (`Trabajo` / `Cita`, por defecto `Trabajo`)
    - Relación con **`RelationSelect`** (obligatoria si es `Trabajo`, con `"Sin vínculo"` si es `Cita`, y opción `"Crear nueva…"` que muestra el subformulario inline y crea la oportunidad con `SaveOpportunity Domain.New ...` y la auto-selecciona al llegar `reconcile`, igual que `DeepWork.CreateParent`)
    - Bloques previstos (`input type="number" min="1" max="1000"`)
    - Botones `Guardar` y `Cerrar`
  - Al enviar `SaveWork`:
    - Validar título no vacío (`<= 30`), `count >= 1`, y relación obligatoria si es `InlineWork`.
    - Si `InlineWork`: emitir `Just (Domain.WorkChange (WorkPlan.Apply (WorkPlan.Create { title = cleanTitle, link = link, count = quantity })))`.
    - Si `InlineAppointment`: emitir `Just (Domain.WorkChange (WorkPlan.CreateAppointment { title = cleanTitle, link = maybeLink, count = quantity } Nothing))`.
- En **`src/Dashboard.elm`**:
  - Quitar el argumento `newWork` (`DeepWork.newWork`) de la llamada a `Pending.view` (línea 992); el botón «Nuevo trabajo» vive ahora dentro de `Pending.view` (`AddWork`) y **NO** activa `opensWork` ni abre la sección Trabajo Profundo!
  - Mantener `DeepWork.Edit _` y `DeepWork.Choose _` abriendo Trabajo Profundo cuando corresponda desde una fila existente, o revisar que `Pending.isEditing` incluya `EditingWork _`.
- En **`src/ActivityUi.elm`**:
  - Añadir `relationSelect : RelationSelect.Model` al `Model` (o dentro de `Conversion`) y reemplazar el `<select>` de conversión a trabajo (`src/ActivityUi.elm:418`) por `RelationSelect` (con las opciones ordenadas alfabéticamente y filtrables por teclado).

### Comprobación de cierre de Etapa 17
- `ELM_HOME="$PWD/node_modules/.cache/elm" lamdera make src/Pending.elm src/ActivityUi.elm --output=/dev/null` → `Success!`.

---

## Etapa 18 · Mejoras integrales en «Trabajo Profundo» y calendario (`src/Calendar.elm`, `src/DeepWork.elm`, `src/styles.css`)

> **Clave anti-retrabajo:** aplicar en una sola pasada los 5 ajustes de Trabajo Profundo y calendario.

### 18.1 Vista semanal de 5 días y +20% de altura/separación vertical
- **`src/Calendar.elm`**:
  - Línea 113: cambiar `windowDays = 5` por defecto.
  - Línea 354–363 (`viewWeek`): cambiar la rama por defecto a **5 días** (`[ -1, 0, 1, 2, 3 ]`: ayer, hoy y 3 días siguientes), conservando `windowDays == 1 -> [ 0 ]` y `windowDays == 3 -> [ -1, 0, 1 ]`.
- **`src/DeepWork.elm`**:
  - `windowDays` (línea 1210): cambiar `6` → `5`.
  - `toolbar` (línea 1673): cambiar `"Semana · 6 días"` → `"Semana · 5 días"`.
- **`src/styles.css`** (líneas 646–656 y 673):
  - Aumentar ~20% la altura de filas y bloques del calendario:
    - `.work-hour`: `line-height: 1.4rem;`
    - `.work-slot`: `min-height: 1.4rem; padding: .08rem .12rem;`
    - `.work-cell-action`: `min-height: 1.35rem; line-height: 1.35rem;`
    - `.work-block`: `min-height: 1.35rem; line-height: 1.35rem;`
    - `.work-disclosure`: `line-height: 1.35rem;`

### 18.2 Retirar leyendas de «◷ sin marcar» / «Bloque empezado sin marcar realizado» (`src/DeepWork.elm`)
- En `isRealized`: devolver `True` tanto para `W.Realized _ _` como para cualquier `W.Started _ _` legado.
- En `blockCard`, `blockMenu`, `gridData`, `activityDay` y resúmenes: eliminar los textos `"◷ sin marcar"`, `"Bloque empezado sin marcar realizado"`, `" · Empezado sin marcar realizado"` y `" empezados sin marcar"`, mostrando cualquier bloque `Started` legado exactamente como `Realized` (`✓` / `"Bloque realizado"`).

### 18.3 Menú del triangulito: añadir «Editar» y cerrar limpiamente al hacer clic fuera
- **Añadir «Editar» en `blockMenu` (`src/DeepWork.elm:2131-2197`):**
  - Cuando `work.status == W.Open`: añadir botón:
    ```elm
    button (Edit work.id) "work-link"
        (if W.isAppointment work then
            "Editar cita"
         else
            "Editar trabajo"
        )
    ```
    (colocarlo arriba entre las acciones principales, p. ej. justo debajo de «Mover bloque»).
- **Clic fuera del menú solo cierra el menú (sin disparar creación en la celda):**
  1. En `DeepWork.view` (o junto a `blockMenu`): cuando `model.menu /= Nothing`, renderizar un backdrop transparente a pantalla completa:
     ```elm
     Html.div
         [ A.class "work-menu-backdrop"
         , E.stopPropagationOn "click" (Decode.succeed ( CloseOverlay, True ))
         ]
         []
     ```
     Con CSS en `src/styles.css`: `.work-menu-backdrop { position: fixed; inset: 0; z-index: 34; background: transparent; }` (debajo de `.work-block-menu` que tiene `z-index: 35`).
  2. Como defensa adicional en `DeepWork.update` rama `ClickSlot`: al inicio, comprobar:
     ```elm
     if model.menu /= Nothing then
         local { model | menu = Nothing }
     else ...
     ```
  - Resultado garantizado: si el submenú está abierto y Rolo hace clic en cualquier celda libre o fuera del menú, **la única acción que ocurre es cerrar el menú**.

### 18.4 Cabecera en dos mitades + desplegable «Trabajos no agendados» con drag-and-drop al calendario
- En **`src/DeepWork.elm`**:
  - Añadir a `Model`: `unscheduledOpen : Bool` (inicializado a `False`) y `relationSelect : RelationSelect.Model` (inicializado a `RelationSelect.init`).
  - Añadir a `Msg`: `ToggleUnscheduled` y `RelationSelectMsg RelationSelect.Msg`.
  - En `view` (línea 998): renderizar `.work-top-panels` con dos elementos lado a lado en escritorio:
    1. Mitad izquierda: `editor user board model` («Nuevo trabajo o cita»).
    2. Mitad derecha: `unscheduledDrawer user board selected model` (`<details class="work-unscheduled">`, `<summary>` con `"Trabajos no agendados (" ++ String.fromInt (List.length rows) ++ ")"` y `ToggleUnscheduled`):
       - Lista todos los trabajos y citas abiertos (`work.status == W.Open`) que tengan `W.remaining work > 0` (ordenados igual que `Activity.orderedWorks`, aplicando atenuación `.work-unrelated` si hay filtro activo ajeno).
       - Si está vacía, mostrar `"Todos los trabajos están agendados."`.
       - Cada tarjeta/fila lleva:
         - `A.draggable "true"`
         - `E.on "dragstart" (Decode.succeed (StartDrag (WholeWork work.id)))`
         - `E.on "dragend" (Decode.succeed EndDrag)`
         - Título, badge `Cita` si aplica, cantidad restante (`"1 bloque"` / `"3 bloques"`), botón opcional `▦` (`Choose (WholeWork work.id)`) y `A.title (ActivityUi.activityTip board (Domain.ActivityRef work.id))`.
       - **Confirmar `Drop slot`:** en `DeepWork.elm:618-680`, `Drop slot` ya maneja `WholeWork workId` agendando los bloques pendientes desde `slot`! Verificar que funcione tanto para `Trabajo` como para `Cita` y que limpie `drag = Nothing` en `EndDrag` y `Drop`.
  - En **`src/styles.css`**:
    - Añadir `.work-top-panels { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: .55rem; align-items: start; margin-bottom: .55rem; }` (con `@media (max-width: 760px) { .work-top-panels { grid-template-columns: 1fr; } }`).
    - `.work-unscheduled` con el mismo recuadro base que `.work-editor` (`border: 1px solid var(--line); background: var(--surface-soft); border-radius: .25rem; padding: .5rem;`).
    - Lista interna con `max-height: 13rem; overflow-y: auto;` y filas compactas arrastrables (`cursor: grab`).

### 18.5 Integrar `RelationSelect` en `DeepWork.elm`
- Reemplazar el `<select>` de `linkSelect` (líneas 1194–1205) por `RelationSelect.view`, pasando:
  - `specialOptions`: `[ { value = "", label = "Sin vínculo", sortKey = "" }, { value = "new", label = "Crear nueva…", sortKey = "" } ]` si es `AppointmentDraft`, o `[ { value = "new", label = "Crear nueva…", sortKey = "" } ]` si es `WorkDraft`.
  - `options`: `RelationSelect.optionsFromBoard board (if model.link /= "" && model.link /= "new" then Just model.link else Nothing)`.
- Resetear `model.relationSelect = RelationSelect.close model.relationSelect` al abrir/cerrar/guardar el editor o cambiar de celda.

### Comprobación de cierre de Etapa 18
- `npm run build:css` → éxito.
- `ELM_HOME="$PWD/node_modules/.cache/elm" lamdera make src/Frontend.elm src/Backend.elm src/RPC.elm --output=/dev/null` → `Success!`.

---

## Etapa 19 · Verificación integral en `seguimiento-dev`, revisión con Rolo y Evergreen

### 19.1 Verificación interactiva y visual con Playwright CLI (WSL Chromium)
Detener producción local (previa confirmación de Rolo si está corriendo) y arrancar `npm start` en `../seguimiento-dev`. Comprobar en modo claro y modo oscuro:
1. **Selector filtrable de relación:** desplegar en Pendientes, Trabajo Profundo y R/C; confirmar orden alfabético y formato `<Nombre> · <Op|Resp> · <Vtx|Cont|Pers>`; escribir letras de subsecuencia, comprobar filtrado; pulsar `Esc` y verificar que borra el filtro; usar `↓`/`↑` + `Enter` para elegir 2.ª/3.ª opción; con una sola coincidencia, pulsar `Enter` y verificar selección.
2. **Completados y toasts:** abrir Completados en Pendientes; verificar ausencia de botón «Editar»; verificar `✕` junto a la palomita borrando 1 línea + aparición y cierre automático del toast; verificar `✕` de cabecera pidiendo confirmación antes de borrar todos los completados + toast.
3. **Bloques al terminar trabajo:** agendar un bloque pasado/actual y uno futuro, pulsar «Terminar trabajo completo»; comprobar que el bloque actual/anterior queda marcado **Realizado** (`✓`, sin «◷ sin marcar» ni «Bloque empezado sin marcar realizado») y que el futuro desaparece.
4. **Pendientes (clic en texto y Box):** hacer clic sobre el texto de un pendiente activo y verificar que **NO** lo completa; hacer clic en el checkbox y verificar que sí lo completa (+ toast); verificar que el botón de Box está a la derecha junto a `R/C` con doble borde exterior legible en claro y oscuro.
5. **Calendario y menú de bloque:** verificar vista de **5 días** (`ayer`, `hoy` + 3 futuros) y filas ~20% más altas; abrir el triangulito de un bloque, confirmar opción «Editar trabajo»/«Editar cita»; abrir de nuevo el triangulito y hacer clic en una celda vacía del calendario confirmando que **solo cierra el menú** sin abrir «Nueva actividad».
6. **«Nuevo trabajo» en línea en Pendientes:** pulsar «Nuevo trabajo» en Pendientes y confirmar que abre el formulario ahí mismo en línea con «Bloques previstos» sin saltar a Trabajo Profundo, y crea el trabajo.
7. **«Trabajos no agendados» en Trabajo Profundo:** confirmar que aparece en la mitad derecha de «Nuevo trabajo o cita», muestra trabajos con bloques pendientes y permite arrastrar uno a una celda del calendario para agendarlo.

### 19.2 Revisión con Rolo y Evergreen
- Presentar capturas y resumen de verificación a Rolo en `../seguimiento-dev`.
- Para promoción a nube: consultar `https://seguimiento.lamdera.app/_i`, preparar migración Evergreen desde la versión publicada (`BackendModel` sin cambios destructivos; migrar `ToBackend`, `FrontendModel`, `FrontendMsg`), comprobar `lamdera check` con salida `0` en copia desechable y actualizar `README.md`, sin commits ni despliegue hasta autorización de Rolo.
