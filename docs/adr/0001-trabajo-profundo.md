# ADR 0001: trabajos, bloques y propuestas

Fecha de registro: 29 de octubre de 2026. Estado: aceptado e implementado localmente; sin despliegue. La compilación no verifica datos ni migraciones de producción.

## Contexto

Un trabajo de Rolo puede necesitar más bloques que los previstos, repartirse en el calendario y compartir una oportunidad con pendientes independientes. Dot propone cambios que Rolo debe confirmar. El historial realizado debe sobrevivir al borrado de un trabajo o de un padre cuyos trabajos y pendientes ya estén completados.

## Decisiones

1. Separar trabajo y bloques en `WorkPlan`. Cada bloque es `Unscheduled`, `Scheduled Slot` o `Realized Slot Snapshot`; el trabajo tiene estado `Open`, `Finished` o `Deleted`. Las cantidades se calculan desde los bloques; realizar no termina el trabajo.
2. Exigir `Link` a oportunidad/responsabilidad o proceso por trabajo. Los pendientes independientes guardan una relación opcional en `Board.pendingLinks`; las copias de actividades conservan su `origin` y derivan de él la relación al proceso.
3. Guardar propuestas aparte de la agenda confirmada. Dot propone un conjunto de ediciones; solo Rolo lo acepta o rechaza completo y elige las reubicaciones necesarias.
4. Aplicar el conjunto mediante una transición pura que valida el resultado final antes de guardarlo. `BoardStore` aporta actor, revisión, reloj y relaciones; se comprueban versiones, vínculos, bloqueos y exclusividad de horarios. Los tipos distinguen estados y operaciones; los límites validan fechas, posiciones e invariantes del modelo.
5. Capturar al realizar cada bloque un `Snapshot` con referencia, título y clase de color del padre. Borrar conserva esos bloques y la identidad del trabajo con estado `Deleted`. Un padre no se borra mientras haya trabajo abierto o pendientes relacionados sin completar; el historial completado no lo impide permanentemente.
6. Reservar una semilla de IDs por propuesta para que los trabajos nuevos y sus bloques puedan proyectarse y reubicarse durante una sola aceptación. La reserva es de dominio; HTTP 202 no confirma almacenamiento, aceptación ni idempotencia.

## Consecuencias y alternativas

La representación evita contadores y booleanos paralelos que puedan contradecirse. Un bloque realizado conserva su horario y su clasificación histórica; uno por agendar no necesita fechas ficticias. La fecha civil está validada en `WorkDate`; los horarios de media hora se validan en los decodificadores y transiciones.

Convertir pendientes en trabajos mezclaría conceptos que Rolo distinguió. Confirmar primero los cambios de Dot y pedir aprobación después alteraría una agenda no revisada. Permitir dos reservas confirmadas dejaría el conflicto sin resolver. Prohibir para siempre borrar un padre con historial impediría un borrado expresamente permitido.

## Rutas y referencias

La decisión se implementa en `WorkPlan.elm`, `WorkDate.elm`, `WorkCodec.elm`, `DeepWork.elm`, `Domain.elm`, `BoardStore.elm`, la API, el respaldo v6 y la migración V3→V4. V2 y V3 se conservan; el 29 de octubre se confirmó V3 publicada y `lamdera check` validó V4 con configuración y salida 0.

[Acuerdos completos](../plan_context/trabajo-profundo.md), [diseño implementado](../plan_context/trabajo-profundo-diseno.md), [contrato API](../API_LLM.md#trabajo-profundo-consulta-y-propuestas) y [plan de comprobación](../../PLAN.md).
