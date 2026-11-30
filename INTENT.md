## Guardar desde la cabecera de «Editar elemento»

Al editar una oportunidad o una responsabilidad, añadir un segundo botón «Guardar» junto a «Cerrar» para poder guardar sin desplazarse hasta el pie del formulario. Conservar el botón «Guardar» inferior.

En `src/Opportunities.elm`, ajustar `viewPanel` para ofrecer el botón superior solo al editar un elemento existente y `panelFrame` para mostrarlo junto a «Cerrar». Asociar ese botón al formulario de `viewEditor` para que ambos envíen el mismo mensaje `Save` mediante el envío normal del formulario, con las mismas validaciones y el mismo estado «Guardando…».

## Un solo mapa para oportunidades y responsabilidades en todos los estados

Usar el mapa de Vigentes en los cuatro estados de «Oportunidades y responsabilidades». Al elegir Vigentes, Box, Descartados o Completados, mostrar los elementos de ese estado en el mismo cuadrante 5×5, con sus coordenadas y desplazamientos guardados. Mantener la misma información, colores, selección, detalle y controles de acomodo que en Vigentes. En los cuatro estados se deben poder combinar los filtros de categoría (Ventex, Contratista, Personal o Todas) y tipo (oportunidades, responsabilidades o ambas).

Las acciones del elemento dependen de su estado:

- **Box.** Ofrecer «Volver a vigentes» y «Borrar definitivamente» (con los permisos de Rolo, confirmación y validación actual de que no tenga pendientes ni trabajos vinculados sin terminar).
- **Completados.** Ofrecer «Borrar definitivamente» con los permisos y la confirmación actuales.
- **Descartados.** Conservar «Volver a vigentes» y «Borrar definitivamente» desde el mismo mapa.

En `src/Opportunities.elm`, unificar la selección de elementos de `view` y `visibleIds` para que el mapa y la navegación por teclado respeten los mismos filtros. Reutilizar `viewMap`, `viewCell`, `viewLabel` y `viewPanel` en lugar de las listas de `viewCompleted`, `viewDiscarded` y `Box.view OpportunityBox`. Adaptar `detailActions` y revisar las restricciones de movimiento en `update`, `startDrag` y `src/BoardStore.elm`: hoy el acomodo está limitado a elementos vigentes. El alcance es la sección de oportunidades y responsabilidades.

## Etiqueta de «+ Añadir» según el tipo seleccionado

En la cabecera de «Oportunidades y responsabilidades», actualizar el texto del botón al cambiar el filtro «Tipo».

- **Oportunidades** → «+ Añadir oportunidad».
- **Responsabilidades** → «+ Añadir responsabilidad».
- **Ambas** → «+ Añadir oportunidad o responsabilidad».

Permitir que el botón se ensanche para mostrar la etiqueta completa. En `view` de `src/Opportunities.elm`, usar el filtro `model.kind` para obtener tanto el texto visible como el título del botón (`Attr.title`).

## Categoría «Personal» para oportunidades y responsabilidades

Añadir «Personal» junto a Ventex y Contratista al crear o editar una oportunidad o responsabilidad, también cuando se crea desde Pendientes o Trabajo Profundo. Los elementos personales seguirán las mismas reglas de permisos, vínculos, calificación, acomodo en el mapa y cambios de estado. Al filtrar por Personal, el alta debe ofrecer esa categoría preseleccionada, como ocurre con las otras dos.

En el filtro de categoría, «Todas» incluirá las tres categorías. El filtro de tipo conservará «Ambas» para ver oportunidades y responsabilidades juntas.

Ampliar `Category` en `src/Domain.elm` y los selectores de `Opportunities`, `Pending` y `DeepWork`. Incluir Personal en la identificación visual de las relaciones del calendario, en las consultas y altas de la API y en la exportación e importación de respaldos. Al migrar el modelo persistido, conservar los registros existentes con sus categorías Ventex o Contratista.

## Ajustar las leyendas del mapa de oportunidades y responsabilidades

Arriba de los filtros, retirar el título interno «Oportunidades y responsabilidades» y la frase «Más fácil y mayor potencial hacia arriba a la derecha.» de `view` en `src/Opportunities.elm`. El título del acordeón en `src/Dashboard.elm` sigue identificando la sección.

Debajo de los filtros, quitar de `view` el renglón que muestra el número de elementos y explica los colores de cercanía y el borde punteado.

Arriba del cuadrante, conservar la leyenda del eje vertical en `viewMap` y añadir «/beneficio» al final para que diga «Beneficio potencial ↑ · 5: mayor potencial/beneficio». Conservar también el número 5 que identifica la primera fila del cuadrante.

Al pie del mapa, retirar de `viewMap` el párrafo completo que comienza con «Selecciona un elemento para filtrar pendientes y resaltar sus trabajos» y termina con «cambia la cercanía en Editar».

## Retirar «Fuente o enlace (opcional)»

Quitar el campo del formulario compartido para crear y editar oportunidades y responsabilidades (`viewEditor` en `src/Opportunities.elm`). Retirar también el enlace de la vista de detalle (`viewDetail`). Al guardar otros cambios en un elemento existente, conservar cualquier fuente registrada previamente y mantener la compatibilidad con los respaldos y la API.

## Recuperar el signo de admiración al volver a «Por validar»

Al editar una oportunidad o responsabilidad validada, marcar «Por validar» y guardar, el panel derecho vuelve a ofrecer «Validar elemento», pero en el cuadrante falta el botón circular «!». Para Rolo, el botón debe reaparecer al guardar y ejecutar la misma acción que ofrece el panel. Al validar o confirmar el elemento, debe desaparecer y el panel debe indicar «Validado».

En `src/Opportunities.elm`, alinear `confirmControl` con `viewReview`: si hay una revisión pendiente, ofrecer `Confirm`; si la revisión ya está hecha pero `fields.proposed` está activo, ofrecer `Validate`. Hoy el mapa solo comprueba `item.review` y omite ese segundo caso.

## Mostrar el vínculo en el tooltip de pendientes y trabajos

Al pasar el cursor sobre un pendiente o un trabajo del tablero, mostrar el tipo y el nombre del elemento vinculado, por ejemplo «Responsabilidad: Administración». Si el vínculo es con un proceso, mostrar su nombre. Para un pendiente sin vínculo, indicar «Sin relación». Cuando haya requisitos sin completar, añadir en otra línea «Bloqueado por: …» con sus títulos, de modo que se vean tanto la relación como el motivo del bloqueo.

En `src/Pending.elm` (`activeRow`) y `src/DeepWork.elm` (`workCard`), componer el tooltip con la relación y el detalle que ya aporta `ActivityUi.blockedTip`. En `workCard`, determinar el estilo de bloqueo por los requisitos pendientes, independientemente de que el tooltip contenga una relación.

## Administración directa de agenda por Dot con aviso «!» y retiro de «Propuestas de Dot»

Dot debe poder administrar directamente la agenda de Rolo mediante la API —en lugar de dejar cambios congelados en la lista separada «Propuestas de Dot»— marcando cada cambio reciente con un signo de admiración (`!`) para avisar y permitir su confirmación en el tablero.

Operaciones que Dot debe poder aplicar directamente por API sobre la agenda confirmada (siempre con `revisionEsperada`, ID y versión vigentes, rechazando choques con bloques ocupados, bloqueos o comida, y sin alterar bloques `realizado` o `iniciado`):

- **Convertir pendiente ↔ trabajo:** tomar un pendiente aprobado de Rolo y convertirlo en trabajo (conservando su ID estable, su vínculo si ya lo tenía y los bloques previstos), y convertir un trabajo abierto de vuelta en pendiente de Rolo (conservando ID estable y relación).
- **Crear y editar trabajos y citas:** crear trabajos (con vínculo obligatorio) y citas (con vínculo opcional `null` o relación existente), con o sin horario inicial, y editar título/relación de trabajos y citas existentes.
- **Agendar trabajos y citas:** colocar bloques por agendar en un horario específico o en los primeros huecos disponibles.
- **Mover bloques agendados:** cambiar un bloque de trabajo o cita a otro horario o a otro día (primer hueco libre de esa fecha).
- **Desagendar:** quitar de la agenda un bloque concreto o todos los bloques pendientes de un trabajo o cita y dejarlo abierto «por agendar».
- **Borrar trabajos y citas:** marcar como borrado recuperable un trabajo o cita abiertos (conservando historial).

En la interfaz:

- **Retirar definitivamente la sección «Propuestas de Dot»** al pie de Trabajo Profundo (`DeepWork.proposals`).
- En la sección «Pendientes», mostrar cada actividad creada o modificada por Dot en su propia columna (pendientes de Rolo en la primera columna, trabajos y citas en «Trabajos y citas» y otros responsables en su columna).
- Mostrar el botón circular **`!`** junto a cada trabajo o cita creado, convertido, editado, agendado, movido o desagendado por Dot, y reflejar también la señal **`!`** en las celdas del calendario afectadas por ese cambio reciente. Al confirmar/dar por visto desde `!`, el aviso desaparece sin duplicar la fila. (Los pendientes simples de Dot conservan su botón `!` en su propia fila).
- Al migrar desde `agenda.proposals` (si hubiera propuestas legadas en espera como `proposal-11` o `proposal-15`), definir en el plan su limpieza o transición limpia, y retirar la necesidad de mantener el flujo de propuestas separadas.

Abarca `src/WorkPlan.elm` (añadir marca de revisión/aviso en `Work`, permitir comandos directos de `Dot` sobre trabajos y citas con validación de agenda libre, levantando la restricción actual sobre citas), `src/BoardStore.elm` (habilitar `convertToWork` y `convertToPending` para Dot), `src/RPC.elm`, `src/BoardApi.elm`, `src/WorkCodec.elm`, `src/DeepWork.elm`, `src/Pending.elm`, migración Evergreen/respaldos y `docs/API_LLM.md`.

## Permitir que Dot edite registros existentes por la API

Rolo quiere delegar a Dot la edición de responsabilidades, oportunidades, pendientes y trabajos mediante la API. Por ejemplo, si pide cambiar el nombre de la responsabilidad «DavidRefJessica» a «David Jessica», Dot debe poder localizarla, cambiar solo el nombre y comprobar el resultado. La responsabilidad debe conservar su ID y todos los pendientes y trabajos vinculados.

Incorporar la edición de oportunidades, responsabilidades y pendientes al contrato de escritura, junto con la edición directa de trabajos integrada en el flujo de agenda con aviso `!`. En los cuatro casos, usar el ID y la versión consultados, conservar los campos ajenos al encargo y marcar la revisión/aviso correspondiente para Rolo. Documentar en `docs/API_LLM.md` cómo verificar el resultado por lectura.

## Agrandar ligeramente los círculos de agendado en «Trabajos y citas»

Conservar los símbolos actuales de estado de agenda (`●`, `◐`, `○`) en las filas de «Trabajos y citas», pero aumentar ligeramente su tamaño para que se distingan con facilidad a simple vista.

En `src/styles.css`, ajustar `.work-agenda-mark` (usada en `workCard` de `src/DeepWork.elm`) para darle un tamaño de fuente algo mayor manteniendo la alineación compacta de una sola línea.

## Excluir horas ya pasadas en la disponibilidad del día actual de la API

Al consultar `POST /_r/trabajo-profundo` con rango de fechas que incluya el día actual (UTC−06:00), la lista `disponibilidad[].libres` devuelve hoy todos los horarios de `07:00` a `22:30` aunque ya hayan transcurrido. Filtrar en `src/WorkApi.elm` (recibiendo el reloj actual desde el backend/RPC) las celdas ya pasadas del día en curso para que Dot no proponga ni agende en horas vencidas.

## Credenciales API locales separadas para el entorno de desarrollo

Definir un mecanismo seguro y separado de producción para habilitar credenciales API locales (`apiReadKeyHash` / `apiWriteKeyHash`) en el worktree de desarrollo (`seguimiento-dev`) sin modificar ni commitear `src/Env.elm` en Git y sin reutilizar las credenciales de producción en desarrollo.
