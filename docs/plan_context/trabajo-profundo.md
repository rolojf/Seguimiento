# Trabajo Profundo: acuerdos funcionales

Registro de la conversación iniciada el 29 de octubre de 2026. Estado: primera versión, ronda visual y ronda de cierre, continuidad, pasado y filtros implementadas en la copia local; sin despliegue. Esta última ronda compila y fue revisada con Playwright localmente, sin tests automatizados. Los resultados y límites de las comprobaciones se registran en el diseño implementado. Rolo pidió aclarar una pregunta a la vez antes de incorporarlo al plan. La separación entre trabajo y bloques con estados `PorAgendar`, `Agendado fecha/hora` y `Realizado fecha/hora` fue explicada y aceptada.

## Trabajo y relación

- Trabajo Profundo es la cuarta sección del acordeón del tablero. Solo contiene trabajos de Rolo; Dot colabora a través de propuestas.
- Cada trabajo pertenece a una sola oportunidad, responsabilidad o proceso. La relación es obligatoria desde su creación, incluso si todavía no tiene fecha.
- Un trabajo no nace de un pendiente. Ambos pueden compartir la misma oportunidad, responsabilidad o proceso y mantienen vidas independientes.
- Los pendientes pueden permanecer sin relación. En trabajos y pendientes, incorporar selección de un elemento existente y la posibilidad de crear una oportunidad relacionada; usar esas referencias para el filtro compartido de oportunidad o responsabilidad. La opción de no relacionar corresponde a pendientes, no a trabajos.
- Un trabajo tiene una cantidad prevista de bloques. Puede repartirse, aunque normalmente serán consecutivos. Se permite guardarlo en «Trabajos por agendar» sin bloques colocados en el calendario.

## Tiempo y disponibilidad

- Cada bloque reserva 30 minutos: 20 de trabajo y 10 de descanso. Los comienzos válidos son a los minutos `:00` y `:30`.
- Mostrar solamente de 07:00 a 23:00; el último comienzo posible es 22:30. La noche queda fuera de la agenda disponible y de su visualización.
- Mantener siempre las mismas fechas y horas civiles de Rolo, con referencia fija UTC−6 de Ciudad de México. Sin selector de zona ni desplazamientos por la ubicación del dispositivo o del cliente API.
- Partir del bloqueo de comida de 14:30 a 16:00. Sus cambios manuales afectan únicamente a la fecha seleccionada; los demás días mantienen su disponibilidad base.
- Permitir marcar con clic otros horarios o días completos como no disponibles, representados en gris. Los bloqueos manuales no se repiten en otras fechas.
- Si el horario o día contiene bloques agendados, Rolo debe reubicarlos antes de bloquearlo. No devolverlos automáticamente al listado ni moverlos automáticamente a otros horarios.

## Ventana móvil de días

La vista de varios días sustituye la semana fija de siete días por una ventana de **seis días consecutivos**: un día anterior, el día seleccionado y cuatro posteriores. El día seleccionado ocupa la segunda columna y es la fecha de referencia en la que se está planificando o editando, aunque no coincida con la fecha real de hoy.

Cada clic en la flecha derecha avanza esa referencia un día; cada clic en la izquierda la retrocede un día. La ventana completa se desplaza conservando la distribución `-1, 0, +1, +2, +3, +4`. No se alinea al inicio de una semana ni salta siete días. Incluye sábados y domingos y atraviesa los límites de mes y año.

Ejemplo: con viernes seleccionado se muestran jueves, viernes, sábado, domingo, lunes y martes. Al avanzar una vez quedan viernes, sábado seleccionado, domingo, lunes, martes y miércoles.

La fecha de referencia determina qué se muestra. Navegar no cambia las fechas de los bloques ni el reloj que determina si se pueden marcar realizados. La regla de «+» depende del último bloque del trabajo, no del reloj. Distinguir visualmente la fecha seleccionada de la fecha real de hoy cuando sean distintas. La vista de día sigue mostrando una fecha; mes y año conservan sus resúmenes de actividad realizada.

## Agendar y mover

Arrastrar un trabajo desde el listado hasta el horario de su primer bloque. A partir de ahí colocar sus bloques previstos pendientes de agendar, consecutivamente. Detenerse en el primer horario ocupado, bloqueado o al terminar el día. Los bloques que no se pudieron colocar siguen por agendar; el trabajo continúa en el listado con esa cantidad restante.

Ejemplo: un trabajo tiene cinco bloques por agendar. Si desde el punto elegido solo caben tres consecutivos, se colocan tres y el listado conserva dos. No saltar un hueco ocupado para seguir más tarde ni distribuir los restantes automáticamente en otro día.

Cada bloque agendado puede moverse arrastrando con el mouse. También se puede introducir una nueva fecha, especialmente para cambiar de semana; se coloca en el primer horario disponible de esa fecha. La respuesta cuando esa fecha esté llena se propone en el diseño técnico para evitar cambiar silenciosamente la fecha elegida.

## Regla final del botón «+»

Mostrar «+» únicamente en el último bloque cronológico de un trabajo todavía abierto, si no tiene bloques por agendar. Se puede ampliar aunque ese último bloque todavía sea futuro; no debe existir otro bloque del mismo trabajo posterior a él. La condición se calcula sobre el trabajo completo. Haber realizado el bloque no equivale a haber terminado el trabajo.

Corrección solicitada al no aparecer la opción en «Otra terea», de un solo bloque: se elimina la restricción anterior basada en el reloj real, que contaba el propio bloque futuro e impedía ampliarlo. En el menú compartido de un tramo, «Añadir bloque» actúa sobre el último renglón; el selector de hora se usa para mover o realizar un bloque individual y no oculta la ampliación.

Al pulsar «+», crear un bloque adicional del mismo trabajo. Colocarlo inmediatamente después del bloque original si ese horario está libre y pertenece al mismo día. En caso contrario, dejar el nuevo bloque por agendar y mostrar el trabajo en el listado.

Esta regla sustituye las ideas anteriores de buscar el siguiente hueco posterior y continuar en días siguientes. También sustituye la sugerencia de crear o reagendar un bloque automáticamente al agotarse la estimación: la ampliación ocurre mediante el botón. No mostrarlo en todos los bloques ni permitir añadir mientras ya haya bloques futuros o pendientes de agendar.

## Realización, cierre e historial

- Marcar un bloque realizado confirma que Rolo trabajó esos 20 minutos. No completa el trabajo ni una oportunidad, proceso o pendiente relacionado.
- Los bloques pasados sin marcar permanecen en su fecha para revisión o reprogramación; el paso del tiempo no los realiza ni los mueve.
- Solo Rolo puede marcar bloques realizados y terminar trabajos. Dot no dispone de esas operaciones, ni como propuestas de cumplimiento.
- «Terminar trabajo» (`Finish`) conserva los bloques realizados y retira todos los demás del trabajo: pasados sin realizar, futuros y por agendar. Se ejecuta sin confirmación adicional y sin acreditar cumplimiento de los bloques retirados. Su acceso está en el menú de acciones del tramo.
- Borrar un trabajo conserva su historial realizado. La visualización mensual/anual mantiene esa actividad.
- Impedir el borrado definitivo de una oportunidad, responsabilidad o proceso mientras tenga trabajos o pendientes vinculados sin terminar. Si todos están completados, permitir borrarlo conservando el registro identificable del trabajo realizado. No imponer una prohibición permanente por la mera existencia de historial.

## Propuestas de Dot y conflictos

Dot debe poder leer por API los trabajos, la planificación, la disponibilidad, las propuestas y el historial realizado necesario para entender la agenda. Puede proponer altas, modificaciones, borrados y cambios de fecha/hora. Todas esas escrituras requieren confirmación de Rolo antes de afectar la agenda confirmada.

Las propuestas se muestran en el propio calendario. En día y en la ventana móvil, un horario puede mostrar hasta dos asignaciones: un trabajo confirmado y un segundo trabajo propuesto, haciendo visible el empalme. Nunca pueden quedar dos trabajos confirmados en el mismo horario.

Aceptar una propuesta sin conflicto deja al trabajo ocupando el bloque completo. Si hay dos trabajos distintos que pretenden ese horario, Rolo elige cuál mover y dónde reubicarlo antes de aceptar. No desplazar automáticamente al trabajo ya confirmado.

Si una propuesta afecta a varios bloques de un trabajo, aceptar o rechazar el conjunto con una sola confirmación. Resolver primero los conflictos. El conjunto aceptado debe aplicarse completo; no confirmar parcialmente una propuesta que Rolo revisó como una unidad.

## Vistas y colores

Día y la ventana móvil de seis días muestran los bloques específicos, los horarios no disponibles, la realización y las propuestas/conflictos. Mes y año muestran únicamente marcas de color correspondientes a actividad realizada, sin títulos ni detalle de los trabajos específicos. Los trabajos planeados no acreditan actividad realizada.

Los cinco colores significan:

| Clasificación | Color lógico |
| --- | --- |
| Oportunidad de Ventex | 1 |
| Responsabilidad de Ventex | 2 |
| Oportunidad de Contratista | 3 |
| Responsabilidad de Contratista | 4 |
| Proceso | 5 |

La paleta concreta queda como detalle visual. Los colores identifican estas cinco clases; no asignar un color único a cada oportunidad. Mantener una leyenda. Cuando un día tenga trabajo realizado de varias clases, su resumen debe conservar esa diversidad.

## Ronda visual implementada: 29 de octubre de 2026

Rolo pidió registrar estos cambios en el plan y después autorizó implementarlos. Las cantidades de días y la persistencia de «X» se resolvieron como decisiones de implementación comunicadas antes de programar.

- El calendario debe ocupar todo el ancho disponible de su sección, sin contenido ni columnas a los lados. Los trabajos/bloques por agendar pasan arriba del calendario.
- Hasta 640 px se muestra solo la fecha seleccionada; entre 641 y 1023 px, tres días (anterior, seleccionado y siguiente); desde 1024 px, la ventana de seis días. Se conserva el avance o retroceso de un día y la distinción entre fecha seleccionada y fecha real.
- Cada bloque del calendario ocupará un solo renglón. Evitar una segunda línea de controles o estado debajo del título.
- Quitar los botones individuales con íconos del bloque. En su lugar, poner un triángulo pequeño hacia abajo al final del mismo renglón; al pulsarlo se abre una lista de acciones.
- Las acciones actuales pasan a esa lista con sus permisos y condiciones existentes: mover, marcar realizado, terminar trabajo y añadir un bloque cuando corresponda. Esta presentación sustituye los botones visibles de «+» y «Terminar trabajo» descritos para la primera versión; las reglas de dominio se conservan.
- El objetivo de la compactación es intentar ver todo el horario de 07:00 a 23:00 en una sola pantalla. La grilla de 32 horarios mide unos 800 px en la revisión a escala normal; el conjunto con sus controles mide unos 982 px. Pantallas de menor altura conservan desplazamiento vertical; un empalme agrega el renglón de la propuesta.
- La compactación debe conservar la indicación gris de indisponibilidad y la distinción entre confirmado y propuesta cuando existe empalme. Cada asignación conserva su renglón y sigue siendo posible resolver el conflicto.

### Selector de relación al crear un trabajo

- En la lista «Oportunidad, responsabilidad o proceso», la primera opción será «Crear nueva…», antes de las relaciones existentes.
- Elegir esa opción abre el formulario de alta correspondiente. El acceso al alta queda integrado en el selector.
- Si no se elige crear una nueva, el formulario permanece oculto y no ocupa espacio. Seleccionar una relación existente vuelve a ocultarlo.
- Al guardar la relación nueva, queda seleccionada para el trabajo conservando los datos que ya se hayan escrito en su borrador.

### Clic en un horario libre y bloqueo explícito

- El clic normal en un espacio libre deja de bloquear el horario. Inicia un bloque de un trabajo nuevo y abre el editor en ese mismo lugar para escribir su título y seleccionar la oportunidad, responsabilidad o proceso al que estará ligado, tomando la fecha y hora de la celda. Rolo confirmó que esta relación es lo que llamó «selección de la tarea».
- El editor mantiene un borrador hasta guardar los datos necesarios; cancelar no deja un trabajo incompleto ni un horario reservado. El trabajo conserva su relación obligatoria con una oportunidad, responsabilidad o proceso.
- Añadir un botón «X» en los controles del calendario. Al activarlo antes de pulsar un espacio libre, ese clic lo convierte en horario no disponible. La activación debe ser visible para distinguirla del clic normal de creación.
- Los bloqueos siguen afectando solo a la fecha elegida y exigen reubicar previamente cualquier trabajo confirmado que ocupe el horario.
- «X» permanece activo para marcar varios horarios hasta volver a pulsarlo; su estado se indica en el botón. Elegir o arrastrar un trabajo para agendar desactiva el bloqueo y da prioridad a la colocación.
- Este cambio sustituye el gesto de bloqueo por clic normal descrito para la primera versión. No cambia las reglas de arrastre ni de confirmación de propuestas de Dot.

## Ronda implementada: cierre, continuidad, pasado y filtros

Observaciones posteriores a la ronda visual, recibidas el 29 de octubre de 2026 y autorizadas para implementación. Al comenzar esta ronda se comunicaron los valores por defecto de cierre y elección de bloque descritos abajo; no se registran como una aclaración explícita posterior de Rolo. Los cambios están en la copia local, compilan y cuentan con revisión de Playwright documentada en el diseño implementado.

### Cierre y bloques restantes

- La acción de cierre es «Terminar trabajo» (`Finish`), distinta de «Marcar realizado». Realizar un bloque sigue sin terminar el trabajo.
- Terminar retira automáticamente todos los bloques sin realizar del mismo trabajo, incluidos los pasados y los que estaban por agendar, sin confirmación adicional. Conserva solo los bloques realizados como historial y no modifica otros trabajos.
- Esto sustituye la regla anterior que conservaba los bloques pasados sin realizar al terminar. Un trabajo abierto sí conserva esos bloques para revisión o reprogramación.

### Bloques consecutivos del mismo trabajo

- Cada tramo consecutivo muestra el título en el primer renglón, una línea izquierda continua y un solo triángulo de acciones en el último renglón. Un bloque aislado es a la vez primero y último.
- La agrupación es visual: cada bloque mantiene su identidad, fecha, hora y estado; los huecos u otros trabajos separan tramos. Se conservan las indicaciones de realización y de propuestas o empalmes.
- El menú compartido incluye un selector por hora para elegir a qué bloque se aplican las acciones individuales. Selecciona inicialmente el primer bloque sin realizar del tramo; si todos están realizados, usa el primero. El arrastre individual de cada bloque se conserva.

### Sombreado de espacios pasados

- Los días anteriores al día real de hoy y las franjas ya pasadas del día actual se sombrean con el reloj real de Rolo, en UTC−6 fijo. La referencia no depende de la fecha seleccionada ni de la zona del navegador.
- El reloj se actualiza cada segundo con precisión de minutos. El sombreado mantiene legibles contenido, colores de relación, indisponibilidad y propuestas.
- Es una indicación visual: no realiza bloques, elimina reservas ni cambia por sí sola la disponibilidad de una franja.

### Filtro por oportunidad o responsabilidad seleccionada

- Seleccionar una oportunidad o responsabilidad desde su detalle activa una única selección compartida en `Dashboard`. Elegir otra sustituye la anterior; crear o editar no activa el filtro por sí solo, y arrastrar una etiqueta no selecciona accidentalmente.
- La selección se conserva al cambiar o colapsar secciones. Su nombre y el botón «Quitar filtros» aparecen por encima del acordeón para que sigan disponibles con oportunidades cerrada. Si se borra el elemento seleccionado, el filtro se limpia.
- En pendientes se muestran solo los ligados a la selección, en todas las pestañas, incluido Box. Se ocultan temporalmente los ajenos y los que carecen de relación. Al quitar el filtro se restaura la pestaña y sus datos.
- Todos los trabajos permanecen visibles: agenda, trabajos por agendar, propuestas e historial. Los ajenos a la selección se atenúan; los relacionados mantienen su presentación normal. Los resúmenes de mes y año conservan toda la actividad realizada y atenúan la ajena.
- La disponibilidad y la detección de empalmes siguen usando el tablero completo. Atenuar no libera reservas ni modifica relaciones, estados o fechas. El sombreado de pasado y la atenuación por relación son indicaciones distintas que pueden coincidir.
- El filtro es estado transitorio de interfaz; no se guarda en Lamdera ni se comparte con el otro usuario. No incluye procesos ni selección múltiple. Decisión en [ADR 0003](../adr/0003-filtro-y-tramos.md).

## Estado y siguientes documentos

La primera versión, la ronda visual y esta ronda están implementadas localmente. Los últimos cambios compilan y fueron revisados con Playwright, sin tests automatizados. [El diseño implementado](trabajo-profundo-diseno.md) registra módulos, datos, API, respaldo, comprobaciones y límites de la migración candidata. [PLAN.md](../../PLAN.md) conserva el trabajo restante; ninguno de estos documentos acredita un despliegue.
