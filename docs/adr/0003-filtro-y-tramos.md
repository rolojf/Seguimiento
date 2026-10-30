# ADR 0003: selección transitoria y tramos visuales

Fecha de registro: 29 de octubre de 2026. Estado: implementado y compilado localmente, con revisión de Playwright y sin despliegue.

## Contexto

Rolo pidió seleccionar una oportunidad o responsabilidad para enfocar pendientes y trabajos entre secciones, y presentar juntos los bloques consecutivos de un trabajo. El filtro no debe ocultar reservas ni alterar disponibilidad. Cada bloque debe seguir pudiendo realizarse o moverse individualmente.

## Decisión

Guardar un único `Maybe String` en `Dashboard.Model`, con el ID de la oportunidad o responsabilidad. Se conserva al cambiar secciones y se elimina si desaparece el registro. El nombre y «Quitar filtros» quedan por encima del acordeón. Seleccionar otro elemento sustituye el anterior; crear, editar o arrastrar no activa una selección accidental. No se guarda ni comparte este estado en Lamdera.

Pasar la selección a las vistas junto al tablero completo. Pendientes oculta las filas ajenas o sin vínculo en todas las pestañas, incluido Box; Trabajo Profundo conserva y atenúa los trabajos ajenos, incluidos listado, propuestas e historial. Las operaciones y la disponibilidad siguen usando todos los datos.

Derivar los tramos consecutivos al renderizar: título inicial, borde izquierdo continuo y un menú al final. Un selector por hora identifica el bloque al que se aplica cada acción; inicialmente elige el primero sin realizar, o el primero si todos están realizados. Cada bloque conserva identidad, estado, horario y arrastre. La agrupación no se guarda como una entidad de dominio.

El sombreado de pasado deriva de un reloj UTC−6 fijo, con precisión de minutos y actualización cada segundo. Se distingue de la atenuación del filtro; ambos pueden coincidir sin cambiar estados ni reservas.

## Consecuencias

El filtro desaparece al reiniciar la interfaz y no afecta la vista del otro usuario. No hacen falta nuevos estados persistentes ni migraciones por estos controles. Se evita calcular disponibilidad desde una vista parcial o confundir un tramo visual con un bloque único. Procesos y selección múltiple quedan fuera de esta ronda.

[Acuerdos](../plan_context/trabajo-profundo.md), [intención](../../INTENT.md) y [diseño y comprobaciones](../plan_context/trabajo-profundo-diseno.md).
