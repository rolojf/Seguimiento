# Hoja de ruta técnica (noviembre 2026)

Documento de contexto para ejecutar [PLAN.md](../../PLAN.md) a partir de [INTENT.md](../../INTENT.md).

## Reglas operativas para todas las etapas

- **Entorno de trabajo**: desarrollar y probar siempre en el `git worktree` hermano `../seguimiento-dev` (rama `dev` o ramas de etapa desde `dev`), nunca en la carpeta principal `seguimiento-lamdera` (`main`, datos reales).
- **Servidor único**: detener producción local (`Ctrl+Z` → `Ctrl+C`) antes de arrancar `npm start` en `../seguimiento-dev`; Lamdera 0.19.3 usa el puerto auxiliar fijo `127.0.0.1:8001` y dos instancias simultáneas chocan.
- **Sin pruebas automatizadas**: no crear ni añadir suites de tests. Verificar la compilación al final de cada etapa (`ELM_HOME="$PWD/node_modules/.cache/elm" lamdera make src/Frontend.elm src/Backend.elm src/RPC.elm --output=/dev/null` y `npm run build:css`), pero **pausar para revisión interactiva de Rolo únicamente en 3 hitos** usando una réplica de prueba en `../seguimiento-dev`:
  1. **Revisión 1 (tras Etapas 1–3)**: reemplazo desde respaldo + validación por defecto de Oportunidades + rediseño compacto/Iosevka/mapa XY; en esa misma revisión se acuerdan los atajos de navegador y si se autoriza JS mínimo para edición de texto en la Etapa 4.
  2. **Revisión 2 (tras Etapa 4)**: navegación y atajos estilo Emacs (corte limpio sin cambios en `BackendModel`, que Rolo puede promover a producción local si desea usarlo antes de entrar al cambio de modelo).
  3. **Revisión 3 (desarrollo local)**: procesos simplificados, plantillas editables, generación automática con dependencias, filtro por proceso y respaldo v8 con datos ficticios. Evergreen y la promoción a `main` o Lamdera nube quedan en pausa.
- **Elm primero**: evitar JavaScript salvo autorización explícita de Rolo después de explicar por qué no puede resolverse solo en Elm.
- **Sin tocar `src/Env.elm` en commits** y sin hacer `push` ni `lamdera deploy` sin autorización explícita.

## Por qué este orden de etapas (no cronológico)

1. **Etapa 1 (Reemplazo desde respaldo)** no cambia `BackendModel` y desbloquea recargar la réplica de prueba y sincronizar datos entre `main`, `seguimiento-dev` y la nube en un paso.
2. **Etapa 2 (Validación por defecto en Oportunidades)** tampoco cambia `BackendModel` y deja limpio el formulario antes de rediseñar el CSS.
3. **Etapa 3 (Rediseño compacto e Iosevka + mapa XY)** tampoco cambia `BackendModel`; validar la estética y la estructura DOM compacta antes de añadir atajos evita rehacer foco/navegación después.
4. **Etapa 4 (Navegación y atajos estilo Emacs)** se construye sobre el DOM compacto ya aprobado en la Etapa 3 e incluye una revisión previa de conflictos de atajos con el navegador y la regla de JS.
5. **Etapa 5 (Procesos simplificados, plantillas editables y filtrado unificado)** sí cambia `BackendModel`, `Backup` (v7 → v8) y `BoardApi`; llega al final ya protegida por la Etapa 1 y construida directamente con el diseño compacto validado en las Etapas 3–4.
6. **Etapa 6 (Evergreen y promoción)** consolida la migración solo después de validar funcionalmente todo en `seguimiento-dev`.

---

## Etapa 1 · Reemplazar el tablero desde un respaldo

- **Objetivo**: permitir que «Importar respaldo» reemplace completamente un tablero ya poblado (nube ↔ local, una sola copia activa, sin combinar ni sincronizar; registros ausentes del JSON se retiran del receptor).
- **Estado actual relevante**:
  - `src/Frontend.elm:476-483` deshabilita el botón «Importar respaldo» cuando `not empty`.
  - `src/Backend.elm:70-92` (`ApplyImport`) rechaza la operación cuando `not (isEmpty model)` (`src/Backend.elm:177-188`).
  - `src/Backup.elm` ya expone `decode : String -> Result String ( Domain.Board, Domain.Archive )` (soporta D1 v1 y Lamdera v2–v7) y `encode` (v7).
  - En `MEMORIES/importar-respaldos-no-debe-retroceder-las-revisiones-del-tablero-receptor.frontmatter.md` queda fijado que `ApplyImport` debe mantener monótonos `revision`, `pendingOrderRevision` y `nextId`:
    - `revision = max board.revision (model.board.revision + 1)`
    - `pendingOrderRevision = max board.pendingOrderRevision (model.board.pendingOrderRevision + 1)`
    - `nextId = max model.board.nextId board.nextId`
- **Flujo esperado**:
  1. Habilitar «Importar respaldo» aunque el tablero tenga datos (solo deshabilitado mientras haya una operación en curso o revisión activa).
  2. Al seleccionar el archivo JSON en `src/Frontend.elm`, verificar límite de 5 MB y validar el contenido completo con `Backup.decode` **antes** de pedir confirmación.
  3. Si `Backup.decode` falla, mostrar el error sin abrir confirmación y sin enviar nada al backend; el tablero queda intacto.
  4. Si es válido y el tablero receptor tiene datos (o siempre como confirmación explícita del reemplazo), abrir un modal accesible en `Frontend.elm` indicando el resumen del respaldo (conteos de oportunidades, pendientes, procesos y trabajos) y advirtiendo que se reemplazarán todos los datos actuales y se retirarán los registros ausentes del archivo.
  5. Cancelar descarta el borrador local sin tocar el backend. Confirmar envía `ImportBoard` una sola vez; `Backend.ApplyImport` valida nuevamente sesión, tamaño y `Backup.decode`, reemplaza `board` y `archive` atómicamente conservando revisiones/IDs monótonos y difunde `BoardChanged` a los clientes autenticados.
- **Compatibilidad de tipos**: evitar cambiar `BackendModel` en esta etapa (los cambios de estado del diálogo viven solo en `FrontendModel` / `Types.elm`).
- **Comprobación de etapa**: verificar compilación (`lamdera make`) y continuar a la Etapa 2; la validación interactiva con Rolo (descarga → edición → reemplazo, cancelación y JSON inválido en `seguimiento-dev`) se agrupa en la **Revisión 1** al cerrar la Etapa 3.

---

## Etapa 2 · Validación por defecto en Oportunidades y Responsabilidades

- **Objetivo**: retirar el texto obsoleto «Valor sugerido; no es una comisión confirmada.» conservando el campo `proposed : Bool`, y fijar su valor inicial según el usuario creador (`Rolo` → `False`, `Dot` → `True`).
- **Puntos exactos del código**:
  - `src/Opportunities.elm:211-222` (`blank`): hoy fija `proposed = True`; al iniciar `Add` debe inicializar `proposed = (user /= UserOne)` (o recibir `User` en `Opportunities.update` / inicializar según `user`).
  - `src/Opportunities.elm:1337-1355`: eliminar `<small>Valor sugerido; no es una comisión confirmada.</small>` dejando la etiqueta «Por validar».
  - `src/Pending.elm:1756` (alta rápida de oportunidad desde pendiente) y `src/DeepWork.elm:804` (alta rápida desde Trabajo Profundo): alinear el valor inicial de `proposed` según el `User` activo (`UserOne` → `False`, `UserTwo` → `True`).
  - `src/BoardStore.elm:751-762` (`saveOpportunity` rama `New`): revisar si el backend debe garantizar coherencia al crear (p. ej. si crea `UserTwo` / Dot, asegurar `proposed = True`; si crea `UserOne` / Rolo, respetar el valor del formulario que ya parte en `False`, o fijarlo explícitamente según acuerde Rolo).
  - `src/BoardApi.elm:487` (`opportunityInput`): hoy usa `optionalField "propuesta" False Decode.bool`; como la API siempre actúa como Dot (`UserTwo`), cambiar el valor por defecto/aplicado a `True` y actualizar `docs/API_LLM.md` si cambia la documentación del campo.
- **Comprobación de etapa**: verificar compilación (`lamdera make`) y continuar a la Etapa 3; la prueba interactiva de altas como Rolo (borde sólido) y como Dot (borde punteado) se valida junto con las Etapas 1 y 3 en la **Revisión 1**.

---

## Etapa 3 · Rediseño visual compacto orientado a texto, Iosevka y mapa XY dinámico

- **Objetivo**: pasar de tarjetas web amplias a una interfaz densa, compacta y tipo texto (inspirada en Emacs), con tipografía monoespaciada (**Iosevka** con fallback monoespaciado) para la interfaz y fuente proporcional para notas/campos de texto largo, y un mapa 5×5 que solo crece en los cuadrantes/filas que acumulan múltiples elementos.
- **Puntos exactos del código**:
  - `head.html` y `src/styles.css`: definir pila tipográfica monoespaciada (`"Iosevka", "Iosevka Term", ui-monospace, SFMono-Regular, Menlo, Consolas, monospace` — si se carga webfont o se usa fuente local instalada en el equipo de Rolo, preferir fuente local sin dependencias externas de red y confirmar con Rolo cómo la tiene instalada). Definir una clase utilitaria (p. ej. `.font-prose`) con fuente proporcional para `<textarea>`, bloques de notas y textos largos.
  - `src/styles.css` + vistas (`src/Frontend.elm`, `src/Dashboard.elm`, `src/Pending.elm`, `src/Processes.elm`, `src/Opportunities.elm`, `src/DeepWork.elm`): reducir paddings, márgenes, radios decorativos y altura de encabezados/renglones; ajustar `html { font-size }` si conviene para densidad tipo Emacs sin romper legibilidad ni zoom; conservar los tres modos de apariencia (`Sistema`, `Claro`, `Oscuro`) y los matices semánticos por sección.
  - **Mapa XY 5×5 compacto** (`src/Opportunities.elm:953-1080`):
    - Hoy `rowSize` (`Opportunities.elm:1012-1018`) calcula el máximo de elementos entre las 5 filas y aplica la misma altura mínima de `96px` a todas las filas (`480px+`).
    - Cambiar la cuadrícula 5×5 a una tabla/grid CSS donde cada celda `(x, z)` sea un contenedor real (no `position: absolute` sobre filas rígidas de igual altura): cada fila parte con altura mínima de un elemento y crece dinámicamente solo según el cuadrante con más elementos dentro de esa fila (y conservando arrastre o movimiento de celdas/teclado sin perder `x`, `z`, `y`/color ni la selección para filtrar).
    - Verificar qué pasa con `dx`/`dy` (desplazamiento fino): si la cuadrícula pasa a celdas apiladas compactas, `dx`/`dy` puede conservarse en `Domain` para compatibilidad de respaldo/Evergreen sin forzar posicionamiento absoluto disperso.
- **Revisión 1 con Rolo**: compilar, regenerar CSS (`npm run build:css`) y correr `seguimiento-dev` para validar juntas las Etapas 1–3 (reemplazo desde respaldo, altas Rolo/Dot, densidad Iosevka, modos claro/oscuro y mapa 5×5), y en esa misma revisión acordar conflictos de atajos de navegador y si se autoriza JS mínimo para la Etapa 4.

---

## Etapa 4 · Navegación y atajos de teclado estilo Emacs

- **Objetivo**: operar el tablero por teclado al estilo Emacs/Org-mode, unificando los atajos existentes (`public/keyboard.js`).
- **Auditoría previa obligatoria (antes de programar)**:
  - Revisar junto con Rolo en su navegador habitual qué combinaciones reserva el navegador y no permite interceptar con `preventDefault()` (en Chrome/Firefox en Linux, `Ctrl+n` suele abrir nueva ventana y `Ctrl+t` nueva pestaña, mientras `Ctrl+p`, `Ctrl+f`, `Ctrl+b`, `Ctrl+o`, `Ctrl+k`, `Ctrl+e`, `Ctrl+a` sí suelen interceptarse o variar según navegador/PWA). Acordar alternativas si alguna está bloqueada (p. ej. `n`/`p` sin Ctrl fuera de inputs, o modo app/PWA).
  - Revisar la edición de texto (`Ctrl+a` inicio, `Ctrl+e` fin, `Ctrl+k` borrar hasta fin de línea): en Linux/GTK o Chromium con tema de teclas Emacs del sistema esto puede funcionar de forma nativa; en Elm puro no existe API directa para `selectionStart`/`setSelectionRange`. Si se necesita JavaScript para emular `Ctrl+a`/`Ctrl+e`/`Ctrl+k` dentro de `<input>`/`<textarea>`, **explicarlo y pedir autorización explícita a Rolo antes de escribir JS** (regla de `AGENTS.md`).
- **Implementación en Elm**:
  - Estado de foco/cursor de navegación en `src/Dashboard.elm` (sección enfocada) y en las vistas de listas (`src/Pending.elm`, `src/DeepWork.elm`, `src/Processes.elm`, `src/Opportunities.elm`), con indicador visual claro del elemento/sección enfocado.
  - Atajos de sección (solo fuera de inputs/textareas/selects/diálogos): `n` (siguiente sección), `p` (sección anterior), `Tab` (desplegar/plegar la sección enfocada).
  - Atajos dentro de sección: `Ctrl+n`/`Ctrl+p` (mover selección entre pendientes o trabajos), `Ctrl+f`/`Ctrl+b` (cambiar de columna), `Ctrl+o` (insertar nuevo pendiente), `Enter` (editar tarea enfocada), secuencia de dos teclas `Ctrl+c` seguido de `Ctrl+c` (completar tarea enfocada, con estado temporal en el modelo Elm y limpieza al pulsar otra tecla o `Escape`).
  - Actualizar o simplificar `public/keyboard.js` para evitar choques entre el antiguo `Ctrl+o` (añadir oportunidad) / `Ctrl+a` (añadir pendiente) y el nuevo esquema Emacs.
- **Validación con Rolo**: probar en `seguimiento-dev` el flujo completo solo con teclado (navegar secciones, abrir/cerrar, recorrer columnas/tareas, crear, editar, completar y escribir en campos sin interferencias).

---

## Etapa 5 · Procesos simplificados, plantillas editables y filtrado unificado

- **Objetivo**: convertir `Nueva OTI` y `Entregas` en plantillas editables (fuera de código en duro), simplificar la sección «Procesos» a una lista compacta con avance `(completadas/total)` y filtro unificado, y generar automáticamente los pendientes vinculados con aprobación normal y dependencias automáticas al crear un proceso.
- **Diseño técnico base (a confirmar detalles finos al arrancar la etapa)**:
  - **Modelo de dominio (`src/Domain.elm`)**:
    - Retirar el tipo cerrado `ProcessKind = NewOti | Deliveries` y la función en duro `tasks : ProcessKind -> List Task`.
    - Introducir plantillas persistidas en `Board`, p. ej. `processTemplates : Dict String ProcessTemplate` donde cada `ProcessTemplate` tiene `id`, `name`, `tasks : List TemplateTask`, `version`, `updatedAt`; cada `TemplateTask` define `id`, `title`, `owner : Owner` (o lista si un paso genera varias tareas por responsable) y `requires : List String` (IDs de otros pasos dentro de la misma plantilla que representan la secuencia/dependencias).
    - Simplificar `Process`: referencia a `templateId` + `templateName` (instantánea del nombre al crear, para que editar o borrar una plantilla no rompa procesos existentes), `client`, `startDate`, `context`, `status` (`ActiveProcess | CompletedProcess`), `version`, `createdAt`, `updatedAt`. El avance `(completadas/total)` se calcula dinámicamente sobre los registros vinculados al proceso (pendientes activos/completados no descartados + trabajos abiertos/terminados no borrados con ese proceso).
    - Extender `ActivityFilter` en `src/Domain.elm`: añadir `ProcessFilter String` junto a `AllActivities`, `OpportunityFilter String` y `UnlinkedPending`.
  - **Reglas de negocio (`src/BoardStore.elm`)**:
    - CRUD de plantillas (`SaveProcessTemplate`, `DeleteProcessTemplate` solo cuando corresponda/Rolo, validando títulos no vacíos, responsables válidos y secuencia sin ciclos ni autorreferencias).
    - Al ejecutar `CreateProcess` con una plantilla: crear el proceso y, en la misma transacción atómica, generar los pendientes vinculados (`WorkPlan.ProcessLink processId` / `origin = ProcessTask processId templateTaskId`) asignados a sus responsables con `initialApproval actor owner` (flujo normal Rolo/Dot) y crear automáticamente las aristas en `board.activity.requirements` traduciendo la secuencia de la plantilla a los IDs reales recién generados.
    - Editar una plantilla afecta únicamente a **nuevos** procesos creados después; los procesos existentes conservan sus pendientes ya generados.
    - Solo Rolo puede completar un proceso, y solo si no quedan pendientes o trabajos vinculados sin finalizar. Solo Rolo puede borrar definitivamente un proceso desde Completados: tras confirmar, se eliminan también los pendientes completados o descartados y los trabajos terminados o borrados que sigan vinculados. No hay descarte de procesos.
  - **Interfaz**:
    - `src/Processes.elm`: reemplazar las tarjetas desplegables con tabla de pasos por un listado compacto ordenado por fecha de creación/inicio (`startDate` / `createdAt`), mostrando cliente, tipo/plantilla, avance `(completadas/total)`, selección para activar `ProcessFilter`, botón de completar y borrar, más botones para «+ Nuevo proceso» y «Plantillas de proceso» (crear/editar plantillas).
    - Hoja/formulario de plantillas de proceso: reutilizar al máximo las funciones y patrones visuales de `src/Pending.elm` (listado editable de tareas, selector de responsable `Rolo`/`Dot`/`Otros`, orden/secuencia y dependencias entre tareas de la plantilla).
    - `src/Dashboard.elm`, `src/Pending.elm`, `src/DeepWork.elm`: conectar `ProcessFilter String` igual que `OpportunityFilter String` (barra de filtro superior con nombre del proceso y «Quitar filtros», filtrado de Pendientes y atenuación/filtrado de Trabajo Profundo, preselección del proceso al añadir pendientes o trabajos, y `Dashboard.reconcile` limpiando el filtro si el proceso se borra).
  - **Respaldo y API**:
    - `src/Backup.elm`: exportar formato v8 con `process_templates` y procesos simplificados, y admitir respaldos v1–v7. La importación asigna `NewOti`/`Deliveries` a las dos plantillas editables iniciales (`Nueva OTI` y `Entregas`) y conserva los procesos y vínculos ya presentes, salvo el detalle interno antiguo descrito al final.
    - `src/BoardApi.elm` y `docs/API_LLM.md`: adaptar lectura y creación de procesos para trabajar con plantillas editables (`templateId` o nombre) y reflejar el avance real `(completadas/total)`.
- **Comprobación de etapa**: verificar compilación (`lamdera make`). La **Revisión 3** con Rolo queda limitada a desarrollo local: importación v7 → v8, edición de plantillas, generación automática con dependencias y filtro por proceso, con datos ficticios.

---

## Etapa 6 · Migración Evergreen y promoción controlada

- **Objetivo**: preparar el salto limpio de `dev` → `main` (producción local) → Lamdera nube (producción estable) una vez que Rolo haya aprobado todas las etapas en `seguimiento-dev`.
- **Pasos clave**:
  - Consultar `https://seguimiento.lamdera.app/_i` para confirmar la versión Evergreen publicada antes de generar la migración.
  - Preparar la migración Evergreen (`V6 → V7` o la versión correspondiente), con las plantillas iniciales editables `Nueva OTI` y `Entregas`. La V7 conserva los registros y sesiones, con la excepción del detalle interno antiguo indicada abajo.
  - Ejecutar `lamdera check` y registrar resultado (o bloqueo de `lamdera login` si aplica).
  - Documentar cambios en `README.md`, `AGENTS.md` y `docs/API_LLM.md`.
  - Procedimiento de promoción a producción local (ejecutado con autorización de Rolo): descargar respaldo JSON desde `:8000` + detener servidor + `npm run backup` → fusionar en `main` → arrancar nueva versión e importar el respaldo JSON si cambiaron tipos persistidos → validar en uso real → finalmente desplegar a Lamdera nube solo cuando Rolo lo confirme.

### Estado de la Revisión 3

Producción reporta V6 en `/_i`. Compilaron Frontend, Backend, RPC y la migración V6→V7; el CSS generado coincide con el del worktree. `lamdera check --force` pasó Evergreen y configuración en una copia temporal, pero no verifica la conservación de datos.

**Límite aceptado por Rolo:** la [migración Evergreen V6→V7](../../src/Evergreen/Migrate/V7.elm#L346) y la [importación de JSON antiguo](../../src/Backup.elm#L800) omiten el detalle guardado dentro de los [procesos antiguos](../../src/Evergreen/V6/Domain.elm#L155): cumplimiento por responsable, aplicabilidad, revisiones, evidencia, notas, cierre personal y resumen anterior. No convierten esos pasos en pendientes nuevos. Los pendientes y trabajos que ya existían como registros independientes conservan su vínculo si está presente en el origen.

Rolo confirmó que realizó la validación interactiva de la Revisión 3 en la sesión anterior y que el recorrido funcionó bien a su parecer. La revisión local está cerrada; Evergreen y la promoción siguen en pausa.
