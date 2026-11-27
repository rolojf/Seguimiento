# PLAN

Archivos relacionados: [Intención](INTENT.md) · [Historial del plan](docs/PLAN_LOG.md) · [Hoja de ruta técnica](docs/plan_context/hoja-de-ruta-2026-11.md) · [Detalle de las vistas de la ronda 2 (árbol principal)](docs/plan_context/ronda-2-ui-citas.md)
Trabajar en una copia aislada de `seguimiento-dev`, sin recargar el tablero en uso ni arrancar otro `lamdera live` mientras esté ocupado el puerto `8001`. Comprobar compilación por etapa, sin crear ni ejecutar suites de pruebas.

## Etapa 7.4 · Verificación y decisión de aplicación

- [ ] Para una eventual promoción, consultar `/_i`, preparar la migración Evergreen desde la versión publicada con la misma política selectiva y comprobar `lamdera check` en una copia desechable, sin commits ni despliegue.
- [ ] [Solo con confirmación de Rolo] Antes de aplicar la migración al tablero en uso, disponer de un respaldo privado recuperable; después cotejar oportunidades y responsabilidades por ID y contenido y confirmar que pendientes y trabajos empezaron vacíos. Esto no autoriza promoción a `main` ni a la nube.
