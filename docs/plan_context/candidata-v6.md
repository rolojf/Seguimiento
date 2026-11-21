# Candidata V6: tablero, requisitos y agenda

Implementación local del 20 de noviembre de 2026; **no publicada**. Producción respondió `v = 5` en `/_i`. Los acuerdos de producto siguen en [tablero-agenda-requisitos.md](tablero-agenda-requisitos.md).

## Organización y operaciones

- Activos reúne pendientes de Rolo, trabajos abiertos y pendientes de Dot u Otros. Box, Completados y Descartados mantienen su distribución anterior.
- El filtro por oportunidad/responsabilidad oculta filas ajenas; el calendario conserva y atenúa sus reservas. Las altas nuevas, también desde celda, heredan el filtro. «Sin vínculo» consulta `Domain.pendingLink`: excluye también los orígenes de proceso y no filtra trabajos.
- El orden manual solo se modifica sin filtros. El arrastre del asa conserva el orden de pendientes; arrastrar tarjetas de trabajo sin filtro cambia su orden. Con una relación seleccionada, soltar A sobre B añade B como requisito de A. Las zonas de conversión son destinos distintos.
- «Requisitos / convertir» abre un formulario compartido. Los candidatos incluyen tipo e ID para distinguir títulos iguales; se admiten requisitos de otras relaciones. Los avisos muestran qué falta y quién espera.
- La conversión guarda destino, retiro del origen, relación, origen exacto de proceso y redirección de los dos extremos del grafo en una transacción. Solo Rolo puede convertir; un pendiente debe ser suyo, aprobado y sin completar. Si falta relación, el formulario la exige. El límite existente de 30 caracteres del trabajo exige acortar explícitamente títulos más largos: no se truncan en silencio.
- Convertir en trabajo crea bloques sin horario. Convertir en pendiente elimina el trabajo y todos sus bloques, incluso históricos; no crea un registro completado.
- Una actividad de proceso convertida se gestiona desde Trabajo Profundo. No se generan copias duplicadas ni se permite cambiar su casilla directamente. Antes de retirar sus copias o cancelar el paso, se convierte nuevamente en pendiente. Un trabajo borrado recuperablemente conserva su origen, pero no puede reactivarse si ese mismo proceso/actividad ya tiene otro pendiente o trabajo no borrado de Rolo; el conflicto se rechaza antes de sincronizar cumplimiento y también al importar. Terminar completa solo la parte de Rolo de la actividad exacta; agendar/realizar bloques no la completa.

## Reservas y cierre

`Activity` calcula requisitos y el impacto; `BoardStore.preview` prepara la misma operación pura que ejecuta el backend. La interfaz no publica ese candidato: muestra los bloques afectados y envía `ConfirmImpact` con revisión e impacto exactos. El backend recalcula y rechaza cambios obsoletos o impactos distintos. Solo Rolo puede confirmar impactos; Dot puede consultarlos y cancelar, no liberar reservas por esa vía. Cancelar no envía una escritura.

Los requisitos incompletos sin horario completo impiden reservar. Cuando todos sus bloques tienen horario, el dependiente empieza después del último. La regla cubre altas desde celda, movimientos, agendado rápido y aceptación de propuestas. Si liberar una reserva deja incompleto otro requisito, el cálculo propaga el impacto antes de pedir confirmación.

«Agendar» ofrece de uno al número de bloques aún sin horario, inicialmente todos. Busca desde la próxima media hora del reloj del backend en Ciudad de México, usando la agenda completa, comida, bloqueos y propuestas. Puede saltar huecos y días; no amplía la estimación ni mueve reservas existentes. La búsqueda está acotada a 366 días; si no cabe la cantidad completa, falla sin cambios.

«Elegir celda inicial» selecciona un trabajo existente y abre el calendario: coloca solo sus bloques sin horario consecutivos hasta el primer obstáculo. No se confunde con «Agendar» entre huecos ni con el alta desde celda, que ofrece «Bloques previstos», inicialmente uno. Terminar conserva cada bloque cuyo inicio ya pasó y libera los futuros y los no agendados. Un bloque ya marcado realizado conserva `Realized`; uno empezado sin marcar usa `Started`, con su horario y snapshot, sin fingir realización. No representan un contador de minutos. El calendario identifica los trabajos terminados con sombreado; distingue «✓» realizado de «◷ sin marcar» empezado en día/semana y listados, y en mes/año muestra `fin`, `✓N` y `◷N` con etiquetas accesibles completas. Borrar definitivamente retira el registro y sus bloques; si otros lo requieren, pide confirmación para retirar esos vínculos juntos.

## Persistencia y migración

| Campo V5 | Destino V6 |
| --- | --- |
| opportunities, pending, processes | Mismos IDs, campos, estados, versiones, revisiones, posiciones y orígenes |
| nextId, revision, pendingOrderRevision | Sin cambio |
| workPlan | Mismos trabajos, bloques, estados, horarios, snapshots, propuestas, secuencia, comida y bloqueos |
| pendingLinks | Sin cambio |
| archive, sessions, clients | Sin cambio; se convierten los tipos nominales de usuario sin perder valores |
| Sin equivalente | `activity.requirements = []`, `activity.workOrigins = Dict.empty` |
| Orden de trabajos derivado de Dict.values | `activity.workOrder = Dict.keys old.workPlan.works` |

No se infieren requisitos ni orígenes de trabajos anteriores. No se reconstruye historia que versiones anteriores ya retiraron. El frontend vuelve a pedir acceso y se ignoran mensajes V5 en tránsito; el backend se conserva íntegro.

El respaldo pasa de formato **6 a 7**, independientemente de Evergreen **V5 a V6**. Añade `activity`, revisiones del tablero/orden y avisos de oportunidad y proceso que el formato 6 no exportaba. Los formatos anteriores 1–6 conservan sus decodificadores; lo que nunca exportaron no puede recuperarse. Importar toma, para cada revisión, el máximo entre la del respaldo y la del receptor más uno: conserva 18/11 en uno nuevo y nunca retrocede al restaurar sobre uno vaciado. `WorkCodec` añade el estado de bloque `iniciado` con horario e historial; no concede escrituras nuevas a la API. `BoardApi`, `WorkApi` y su lista de operaciones autorizadas se conservan; los metadatos de actividad se serializan aparte mediante `ActivityCodec`.

Las propuestas que referían un registro retirado por una conversión conservan sus datos, pero quedan obsoletas: su aceptación falla por referencia inexistente/versionada; no se redirigen sus operaciones silenciosamente.

## Validación y entrega

Se compilaron Frontend, Backend y RPC y se revisaron conservación, conversiones, grafo, reservas y cierre mediante evaluaciones manuales de Elm con datos ficticios. Se recorrió la aplicación local aislada con Chromium/Playwright CLI, sin suite de tests ni datos reales. Las comprobaciones y límites concretos están en `HANDOFF-RESULTADO.md`.

La ronda de correcciones reprodujo C1–C5 por la aplicación aislada, con Rolo y Dot, y usó «Importar respaldo» para restauración. Día, seis días, mes y año distinguieron un bloque realizado de uno empezado sin marcar; la reserva futura desapareció al terminar y el borrado definitivo retiró todo su historial. V5 y V6 arrancaron estables al comparar copias secuenciales con puertos HTTP y proxy libres. No se reprodujo el bucle anterior bajo esa configuración ni se atribuye su causa al mensaje Address in use. Evidencia y límites: `HANDOFF-CORRECCIONES.md`; el informe anterior se conserva como antecedente.

La compilación local de Frontend, Backend, RPC y la migración V5→V6 está aprobada. El nuevo `lamdera check` se detuvo al consultar producción con **HTTP525 SSL handshake failed**, antes de validar autenticación y regenerar/verificar remotamente Evergreen. El antecedente había registrado `No CLI auth`; no se hizo login ni se usaron credenciales para superar esos bloqueos. La candidata no queda habilitada para publicación. No se autenticó la CLI ni se verificó un respaldo recuperable de producción. Los scripts de respaldo local no cubren la nube. Revisión del diff, comprobación completa y procedimiento de recuperación de producción siguen siendo requisitos previos a cualquier entrega autorizada.
