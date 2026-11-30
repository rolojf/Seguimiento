# Sobre este proyecto

Revisar [README](./README.md). para entender esta aplicación.

Repositorio: <https://github.com/rolojf/Seguimiento>.

Revisar las mejoras o cambios próximos en el archivo [INTENT](./INTENT.md)
Los cambios y mejoras en proceso están en  [PLAN](./PLAN.md).

## Sobre el repositorio
Esta aplicación se corre en una página web y ha sido programada en lenguaje de programación Elm utilizando el compilador y los servicios de backend de Lamdera.

La idea es programar todo con Elm y evitar hasta donde sea posible, programar en otros lenguajes como Javascript, salvo previa autorización explícita después de explicar porqué no queda otra opción.

## Flujo de desarrollo (`git worktree`)
- **Producción local** (`main`, `:8000`, carpeta principal): uso diario con datos reales; no desarrollar ni probar cambios aquí.
- **Desarrollo** (rama nueva en un `git worktree` aparte, p. ej. `../seguimiento-dev`): trabajo y pruebas con una réplica de prueba de los datos, sin commitear cambios en `src/Env.elm`. Detener producción local antes de arrancar `lamdera live` en desarrollo (Lamdera 0.19.3 usa el puerto auxiliar fijo `8001` y no aísla dos instancias simultáneas). Para probar la API HTTP en desarrollo con credenciales desechables separadas de `~/.config/seguimiento/`, usar `node scripts/setup-dev-api.mjs` (o `--replace`) y ejecutar `node scripts/setup-dev-api.mjs --clear` antes de hacer commits para dejar `src/Env.elm` limpio.
- **Producción estable** (Lamdera nube): recibe los cambios desde `main` solo después de probarlos en producción local (respaldando antes si cambian tipos persistidos).


## Organización
- `src/Domain.elm`: datos tipados, mensajes del tablero y plantillas editables iniciales (`Nueva OTI`, `Entregas`).
- `src/BoardStore.elm`: validación y cambios de estado con control de versiones (incluye plantillas y generación automática de pendientes/requisitos por proceso).
- `src/Backup.elm`: importación de respaldos D1 v1 y Lamdera v2–v8; exportación v8.
- `src/WorkPlan.elm`, `src/WorkDate.elm`: modelo, transiciones y fechas de Trabajo Profundo.
- `src/DeepWork.elm`, `src/Calendar.elm`: interfaz y calendario adaptado; atribución en `public/licenses`.
- `src/WorkApi.elm`, `src/WorkCodec.elm`: consulta y formato de propuestas/respaldos.
- `src/Opportunities.elm`, `src/Processes.elm`, `src/Pending.elm`: vistas y
  formularios de cada sección, con Tailwind.
- `src/Dashboard.elm`: reúne las secciones y sus avisos de guardado.
- `src/Box.elm`: vista de espera con contador y reactivación individual o total.
- `src/Frontend.elm`: acceso, estado de pantalla e importación/descarga de archivos.
- `src/Types.elm`: modelos y mensajes de Lamdera.
- `src/Backend.elm`: estado persistente, conexiones y autorización de cada operación.
- `src/Access.elm`, `src/Env.elm`: validación de claves y sus hashes.
- `scripts/setup-access.mjs`: generador local de claves con `node:crypto`.
- `scripts/live.sh`: arranque local y registro de compatibilidad al cerrar, sin respaldo.
- `scripts/backup.sh`: respaldo local manual, con Lamdera detenido.
- `scripts/restore.sh`: selección, comprobación y restauración antes del arranque.
- `scripts/persistence.sh`: bloqueo, copia privada y retención de cinco respaldos.
- `src/styles.css`, `tailwind.config.js`, `public/styles.css`: estilos Tailwind.


Referencias:

- [Desarrollo local de Lamdera](https://dashboard.lamdera.app/docs/building)
- [Mensajes entre frontend y backend](https://dashboard.lamdera.app/docs/wire)
- [Evergreen](https://dashboard.lamdera.app/docs/evergreen)
- [Configuración de entorno](https://dashboard.lamdera.app/docs/environment)
- [Tailwind CLI](https://v3.tailwindcss.com/docs/installation)
