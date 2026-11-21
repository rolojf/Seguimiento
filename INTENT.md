# Intención de Seguimiento

Seguimiento permite a Rolo organizar sus compromisos, planear su tiempo y colaborar con Dot. Está construido con Elm y Lamdera para expresar las reglas mediante tipos y conservar el estado compartido. El código debe ser comprensible y modificable por Rolo, quien también busca aprender desarrollo de backend.

## Conceptos principales

- **Oportunidades y responsabilidades:** dan contexto y propósito al trabajo.
- **Procesos:** organizan actividades mediante plantillas y seguimiento de avance.
- **Pendientes:** compromisos asignados a Rolo, Dot u otros; pueden vincularse a una oportunidad, responsabilidad o proceso, o permanecer sin relación.
- **Trabajo Profundo:** agenda exclusiva de Rolo. Cada trabajo pertenece a una sola oportunidad, responsabilidad o proceso y se programa en bloques de 20 minutos de trabajo y 10 de descanso.

Pendientes y trabajos son registros distintos que pueden convertirse uno en otro sin perder su contexto, requisitos ni origen exacto de proceso. Un requisito identifica al registro, no a su título. Terminar un trabajo conserva los bloques ya empezados sin marcarlos realizados automáticamente y libera los futuros; no se lleva un contador de minutos. Box permite apartar pendientes y oportunidades/responsabilidades conservando sus datos y recuperarlos después.

## Colaboración y datos

Un asistente LLM puede consultar el tablero y actuar mediante la API dentro de sus permisos. Sus propuestas de cambios a Trabajo Profundo requieren confirmación de Rolo. El backend valida permisos, versiones y transiciones; el historial realizado debe conservarse.

Los datos reales están en Lamdera. Los datos y respaldos de desarrollo local son independientes. Los cambios de tipos persistentes deben atender las migraciones Evergreen y preservar la información existente.

## Estado actual

**V5 está publicada en [Seguimiento](https://seguimiento.lamdera.app).** Se volvió a comprobar el 20 de noviembre de 2026 mediante una consulta de lectura a `/_i`, que respondió `"v": 5`. Esta ronda no publicó ni modificó producción.

## Para continuar

La candidata local V6 contiene la implementación de los pasos 2–5 del plan y la migración V5 → V6; la validación sigue incompleta. Conserva el backend, reinicia la interfaz e ignora mensajes V5 en tránsito. El respaldo nuevo es formato 7; ese número no es la versión Evergreen. El [diseño y mapeo](docs/plan_context/candidata-v6.md) describe las reglas y los cambios de persistencia.

Las correcciones C1–C5 y sus recorridos con ambos usuarios están en `HANDOFF-CORRECCIONES.md`; `HANDOFF-RESULTADO.md` se conserva como antecedente. Frontend, Backend, RPC y la migración compilan. Se comprobó el historial en día, seis días, mes y año y se compararon arranques fríos estables de V5/V6 con puertos libres. El `lamdera check` actual se detuvo por HTTP525 al consultar producción, antes de verificar autenticación; el antecedente registraba `No CLI auth`. Primero corresponde revisar el diff; antes de cualquier publicación faltan además un respaldo recuperable de producción, el procedimiento de recuperación y la confirmación del despliegue. No se usaron credenciales ni respaldos reales para validar esta candidata.

Los [ajustes del 30 de octubre](docs/plan_context/ajustes-2026-10-30.md) están implementados y verificados localmente, sin commit ni despliegue. Incluyen los menús y listados de trabajos, el límite de título, el formulario de pendientes y el borrado desde Descartados. El 31 de octubre se añadió la excepción acordada: Rolo puede completar pendientes de Dot sin aprobación previa, conservando la revisión posterior del cumplimiento.

Leer las instrucciones de [AGENTS.md](../AGENTS.md), este documento y [PLAN.md](PLAN.md). La próxima tarea se define con Rolo.

Consultar según el cambio: [decisiones de arquitectura](docs/adr/), [contrato del API](docs/API_LLM.md) y [diseño implementado](docs/plan_context/trabajo-profundo-diseno.md). Los detalles de rondas anteriores quedan como referencia en esos documentos y en el [historial del plan](docs/PLAN_LOG.md); el estado vigente de publicación es el registrado aquí.
