## Selector de relación alfabético, compacto y filtrable por teclado

Al elegir una relación (en Pendientes, Trabajo Profundo o conversión/requisitos), presentar las opciones **ordenadas alfabéticamente por el nombre del proyecto/elemento** y con etiquetas cortas en el orden: **nombre · tipo abreviado (`Op` o `Resp`) · categoría abreviada (`Vtx`, `Cont` o `Pers`)** (y una etiqueta corta equivalente para procesos, p. ej. `Proc`). Por ejemplo: `VentZoltec · Op · Vtx` o `Administración · Resp · Cont`.

Sustituir el `<select>` simple por un desplegable filtrable en Elm puro (conservando las opciones especiales «Sin vínculo» o «Crear nueva…» donde aplique):

- Al desplegarlo y escribir letras, filtrar automáticamente las opciones que contengan esas letras **en ese orden** (búsqueda ordenada / subsecuencia, insensible a mayúsculas y acentos).
- `Esc` borra el texto de filtro escrito y vuelve a mostrar todas las opciones (o cierra si no hay filtro activo).
- Si queda una opción (o sobre la opción resaltada), `Enter` la selecciona de inmediato.
- Con las flechas `↑` y `↓` se puede elegir la segunda, tercera u otra coincidencia filtrada y confirmarla con `Enter`.

Abarca un selector reutilizable en Elm integrado en `src/DeepWork.elm` (`linkSelect`), `src/Pending.elm` y `src/ActivityUi.elm`.

## Limpieza de «Completados» en Pendientes y notificaciones temporales de acción

Mejorar la gestión de la vista «Completados» en `src/Pending.elm` y añadir retroalimentación breve tras acciones en el tablero:

- **Borrar todos los completados con confirmación:** sustituir la acción actual de `purgeLastButton` (`PurgeCompleted`, que hoy solo elimina el registro más antiguo de la columna) por una acción que elimine **todos los completados** de esa columna/filtro únicamente tras mostrar una confirmación explícita.
- **Borrado rápido por fila:** junto a la casilla/palomita de cada pendiente completado, añadir un botón compacto `✕` para eliminar definitivamente esa línea en un clic.
- **Quitar el botón «Editar» en Completados:** retirar `editButton` de `completedGroup` (`src/Pending.elm`), ya que no tiene sentido editar pendientes ya completados.
- **Notificaciones temporales (toast):** al ejecutar una acción (borrar, borrar todos, reactivar, mover a Box, completar, confirmar, guardar, etc.), mostrar durante unos segundos un aviso breve informando la acción realizada y desaparecer automáticamente.

## Marcar bloques actuales y anteriores como «Realizado» al terminar un trabajo

Al ejecutar «Terminar trabajo completo» (`WorkPlan.Finish`), cada bloque agendado **actual o anterior** (`not (future context slot)`) debe marcarse directamente como **`Realized`** (conservando su historial), mientras que los bloques **futuros** (`future context slot`) y los `Unscheduled` se eliminan como hoy.

Retirar del comportamiento y de la interfaz la distinción confusa de «◷ sin marcar» / «Bloque empezado sin marcar realizado» (`Started`): si hubiera bloques legados ya guardados en estado `Started` (en datos locales, respaldos o migración), convertirlos o presentarlos como `Realized` sin perder su horario ni su historial. Abarca `src/WorkPlan.elm`, `src/DeepWork.elm` y, si se simplifica o convierte el estado persistido, `src/Backup.elm` / `src/WorkCodec.elm` y `docs/API_LLM.md`.

## Completar pendientes únicamente desde la casilla de verificación

En la lista de pendientes (`contentView` en `src/Pending.elm`), actualmente el texto del pendiente está envuelto en `Html.label [ A.for ("pending-complete-" ++ item.id) ]`, por lo que hacer clic sobre el texto activa la casilla y completa el pendiente por accidente.

Cambiar ese contenedor de texto a un elemento que no active la casilla (p. ej. `Html.span`, conservando `aria-label` en el `<input type="checkbox">`), de modo que el pendiente **solo** se complete o reabra al hacer clic directamente en su casilla de verificación.

## Reubicar el control de Box a la derecha con estilo de doble borde

Actualmente, en `Pending.contentView`, el recuadro de «Mover a Box» / «Reactivar» (`locationButton`) aparece a la izquierda, pegado a la casilla de completar y con una apariencia muy similar.

Mover ese control hacia el lado derecho de la fila en `Pending.activeRow`, junto al botón `R/C`, y darle una apariencia distintiva de **recuadro con doble línea exterior** (legible en modo claro y oscuro) para diferenciarlo claramente de la casilla de completar.

## Calendario más holgado: mayor separación vertical y vista de 5 días

Relajar la densidad visual de la vista semanal en Trabajo Profundo (`src/Calendar.elm`, `src/DeepWork.elm`, `src/styles.css`):

- **Aumentar ~20% la altura/separación vertical** de cada renglón/bloque del calendario (`.work-slot`, `.work-hour`, `.work-block`).
- **Reducir la vista semanal de 6 días a 5 días** (`offsets = [ -1, 0, 1, 2, 3 ]`: ayer, hoy y 3 días siguientes), actualizando `windowDays` en `src/DeepWork.elm`, `Calendar.viewWeek` en `src/Calendar.elm` y la etiqueta del botón selector («Semana · 5 días»).

## Añadir «Editar» al menú del triangulito en bloques del calendario

En `DeepWork.blockMenu` (`src/DeepWork.elm`), incorporar la opción **«Editar trabajo»** (o **«Editar cita»** cuando corresponda) dentro del submenú que se abre con el triángulo derecho de cada bloque en el calendario, disparando la edición existente (`Edit work.id`).

## Cerrar el menú del triangulito al hacer clic fuera sin abrir «Nueva actividad»

Actualmente, cuando el submenú de un bloque (`model.menu`) está abierto en el calendario y se hace clic fuera sobre una celda libre, `ClickSlot` (`src/DeepWork.elm`) cierra el menú pero al mismo tiempo abre inmediatamente el formulario emergente de crear un nuevo trabajo agendado en esa celda.

Cambiar ese comportamiento para que, cuando el submenú del bloque esté abierto, un clic fuera de él **solo cierre el submenú** (`CloseOverlay` / `menu = Nothing`) sin disparar la creación de una actividad ni ninguna otra acción sobre la celda clickeada.

## Formulario de «Nuevo trabajo» en línea dentro de la sección Pendientes

Actualmente, al pulsar «Nuevo trabajo» desde la cabecera de la sección Pendientes (`src/Dashboard.elm` / `src/DeepWork.elm`), `opensWork` salta y despliega el formulario en la sección Trabajo Profundo.

Permitir crear un trabajo directamente **en línea dentro de la sección Pendientes**, reutilizando el mismo estilo de formulario que «Añadir pendiente» en el propio listado, agregando únicamente los campos propios de un trabajo (relación y bloques previstos, además de modalidad si aplica), sin saltar a Trabajo Profundo.

## Desplegable «Trabajos no agendados» en Trabajo Profundo con arrastre al calendario

En la cabecera superior de Trabajo Profundo (`src/DeepWork.elm`), dividir el área en dos mitades horizontales (en escritorio):

- **Mitad izquierda:** el desplegable actual «Nuevo trabajo o cita».
- **Mitad derecha:** un nuevo desplegable **«Trabajos no agendados»** que liste los trabajos y citas abiertos con bloques pendientes por agendar (`W.remaining work > 0`), mostrando cuántos bloques restan.
- **Arrastrar al calendario:** habilitar arrastre con el mouse desde cada fila de «Trabajos no agendados» hacia cualquier celda del calendario para agendar el trabajo desde ese horario (reutilizando `StartDrag (WholeWork work.id)` y `Drop slot` existentes en `src/DeepWork.elm`).
