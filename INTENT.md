## Instructivo operativo para Dot (borrador para documento futuro)

- Crear más adelante un documento dedicado para la sesión de **Dot** (asistente LLM operando exclusivamente vía API HTTP POST `/_r/*`, nunca mediante navegador ni Playwright) que combine cómo usar la API (`docs/API_LLM.md`) con las reglas de comportamiento que Rolo espera de Dot.
- **Cómo debe actuar Dot antes de escribir**:
  - Consultar primero el tablero (`oportunidades`, `procesos`, `pendientes`, `trabajo-profundo`) para trabajar siempre con IDs, versiones y `revision` vigentes, sin adivinar relaciones ni horarios.
  - Al recibir solicitudes de crear pendientes o trabajos, confirmar siempre con qué **oportunidad, responsabilidad o proceso** se liga (si no se indicó o hay ambigüedad al buscar en el tablero, preguntar antes de crear/proponer).
  - Validar completitud y consistencia de la petición antes de ejecutar: por ejemplo, verificar si faltan ítems mencionados (p. ej. se piden tres trabajos pero solo se describen dos), si los títulos respetan el límite (30 caracteres en trabajos), revisar si ya existe un trabajo abierto similar en la misma relación, y comprobar la hora actual UTC−6 frente a la disponibilidad (`07:00–22:30`); si no caben hoy, avisar y preguntar si dejarlos «por agendar» o proponer otro horario.
  - Confirmar el resultado leyendo de nuevo tras un `HTTP 202` (que solo acusa recepción, no guardado ni aceptación) e informar claramente qué quedó como pendiente por aprobar o como propuesta de trabajo pendiente de aceptación por Rolo.
- **Ajustes/habilitación de API detectados al probar como Dot**:
  - Definir un mecanismo seguro y separado de producción para habilitar credenciales API locales (`apiReadKeyHash` / `apiWriteKeyHash`) en el entorno de desarrollo (`seguimiento-dev`) sin commitear cambios en `src/Env.elm` ni usar credenciales de producción en desarrollo.
  - Evaluar si `disponibilidad` en `POST /_r/trabajo-profundo` debe filtrar las horas ya pasadas del día actual (hoy devuelve `07:00–22:30` completas aunque ya hayan transcurrido) y si el flujo de `POST /_r/proponer-trabajo` (propuestas sujetas a aceptación de Rolo) cubre bien el día a día de Dot al crear trabajos.
