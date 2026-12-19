## Unificar Pendientes con el calendario y columna horaria de pendientes de hoy

Eliminar la sección separada de **Pendientes** del acordeón (`src/Dashboard.elm`) y llevar su gestión directamente a la vista principal del calendario (`src/DeepWork.elm`, `src/Calendar.elm`, `src/Pending.elm`, `src/styles.css`) para trabajar bloques y pendientes cortos en una misma pantalla:

- **Distribución en escritorio:**
  - **Panel lateral izquierdo de Pendientes**, pegado al calendario, con selector superior de responsable (**Rolo | Dot | Otros**) y filtros compactos de estado (**Activos | Box | Completados | Descartados**). Conservar ahí los controles actuales (`+ Pendiente`, `+ Separador`, `R/C` para requisitos y conversión a trabajo, botón de Box, edición, borrado y reordenamiento). Los trabajos y citas siguen gestionándose en el calendario, en «Trabajos no agendados» y en el modal de listado completo, sin duplicar la antigua columna central.
  - **Calendario semanal de 4 días** (`hoy`, `mañana`, `+2`, `+3`) con una **columna vertical de pendientes de hoy** pegada a `hoy`.
- **Columna de pendientes únicamente en «Hoy»:**
  - Mostrar esta columna únicamente para el día actual (`hoy`, sin replicarla en días pasados al navegar con `<`).
  - Dividirla por **bloques de 1 hora** alineados con la cuadrícula horaria del calendario, permitiendo visualizar **hasta 4 pendientes por hora** (creciendo la fila de esa hora cuando haya 3 o 4 elementos, sin perder la alineación horaria entre columnas).
  - Permitir **arrastrar pendientes** desde el panel izquierdo hacia una hora de la columna de hoy para indicar qué sigue por trabajar (y poder quitarlos o moverlos de hora).
- **Una sola forma de completar (registrando en hoy):**
  - Palomear un pendiente siempre lo marca completado y lo deja anotado en la columna de pendientes de hoy como registro del día: si ya estaba colocado en una hora de la columna de hoy permanece ahí marcado; si se palomea directamente desde el panel izquierdo, se registra automáticamente en la **hora actual** de hoy.
- **Cambio de día:**
  - Al iniciar un nuevo día, los pendientes arrastrados a una hora del día anterior que no se completaron regresan automáticamente al listado general de pendientes activos (sin quedarse fijos en una hora del día nuevo), y los completados del día anterior salen de la columna de hoy conservándose en el filtro «Completados».

## Conversión por arrastre entre Pendientes y «Trabajos no agendados»

Permitir convertir actividades por arrastre en ambos sentidos directamente desde la vista unificada (`src/DeepWork.elm`, `src/Pending.elm`, `src/ActivityUi.elm`, `src/BoardStore.elm`), conservando `R/C` como alternativa sin arrastre:

- **Pendiente → Trabajo:** al arrastrar un pendiente (desde el panel izquierdo o la columna de hoy) y soltarlo sobre el área de **«Trabajos no agendados»** —incluso cuando el desplegable esté cerrado—, si el pendiente **ya tiene relación** convertirlo de inmediato en trabajo no agendado con **1 bloque previsto** (conservando su ID estable, título, relación y requisitos); si **no tiene relación**, abrir el diálogo de conversión existente para seleccionar la relación obligatoria antes de guardar.
- **Trabajo → Pendiente:** al arrastrar un trabajo desde **«Trabajos no agendados»** y soltarlo sobre el panel izquierdo de **Pendientes**, convertirlo de vuelta en pendiente de Rolo conservando su ID estable, relación y requisitos (siempre que no tenga bloques realizados, y aplicando las reglas y confirmaciones existentes si tuviera bloques agendados).

## Filtrado rápido desde Oportunidades y cancelación con `Escape`

Agilizar el salto desde el mapa de Oportunidades y responsabilidades hacia Trabajo Profundo (`src/Opportunities.elm`, `src/Dashboard.elm`):

- **Clic simple:** al hacer clic en una tarjeta del mapa de Oportunidades y responsabilidades, activar el filtro por ese elemento, cerrar automáticamente esa sección y abrir la sección de Trabajo Profundo.
- **Doble clic:** al hacer doble clic sobre una tarjeta del mapa, abrir el panel lateral de **Detalle** sin cerrar la sección (para revisar notas, editar, mover a Box, completar o descartar).
- **Cancelar filtro con `Escape`:** cuando haya un filtro activo y no se esté editando ni llenando formularios, ni haya menús emergentes o modales abiertos, presionar `Esc` cancela el filtro activo.

## Ajustes en el Detalle y etiquetas de Oportunidades y Responsabilidades

Mejorar la claridad visual y terminología en `src/Opportunities.elm`:

- **Tres botones con recuadro en Detalle:** cambiar la acción «Descartar» (actualmente una liga roja subrayada) por un botón con recuadro coherente con los dos botones contiguos («Mover a Box» y «Completar»).
- **Renombrar «Cercanía» a «Caliente»:** sustituir la etiqueta visible «Cercanía» por «Caliente» en editor, detalle y descripciones de la interfaz (conservando la clave JSON `cercania` en la API para compatibilidad con Dot).

## Cabecera de Trabajo Profundo con tres columnas y «Trabajos rezagados»

Ampliar la cabecera superior de Trabajo Profundo (`src/DeepWork.elm`, `src/styles.css`) de dos a tres columnas en escritorio:

1. **«Nuevo trabajo o cita»** (que cambia a edición al seleccionar un trabajo/cita).
2. **«Trabajos no agendados»**.
3. **«Trabajos rezagados»** (nueva columna): lista los trabajos y citas abiertos que tienen bloques agendados de **ayer o antes** sin completar ni marcar realizados. Al hacer clic en un elemento de esta lista, la agenda salta automáticamente al día del bloque rezagado más antiguo de ese trabajo y deja preseleccionado ese bloque en el calendario.

## Edición y acciones rápidas al hacer clic en «Trabajos no agendados»

En la columna «Trabajos no agendados» (`src/DeepWork.elm`, `src/BoardStore.elm`):

- Mantener el **arrastre hacia el calendario** para agendar bloques en un horario.
- Al hacer **clic simple** sobre un trabajo no agendado, cargarlo en la columna izquierda («Nuevo trabajo o cita» / «Editar trabajo») permitiendo editarlo y cambiar su estado: **Completar**, **Mandar a Box** y **Descartar**.

## Box para trabajos y reglas de bloques realizados

Extender el soporte de Box a trabajos y precisar las reglas cuando un trabajo ya tiene bloques realizados (`src/BoardStore.elm`, `src/WorkPlan.elm`, `src/DeepWork.elm`, `src/Pending.elm`, `src/ActivityUi.elm`):

- **Mandar trabajos a Box:** los trabajos abiertos pueden enviarse a Box (además de oportunidades, responsabilidades y pendientes) para postergar la decisión de continuarlos. Si el trabajo ya tenía bloques realizados, esos bloques se conservan intactos en el calendario/historial y se liberan los bloques futuros que tuviera agendados. Los trabajos en Box se muestran y reactivan dentro del filtro **`Box` del panel lateral izquierdo** (junto con los pendientes en Box, identificados como trabajo); al salir de Box, el trabajo reaparece en **«Trabajos no agendados»** (conservando sus bloques realizados intactos).
- **No convertir a pendiente si tiene bloques realizados:** un trabajo que ya tenga al menos un bloque realizado no puede convertirse en pendiente (regla aplicada a todos los usuarios en backend, `R/C`, arrastre y API).
- **Bloques realizados y «Trabajos no agendados»:** un trabajo abierto puede tener bloques ya realizados (que permanecen fijos en sus fechas del calendario) y seguir apareciendo en «Trabajos no agendados» cuando aún requiere más bloques por trabajar sin fecha definida (incluyendo al regresar de Box).

## Datos completos al crear una oportunidad o responsabilidad desde un trabajo o pendiente

Al elegir «Crear nueva…» en el selector de relación al crear un trabajo o un pendiente (`src/DeepWork.elm`, `src/Pending.elm`), incorporar los campos adicionales que hoy solo existen en el editor de Oportunidades (`src/Opportunities.elm`): **Facilidad (1–5)**, **Caliente (1–5)**, **Potencial (1–5)**, **Por validar** y **Notas (opcional)**, manteniendo valores por defecto sensatos para no frenar el alta rápida.

## Purga de pendientes completados con más de un mes

En la vista de pendientes completados (`src/Pending.elm`, `src/BoardStore.elm`), añadir un botón (con confirmación) que borre automáticamente todos los pendientes completados hace más de un mes (más de 30 días), sin afectar los completados recientes ni los bloques realizados de trabajos.

## Corrección del completado de pendientes y completado de trabajos/citas por API

- **Corregir `POST /_r/completar-pendiente`:** corregir el fallo confirmado (`src/BoardApi.elm`, `src/BoardStore.elm`), donde actualmente la solicitud devuelve HTTP `202` pero el estatus del pendiente no cambia porque `saveExistingPending` pasa primero por `editPendingFields` (que regresa el pendiente a `AwaitingApproval UserOne` cuando actúa Dot) y luego `applyCompletionEdit` rechaza completarlo por no estar aprobado, descartándose el error en silencio.
- **Completar trabajos y citas desde la API:** habilitar que Dot pueda completar/terminar un trabajo o cita abierto mediante la API (`src/WorkPlan.elm`, `src/BoardApi.elm`, `src/DeepWork.elm`, `docs/API_LLM.md`, `docs/DOT_INSTRUCTIVO.md`), conservando el historial de bloques realizados y dejando el trabajo/cita completado marcado con aviso **`!`** en Completados para confirmación de Rolo.

## Posicionamiento y gestión completa de separadores por API

Ampliar la API HTTP de pendientes (`src/BoardApi.elm`, `src/RPC.elm`, `src/BoardStore.elm`, `docs/API_LLM.md`, `docs/DOT_INSTRUCTIVO.md`) para que Dot pueda ordenar la lista y administrar separadores:

- **Lectura con separadores:** exponer los separadores en `POST /_r/pendientes` (identificados con `tipo: "separador"`, su `id`, `version`, `titulo`, `responsable` y `posicion`) y exponer la revisión de orden vigente (`revisionOrden`).
- **Mover posiciones:** permitir a Dot mover un pendiente activo o un separador a una posición objetivo dentro de su columna.
- **CRUD de separadores:** permitir a Dot crear, editar y borrar separadores mediante la API (siempre con `revisionEsperada` y control de versión).

## Enviar y reactivar registros en Box por API

Permitir que Dot, mediante la API HTTP (`src/BoardApi.elm`, `src/RPC.elm`, `src/BoardStore.elm`, `docs/API_LLM.md`, `docs/DOT_INSTRUCTIVO.md`), pueda **mover a Box** y **reactivar desde Box** pendientes, trabajos, oportunidades y responsabilidades (con `revisionEsperada`, `id` y `version` vigentes, aplicando las reglas del dominio; al enviar trabajos a Box se conservan los bloques realizados y se liberan los bloques futuros, y al reactivarlos reaparecen en «Trabajos no agendados»).
