# Tablero, agenda y requisitos — próxima ronda

Estado: Rolo aprobó los cinco pasos de implementación y pidió añadir a [PLAN.md](../../PLAN.md) la migración, la validación y el despliegue. Las decisiones de producto se registran aquí según las resuelva Rolo; no implementar una regla abierta. Este documento registra los acuerdos nuevos; [Trabajo Profundo](trabajo-profundo.md) y el [ADR del filtro](../adr/0003-filtro-y-tramos.md) describen el comportamiento anterior.

## Tablero y filtros

- Orden visual del acordeón: Trabajo Profundo, Procesos, Pendientes, Oportunidades y responsabilidades. No cambiar navegación ni qué sección se abre. El título del acordeón de pendientes es «Pendientes».
- En Activos, mostrar tres columnas: pendientes de Rolo, trabajos abiertos de Rolo y pendientes de Dot u Otros según el selector de la derecha. Distinguir trabajos agendados, sin agendar y parcialmente agendados. El calendario conserva su sección de ancho completo. La reorganización de la lista central no altera los horarios. No cambiar por esta distribución Box, Completados ni Descartados.
- Conservar la aprobación de altas de Dot donde aplique, las revisiones de cumplimiento y los controles existentes. En Descartados, mostrar una «X» accesible, «Borrar definitivamente», junto a Reactivar. Reutilizar la operación de borrado de descartados; reactivar y borrar son acciones distintas.
- Elegir una oportunidad o responsabilidad muestra solo sus pendientes y sus trabajos en la columna central. En el calendario los ajenos siguen visibles, atenuados; todas las reservas siguen contando. Al abrir un alta de pendiente o trabajo con ese filtro, incluida un alta desde una celda, queda preseleccionada la relación; se guarda con el registro. No cambiar relaciones de elementos existentes ni aplicar este valor a la API.
- «Sin vínculo» muestra solo pendientes sin oportunidad, responsabilidad ni proceso. Usar `Domain.pendingLink`, que reconoce tanto la relación elegida como el origen en una actividad de proceso. Este modo no filtra los trabajos ni preselecciona una relación al crear.
- Con cualquier filtro activo, no permitir reordenar por arrastre ni con «Mover posiciones» del formulario. «Quitar filtros» restaura el orden manual. La restricción es para el orden de las listas, no para mover reservas del calendario.

## Conversión y requisitos

Los requisitos identifican al registro (pendiente o trabajo) por su ID, no por su título. Al convertirlo, el backend redirige las referencias al registro de destino en la misma operación. Renombrar una actividad no rompe los vínculos, y dos actividades con el mismo título siguen siendo distintas.

- Convertir es cambiar de tipo, no copiar, completar ni descartar. Usar zonas explícitas de destino «Convertir en trabajo» y «Convertir en pendiente». Validar y guardar juntos el alta del destino, el retiro del origen y la conservación de las referencias; cancelar o fallar deja el original intacto. Una conversión de pendiente a trabajo no agenda bloques.
- El trabajo hereda la oportunidad, responsabilidad o proceso del pendiente. Si no tiene relación, pedirla antes de guardar. Si el pendiente venía de una actividad de proceso, conservar la referencia exacta: «Terminar trabajo» completa esa actividad; agendar o realizar un bloque no la completa. Volver a pendiente conserva ese origen cuando exista.
- Al convertir un trabajo en pendiente de Rolo, quitar también todos sus bloques del calendario, incluidos los pasados, y liberar reservas futuras. No dejarlo en la lista de trabajos ni en Completados. Los requisitos propios y las referencias de las actividades que lo requieren deben sobrevivir a ambas conversiones.
- Los requisitos son opcionales. Se añaden o quitan en el formulario. Con una oportunidad o responsabilidad seleccionada, soltar A sobre la tarjeta B añade B como requisito de A; A vuelve a su sitio, conserva los demás requisitos y no se convierte ni reordena. Funciona entre pendientes y trabajos. Las zonas de conversión son distintas del destino sobre una tarjeta. `Sin vínculo` no habilita este gesto.
- Mostrar «Bloqueado» y los nombres de los requisitos que faltan. Para ayudar a priorizar, indicar qué actividades esperan al pendiente o trabajo. No aceptar autorreferencias, duplicados ni cadenas circulares; no aceptar referencias inexistentes. Los permisos para pendientes y las propuestas de Dot se mantienen; la ronda no concede nuevas escrituras por API.

## Agenda e historial

- «Agendar» en la lista central pregunta cuántos bloques de 30 minutos colocar. Empieza en la siguiente media hora respecto del reloj de servidor en la hora de Rolo y toma los primeros horarios libres en orden cronológico. Puede repartir los bloques entre huecos y días. Respeta la jornada, la comida, los bloqueos y las reservas del tablero completo. Ejemplo: si caben dos antes de la comida y se piden tres, tomar dos allí y el siguiente libre después de la comida.
- Un trabajo con requisitos sin completar sigue bloqueado aunque ya tenga reserva. Puede agendarse después del final del requisito si este ya tiene horario; si no tiene horario, debe esperar a que se agende o complete. Si un requisito es un pendiente, no tiene horario propio. Comprobar esta regla en agendado rápido y manual, al mover bloques y al confirmar propuestas, no solo en la interfaz.
- Al pulsar una celda libre para crear un trabajo, reutilizar «Bloques previstos», con 1 por defecto. La colocación manual empieza en esa celda, toma los bloques consecutivos que quepan y deja los restantes por agendar. No confundir con la búsqueda entre huecos de «Agendar».
- Al completar un trabajo, conservar en su horario cada bloque ya empezado y liberar los futuros. Ejemplo: si se completa a las 11:00, queda el de las 9:00 y se libera el de las 16:00. Mostrar el historial completado con sombreado y una indicación de estado distinta del pasado o del filtro. No llevar conteo de minutos trabajados. Si el trabajo nunca se agendó, aparece en Completados pero no en el calendario.
- «Borrar permanentemente» en Completados elimina el trabajo y todas sus apariciones en el calendario, sin dejar otra copia del historial en el tablero. El cierre y el borrado definitivo no son lo mismo.
- En la cuadrícula, horas en punto con línea continua y medias horas con línea punteada tenue, sin cambiar las celdas de 30 minutos. En el contenido abierto de Trabajo Profundo, quitar el título interno y el subtítulo; poner el contador dinámico de trabajos abiertos en el renglón de «Nuevo trabajo».

## Borrado de un requisito (acordado)

Si el registro que se quiere borrar definitivamente todavía es requisito, mostrar por nombre las actividades que dependen de él. Solo tras confirmar, eliminar el registro y quitarlo de todos sus dependientes en la misma operación. Cancelar conserva el registro y los vínculos. No exigir que el usuario los retire uno por uno.

## Reglas acordadas para reservas, alcance y cantidad

- Un requisito incompleto con bloques todavía sin horario impide agendar el dependiente. Si todos sus bloques tienen horario, el dependiente puede reservarse a partir del final del último. Si ya se completó, no impone una espera.
- Si mover, cancelar o reabrir un requisito invalida reservas de actividades dependientes, mostrar cuáles se liberarían antes de guardar. Confirmar aplica el cambio y devuelve solo los bloques en conflicto a «Por agendar»; cancelar mantiene todos los horarios y el requisito como estaban.
- El formulario sí puede añadir requisitos de otra oportunidad o responsabilidad. El arrastre sigue limitado a las tarjetas visibles con una oportunidad o responsabilidad seleccionada.
- «Agendar» ofrece por defecto el número de bloques aún por agendar y permite elegir desde uno hasta ese número. Con cinco previstos y dos reservados, permite de uno a tres: no añade bloques a la estimación ni mueve los dos reservados. Si no queda ninguno, no hay bloques que agendar.

## Puntos de integración y comprobación

- `Domain.elm` y `BoardStore.elm` coordinan las referencias entre pendientes y trabajos, las conversiones, los vínculos de proceso y la validación de cada cambio. `WorkPlan.elm` y `WorkDate.elm` concentran las transiciones de bloques y el cálculo de horarios; `WorkPlan.isFree` ya tiene en cuenta comida, bloqueos, reservas y propuestas.
- `Dashboard.elm` comparte el filtro y coordina las zonas de arrastre; `Pending.elm` y `DeepWork.elm` conservan sus formularios y acciones. `Calendar.elm` y `src/styles.css` controlan la cuadrícula. Hoy Pendientes oculta los ajenos, Trabajo Profundo los atenúa, y el alta desde celda fija `count = 1`; son puntos de cambio, no funcionalidades nuevas independientes.
- Revisar `Backup.elm` y `WorkCodec.elm`: respaldo actual v6 y formato compartido con la API. Elegir la base Evergreen según la versión publicada cuando corresponda; la migración V4→V5 del repositorio no cambia el backend. Conservar los datos anteriores, incluidos orden, relaciones, estados, propuestas y bloques visibles; no reconstruir horarios que versiones previas ya eliminaron.
- Verificar por compilación local y revisión de código: conversión en ambos sentidos, vínculo exacto de proceso, referencias sin ciclos, aprobación de Dot, filtros y orden, agendado entre huecos, cierre con bloques pasados y futuros, borrado del historial y compatibilidad de respaldos. Usar datos ficticios en una copia aislada, sin crear ni ejecutar tests. El despliegue es una fase posterior: requiere validar la versión candidata con `lamdera check`, verificar un respaldo recuperable de producción y confirmar la publicación con Rolo. Después, cotejar la versión en `/_i` y revisar los datos en modo de lectura.
