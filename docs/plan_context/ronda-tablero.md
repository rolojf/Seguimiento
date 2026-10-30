# Ronda del tablero: Box y secciones

Solicitud iniciada el 29 de octubre de 2026. El acceso por pestañas, las secciones colapsables y el control de enviar a Box están implementados localmente, sin despliegue. Esta ronda incorpora las tres listas de pendientes dentro de Box y el filtro compartido; compila y fue revisada con Playwright localmente. Las comprobaciones y sus límites se registran en el [diseño implementado](trabajo-profundo-diseno.md).

## Box dentro de cada sección

Sustituir el acceso global superior a Box por una pestaña junto a Activos/Vigentes, Completados y Descartados, en las secciones que ya admiten Box: pendientes y oportunidades/responsabilidades. Cada vista mostrará únicamente los elementos de su sección. Conservar la reactivación individual y limitar «Reactivar todos» al ámbito de esa sección.

Enviar a Box conserva estado, aprobación, responsable, vínculos y orden. Reactivar devuelve el registro al tablero con esos datos conservados. Las vistas activas y la gráfica siguen excluyendo los elementos de Box.

Los pendientes se pueden completar directamente desde Box. Editar sus demás datos requiere reactivarlos; las oportunidades de Box conservan su flujo de reactivación previo. Los procesos no tienen Box propio; sus pendientes vinculados se consultan en pendientes. No se pidió añadir Box a Trabajo Profundo.

## Ajuste de pendientes solicitado el 29 de octubre

El control para enviar un pendiente a Box se coloca junto a su casilla de completar, como un segundo control cuadrado del mismo tamaño. Ambos comparten un grupo horizontal sin forzar una segunda línea. El control conserva la acción de enviar a Box, su nombre accesible y las restricciones de guardado y revisión; no cambia el estado de cumplimiento. Esta modificación se implementó en la ronda visual anterior y se comprobó entonces con Playwright: ambos controles comparten tamaño y coordenada vertical, y Box conserva su acción.

## Tres listas de pendientes en Box

Implementado localmente en esta ronda, compilado y revisado con Playwright. Box reutiliza las filas de Activos y sus tres listas por responsable: Rolo, Dot y Otros. Conserva el orden y los separadores de los pendientes.

Cada fila tiene dos controles cuadrados contiguos: completar y reactivar. Completar conserva la ubicación `InBox`; no regresa el pendiente al tablero. La aprobación previa y la revisión de cumplimiento por el otro usuario conservan sus reglas, incluida la espera de tres segundos y la protección frente a temporizadores obsoletos. Reactivar es una operación distinta que conserva el estado de cumplimiento, la aprobación, el responsable, los vínculos y los demás datos.

`Domain.orderedPending` reserva también las posiciones de pendientes completados que siguen en Box. Completar allí no pierde su posición ni permite que las altas y movimientos la reutilicen.

El filtro compartido de oportunidad o responsabilidad oculta en Box los pendientes ajenos o sin vínculo, igual que en las demás pestañas. El tablero de dominio permanece completo para las operaciones de guardado. Al filtrar se desactiva el arrastre y se oculta la reactivación masiva para que la vista parcial no cambie registros ocultos. Véase [Trabajo Profundo](trabajo-profundo.md#filtro-por-oportunidad-o-responsabilidad-seleccionada).

## Secciones colapsables

Las cuatro secciones son Oportunidades/responsabilidades, Procesos, Tareas/pendientes y Trabajo Profundo. La cuarta amplía el acuerdo inicial que mencionaba tres secciones.

Al entrar, todas están colapsadas y sus encabezados visibles. Un clic en el encabezado abre esa sección y cierra cualquier otra abierta. Otro clic en la abierta la colapsa; puede no haber ninguna abierta. Sus pestañas y controles se muestran dentro del contenido desplegado.

Conservar filtros y trabajo en curso al colapsar. Los atajos de alta existentes deben abrir la sección correspondiente y mostrar su formulario. En `Dashboard.elm`, `active` identifica la sección que espera el resultado de un guardado; la sección abierta tiene una representación independiente.

## Comprobación

La compilación y revisión de esta ronda se detallan al final del diseño implementado. La evidencia siguiente corresponde a la ronda visual anterior: la integración compiló. Playwright confirmó el inicio colapsado, la apertura exclusiva y los enlaces superiores; mover pendientes y oportunidades a sus respectivas pestañas Box; y que reactivar todas las oportunidades deja intactos los pendientes en Box. La conservación de modelos de sección y el despacho de atajos se revisaron en código. El detalle de los recorridos y sus límites está en el [diseño implementado](trabajo-profundo-diseno.md#comprobación-y-límites). No se crearon ni ejecutaron tests automatizados.
