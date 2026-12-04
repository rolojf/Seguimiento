# PLAN

Archivos relacionados: [Intención](INTENT.md) · [Historial del plan](docs/PLAN_LOG.md) · [Guía técnica Ronda 4](docs/plan_context/ronda-4-ux-calendario-pendientes.md) · [Instructivo de Dot](docs/DOT_INSTRUCTIVO.md)
Trabajar en `../seguimiento-dev` (rama nueva desde `main`), deteniendo producción local antes de arrancar `lamdera live` por el puerto fijo `8001`, sin commitear `src/Env.elm` ni `seguimiento-data*.json` y sin crear suites de pruebas automatizadas.

## Etapa 14 · Dominio y reglas puras (sin cambios destructivos en BackendModel)


## Etapa 15 · Componente reutilizable de selector filtrable de relaciones


## Etapa 16 · Notificaciones temporales globales (toast)

- [x] Implementar en `src/Dashboard.elm` y `src/styles.css` notificaciones temporales flotantes (toast con cierre automático en pocos segundos y botón `✕`) con mensajes descriptivos por acción (`changeLabel`), reutilizando `settle`, `notice` y `Time.every` sin alterar firmas de `Frontend.elm` (context: docs/plan_context/ronda-4-ux-calendario-pendientes.md). (done 2026-12-03 21:32 CST)

## Etapa 17 · Mejoras integrales en Pendientes y conversión/requisitos

- [x] Cambiar en `Pending.contentView` el `<label for=...>` del título por `<span>` para que un pendiente solo se complete al hacer clic en su casilla de verificación (context: docs/plan_context/ronda-4-ux-calendario-pendientes.md). (done 2026-12-03 21:34 CST)
- [x] Reubicar `locationButton` (Box) al lado derecho de cada fila en `Pending.activeRow` junto al botón `R/C` con estilo `.box-toggle-btn` de doble línea exterior en `src/styles.css` (context: docs/plan_context/ronda-4-ux-calendario-pendientes.md). (done 2026-12-03 21:34 CST)
- [x] Actualizar la vista «Completados» en `src/Pending.elm`: retirar el botón «Editar», añadir una `✕` rápida junto a la palomita para borrar una línea y sustituir el borrado del más antiguo por «Borrar todos los completados» con confirmación explícita vía `PurgeAllCompleted` (context: docs/plan_context/ronda-4-ux-calendario-pendientes.md). (done 2026-12-03 21:34 CST)
- [x] Implementar el formulario de «Nuevo trabajo» en línea dentro de `src/Pending.elm` (con modalidad, título, `RelationSelect` y bloques previstos, retirando el salto a Trabajo Profundo en `src/Dashboard.elm`) e integrar `RelationSelect` en `Pending.relationField` y `ActivityUi` (context: docs/plan_context/ronda-4-ux-calendario-pendientes.md). (done 2026-12-03 21:34 CST)

## Etapa 18 · Mejoras integrales en Trabajo Profundo y calendario

- [x] Ajustar la vista semanal del calendario a 5 días (`ayer`, `hoy` y 3 siguientes) en `src/Calendar.elm` y `src/DeepWork.elm`, aumentar ~20% la altura/separación vertical de celdas y bloques en `src/styles.css`, y retirar de `src/DeepWork.elm` las leyendas de «◷ sin marcar» / «Bloque empezado sin marcar realizado» (context: docs/plan_context/ronda-4-ux-calendario-pendientes.md). (done 2026-12-03 21:36 CST)
- [x] Añadir la opción «Editar trabajo»/«Editar cita» en `DeepWork.blockMenu` e impedir que un clic fuera del menú abierto dispare «Nueva actividad» mediante backdrop `.work-menu-backdrop` y guarda en `ClickSlot` (context: docs/plan_context/ronda-4-ux-calendario-pendientes.md). (done 2026-12-03 21:36 CST)
- [x] Dividir la cabecera superior de Trabajo Profundo en dos mitades (`.work-top-panels`): «Nuevo trabajo o cita» a la izquierda (integrando `RelationSelect` ahí y en `cellEditor`) y nuevo desplegable «Trabajos no agendados» a la derecha con arrastre al calendario reutilizando `StartDrag (WholeWork ...)` y `Drop slot`, comprobando compilación completa y `npm run build:css` (context: docs/plan_context/ronda-4-ux-calendario-pendientes.md). (done 2026-12-03 21:36 CST)

## Etapa 19 · Verificación integral en desarrollo, revisión con Rolo y Evergreen

- [x] Verificar visual e interactivamente en `../seguimiento-dev` con Playwright CLI (WSL Chromium, modos claro y oscuro) las 10 mejoras de la Ronda 4: selector filtrable por teclado (incluyendo foco diferido con `onAnimationFrame`), Completados y toasts, `Finish` marcando `Realized`, clic en texto sin completar, botón Box derecho de doble borde, calendario de 5 días +20% altura, Editar y cierre limpio del menú de bloque, Nuevo trabajo en línea en Pendientes y arrastre desde Trabajos no agendados (context: docs/plan_context/ronda-4-ux-calendario-pendientes.md; done 2026-12-04 00:00 CST).
- [x] Revisión con Rolo en `../seguimiento-dev` antes de integrar a `main` — Rolo autorizó corregir el foco de `RelationSelect` e integrar a `seguimiento-lamdera` (context: docs/plan_context/ronda-4-ux-calendario-pendientes.md; done 2026-12-04 00:00 CST).
- [ ] Para promoción a nube, consultar `/_i`, preparar migración Evergreen desde la versión publicada (`BackendModel` sin cambios destructivos), comprobar `lamdera check` con salida 0 en copia desechable y actualizar `README.md` sin commits ni despliegue (context: docs/plan_context/ronda-4-ux-calendario-pendientes.md).
