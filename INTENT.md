# Intención de Seguimiento

Seguimiento permite a Rolo organizar sus compromisos, planear su tiempo y colaborar con Dot. Está construido con Elm y Lamdera para expresar las reglas mediante tipos y conservar el estado compartido. El código debe ser comprensible y modificable por Rolo, quien también busca aprender desarrollo de backend.

## Conceptos principales

- **Oportunidades y responsabilidades:** dan contexto y propósito al trabajo.
- **Procesos:** organizan actividades mediante plantillas y seguimiento de avance.
- **Pendientes:** compromisos asignados a Rolo, Dot u otros; pueden vincularse a una oportunidad, responsabilidad o proceso, o permanecer sin relación.
- **Trabajo Profundo:** agenda exclusiva de Rolo. Cada trabajo pertenece a una sola oportunidad, responsabilidad o proceso y se programa en bloques de 20 minutos de trabajo y 10 de descanso.

Pendientes y trabajos son independientes; pueden compartir el mismo contexto. Realizar un bloque registra tiempo trabajado; terminar el trabajo es una decisión distinta que conserva lo realizado y retira lo que quedó sin realizar. Box permite apartar pendientes y oportunidades/responsabilidades conservando sus datos y recuperarlos después.

## Colaboración y datos

Dot puede consultar el tablero y actuar mediante la API dentro de sus permisos. Sus propuestas de cambios a Trabajo Profundo requieren confirmación de Rolo. El backend valida permisos, versiones y transiciones; el historial realizado debe conservarse.

Los datos reales están en Lamdera. Los datos y respaldos de desarrollo local son independientes. Los cambios de tipos persistentes deben atender las migraciones Evergreen y preservar la información existente.

## Estado actual

**V4 está publicada en [Seguimiento](https://seguimiento.lamdera.app).** Se confirmó el 29 de octubre de 2026 consultando `/_i`, que respondió `"v": 4`. La preparación incluyó compilación, revisión local con Playwright y `lamdera check` satisfactorio con Lamdera 1.5.0. La comprobación posterior en producción confirmó la versión publicada.

## Para continuar

La migración V4 → V5 está completa y `lamdera check` pasó el 31 de octubre de 2026. Conserva el backend íntegro; reinicia la interfaz y descarta mensajes en tránsito de V4, por lo que habrá que volver a entrar y repetir cambios que no llegaron a guardarse. Falta incorporar los cambios a Git y publicar; ninguna de esas acciones se ha ejecutado en esta ronda.

Los [ajustes del 30 de octubre](docs/plan_context/ajustes-2026-10-30.md) están implementados y verificados localmente, sin commit ni despliegue. Incluyen los menús y listados de trabajos, el límite de título, el formulario de pendientes y el borrado desde Descartados. El 31 de octubre se añadió la excepción acordada: Rolo puede completar pendientes de Dot sin aprobación previa, conservando la revisión posterior del cumplimiento.

Leer las instrucciones de [AGENTS.md](../AGENTS.md), este documento y [PLAN.md](PLAN.md). La próxima tarea se define con Rolo.

Consultar según el cambio: [decisiones de arquitectura](docs/adr/), [contrato del API](docs/API_LLM.md) y [diseño implementado](docs/plan_context/trabajo-profundo-diseno.md). Los detalles de rondas anteriores quedan como referencia en esos documentos y en el [historial del plan](docs/PLAN_LOG.md); el estado vigente de publicación es el registrado aquí.
