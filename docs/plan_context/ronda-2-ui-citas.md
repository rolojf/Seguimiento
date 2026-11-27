# Ronda 2 · Compactación de Pendientes/Trabajos, calendario simplificado y citas

Documento de contexto para ejecutar las Etapas 7 y 8 de [PLAN.md](../../PLAN.md).

## Reglas operativas

- **Entorno**: trabajar sobre el worktree `../seguimiento-dev` una vez cerrada/integrada la Ronda 1 (Etapas 1–6), deteniendo producción local (`main`, `:8000`) antes de arrancar `npm start` por el puerto auxiliar fijo `8001` de Lamdera 0.19.3.
- **Sin pruebas automatizadas**: no crear suites de tests; comprobar compilación (`ELM_HOME="$PWD/node_modules/.cache/elm" lamdera make src/Frontend.elm src/Backend.elm src/RPC.elm --output=/dev/null` y `npm run build:css`), revisar visualmente la alineación de columnas con **Playwright** donde se indica, y validar con Rolo únicamente en los 2 hitos marcados (`Revisión A` y `Revisión B`).
- **Elm primero**: no introducir JavaScript salvo autorización explícita previa.
- **No commitear `src/Env.elm`** (contiene hashes locales temporales en desarrollo).

---

## Etapa 7 · Compactación de Pendientes/Trabajos, columnas homologadas y calendario simplificado (sin cambios en `BackendModel`)

### 1. Limpieza visual y foco inmediato
- **Pie de página** (`src/Dashboard.elm`): retirar `Html.footer` con la leyenda de atajos de teclado («Teclado: n/p secciones…») y la nota «Los cambios se guardan en Lamdera y se comparten entre los dos usuarios.».
- **Leyendas redundantes**: retirar el encabezado/subtítulo «Pendientes · N por resolver» (y sus textos equivalentes en Completados/Descartados/Box) en `src/Pending.elm`, y el contador «N abiertos» en `openView` de `src/DeepWork.elm`.
- **Foco automático en «Añadir pendiente»** (`src/Pending.elm`): hoy `AddTask` ejecuta `Browser.Dom.focus "pending-content"` inmediatamente antes de que Elm pinte el input o quite `hidden` del acordeón, por lo que falla silenciosamente. Diferir el foco al siguiente `Browser.Events.onAnimationFrame` (como ya hace `src/Processes.elm`) para garantizar que el cursor entre en `#pending-content` al pulsar el botón o el atajo, incluso si el acordeón estaba cerrado.

### 2. Filas de una sola línea y editores completos
- **Pendientes en una sola línea** (`src/ActivityUi.elm`, `src/Pending.elm`):
  - Separar en `ActivityUi` el botón de acción de los avisos de estado (`Bloqueado: ...` / `Esperan: ...`).
  - Mostrar el botón «Requisitos / convertir» al final del mismo renglón del pendiente como un botón compacto con texto **`R/C`** (conservando `title="Requisitos / convertir"` y `aria-label` accesible).
  - Mostrar avisos de bloqueo/dependientes debajo solo cuando existan (o compactos), de modo que un pendiente normal ocupe exactamente un renglón.
- **Trabajos abiertos en una sola línea** (`src/DeepWork.elm`):
  - En `openView` / `workCard`, quitar el texto de la relación a la que está ligado el trabajo.
  - Mostrar con un ícono/indicador compacto si está agendado (total/parcial) o sin agendar (con `title` descriptivo).
  - Acortar las etiquetas de los botones de acción (incluido **`R/C`**) para que quepan en el mismo renglón del trabajo.
  - Retirar el control en línea «Mover posiciones» (input numérico + botón «Mover» bajo cada tarjeta en `openView`), manteniendo el arrastre con mouse en la lista y trasladando el campo numérico de «Mover posiciones» al formulario de edición del trabajo (replicando el patrón de `Pending.elm`).
- **Editor de pendientes** (`editorView` en `src/Pending.elm`):
  - Añadir la opción/botón **`R`** para abrir/editar requisitos previos directamente desde el editor del pendiente.
  - Mostrar el estado de aprobación (`PendingStatus`: si está `AwaitingApproval reviewer` indicando a quién le corresponde aprobar, o `Approved`), permitiendo aprobar directamente desde el editor cuando el usuario activo sea el aprobador.

### 3. Barra superior unificada y 3 columnas alineadas en todos los estados
- **Barra superior en una sola fila** (`src/Pending.elm`, `src/Dashboard.elm`, `src/DeepWork.elm`):
  - A la **izquierda**: un recuadro enmarcado con los botones de estado (`Activos`, `Completados`, `Descartados`, `Box`).
  - A la **derecha**: los botones de alta (`Nuevo trabajo`, `Añadir pendiente`, `Añadir separador`), alineados en la misma fila.
- **Tres columnas homologadas**:
  - Unificar contenedor, bordes, relleno y estilo de encabezado entre `Rolo`, `Trabajos abiertos de Rolo` (retirar `<fieldset>`/`<legend>` disparejo) y la columna derecha (`Dot` / `Otros`, integrando el selector `Dot`/`Otros` dentro de su encabezado para que los tres recuadros arranquen exactamente a la misma altura).
- **Mismo estado aplicado simultáneamente a las 3 columnas**:
  - Al pulsar `Activos`, `Completados`, `Descartados` o `Box`, mostrar ese mismo estado en las tres columnas a la vez (`Pendientes de Rolo` | `Trabajos` | `Dot` / `Otros`):
    - `Activos`: pendientes activos de Rolo | trabajos abiertos | pendientes activos de Dot/Otros.
    - `Completados`: pendientes completados de Rolo | trabajos terminados (`WorkPlan.Finished`) | pendientes completados de Dot/Otros.
    - `Descartados`: pendientes descartados de Rolo | trabajos borrados/descartados (`WorkPlan.Deleted`) | pendientes descartados de Dot/Otros.
    - `Box`: pendientes en Box de Rolo | trabajos en Box (o mensaje claro si trabajos no usa Box; decidir al implementar si se mantiene sin cambios de modelo en Etapa 7) | pendientes en Box de Dot/Otros.
- **Verificación visual obligatoria con Playwright**: abrir en Chromium (vía Playwright CLI según configuración del entorno) la vista de Pendientes en escritorio y modo claro/oscuro, comprobando visualmente con capturas que los 4 botones a la izquierda y los 3 botones a la derecha están alineados y que los 3 recuadros de columnas quedan nivelados y con diseño homogéneo.

### 4. Calendario simplificado
- Retirar los selectores y vistas de «Día» y «Año» en `src/DeepWork.elm` (y limpiar opciones no usadas en la UI manteniendo `src/Calendar.elm` limpio), conservando únicamente la vista por defecto de **semana (6 días)** y la vista **mensual**.

---

## Etapa 8 · Citas en el calendario y migración Evergreen

- **Modelo (`src/WorkPlan.elm`, `src/Domain.elm`, `src/BoardStore.elm`)**:
  - Distinguir dos tipos de registro en la agenda (p. ej. `WorkKind = DeepWorkTask | Appointment`, o `Work` con `kind` y `link : Maybe Link` — aplicando MISI para que `DeepWorkTask` exija `Link` obligatorio y `Appointment` acepte `Maybe Link` opcional).
  - Administrar las citas con el mismo flujo que los trabajos (crear desde formulario o celda, agendar bloques, mover, editar, terminar, borrar, reactivar).
  - Respetar filtros activos: cuando una cita tiene relación con una oportunidad/responsabilidad/proceso se filtra igual que los trabajos; cuando no tiene vínculo, tratarla consistentemente con «Sin vínculo» y el filtro activo.
- **Despliegue visual (`src/DeepWork.elm`, `src/styles.css`)**:
  - Diferenciar claramente las citas frente a los trabajos dentro del calendario y en la columna de trabajos/citas (estilo de borde/fondo/etiqueta o ícono propio, legible en modo claro y oscuro).
- **Persistencia, API y Evergreen**:
  - Actualizar `src/Backup.elm` (incrementando versión de respaldo y conservando lectura retrocompatible de respaldos previos, donde todo trabajo existente se decodifica como trabajo con relación obligatoria).
  - Actualizar `src/WorkCodec.elm`, `src/WorkApi.elm` y `docs/API_LLM.md` si corresponde para exponer/distinguir citas.
  - Consultar `https://seguimiento.lamdera.app/_i`, generar y revisar la migración Evergreen correspondiente, correr `lamdera check` y actualizar `README.md`.
- **Revisión B con Rolo**: validar en `../seguimiento-dev` alta/edición/agenda/visualización de citas con y sin vínculo, respaldo/restauración y resultado de `lamdera check` antes de promover a `main` y nube.
