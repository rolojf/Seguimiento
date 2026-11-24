## Reemplazar el tablero desde un respaldo (sesión posterior)

- Extender «Importar respaldo» para que el JSON de «Descargar respaldo» reemplace por completo los datos del tablero receptor, aunque ya tenga registros: nube → local y local → nube, una sola copia activa, sin comparar, combinar ni sincronizar; los registros ausentes del JSON se retiran del receptor.
- Validar el archivo completo antes de pedir confirmación explícita del reemplazo y aplicar el cambio en una sola operación de backend; cancelar o rechazar un archivo inválido debe dejar el tablero intacto (`src/Frontend.elm`, `src/Backend.elm`, `src/Backup.elm`).
- Comprobar compilación y el recorrido descarga → edición → importación sobre un tablero poblado con datos ficticios; verificar que desaparecen los registros exclusivos del receptor, y que cancelar o usar un JSON inválido no cambia nada.

## Procesos simplificados, plantillas editables y filtrado unificado

- Simplificar la sección «Procesos» para que muestre un listado compacto ordenado por fecha de creación/inicio (sin la tabla embebida de pasos, casillas ni notas por paso), con el avance entre paréntesis como `(completadas/total)` y las acciones de completar y borrar (sin descartar).
- Unificar el comportamiento con «Oportunidades y responsabilidades»: seleccionar un proceso filtra «Pendientes» y «Trabajo Profundo» por ese proceso, y lo deja preseleccionado al crear nuevos pendientes o trabajos (`src/Domain.elm`, `src/Dashboard.elm`, `src/Processes.elm`, `src/Pending.elm`, `src/DeepWork.elm`).
- Retirar las plantillas en duro (`Nueva OTI` y `Entregas` en `src/Domain.elm`) y convertirlas en plantillas de proceso editables, igual que cualquier nuevo proceso que se quiera integrar. Añadir una hoja o formulario para crear y editar plantillas de proceso (reutilizando al máximo las funciones y vistas que manejan pendientes), definiendo su listado de actividades, el responsable de cada una (`Rolo`, `Dot`, `Otros`) y su secuencia.
- Al instanciar un proceso a partir de una plantilla, crear automáticamente sus pendientes vinculados en «Pendientes» siguiendo el flujo normal de aprobación entre Rolo y Dot, y traducir la secuencia definida en la plantilla en requisitos previos (dependencias) automáticos entre esas tareas (`src/BoardStore.elm`). Los casos condicionales, descartes y notas pasan a gestionarse mediante el flujo estándar de pendientes.
- Contemplar compatibilidad con respaldos JSON (`src/Backup.elm`), API LLM (`src/WorkApi.elm`, `src/WorkCodec.elm`) y migración Evergreen al cambiar el modelo persistido de procesos y plantillas.

## Rediseño compacto orientado a texto y navegación estilo Emacs

- Rediseñar los estilos (`src/styles.css` y vistas de secciones) para pasar de una estética de página web comercial con tarjetas amplias a una vista compacta, densa y orientada a texto (estilo Emacs), conservando los modos claro, oscuro y sistema.
- Usar tipografía monoespaciada —con preferencia por **Iosevka** (y respaldo monoespaciado estándar)— en la interfaz principal, manteniendo tipografía de ancho variable para cuadros de texto y secciones de notas.
- Compactar el gráfico XY 5×5 de «Oportunidades y responsabilidades» (`src/Opportunities.elm`): cada cuadrante parte del espacio mínimo para un elemento y se amplía únicamente cuando se agregan varias oportunidades en ese cuadrante, en lugar de expandir por igual toda la cuadrícula.
- Incorporar navegación y operación por teclado estilo Emacs/Org-mode, unificando los atajos actuales (`src/Dashboard.elm`, `src/Pending.elm`, `src/Processes.elm`, `src/Opportunities.elm`, `src/DeepWork.elm`):
  - Secciones: `n` / `p` para saltar entre secciones y `Tab` sobre la sección actual para desplegarla o cerrarla (sin interferir cuando el foco está en un campo o diálogo).
  - Dentro de una sección: `Ctrl+n` / `Ctrl+p` para moverse entre pendientes o trabajos de una lista, `Ctrl+f` / `Ctrl+b` para saltar entre columnas, `Ctrl+o` para insertar un pendiente, `Enter` para editar y `Ctrl+c Ctrl+c` para completar una tarea.
  - Edición de texto: `Ctrl+a` (inicio), `Ctrl+e` (fin) y `Ctrl+k` (borrar hasta el final de línea).
- Revisar antes de implementar las limitaciones del navegador y la regla de evitar JavaScript: implementar la navegación en Elm hasta donde sea posible, comprobar qué atajos `Ctrl+...` bloquea o reserva el navegador (p. ej. `Ctrl+n` para nueva ventana) para acordar alternativas si aplica, y pedir autorización explícita antes de añadir JS si la edición de cursor (`Ctrl+a`, `Ctrl+e`, `Ctrl+k`) no se resuelve solo desde Elm o el sistema operativo.

## Validación por defecto en Oportunidades y Responsabilidades

- Conservar el campo booleano `proposed` («Por validar») en oportunidades y responsabilidades, pero retirar el subtítulo obsoleto «Valor sugerido; no es una comisión confirmada.» del formulario (`src/Opportunities.elm`).
- Cambiar el estado inicial al crear una nueva oportunidad o responsabilidad según el usuario: cuando la crea **Rolo** debe nacer confirmada/validada por defecto (`proposed = False`), y cuando la crea **Dot** debe nacer por validar/propuesta (`proposed = True`), aplicando la misma regla desde cualquier punto de alta (mapa, pendientes, trabajo profundo y API en `src/Opportunities.elm`, `src/Pending.elm`, `src/BoardStore.elm`, `src/BoardApi.elm`).
