# PLAN

Archivos relacionados: [Intención](INTENT.md) · [Historial del plan](docs/PLAN_LOG.md) · [Guía técnica Ronda 3](docs/plan_context/ronda-3-mapa-personal-dot-api.md) · [Instructivo de Dot](docs/DOT_INSTRUCTIVO.md)
Trabajar en `../seguimiento-dev` (rama de desarrollo), deteniendo producción local antes de arrancar `lamdera live` por el puerto fijo `8001`, sin commitear `src/Env.elm` ni `seguimiento-data.json` y sin crear suites de pruebas automatizadas.

## Decisión cerrada sobre Box


## Etapa 8 · Credenciales API separadas para desarrollo local


## Etapa 9 · Modelo de dominio, agenda directa de Dot, reloj y respaldo v10


## Etapa 10 · Refactorización única de Oportunidades y responsabilidades


## Etapa 11 · Vistas de Pendientes, Trabajo Profundo y estilos

- [x] Añadir categoría `Personal` en los selectores de alta de `src/Pending.elm` y `src/DeepWork.elm`, e incorporar `.work-color-6`, `.work-color-7` y leyenda/marcas de Personal en `src/styles.css` y `src/DeepWork.elm` (context: docs/plan_context/ronda-3-mapa-personal-dot-api.md; done 2026-11-29 03:29 CST; sin commit).
- [x] Implementar `ActivityUi.activityTip` con relación (o «Sin relación») más bloqueos pendientes y conectarlo en `Pending.activeRow` y `DeepWork.workCard` separando la clase `.pending-waiting` del tooltip (context: docs/plan_context/ronda-3-mapa-personal-dot-api.md; done 2026-11-29 03:29 CST; sin commit).
- [x] Retirar «Propuestas de Dot» (`DeepWork.proposals`, `reviewPanel` y bloques propuestos) y mostrar el botón/insignia `!` de `Work.notice == DotChanged` tanto en `workCard` como en `blockCard` del calendario con acción `ConfirmWork` para Rolo (context: docs/plan_context/ronda-3-mapa-personal-dot-api.md; done 2026-11-29 03:29 CST; sin commit).
- [x] Agrandar ligeramente `.work-agenda-mark` en `src/styles.css` manteniendo la fila compacta y comprobar compilación de `src/Frontend.elm` y `npm run build:css` (context: docs/plan_context/ronda-3-mapa-personal-dot-api.md; done 2026-11-29 03:29 CST; sin commit).

## Etapa 12 · API HTTP completa para Dot y documentación

- [x] Actualizar `src/RPC.elm`, `src/BoardApi.elm`, `src/WorkApi.elm` y `src/WorkCodec.elm` para aceptar `categoria: "personal"`, exponer `avisoDot`, retirar `propuestas` y filtrar en `disponibilidad[].libres` las horas ya pasadas del día actual (UTC−06:00) usando `BackendModel.clock` (context: docs/plan_context/ronda-3-mapa-personal-dot-api.md; done 2026-11-29 03:32 CST; sin commit).
- [x] Sustituir `POST /_r/proponer-trabajo` por `POST /_r/gestionar-agenda` con operaciones directas atómicas sobre trabajos y citas (`crear-trabajo`, `crear-cita`, `editar`, `agendar`, `agendar-siguientes`, `mover`, `mover-fecha`, `desagendar`, `desagendar-todo`, `borrar`) con marca `!` (context: docs/plan_context/ronda-3-mapa-personal-dot-api.md; done 2026-11-29 03:32 CST; sin commit).
- [x] Añadir las rutas de escritura `POST /_r/editar-oportunidad`, `POST /_r/editar-pendiente`, `POST /_r/convertir-a-trabajo` y `POST /_r/convertir-a-pendiente` conservando IDs, versiones y campos omitidos con aviso `!` para Rolo (context: docs/plan_context/ronda-3-mapa-personal-dot-api.md; done 2026-11-29 03:32 CST; sin commit).
- [x] Actualizar `docs/API_LLM.md` y alinear `docs/DOT_INSTRUCTIVO.md` con las rutas y verificaciones finales, y comprobar compilación completa de `Frontend`, `Backend` y `RPC` (context: docs/plan_context/ronda-3-mapa-personal-dot-api.md; done 2026-11-29 03:32 CST; sin commit).

## Etapa 13 · Verificación integral en desarrollo, Evergreen único y revisión

- [x] Ejecutar en `../seguimiento-dev` el smoke test HTTP con `scripts/setup-dev-api.mjs` validando disponibilidad filtrada, ediciones parciales, conversiones pendiente ↔ trabajo y agenda directa de trabajos/citas con `avisoDot`, limpiando después `src/Env.elm` con `--clear` (context: docs/plan_context/ronda-3-mapa-personal-dot-api.md; done 2026-11-29 19:42 CST; sin commit).
- [x] Verificar visualmente con Playwright (WSL Chromium, modos claro y oscuro) el mapa en 4 estados, categoría Personal, leyendas, Guardar superior, `!` en Por validar, tooltips con vínculo, ausencia de «Propuestas de Dot», `!` de Dot en fila y calendario y círculos `.work-agenda-mark` (context: docs/plan_context/ronda-3-mapa-personal-dot-api.md; done 2026-11-29 19:42 CST; sin commit).
- [ ] Revisión con Rolo en `../seguimiento-dev` antes de integrar a `main` (context: docs/plan_context/ronda-3-mapa-personal-dot-api.md).
- [ ] Para promoción a nube, consultar `/_i`, preparar una sola migración Evergreen desde la versión publicada (conservando Ventex/Contratista, descartando `proposals` legadas e inicializando `clock = Nothing`), verificar `lamdera check` en copia desechable y actualizar `README.md` sin commits ni despliegue (context: docs/plan_context/ronda-3-mapa-personal-dot-api.md).
