# Intención de Seguimiento

Seguimiento reúne oportunidades y responsabilidades, procesos y pendientes para que Rolo pueda organizar su trabajo y colaborar con Dot. Elm expresa los datos y las reglas; Lamdera conserva el estado compartido y valida los cambios. El tablero debe seguir siendo comprensible para Rolo, que quiere aprender y modificar su implementación.

## Trabajo Profundo y tablero

Trabajo Profundo es la cuarta sección para reservar tiempo de Rolo y registrar lo que efectivamente trabajó. Un trabajo tiene un vínculo obligatorio con una oportunidad, responsabilidad o proceso y se desarrolla en bloques. Los pendientes son registros independientes y pueden carecer de vínculo.

Las cuatro secciones empiezan colapsadas y se abre como máximo una. Box se consulta mediante las pestañas de las secciones que ya lo admiten. Trabajo Profundo tiene calendario y listado de trabajos por agendar. La planificación de varios días usa una ventana móvil de seis fechas en escritorio: una anterior, la seleccionada y cuatro posteriores, avanzando o retrocediendo un día con las flechas. La ventana se reduce a tres fechas en pantallas medianas y a la fecha seleccionada en móvil.

El calendario debe facilitar tres acciones: reservar bloques, reorganizar la agenda y registrar bloques realizados. Completar un bloque acredita tiempo trabajado; terminar el trabajo es una decisión aparte de Rolo que conserva lo realizado y retira todos los bloques sin realizar, incluidos los pasados y los que estaban por agendar, sin confirmación adicional. Dot puede consultar y proponer cambios, sujetos a confirmación de Rolo en el calendario.

La selección de una sola oportunidad o responsabilidad ya filtra los pendientes, incluido Box, y atenúa todos los trabajos ajenos sin retirarlos de agenda, listado ni historial. Su nombre y «Quitar filtros» quedan accesibles por encima de las secciones. Es una selección transitoria de interfaz que no cambia reservas ni disponibilidad.

Los tramos consecutivos comparten título, borde y menú; un selector de hora identifica el bloque de cada acción, conservando el arrastre individual. El sombreado de pasado usa el reloj real UTC−6 y se actualiza cada segundo con precisión de minutos. Box reutiliza las tres listas de Activos y permite completar sin sacar el registro de Box, conservando aprobación y revisión; reactivar conserva su estado. Filtrar por procesos o por varias relaciones queda para otra etapa. No se han solicitado sincronización con calendarios externos, alarmas, temporizadores de trabajo, trabajos recurrentes ni trabajos de Dot en Trabajo Profundo.

## Continuidad del acceso por API

Acceso de un agente LLM a los datos alojados en Lamdera, sin sustituir el tablero visual.
Identidad acordada: solo Dot; consulta todo el tablero y escribe dentro de sus permisos actuales.
La fase anterior incorporó lectura, altas y completado permitido con comprobación HTTP local. Se autorizó a Lamdera a crear el commit de preparación de Evergreen V4 y se solicitó publicar. El primer despliegue fue rechazado porque solo incluía Evergreen; este commit incorpora la aplicación completa para repetirlo.
Los cierres de procesos y oportunidades siguen a cargo de Rolo en el tablero; producción requiere autorización separada.

El contrato implementado se describe en [docs/API_LLM.md](docs/API_LLM.md). Las propuestas de Trabajo Profundo están implementadas localmente y requieren la credencial de escritura; no amplían automáticamente las escrituras de las demás secciones.

## Documentación y estado

Los cambios están implementados en la copia local, compilan y fueron revisados con Playwright. El diseño implementado conserva la evidencia de cada ronda y el plan, las tareas de publicación. El modelo quedó en `WorkPlan`/`WorkDate`; respaldo v6 y contrato de propuestas están documentados. Se confirmó V3 publicada y `lamdera check` terminó con salida 0 para V4. Lamdera creó el commit autorizado `4ac86d3` con la migración e instantáneas. El primer despliegue fue rechazado porque faltaba el código de aplicación en Git; este commit lo incorpora junto con sus recursos y documentación. La CLI actualizada a 0.19.3-1.5.0 completó nuevamente `lamdera check` con salida 0. El código completo quedó en `217dc73`; el reintento pasó las comprobaciones y se detuvo por autenticación SSH antes de enviar código. Producción sigue en V3. Falta ejecutar `lamdera deploy` desde la terminal de Rolo con su llave desbloqueada; no se cambiaron secretos de producción.

- [PLAN.md](PLAN.md): trabajo pendiente y orden de ejecución.
- [Contexto del tablero](docs/plan_context/ronda-tablero.md): Box y secciones colapsables.
- [Trabajo Profundo](docs/plan_context/trabajo-profundo.md): requisitos acordados y ejemplos.
- [Diseño implementado](docs/plan_context/trabajo-profundo-diseno.md): módulos, tipos, integración y comprobación.
- [ADR del modelo](docs/adr/0001-trabajo-profundo.md) y [ADR del calendario](docs/adr/0002-calendario-elm.md): decisiones, motivos y alternativas.
- [ADR del filtro y los tramos](docs/adr/0003-filtro-y-tramos.md): selección transitoria y agrupación visual sin cambiar identidad ni disponibilidad.
- [Memoria](MEMORIES/trabajo-profundo.md): acuerdos duraderos y correcciones que deben conservarse.
- [Historial del plan](docs/PLAN_LOG.md): avances anteriores, con sus firmas originales.
