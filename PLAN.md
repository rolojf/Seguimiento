# PLAN

Archivos relacionados: [Intención](INTENT.md) · [Historial del plan](docs/PLAN_LOG.md) · [Hoja de ruta técnica](docs/plan_context/hoja-de-ruta-2026-11.md)
Trabajar en `../seguimiento-dev` (deteniendo antes producción local por el puerto fijo `8001` de Lamdera), sin crear suites de pruebas automatizadas: validar con el compilador en cada etapa y pausar para revisión de Rolo únicamente en los 3 puntos marcados.

## Etapa 1 · Reemplazar el tablero desde un respaldo

- [ ] Habilitar «Importar respaldo» sobre tableros con datos y validar el archivo JSON completo con `Backup.decode` antes de confirmar, rechazando archivos inválidos o mayores a 5 MB sin tocar el tablero (`src/Frontend.elm`, `src/Backup.elm`) (context: docs/plan_context/hoja-de-ruta-2026-11.md).
- [ ] Añadir diálogo de confirmación explícita en frontend mostrando el resumen del respaldo y advirtiendo que se reemplazarán todos los registros actuales y se retirarán los ausentes del JSON; cancelar deja el tablero intacto (`src/Frontend.elm`, `src/Types.elm`) (context: docs/plan_context/hoja-de-ruta-2026-11.md).
- [ ] Actualizar `Backend.ApplyImport` para reemplazar `board` y `archive` en una sola operación atómica aun en tableros no vacíos, conservando `revision`, `pendingOrderRevision` y `nextId` monótonos y notificando a clientes autenticados (`src/Backend.elm`) (context: docs/plan_context/hoja-de-ruta-2026-11.md).
- [ ] Verificar compilación de Frontend, Backend y RPC tras la Etapa 1 y continuar sin pausa a la Etapa 2 (context: docs/plan_context/hoja-de-ruta-2026-11.md).

## Etapa 2 · Validación por defecto en Oportunidades y Responsabilidades

- [ ] Retirar el subtítulo «Valor sugerido; no es una comisión confirmada.» del formulario de oportunidades conservando la casilla «Por validar» (`src/Opportunities.elm`) (context: docs/plan_context/hoja-de-ruta-2026-11.md).
- [ ] Inicializar `proposed = False` por defecto cuando crea Rolo y `proposed = True` cuando crea Dot en mapa, alta rápida desde pendientes y trabajo profundo, reforzando la regla en backend y API (`src/Opportunities.elm`, `src/Pending.elm`, `src/DeepWork.elm`, `src/BoardStore.elm`, `src/BoardApi.elm`) (context: docs/plan_context/hoja-de-ruta-2026-11.md).
- [ ] Verificar compilación de Frontend, Backend y RPC tras la Etapa 2 y continuar sin pausa a la Etapa 3 (context: docs/plan_context/hoja-de-ruta-2026-11.md).

## Etapa 3 · Rediseño compacto orientado a texto, Iosevka y mapa XY dinámico

- [ ] Definir tipografía monoespaciada con preferencia por Iosevka en la interfaz y tipografía proporcional para notas y cuadros de texto largo, manteniendo los modos claro, oscuro y sistema (`src/styles.css`, `head.html`) (context: docs/plan_context/hoja-de-ruta-2026-11.md).
- [ ] Compactar el diseño visual y espaciado de cabecera, acordeón y secciones para lograr densidad orientada a texto estilo Emacs (`src/styles.css`, `src/Frontend.elm`, `src/Dashboard.elm`, `src/Pending.elm`, `src/Processes.elm`, `src/DeepWork.elm`) (context: docs/plan_context/hoja-de-ruta-2026-11.md).
- [ ] Rediseñar el gráfico XY 5×5 de Oportunidades y Responsabilidades para que cada cuadrante/fila parta del espacio mínimo de un elemento y se amplíe solo al agregar varias oportunidades, conservando colores por cercanía, selección y movimiento (`src/Opportunities.elm`, `src/styles.css`) (context: docs/plan_context/hoja-de-ruta-2026-11.md).
- [ ] [Revisión 1 con Rolo] Compilar, regenerar CSS y correr `../seguimiento-dev` para validar juntas las Etapas 1–3 (reemplazo desde respaldo, altas Rolo/Dot, densidad Iosevka y mapa XY) y acordar en la misma revisión conflictos de atajos del navegador y si se autoriza JS mínimo para edición de texto en la Etapa 4 (context: docs/plan_context/hoja-de-ruta-2026-11.md).

## Etapa 4 · Navegación y atajos de teclado estilo Emacs

- [ ] Implementar en Elm la navegación entre secciones con `n`/`p` y despliegue/plegado con `Tab` sobre la sección enfocada, sin interferir cuando el foco está en campos de texto o diálogos (`src/Dashboard.elm`) (context: docs/plan_context/hoja-de-ruta-2026-11.md).
- [ ] Implementar en Elm la navegación y acciones dentro de sección (`Ctrl+n`/`Ctrl+p` entre ítems, `Ctrl+f`/`Ctrl+b` entre columnas, `Ctrl+o` insertar pendiente, `Enter` editar, `Ctrl+c Ctrl+c` completar, aplicando alternativas acordadas en Revisión 1 si el navegador reserva alguna) y realinear `public/keyboard.js` sin conflictos (`src/Pending.elm`, `src/DeepWork.elm`, `src/Processes.elm`, `src/Opportunities.elm`, `public/keyboard.js`) (context: docs/plan_context/hoja-de-ruta-2026-11.md).
- [ ] Aplicar el manejo acordado en Revisión 1 para edición de texto (`Ctrl+a`, `Ctrl+e`, `Ctrl+k`) respetando la regla de evitar JS salvo autorización explícita de Rolo (context: docs/plan_context/hoja-de-ruta-2026-11.md).
- [ ] [Revisión 2 con Rolo] Compilar y correr `../seguimiento-dev` para validar la navegación por teclado completa (corte limpio sin cambios en `BackendModel`, opcionalmente promovible a producción local antes de iniciar las Etapas 5–6) (context: docs/plan_context/hoja-de-ruta-2026-11.md).

## Etapa 5 · Procesos simplificados, plantillas editables y filtrado unificado

- [ ] Definir en `src/Domain.elm` el modelo de plantillas editables (`ProcessTemplate`, pasos con responsable y secuencia) retirando `NewOti`/`Deliveries` en duro, y ampliar `ActivityFilter` con `ProcessFilter String` (context: docs/plan_context/hoja-de-ruta-2026-11.md).
- [ ] Implementar en `src/BoardStore.elm` la gestión de plantillas y la creación de procesos con generación automática de pendientes vinculados, flujo normal de aprobación Rolo/Dot y traducción de la secuencia a requisitos previos automáticos (context: docs/plan_context/hoja-de-ruta-2026-11.md).
- [ ] Simplificar `src/Processes.elm` a un listado ordenado por creación/inicio con avance `(completadas/total)`, selección para filtrar, completar y borrar (sin descartar ni tabla embebida de pasos) (context: docs/plan_context/hoja-de-ruta-2026-11.md).
- [ ] Conectar `ProcessFilter String` en `src/Dashboard.elm`, `src/Pending.elm` y `src/DeepWork.elm` para filtrar Pendientes y Trabajo Profundo al seleccionar un proceso y preseleccionarlo al crear nuevos elementos (context: docs/plan_context/hoja-de-ruta-2026-11.md).
- [ ] Crear la hoja/formulario para añadir y editar plantillas de procesos (listado de pendientes, responsable y secuencia) reutilizando al máximo la vista y lógica de pendientes (`src/Processes.elm`, `src/Pending.elm`) (context: docs/plan_context/hoja-de-ruta-2026-11.md).
- [ ] Actualizar `src/Backup.elm` (exportación v8 + importación retrocompatible v1–v7 poblando `Nueva OTI` y `Entregas` como plantillas editables iniciales) y adaptar `src/BoardApi.elm` y `docs/API_LLM.md` (context: docs/plan_context/hoja-de-ruta-2026-11.md).
- [ ] Verificar compilación de Frontend, Backend y RPC tras la Etapa 5 y continuar sin pausa a la Etapa 6 (context: docs/plan_context/hoja-de-ruta-2026-11.md).

## Etapa 6 · Migración Evergreen y promoción controlada

- [ ] Consultar `https://seguimiento.lamdera.app/_i`, preparar la migración Evergreen correspondiente conservando datos y convirtiendo `Nueva OTI` y `Entregas` en plantillas editables iniciales, y verificar `lamdera check` (context: docs/plan_context/hoja-de-ruta-2026-11.md).
- [ ] Actualizar `README.md`, `AGENTS.md` y documentación afectada con los cambios verificados y preparar el checklist de promoción (respaldo JSON + `npm run backup` → merge a `main` → producción local → despliegue a Lamdera nube) (context: docs/plan_context/hoja-de-ruta-2026-11.md).
- [ ] [Revisión 3 con Rolo] Correr `../seguimiento-dev` para validar juntas las Etapas 5–6 (importación de réplica v7 → v8, editor de plantillas, generación automática con dependencias, filtro por proceso y resultado de `lamdera check`) antes de autorizar la promoción a producción local y Lamdera nube (context: docs/plan_context/hoja-de-ruta-2026-11.md).
