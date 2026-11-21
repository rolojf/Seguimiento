# PLAN

V6 sigue en revisión local: C1–C5 y las comprobaciones locales se completaron; el paso 6 sigue abierto. `lamdera check` falla al consultar producción (HTTP 525/500) antes de verificar autenticación.
[Acuerdos](docs/plan_context/tablero-agenda-requisitos.md) · [Candidata y mapeo](docs/plan_context/candidata-v6.md) · [Intención](INTENT.md) · [Historial](docs/PLAN_LOG.md)
Compilar y revisar cada grupo localmente con datos ficticios, sin crear ni ejecutar tests. La publicación queda reservada al paso 6 y requiere confirmación de Rolo.

## Correcciones V6 antes de la entrega

- [x] C1 · Permisos (`BoardStore.apply`, `ActivityUi`): si reabrir un pendiente libera reservas, Dot no puede confirmar el cambio ni modificar el tablero por esa vía; solo Rolo puede confirmar el impacto exacto. Comprobar ambos usuarios, cancelación y revisión obsoleta. (done 2026-11-20 12:04 CST; sin commit)
- [x] C2 · Historial (`WorkPlan.Finish`, `DeepWork`, `WorkCodec`): conservar en su horario los bloques empezados sin marcarlos realizados automáticamente; distinguirlos de los realizados por Rolo en calendario, listado, API y respaldo. Liberar futuros y mantener el cierre sin agenda. (done 2026-11-20 12:14 CST; sin commit)
- [x] C3 · Origen de proceso (`Domain.linkedWork`, `BoardStore`, `WorkPlan.Reactivate`): garantizar un solo registro activo por proceso, actividad y responsable al borrar un trabajo de forma recuperable, reenviar la actividad a Pendientes e intentar reactivarlo; un conflicto no cambia el cumplimiento ni afecta a otros responsables. (done 2026-11-20 12:20 CST; sin commit)
- [x] C4 · Restauración (`Backend.ApplyImport`, `Backup`): comprobar mediante «Importar respaldo» que las revisiones v7 de tablero y orden (p. ej., 18/11) no se degradan a 1/1 en un tablero nuevo; en un receptor vaciado tampoco deben retroceder sus contadores ni volver a aceptarse operaciones obsoletas. Conservar importaciones anteriores. (done 2026-11-20 12:25 CST; sin commit)
- [x] C5 · Agenda manual (`DeepWork.Choose`, `WholeWork`): permitir elegir la celda inicial de un trabajo existente sin agenda y colocar solo los bloques consecutivos que quepan; mantener por separado «Agendar» entre huecos y el alta desde celda, respetando requisitos y reservas. (done 2026-11-20 12:33 CST; sin commit)

### Comprobaciones para volver a revisión

- [x] Comparar el arranque frío de V5 y de la candidata con la misma configuración en copias aisladas y puertos libres; registrar si hay recargas y errores de enlace. «Address in use» es una pista, no una causa demostrada. (done 2026-11-20 13:41 CST; sin commit)
- [x] Tras C2 y con arranque estable, verificar día/semana y mes/año con un bloque realizado, uno empezado sin marcar y uno futuro; comprobar sus estados al terminar y que el borrado definitivo retire todo el historial de ese trabajo. (done 2026-11-20 13:41 CST; sin commit)
- [x] Compilar Frontend, Backend y RPC; si cambian tipos persistentes, revisar la migración V5→V6 y el recorrido de respaldo/restauración. Contrastar cada corrección con datos ficticios y documentar resultados y bloqueos antes del paso 6. (done 2026-11-20 13:41 CST; sin commit)

### Ajustes de interfaz independientes de las reglas (primera implementación)

- [x] Marcar horas con líneas continuas y medias horas con líneas punteadas tenues; conservar las celdas seleccionables de 30 minutos. (done 2026-11-20 07:46 CST; sin commit)
- [x] Quitar el título interno y el subtítulo de Trabajo Profundo y mover el contador de trabajos abiertos al renglón de «Nuevo trabajo»; conservar el encabezado del acordeón. (done 2026-11-20 07:46 CST; sin commit)

## 6. Validar la entrega, desplegar y comprobar producción

- [ ] Tras cerrar C1–C5 y sus comprobaciones, ejecutar `lamdera check` completo sobre la candidata revisada; no avanzar si falta autenticación, falla la validación o hay pérdida de datos sin explicar.
- [ ] Antes de publicar, verificar un respaldo recuperable de producción y documentar cómo recuperar el servicio si falla la migración; los respaldos locales no cubren la nube.
- [ ] Presentar a Rolo la versión de origen y destino, los resultados y el procedimiento de recuperación; confirmar el despliegue del commit validado antes de publicarlo en Lamdera.
- [ ] Tras publicar, verificar la versión esperada en `/_i` y revisar en modo de lectura el tablero, sus relaciones y el calendario; registrar el resultado en `INTENT.md` o activar el procedimiento de recuperación si hay discrepancias.
