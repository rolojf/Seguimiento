# Trabajo Profundo: diseño implementado

Estado al 29 de octubre de 2026: implementado en la copia local; compilación de Frontend, Backend, RPC y migración V4 comprobada. Los recorridos de Playwright y la preparación de Evergreen se detallan al final; [PLAN.md](../../PLAN.md) conserva las tareas restantes. Producción confirmó V3 y `lamdera check` validó V4 con salida 0. Lamdera creó el commit autorizado `4ac86d3` de migración e instantáneas; los demás cambios siguen locales. No se ejecutaron tests automatizados ni se desplegó V4.

Los [acuerdos funcionales](trabajo-profundo.md) siguen siendo la referencia de comportamiento. Este documento describe los nombres y límites que quedaron en el código.

## Datos y reglas

`WorkPlan.elm` contiene los tipos de trabajo y la función pura `apply : Context -> Command -> Model -> Result String Model`. `Context` aporta actor, relaciones existentes, fecha/minuto de Rolo y revisión del tablero. `BoardStore` construye ese contexto y solo guarda el resultado aceptado.

- `Link` distingue `OpportunityLink id` y `ProcessLink id`. Oportunidades y responsabilidades siguen compartiendo `Domain.Opportunity`; su clase y categoría determinan el color.
- `Work` conserva ID, título, relación obligatoria, versión, bloques y `Status`: `Open`, `Finished` o `Deleted`.
- `BlockState` es `Unscheduled`, `Scheduled Slot` o `Realized Slot Snapshot`. Los contadores se calculan desde los bloques. Un `Slot` reúne fecha civil y posición `0..31`, correspondiente a 07:00–22:30; cada bloque reserva 20 minutos de trabajo y 10 de descanso.
- `Snapshot` fija al realizar el bloque la relación, título y una de las cinco clases de color del padre. Borrar el trabajo retiene sus bloques realizados y su identidad con estado `Deleted`; así mes/año no dependen de que el padre siga existiendo.
- `Model` guarda trabajos, bloqueos por fecha, comida por fecha, propuestas y su secuencia de IDs. La comida inicial es 14:30–16:00; cambiarla o bloquear un horario exige resolver primero las reservas agendadas afectadas.

`WorkDate.Day` es opaco y se construye desde una fecha ISO real `AAAA-MM-DD`. La aritmética civil utiliza `justinmimbs/date`; el reloj de dominio usa la referencia fija UTC−06:00 de Rolo. La fecha seleccionada del calendario es independiente del reloj: navegar no convierte un bloque en futuro ni lo mueve.

Las posiciones de horario y sus límites se validan en los decodificadores y transiciones. No todo dato interno es opaco: `Slot` es un registro y las importaciones validan el modelo completo antes de aceptarlo.

## Transiciones

`Edit` admite crear, editar título/relación, agendar consecutivamente, mover un bloque, moverlo al primer hueco de una fecha, desagendar y borrar. `CreateAt Fields Slot` crea y agenda en una operación atómica para el alta desde una celda: un inicio no disponible no deja un trabajo a medias. Dot puede proponer esa misma operación. La colocación normal se detiene en el primer obstáculo y conserva el resto por agendar. Una fecha llena produce error y mantiene la posición original.

`Command` distingue esas ediciones de realizar, terminar, ampliar mediante «+», cambiar disponibilidad/comida y revisar propuestas. Solo Rolo ejecuta cambios confirmados. Terminar conserva únicamente lo realizado y retira sin confirmación todos los bloques restantes, incluidos pasados sin realizar, futuros y por agendar. Realizar un bloque no termina el trabajo. Borrar conserva solo lo realizado. Las guardas de borrado del padre consideran trabajos abiertos y pendientes relacionados sin completar; el historial terminado no impide para siempre ese borrado.

«+» solo funciona sobre el último bloque cronológico de un trabajo abierto sin bloques por agendar. `canExtend` no depende del reloj: el propio bloque puede ser futuro. En el menú compartido actúa sobre el último bloque del tramo, mientras el selector de hora determina qué bloque mover o realizar. Añade inmediatamente después si cabe en el mismo día; de lo contrario deja el nuevo bloque por agendar.

`Domain.Board.pendingLinks` guarda la relación opcional de pendientes independientes. `pendingLink` deriva la de una copia de actividad desde `Pending.origin`; no sustituye ese origen ni rompe la sincronización con procesos. La selección de relación y el alta de una oportunidad relacionada están en los editores de pendientes y trabajos. `Dashboard.opportunityFilter` mantiene una única oportunidad o responsabilidad seleccionada entre secciones; `reconcile` retira la selección si el registro desaparece. Pendientes filtra sus filas y Trabajo Profundo atenúa las ajenas sin retirar reservas. El tablero completo sigue alimentando las operaciones. Seleccionar procesos o múltiples relaciones queda fuera de esta ronda.

## Propuestas y aceptación conjunta

Dot solo ejecuta `Propose (List Edit)`: entre 1 y 100 cambios, almacenados aparte de la agenda confirmada. Una propuesta conserva ID, revisión de origen, cambios y una semilla `nextId`. Esa semilla reserva IDs estables para las altas proyectadas y permite que Rolo reubique sus bloques antes de aceptarlas; no es un identificador de petición HTTP ni garantiza idempotencia del transporte.

`preview` proyecta los cambios sin guardarlos como confirmados. El calendario muestra el origen y el destino de las propuestas; como máximo una propuesta visible por horario, además de una reserva confirmada. Una nueva propuesta no sobrescribe otra visible. La disponibilidad normal considera ocupados esos horarios provisionales, mientras la proyección permite mostrar el conflicto con un bloque confirmado.

Solo Rolo acepta o rechaza el conjunto completo. `Accept` recibe la revisión actual y las reubicaciones elegidas; valida las referencias del conjunto, aplica propuesta y resoluciones en memoria y comprueba la agenda final. Si hay conflicto de versiones, reservas duplicadas, bloqueos o relación inválida, se conserva el tablero anterior. Una propuesta puede quedar obsoleta tras otra edición; no sobrescribe silenciosamente ese trabajo. Rechazar retira la propuesta sin modificar las reservas confirmadas.

## Módulos y conexión

| Archivo | Responsabilidad |
| --- | --- |
| `src/WorkPlan.elm` | Tipos, transiciones puras, proyección, disponibilidad e invariantes del conjunto. |
| `src/WorkDate.elm` | Fecha civil validada y reloj fijo de Rolo. |
| `src/WorkCodec.elm` | Formato JSON compartido entre API y respaldo; operaciones de propuesta cerradas. |
| `src/WorkApi.elm` | Consulta, filtros, paginación y disponibilidad por rango. |
| `src/DeepWork.elm` | Editor, calendario, arrastre, navegación, historial y revisión conjunta. |
| `src/Calendar.elm` | Adaptación local del calendario de wolfadex; presenta celdas y emite eventos. |
| `src/Domain.elm` y `src/BoardStore.elm` | Integración del tablero, relaciones, permisos, versiones y guardas de borrado. |
| `src/Dashboard.elm` y `src/Box.elm` | Cuatro secciones colapsables, estado de apertura separado del guardado y Box por sección. |
| `src/BoardApi.elm`, `src/RPC.elm` y `src/Backend.elm` | Autenticación existente como Dot, recepción diferida y aplicación mediante las mismas reglas. |
| `src/Backup.elm` y Evergreen V4 | Intercambio de datos y migración candidata del esquema. |

La adaptación de [elm-calendar](../adr/0002-calendario-elm.md) mantiene las vistas de mes/año y añade celdas de media hora y seis fechas `-1, 0, +1, +2, +3, +4` respecto de la seleccionada. Las flechas de la vista de varios días avanzan un día; el mes y el año resumen únicamente los bloques realizados, incluidos los retenidos tras borrar.

La ronda visual añade `Calendar.withWindowDays` y el seguimiento del viewport en `DeepWork`: 1 día hasta 640 px, 3 hasta 1023 px y 6 desde 1024 px. La sección abierta usa todo el ancho de la página y el listado por agendar queda arriba. Cada asignación ocupa un renglón; los tramos consecutivos comparten título inicial, línea izquierda continua y menú ▾ en el último renglón. El selector de hora del menú elige un bloque individual y su arrastre sigue independiente. Los empalmes conservan ambos renglones. El sombreado del pasado deriva del reloj real UTC−6, con precisión de minutos y actualización cada segundo; la atenuación por filtro usa un tratamiento distinto. Véase [ADR 0003](../adr/0003-filtro-y-tramos.md).

`DraftMode` distingue `NewWork`, `EditWork Ref` y `AtSlot Slot Anchor`. El editor anclado al clic se renderiza fuera de la grilla para conservarse al redimensionar o navegar. Sus medidas y las del menú se limitan al viewport con dimensiones consistentes en píxeles. Escape/cancelar cierra el editor sin guardar el trabajo. El selector muestra «Crear nueva…» como primera opción seleccionable y solo entonces renderiza el alta de oportunidad/responsabilidad; conserva el acceso a procesos existentes. «X» activa un modo persistente de bloqueo exclusivo de Rolo.

## API y persistencia

El [contrato exacto](../API_LLM.md#trabajo-profundo-consulta-y-propuestas) añade `POST /_r/trabajo-profundo` y `POST /_r/proponer-trabajo`. La consulta devuelve trabajos confirmados, propuestas separadas, relaciones disponibles e intervalos libres cuando se indica un rango. La propuesta requiere credencial de escritura y `revisionEsperada`; HTTP 202 solo reconoce recepción. Consultar después permite observar propuestas almacenadas; la aceptación sigue reservada al tablero autenticado de Rolo.

El respaldo exporta `formatVersion:6`, con `work_plan` y `pending_links`. Conserva lectores de D1 v1 y Lamdera v2–v5; los formatos anteriores inicializan Trabajo Profundo vacío y mantienen los orígenes de las actividades. El modelo importado se valida, incluidos IDs reservados, referencias e historial. La importación sigue exigiendo tablero e historial vacíos y ahora considera los datos nuevos.

Box de pendientes reutiliza las filas de Activos y las listas Rolo, Dot y Otros. Completar conserva la ubicación y posición; reactivar conserva el cumplimiento. Las aprobaciones y la revisión con espera de tres segundos se mantienen. `orderedPending` reserva los puestos completados dentro de Box, y reactivar cierra los huecos de orden que dejan. Los lectores v5/v6 aceptan el orden actual o validan el orden anterior antes de incorporar los puestos completados; no corrigen posiciones arbitrariamente inválidas. El endpoint API de completar conserva su restricción anterior a registros del tablero.

`Evergreen/Migrate/V4.elm` migra la V3 publicada a V4, validada por `lamdera check`. Preserva los datos de V3, ubicaciones Box, sesiones y archivo; inicializa trabajos y relaciones opcionales vacíos, descarta mensajes antiguos y pide reabrir la sesión de interfaz. Reserva y normaliza por responsable las posiciones de pendientes completados en Box que un respaldo V3 podía haber dejado fuera del orden activo; conserva el orden relativo y avanza `pendingOrderRevision` solo si cambian posiciones. V2 y V3 no se reescribieron. Evergreen no convierte el snapshot de desarrollo local ni publica sus trabajos de ejemplo.

## Comprobación y límites

Se compiló Frontend, Backend y RPC en modo normal y optimizado, además de la migración candidata V4 con sus tipos finales. También se generó CSS, se validó el formato Elm y se revisaron los cambios con `git diff --check`. No se crearon ni ejecutaron tests automatizados.

Los recorridos interactivos de Playwright se hicieron en copias aisladas del proyecto, con credenciales ficticias y datos desechables. Se comprobó:

- Inicio con cuatro secciones cerradas, apertura exclusiva y navegación desde los enlaces superiores. Box en pendientes y oportunidades; reactivar todas las oportunidades conserva los pendientes en Box.
- Alta de oportunidad desde el editor de trabajo conservando el borrador, relación obligatoria del trabajo y selección de relación en un pendiente independiente.
- Ventana de seis fechas cruzando de octubre a noviembre, horario 07:00–23:00 y arrastre de un trabajo de cinco bloques: al caer a las 14:00 se agenda uno y quedan cuatro por agendar ante la comida de las 14:30.
- Propuesta de Dot por API con cambio de título y movimiento a un horario ocupado. Aceptarla sin resolver el conflicto mantiene el conjunto pendiente; reubicar el bloque confirmado y aceptar aplica ambos cambios juntos y retira la propuesta.
- Realizar un bloque conserva abierto el trabajo. «+» ante un bloqueo inmediato crea un bloque por agendar y deja de mostrarse. Mover por fecha a otra semana coloca el bloque a las 07:00, primer espacio libre de esa fecha. El backend rechaza realizar un bloque futuro.
- Dos cambios sucesivos de comida sustituyen el intervalo anterior solo en la fecha elegida; el día siguiente mantiene 14:30–16:00.
- Terminar y borrar un trabajo conserva su bloque realizado. Mes y año muestran su marca de color sin tarjetas de bloques. Dot ve la agenda sin controles para realizar, terminar o cambiar disponibilidad.
- Vista de 390 px sin desbordamiento horizontal del documento, revisión visual de agenda y mes, y consola del navegador sin errores de ejecución durante los recorridos.
- Descarga del respaldo v6 e importación en otra copia vacía: se recuperan el trabajo abierto, sus cuatro bloques por agendar, el trabajo borrado con su bloque realizado, la relación y la comida modificada.

La revisión de código cubrió guardas de borrado de padres, eliminación de relaciones al purgar pendientes, rechazo de reapertura con padre ausente y reserva de IDs de propuestas importadas. Estos casos no sustituyen una migración de datos reales ni acreditan una revisión exhaustiva de todas las combinaciones concurrentes. En esa etapa todavía estaban pendientes la versión publicada y `lamdera check`; su comprobación posterior se registra abajo. No se modificaron V2/V3.

Tras la revisión de Rolo se comprobó también `npm run start` en la carpeta original: el wrapper lo bloqueaba por un snapshot local anterior a Box. Con la autorización de descartar datos locales, se apartó ese archivo y se inició vacío. El comando completo levantó Lamdera y Tailwind, respondió HTTP 200 y mostró el acceso sin errores en Playwright. Se cerró normalmente para liberar el puerto. Las copias aisladas y los archivos temporales de esta revisión se eliminaron al terminar.

### Comprobación de la ronda visual

Frontend, Backend, RPC y candidata V4 compilan; también pasó la compilación optimizada. Se regeneró CSS y se revisó el formato. Los recorridos Playwright con datos ficticios confirmaron:

- Calendario sin columnas laterales, ancho de 1355 px en una ventana de 1440 px; grilla de aproximadamente 800 px de alto y conjunto con controles de 982 px, sin empalmes. En móvil se conserva desplazamiento vertical cuando la pantalla es más baja.
- Ventanas de seis, tres y un día a 1440, 800 y 390 px; un borrador abierto en la última columna de escritorio sigue visible y conserva su título al pasar a móvil, sin desbordamiento horizontal.
- Clic en celda, creación de relación, selección automática y guardado en esa misma fecha/hora. Se corrigió la autoselección de títulos de relación con espacios alrededor. Escape no dejó un trabajo guardado.
- Menú ▾ dentro del borde derecho/inferior, realización del bloque y ampliación mediante «+». Dos bloqueos sucesivos conservaron «X» activo hasta desactivarlo.
- Arrastre desde el listado superior: de tres bloques colocados a partir de las 13:30, dos quedaron agendados y uno por agendar ante la comida de las 14:30.
- Propuesta por API con `crear.horario` sobre un horario ocupado: se mostraron confirmado y propuesta; reubicar el trabajo propuesto a las 11:00 y aceptar confirmó el conjunto y retiró la propuesta.
- En pendientes, las casillas visuales de completar y Box midieron 18×18 px con la misma coordenada vertical; enviar a Box llevó el pendiente a su pestaña.

No se crearon ni ejecutaron tests automatizados. La candidata V4 se actualizó con los tipos finales sin modificar V2/V3. También se volvió a comprobar `npm run start` en la carpeta original: HTTP 200 y acceso visible sin errores. Se detuvieron los servidores de revisión y se eliminaron las copias y archivos temporales; no se guardaron datos ficticios en el proyecto real.

### Comprobación de cierre, tramos, sombreado, filtro y Box

Frontend, Backend, RPC y migración candidata V4 compilaron juntos, también en modo optimizado. Se actualizaron los tipos frontend candidatos de Dashboard y DeepWork, se generó CSS y se validaron formato Elm y diferencias. Sin tests automatizados, commits ni despliegues.

Playwright sobre una copia temporal con datos ficticios confirmó:

- Box con tres listas, controles de completar y reactivar de 18×18 px y misma coordenada vertical. Completar conservó el pendiente en Box; reactivarlo lo llevó a Completados manteniendo ese estado. Se recorrieron aprobación previa y confirmación de cumplimiento tras la espera de tres segundos.
- Selección de oportunidad con solo sus pendientes visibles, también en Box; seleccionar una responsabilidad sustituyó el filtro. «Quitar filtros» restauró los pendientes ajenos y sin vínculo. La selección persistió al abrir otras secciones.
- Trabajos ajenos atenuados y presentes tanto en agenda como en el listado por agendar. Mes conservó ambas marcas históricas y atenuó la ajena; año conservó doce meses y las marcas sin tarjetas de trabajos.
- Tramo de tres bloques con un título, un triángulo final y selector de las tres horas. La selección inicial fue el primer bloque sin realizar; realizarlo conservó abierto el trabajo. Terminar después retiró un bloque pasado sin realizar, uno futuro y uno por agendar, dejando los dos realizados.
- Arrastre del bloque intermedio y reprogramación de ese bloque mediante el selector a otra semana: quedó a las 07:00, primer hueco de la fecha elegida, y los otros bloques conservaron sus horarios.
- Sombreado de los 32 horarios de un día pasado y de los horarios transcurridos del día real. Los bloqueos conservaron su trama gris; las capturas de escritorio y móvil en modo oscuro mantuvieron legibles títulos, realización y línea continua.
- Ventanas de seis, tres y un día a 1440, 800 y 390 px; documento móvil de 390 px sin desbordamiento. Consola del navegador sin errores de ejecución.

La conservación del orden y la compatibilidad de importación anterior se revisaron en código y compilación; no se ejecutó una suite de combinaciones de respaldo. Se cerraron el navegador y el servidor de revisión y se eliminó la copia temporal con sus datos, credenciales ficticias, capturas y caché del navegador. Esta revisión no acredita producción ni una migración publicada.

### Corrección de «Añadir bloque» en un trabajo futuro

Se reprodujo en Playwright la ausencia de la opción con un trabajo ficticio llamado «Otra terea», con un único bloque futuro a las 13:30. La condición anterior contaba ese mismo bloque como trabajo futuro e impedía ampliarlo. Además, el menú compartido evaluaba la hora seleccionada, inicialmente la primera del tramo, en vez de su último bloque.

Tras corregir ambas condiciones, apareció la opción y añadió el bloque de las 14:00. Con 13:30 aún seleccionado, una segunda ampliación intentó continuar después de las 14:00 y quedó por agendar ante la comida de las 14:30; la opción desapareció al existir ese bloque pendiente. La consola no registró errores. Frontend, Backend, RPC y candidata V4 compilaron en modos normal y optimizado, sin tests automatizados ni cambios en tipos persistentes.

### Preparación de Evergreen y `lamdera check`

El 29 de octubre de 2026 se consultó únicamente el metadato público `https://seguimiento.lamdera.app/_i`: `v` era `3`. `lamdera check` regeneró las trece instantáneas V4 desde los tipos actuales y validó la migración para los seis tipos principales: FrontendModel, BackendModel, FrontendMsg, ToBackend, BackendMsg y ToFrontend. Se revisó por separado la preservación de datos y se añadió la normalización de posiciones de Box descrita arriba.

El primer intento llegó a configuración y no encontró autenticación. Rolo ejecutó `lamdera login`; el siguiente intento todavía usaba `ELM_HOME=node_modules/.cache/elm`, que oculta la sesión guardada en la ubicación predeterminada. Ejecutar `lamdera check` sin esa sustitución validó configuración y mostró que V4 estaba lista. No se copiaron ni imprimieron credenciales.

Con autorización explícita de Rolo se respondieron afirmativamente las preguntas de Lamdera para añadir y confirmar sus archivos. Creó `4ac86d3` (`Preparing for v4`), con `src/Evergreen/Migrate/V4.elm` y los trece archivos de `src/Evergreen/V4/`. El comando terminó con código 0. Los demás cambios de aplicación y documentación no forman parte de ese commit.

Avisos del comando: Evergreen no cubre cambios de tipos definidos en paquetes externos (Browser, Date, Time y Url); las versiones usadas permanecen fijadas en `elm.json`. La CLI detectó una actualización de `1.4.0` a `0.19.3-1.5.0` y pidió actualizar antes de desplegar. No se ejecutó `lamdera update`, no hubo push ni despliegue, ni escrituras de prueba en producción. Quedan la actualización autorizada de CLI, incorporar el código de aplicación al commit de publicación y ejecutar la publicación acordada.


### Corrección del primer despliegue

El intento de Rolo del 29 de octubre fue rechazado antes de aplicar V4: el servidor recibió `4ac86d3`, que solo contenía Evergreen, y compiló el código de aplicación anterior. Por eso informó `UNEXPECTED MIGRATION`. La comprobación local había pasado porque veía también los cambios sin commit. La corrección conserva la migración e incorpora al commit de publicación el código completo, `elm.json`, recursos generados, licencias y documentación de la ronda; excluye el handoff histórico local `CONTINUIDAD-BOX-Y-GRAFICA.md`.

`lamdera update` falló al renombrar un archivo entre sistemas de archivos (`Cross-device link`). Rolo actualizó después con npm a `0.19.3-1.5.0`. Aunque npm bloqueó scripts de instalación, el paquete específico de Linux ya contenía el binario: al ejecutar el lanzador con acceso a su instalación, lo enlazó correctamente. No se habilitaron scripts globales ni se instalaron otros paquetes para corregirlo. `lamdera --version` muestra `0.19.3`, la versión de Elm.

Con esta instalación, `lamdera check` volvió a terminar con salida 0: compilación, Evergreen y configuración correctas, sin aviso de actualizar CLI. Los snapshots V4 no cambiaron. La revisión independiente comparó las 117 declaraciones de tipos congeladas con la aplicación, sin diferencias. Queda repetir el despliegue con ambos commits y verificar únicamente metadatos públicos. No se ejecutaron tests, no se modificaron credenciales ni datos de producción.

El código completo quedó en `217dc73`. El reintento desde Codex pasó compilación, migración y configuración; se detuvo antes de enviar el código con `Permission denied (publickey)` al usar SSH sin interacción. No indica un fallo de Evergreen: la llave requiere desbloqueo en la terminal de Rolo. Debe ejecutar allí `lamdera deploy` y responder a la contraseña de su llave, sin compartirla en el chat. La consulta pública posterior a `/_i` confirmó que producción sigue en V3.
