# Seguimiento a Oportunidades, Responsabilidades, Procesos sus Tareas y Trabajos

## Que es
Un sistema de administración y seguimiento a pendientes y tareas para uso personal con colaboración de un asistente de inteligencia artificial (LLM).  Es para operación en internet para que sea accesible desde diferentes partes.

## Objetivo
Este proyecto tiene la finalidad de ayudar con:
- coordinar los trabajos entre un asistente LLM y un usuario.
- Que nos se pierdan de vista oportunidades importantes y priorizar según esas.
- Ayudar a enfocar y proteger los tiempos asignados para trabajo profundo (que requiere concentración).
- Establecer meta de que quiero lograr antes que acabe el día.
- No abrumarme por tener demasiadas cosas por hacer, mejor enfocar los esfuerzos y aprovechar mi tiempo inteligentemente.
Base para migrar el tablero de oportunidades, responsabilidades, procesos y
pendientes a Elm, con la persistencia integrada de Lamdera y estilos Tailwind.


# Intención de Seguimiento

Seguimiento permite a Rolo organizar sus compromisos, planear su tiempo y colaborar con Dot. Está construido con Elm y Lamdera para expresar las reglas mediante tipos y conservar el estado compartido. El código debe ser comprensible y modificable por Rolo, quien también busca aprender desarrollo de backend.

## Conceptos principales

- **Oportunidades y responsabilidades:** Iniciativas de proyectos o áreas de responsabilidad que requieren tareas o trabajos.
- **Procesos:** organizan actividades mediante plantillas
- **Pendientes:** Actividades en modalidad simple asignadas a Rolo, Dot u otros; pueden vincularse a una oportunidad, responsabilidad o proceso, o permanecer sin relación.
- **Trabajo Profundo:** Actividades en modalidad de trabajo exclusivo para Rolo que requieren concentración y se agendan en bloques de 30 minutos (20 de trabajo y 10 de descanso). Cada trabajo exige vínculo obligatorio con una oportunidad, responsabilidad o proceso.
- **Citas:** Actividades independientes en la agenda de Rolo con vínculo opcional (pueden crearse con relación a oportunidad, responsabilidad o proceso, o sin vínculo). Agendar un trabajo modifica sus bloques, no crea una cita aparte.

Pendientes, trabajos, citas y separadores viven en una sola colección (`Board.activities`) bajo el registro `Actividad` con ID estable. Convertir un pendiente en trabajo o volverlo a simple conserva el mismo ID, su vínculo, su origen de plantilla y sus requisitos; pasar a trabajo exige vínculo si falta y volver a simple retira sus bloques.

Los pendientes y trabajos pueden tener como requisito la realización previa de otras actividades (referenciadas por ID estable). El avance de un proceso cuenta una vez cada actividad vinculada —no por bloque ni por vista— y cualquier pendiente, trabajo o cita vinculada que siga abierta impide cerrar el proceso.

Al terminar trabajos, y mientras no sean eliminados, conservan los bloques ya empezados como historial sin declararlos realizados y liberan los bloques futuros o pendientes de agendar. Realizar un bloque no termina el trabajo.

Box permite apartar pendientes y oportunidades/responsabilidades conservando sus datos y recuperarlos después.

## Colaboración y datos

Hay solo dos usuarios fijos, `Rolo` y `Dot`, cada uno con su propia clave de acceso.  Hay seguimiento de pendientes de Otros, pero eso es solo para no perder de vista las cosas.
Un asistente LLM puede consultar el tablero, pero interactua mejor con una API que ya está programada en esta app, al acceder con permiso de un token.
El trabajo que el asistente LLM hará es:
- Ver los pendientes que tiene asignados y marcalos como completados al haber completado dicho trabajo.
- Crear pendientes para Rolo (que deberá aceptar en un momento dado)
- Agendar trabajos y reacomodarlos para el manejo de la agenda.,

Los pendientes y trabajos que Dot asigne requieren confirmación de Rolo. Igual los trabajos terminados.
Los datos reales están en Lamdera o localmente. Se trabaja en una sola fuente de la verdad y se exporta e importa en la otra para continuar.
Rolo puede completar pendientes de Dot sin aprobación previa.
Leer las instrucciones de [AGENTS.md](../AGENTS.md), este documento y [PLAN.md](PLAN.md). La próxima tarea se define con Rolo.

## Como se usa el tableo
Vía un browser de html/css, de una sola página con `Lamdera.frontend` web que se accede dese https://seguimiento.lamdera.app/ y localmente cuando en ambiente de desarrollo.

El backend exige sesión para enviar datos o aceptar modificaciones.

Diferentes secciones para facilitar visualización y administración.

1. Sección de oportunidades y responsabilidades en Mapa 5×5 con escala X = Facilidad y Y = Impacto. Y con filtros según enfoque (Ventex/Contratista), Estado (Vigente, Completados, Descartados, Box) y Tipo (Oportunidad o Responsabilidad).
2. Ciertos procesos (actualmente solo Nueva OTI y Entregas) para seguimiento a tareas.
3. Pendientes, trabajos y citas en tres columnas alineadas (`Rolo`, `Trabajos y citas`, `Dot/Otros`) con filtro de estado compartido (`Activos`, `Completados`, `Descartados`, `Box`).
4. Calendario de Trabajo Profundo y citas (vistas Semana de 6 días por defecto y Mes).

Acceso rápido con desde el tablero con Ctrl+T o Ctrl+A añade un pendiente, Ctrl+O una oportunidad y
Ctrl+R un proceso.

Los pendientes y trabajos deben ir ligados a oportunidades y responbabilidades.

El box es un espacio para mandar cosas temporalmente.
Descartado lo que no se aceptó.

Al asignar tareas por cualquiera de los dos usuarios al otro, debe ser aceptada.

La cancelación está al final de la fila, junto a Notas, mediante un botón X.
Es reversible y tiene su propio aviso de revisión. Excluye la actividad del avance,
la muestra gris y tachada, descarta sus pendientes vinculados todavía abiertos y
conserva los completados. Restaurar la actividad no restaura automáticamente esos
pendientes: «Pend» permite recuperarlos. Los pendientes de una actividad cancelada
no se pueden restaurar ni reabrir hasta restaurarla. No se conservan comentarios N/A.

Solo Rolo puede mover un proceso a «Completados», mediante un botón con
confirmación y siempre que no queden pendientes vinculados activos sin finalizar.
El proceso conserva todos sus pasos y notas, visibles en modo consulta para ambos
usuarios. No se pueden reabrir sus pendientes vinculados mientras esté completado. Desde esa vista, Rolo puede borrarlo definitivamente
con una segunda confirmación. El backend exige tanto el usuario como el estado
correctos. Completar un proceso no cambia automáticamente sus casillas. Borrarlo
desvincula los pendientes conservados, sin borrarlos. Borrar un pendiente no revierte
el cumplimiento ya registrado en el proceso.

La columna Notas, junto al botón de cancelación, abre las notas del paso en un modal. El ícono distingue
entre notas vacías y notas con contenido. Ambos usuarios pueden guardar o vaciar
las notas de procesos activos; se conservan hasta 10000 caracteres por paso.

Las oportunidades nuevas muestran «!» al otro usuario. Confirmarlas las valida.
Descartar oculta el registro de la vista activa y resuelve su aviso, pero conserva
los datos. El filtro «Descartados» permite consultarlos con su fecha de descarte,
del más reciente al más antiguo.

En oportunidades, seleccionar el elemento y pulsar «Descartar» lo retira sin
otro diálogo. Desde «Descartados», «Volver a vigentes» lo restaura al mapa;
también se conserva el aviso inmediato «Deshacer».

Dot puede marcar una casilla pequeña junto a cada burbuja para sugerir su
completado. Rolo ve esa sugerencia y decide: solo él puede completar una
oportunidad, con confirmación. Sale del mapa y pasa al filtro «Completados»,
donde solo Rolo puede borrarla definitivamente, también con confirmación.
Rolo también puede borrar definitivamente oportunidades y responsabilidades desde
«Descartados». Ambos caminos comprueban la versión y exigen terminar los trabajos
y pendientes vinculados; el borrado retira el registro y no se puede deshacer.
El descarte se mantiene como una acción distinta, reversible. Las sugerencias
solo existen en oportunidades activas; al restaurar un descarte comienza sin
sugerencia. El backend valida estos permisos y estados.

En pendientes, ✓ aprueba y ✕ descarta. Una tarea debe aprobarse antes de marcarla
como completada, salvo cuando Rolo completa una tarea de Dot. Si Rolo la crea para
sí mismo, se aprueba automáticamente.
Si uno la asigna al otro, aprueba el destinatario; si Dot la crea para Dot,
aprueba Rolo. Para «Otros» aprueba el otro usuario. Rolo también puede editar,
enviar a Box y completar pendientes de Dot. Puede completarlos desde la casilla
o el editor sin esperar aprobación previa; conserva la revisión de cumplimiento
por Dot.

Al completar una tarea, el otro usuario ve «!» junto a su casilla: el primer
clic inicia una espera de tres segundos, manteniendo la casilla en su lugar.
Si no llega un segundo clic, confirma y pasa de «Activos» a «Completados».
Un segundo clic dentro de esos tres segundos la deja pendiente y pide aprobación a
quien la había marcado como completada. No se guarda una confirmación intermedia.
La casilla de «Completados» también permite reabrirla después.
Si quien la completó desmarca su propia tarea,
se aplica la regla inicial de aprobación. Rolo puede completar sus propias tareas
sin confirmación ajena: pasan directamente a «Completados».

«Completados» muestra lo más reciente arriba. La X junto al nombre de cada
responsable borra la tarea de más abajo, una por clic y sin confirmación.
El backend comprueba que siga siendo la última tarea de ese grupo.

«Editar» permite elegir «Pendiente» o «Completado», incluso desde Completados.
Cambiar el estado desde el editor aplica las mismas reglas de aprobación;
guardar un estado Completado que ya estaba marcado no confirma el aviso ajeno.
El formulario ofrece «Descartar» o «Restaurar» según corresponda.
Dentro del editor, «Borrar definitivamente» aparece únicamente para pendientes
descartados; el backend también exige ese estado. Para modificar un descartado
hay que restaurarlo primero. Una tarea marcada como completada debe guardarse
primero como Pendiente antes de cambiar de responsable o convertirse en separador.
Editar su texto conservando Completado no cambia su fecha de completado.
El orden se cambia arrastrando desde el asa o indicando
cuántas posiciones subir (positivo) o bajar (negativo) al editar, conservando
el responsable. Los separadores ocupan una posición y no cuentan como tareas:
tienen una X en lugar de «Editar», que los borra directamente, sin confirmación
y sin enviarlos a descartados ni completados.
Una actualización ajena del orden obliga a revisar el movimiento antes de
guardarlo, para evitar aplicar posiciones antiguas.

La tipografía principal parte de 18 px y la secundaria de 16 px con la
configuración habitual del navegador; ambas respetan su tamaño de letra y zoom.
Los tooltips conservan su letra pequeña. Oportunidades, procesos y pendientes
usan respectivamente tonos verdes, índigo y ámbar. «Apariencia» permite elegir
Sistema, Claro u Oscuro; Sistema sigue la preferencia del dispositivo. La elección
manual se conserva mientras la página permanece abierta. En modo oscuro, las
tres secciones tienen también textos con su propio matiz de color.

Acadia y SQLite no forman parte del proyecto; la aplicación JavaScript anterior
se conserva en `../Seguimiento/`.

## Trabajo Profundo y API para agentes LLM

El tablero incorpora cuatro secciones colapsables y Box dentro de pendientes y oportunidades/responsabilidades. Trabajo Profundo reserva bloques de Rolo (20 minutos de trabajo y 10 de descanso), con relación obligatoria para trabajos y opcional para citas, calendario en vista de seis días por defecto y mensual, e historial realizado. Los pendientes admiten relación opcional. [Acuerdos](docs/plan_context/trabajo-profundo.md) y [diseño implementado](docs/plan_context/trabajo-profundo-diseno.md).

El calendario ocupa el ancho completo; cada bloque tiene un menú ▾ en su renglón. Un clic en una celda libre abre el alta en ese horario para crear un trabajo o una cita; el botón «X» activa el bloqueo de horarios hasta desactivarlo. El formulario de relación nueva aparece al elegir «Crear nueva…». En pendientes, enviar a Box está junto a la casilla de completar.

La [guía de la API](docs/API_LLM.md) documenta POST RPC experimental como Dot: consultar el tablero, crear pendientes, procesos y oportunidades/responsabilidades, completar pendientes y sugerir completado. Añade consulta `trabajo-profundo` (con campo `modalidad`: `trabajo` o `cita`, y `relacion: null` en citas sin vínculo) y escritura `proponer-trabajo`: Dot propone cambios únicamente sobre trabajos; solo Rolo acepta/rechaza y confirma la agenda, y administra citas. Las claves API son independientes del navegador; escritura también permite lectura.

HTTP `202` solo reconoce recepción, no guardado ni aprobación. Tras pérdida de respuesta o conflicto, consultar; reintentar con la revisión/versión original, sin renovarlas automáticamente. Si persiste la incertidumbre, avisar. El acuse de altas y propuestas lleva `id:null`; una propuesta almacenada tiene su propio ID de dominio y reserva IDs para su proyección, sin constituir un historial de solicitudes HTTP.

`desplazamientoX` y `desplazamientoY` se omiten solo del JSON del API; se conservan en Domain, datos guardados, gráfica y migraciones. Las tres valoraciones siguen disponibles.

La ronda está implementada y compilada localmente; los recorridos de interfaz y sus límites están en el [diseño implementado](docs/plan_context/trabajo-profundo-diseno.md#comprobación-y-límites). No se han creado ni ejecutado tests ni se ha desplegado V4. El respaldo exporta v6 y admite D1 v1 y Lamdera v2–v5. El 29 de octubre se confirmó V3 en producción y `lamdera check` validó V4 con salida 0. La migración conserva los datos previos, normaliza las posiciones reservadas de Box e inicializa Trabajo Profundo vacío. Lamdera creó el commit autorizado `4ac86d3` de migración e instantáneas V4; V2/V3 se conservan. Tras el rechazo del primer despliegue por faltar el código de aplicación en Git, este commit incorpora también código, recursos y documentación. Se verificó Lamdera 0.19.3-1.5.0 y `lamdera check` volvió a terminar con salida 0; queda repetir el despliegue. Detalle en [preparación de Evergreen](docs/plan_context/trabajo-profundo-diseno.md#preparación-de-evergreen-y-lamdera-check).

## Arranque local
Configurar las claves una sola vez:

```sh
node scripts/setup-access.mjs
```

El generador guarda las claves de ambos usuarios en `.local/access.txt`, con
permisos privados y excluido de Git. No las imprime en la consola. Escribe solo
sus hashes en `src/Env.elm`, conservando `apiReadKeyHash` y `apiWriteKeyHash`
(añade vacíos los que faltan en un `Env` legado). No genera ni rota las credenciales API. En esta copia ya se
ejecutó: abre el archivo local para copiar cada clave a tu gestor de contraseñas.

Iniciar la aplicación:

```sh
npm start
```

`npm start` (equivalente a `npm run start`) ejecuta la aplicación que se abre en <http://localhost:8000>.

Para hacer una copia local manualmente, usa `npm run backup` después de detener el servidor.

Para regenerar solo los estilos:
```sh
npm run build:css
```

## Respaldos manuales del desarrollo local

La aplicación de uso real está alojada en Lamdera. Estos comandos solo conservan
el entorno local de desarrollo: **no descargan ni respaldan los datos de la nube**.

`lamdera live` lee y escribe el estado local en
`elm-stuff/lamdera/.lamdera-bem-dev`, dentro de la carpeta que contiene `elm.json`.
El código de Lamdera guarda la instantánea al cerrar el servidor; copiar el
archivo mientras sigue ejecutándose puede copiar una versión anterior. Véase
el [cierre del servidor en el código de Lamdera](https://github.com/lamdera/compiler/blob/lamdera-next/extra/Lamdera/CLI/Live.hs).
En esta máquina está instalado Lamdera 1.5.0 (paquete `0.19.3-1.5.0`);
`lamdera --version` muestra la versión de Elm, no la de Lamdera.

Para trabajar y respaldar:

1. Ejecuta `npm start` y usa el tablero normalmente.
2. Espera a que los cambios terminen de guardarse en la aplicación.
3. En la terminal de `run-pty`, pulsa **Ctrl+Z** para ver su panel y luego
   **Ctrl+C una vez** para cerrar Lamdera y Tailwind. Si ya estás en el panel,
   basta Ctrl+C.
4. Espera a que los comandos terminen y vuelva el prompt. Lamdera guarda su
   snapshot de trabajo; no se crea ninguna copia en `respaldos/`.
5. Solo cuando quieras conservar una copia adicional, ejecuta:

   ```sh
   npm run backup
   ```

   Espera el mensaje **«Respaldo guardado: …»**. El comando exige que el servidor
   local esté detenido y que exista un snapshot guardado; no arranca ni detiene
   Lamdera. También puedes usar `bash scripts/backup.sh`.

Los respaldos se guardan en `respaldos/`, fuera de `elm-stuff` y excluidos de Git.
Cada carpeta tiene fecha UTC y un identificador:

```text
respaldos/lamdera-AAAAMMDDTHHMMSS.nnnnnnnnnZ-XXXXXX/
  .lamdera-bem-dev      Estado completo del backend local
  codigo.tar.gz        Código actual, incluidos cambios sin commit
  modelo.sha256        Huellas de elm.json, Types.elm y Domain.elm
  lamdera-version.txt  Versión del compilador
  revision.txt         Fecha, motivo, revisión Git y estado del código
  restauracion.txt     Indica si admite restauración automática
  SHA256SUMS           Comprobación de integridad de estos archivos
```

Después de crear una copia completa se conservan **los cinco respaldos más
recientes** y se eliminan las carpetas antiguas generadas por estos scripts.
No se rota si falla la copia. Los directorios incompletos no se ofrecen para
restaurar. `codigo.tar.gz` incluye fuentes, configuración y scripts; excluye
dependencias, `.local/` y el CSS generado, que Tailwind reconstruye al arrancar.
Los respaldos tienen permisos privados porque contienen datos, sesiones y hashes.
No copies esta carpeta a `public/` ni la publiques en Git.

Si Lamdera no reescribe el snapshot al cerrar, el script avisa: un respaldo manual
solo podrá copiar el archivo anterior, si existe. **Un cierre forzado, SIGKILL o
un corte de energía puede impedir el guardado de los últimos cambios.** No fuerces
el cierre con varios Ctrl+C seguidos ni cierres la terminal antes de que terminen
los comandos. Controla el cierre mediante `run-pty`, no enviando señales directamente
al PID del script Bash. Esta protección tampoco recupera cambios que aún no llegaron
al servidor ni sustituye una copia en otro disco.

### Restaurar y arrancar

Primero detén la instancia actual normalmente y cierra sus pestañas del navegador.
Desde la carpeta del proyecto ejecuta:

```sh
npm run restore
```

También puedes invocar directamente el script Bash:

```sh
bash scripts/restore.sh
```

El script muestra los respaldos del más reciente al más antiguo. Elige el número
de uno, o `0` para cancelar. Comprueba su integridad y exige las mismas
definiciones de modelo (`Types.elm`, `Domain.elm`), `elm.json` y versión de Lamdera.
Es una comprobación conservadora: un cambio en esos archivos puede impedir la
restauración aunque fuese compatible. No modifica el código ni realiza una
migración automática. Si difieren, recupera el código de `codigo.tar.gz` en una
copia separada y usa la versión indicada antes de recuperar sus datos.

Después pide escribir **RESTAURAR**. Solo entonces guarda el archivo actual
como respaldo `before-restore`, si existe, reemplaza el snapshot con la copia
elegida e inicia `npm start`. Ese respaldo preventivo también cuenta dentro del
límite de cinco. La copia `before-restore` se reserva para recuperación manual,
pues no se puede asegurar con qué tipos se escribió el archivo actual. Conserva
incluso un archivo dañado; no se ofrece como restaurable automáticamente.
La selección se copia a un temporal antes de la rotación, por lo que puede
restaurarse aunque fuera el respaldo más antiguo. Abre de nuevo
<http://localhost:8000> después del arranque.

Los scripts comparten un bloqueo para impedir arranques, respaldos y restauraciones
simultáneos, y detectan una instancia `lamdera live` ejecutada directamente en este
proyecto. Usa siempre estos comandos: una instancia manual no participa en el
bloqueo. La validación comprueba el archivo y sus huellas; no ejecuta el
decodificador Elm.

Al cerrar, `scripts/live.sh` solo registra una huella privada en
`.local/snapshot-signature`, no una copia de los datos. Relaciona el snapshot con
el modelo y la versión del compilador, siempre que estos no hayan cambiado entre
arranque y cierre. Se invalida al iniciar la siguiente sesión. Al ejecutar
`npm run backup`, se comprueba que la copia todavía coincide con esa huella.
Si falta o difiere, el respaldo se conserva **solo para recuperación manual**:
no se certifican datos antiguos con el código actual. Esto incluye snapshots
anteriores a este mecanismo o guardados tras un cierre forzado. Los respaldos
restaurables anteriores siguen admitidos por `npm run restore`.
El archivo de código refleja los archivos al respaldar, no necesariamente la
compilación con la que se guardó el snapshot.
Lamdera puede reiniciar un modelo que no logra decodificar, como muestra su
[código de recuperación](https://github.com/lamdera/compiler/blob/lamdera-next/extra/LocalDev/runtime-src/Lamdera/Live.elm).

`elm-stuff` y `respaldos/` no se incluyen en los commits. Limpiar `elm-stuff` o
ejecutar `lamdera reset` elimina el snapshot de trabajo, pero no estas cinco
copias. Desplegar la aplicación tampoco transfiere automáticamente los datos
locales: el entorno alojado mantiene su propia persistencia.

## Acceso

Las claves tienen 32 bytes aleatorios (256 bits), codificados en 43 caracteres
base64url. Se valida su SHA256 en `Access.elm`, importado únicamente por el
backend. Este diseño depende de usar claves generadas al azar: no sustituirlas
por contraseñas cortas o elegidas por una persona.

El formulario recibe la clave al escribirla y la envía al backend para
validarla. No contiene credenciales incorporadas; vacía la clave del modelo al
enviarla. Una configuración vacía o una clave incorrecta no permiten entrar.
No hay registro de usuarios, recuperación de contraseña ni proveedor externo.

La identidad se obtiene del `SessionId` que entrega Lamdera. Cada mensaje que
modifica datos comprueba esa sesión; los datos se envían exclusivamente a
clientes autenticados. El frontend mantiene los datos privados solo dentro del
estado `SignedIn`. Al reconectar recibe una instantánea autorizada del tablero.

La sesión se conserva hasta cerrar sesión o reemplazar la clave. Cerrar sesión
revoca el acceso de todas las pestañas que comparten esa sesión. No se añadió
vencimiento automático ni limitación de intentos; el control de acceso impide
que una conexión anónima cambie el estado de la aplicación.

Para renovar las dos claves y revocar las sesiones anteriores:

```sh
node scripts/setup-access.mjs --replace
```

La revocación se aplica cuando el backend carga los nuevos hashes. Los clientes
ya conectados dejan de recibir datos y su siguiente petición se rechaza; los
datos que ya habían recibido no se pueden recuperar del navegador.

`lamdera live` ejecuta también el backend en el navegador y dispone de herramientas
de inspección y depuración de mensajes. Estas claves son para desarrollo local,
no deben reutilizarse como claves de producción.
En producción, usar claves propias y configurar `userOneKeyHash` y
`userTwoKeyHash` como valores secretos de Lamdera; su compilador impide usarlos
en el frontend. Fuera de localhost el acceso requiere HTTPS.

## Datos anteriores y respaldos

Por decisión del usuario, la aplicación comienza vacía: no contiene datos personales incrustados en el
código ni publicados en `public/`. Después de entrar, «Importar respaldo» permite
seleccionar `../Seguimiento/seguimiento-data-20261014T202903613Z.json` u otro
respaldo compatible. El archivo local disponible es una instantánea del 14 de
octubre de 2026, no una lectura del sitio actual.

El backend acepta `seguimiento-d1-backup`, versión 1, y
`seguimiento-lamdera-backup`, versiones 2 a 11, hasta 5 MB. Comprueba todas las tablas
y filas antes de modificar el estado y pide confirmación explícita antes de reemplazar
el tablero completo (incluidos tableros ya poblados), manteniendo monótonos `revision`,
`pendingOrderRevision` y `nextId`. Se conservan identificadores, versiones, fechas,
posiciones, filas eliminadas, evidencia, cierre personal y resumen anterior de los procesos.
Las tablas antiguas `checks` y `process_snapshots` se guardan como archivo histórico
en el backend, no se convierten en tareas activas duplicadas.

«Descargar» exporta el tablero completo en el formato Lamdera **versión 11** (`activities`,
`agenda`, `activity` con `requirements`, `workOrder` y `slotsDiarios`, `opportunities`,
`processes`, `process_templates` y archivo histórico). Los respaldos v9 y v10 se decodifican
de forma retrocompatible inicializando `slotsDiarios` vacío.
La importación normal de respaldos v1–v10 incorpora sus pendientes y trabajos al modelo nuevo
sin eliminarlos; el borrado selectivo puntual de actividades heredadas solo ocurre de forma
explícita mediante `scripts/MigrateActivities.elm` (`Backup.migrateLegacy`), nunca al iniciar
la aplicación ni al importar o restaurar un respaldo v9–v11. No es un archivo para restaurar
directamente en la aplicación JavaScript anterior.
No incluye claves, sesiones ni avisos de revisión de oportunidades o casillas de
procesos; esos avisos se consideran ya revisados al importar. Sí conserva el flujo
de aprobación de pendientes. Los pendientes completados de respaldos v1/v2 pasan
a «Completados» sin atribuirles un autor desconocido; los procesos antiguos se
consideran activos. Los motivos N/A antiguos se descartan al importar y no se exportan.

El respaldo JSON que descarga el tablero es distinto del snapshot binario completo del
backend local (`elm-stuff/lamdera/.lamdera-bem-dev`). El archivo JSON v11 sirve para
exportar e importar los registros compatibles entre entornos o esquemas mediante «Importar»;
no debe copiarse a `.lamdera-bem-dev`. Los scripts `npm run backup` y `npm run restore`
conservan y restauran el snapshot binario del mismo esquema de tipos, pero **no migran tipos**
entre versiones del modelo persistido. Antes de cambiar de esquema local, exporta siempre un
respaldo JSON y conserva una copia privada recuperable junto con el código anterior compatible.


No se añadieron paquetes para el tablero: `elm/file` y `elm/time` ya estaban
presentes y ahora se declaran como dependencias directas. No se añadieron servicios
externos ni un generador de páginas. `public/keyboard.js` conecta los atajos de
teclado con los botones existentes de Elm.

## Compilación y Evergreen

```sh
npm run check
```

Para este cambio se comprobó la compilación conjunta sin iniciar el servidor:

```sh
ELM_HOME="$PWD/node_modules/.cache/elm" lamdera make src/Frontend.elm src/Backend.elm --output=/dev/null
npm run build:css
```

Por indicación del usuario, no se añadieron tests ni se ejecutaron pruebas del
tablero. La revisión de reglas, autorización y vínculos fue estática; no se probaron
los flujos nuevos de la interfaz en navegador ni se modificaron datos locales.
El nuevo `TaskState` y el origen de pendientes cambian el modelo persistido; un
snapshot local anterior no constituye una migración al nuevo formato. Los respaldos
JSON con procesos de Entregas de 23 actividades tampoco son compatibles con las
9 actividades actuales: el importador exige los identificadores de la plantilla
actual. No se convierten automáticamente sus avances.

El remoto `lamdera` está asociado a `seguimiento`. La consulta pública del
19 de octubre de 2026 confirmó la versión publicada V1. La migración
`src/Evergreen/Migrate/V2.elm` prepara el reinicio completo autorizado por el
usuario: `ModelReset` lleva el backend y el frontend a sus respectivos `init`.
Al desplegar V2 se vacían el tablero, el historial y las sesiones; será necesario
iniciar sesión otra vez con las mismas claves configuradas en Lamdera. Los mensajes
V1 en tránsito se descartan para que no reapliquen operaciones ni datos anteriores.
Este reinicio corresponde a la transición V1 → V2, no a cada arranque.

`src/Evergreen/V1/` conserva los tipos anteriores y `src/Evergreen/V2/` contiene
la nueva instantánea generada por Lamdera. Ejecutar `lamdera check` verifica la
migración sin desplegarla ni borrar datos. No ejecutar `lamdera reset` para esta
transición: ese comando limpia la persistencia y las cachés locales, no prepara
la migración de producción.

La comprobación de V2 se ejecutó en una copia temporal: pasaron la compilación de
la aplicación, la migración Evergreen y la compilación optimizada. Se detuvo en
la configuración con `No CLI auth, please run lamdera login`. Falta autenticar
la CLI y repetir `lamdera check` antes del despliegue. No se desplegó V2 ni se
reiniciaron datos.

Se usó el compilador nativo ya instalado y una caché dentro de
`node_modules/.cache/elm`, mediante `ELM_HOME`, sin instalar herramientas globales.
Las futuras migraciones `src/Evergreen/` deben revisarse y conservarse en Git.

## Box y nueva gráfica (V3)

Box es una ubicación independiente del estado del registro. «▣ Mover a Box»
retira una tarea pendiente, oportunidad o responsabilidad de las vistas activas;
no la completa ni cambia aprobaciones, sugerencias, responsable o vínculos.
Box conserva su contador al plegarse. «Reactivar» devuelve un registro y
«Reactivar todos» devuelve todos mediante una operación con revisión del tablero.
Las posiciones de pendientes en Box quedan reservadas: el arrastre y el desplazamiento
numérico ordenan los elementos visibles sin ocupar esos lugares.
Los separadores no se envían a Box. Los procesos y sus casillas conservan sus reglas;
un pendiente vinculado en Box sigue impidiendo completar el proceso prematuramente.
Para editar o completar un registro en Box, primero hay que reactivarlo.

La gráfica coloca facilidad (`x`) en horizontal y el potencial existente (`z`) en
vertical. La cercanía (`y`) se conserva y controla el color: 1–2 verde (hay tiempo),
3–4 amarillo (se acerca), 5 rojo (crítico). Cambiar la posición modifica `x`/`z`,
nunca la cercanía. Las etiquetas tienen tamaño fijo y se separan dentro de cada fila
de potencial; la altura crece con su cantidad. Los nombres largos se abrevian
visualmente y se leen completos al seleccionar el detalle, mediante el título o
con lector de pantalla. El mapa se desplaza horizontalmente en pantallas pequeñas.
Los colores usan las paletas clara y oscura existentes.

### Actualizar a Box

Este procedimiento documenta la transición histórica V2→V3 de Box. No acredita compatibilidad del snapshot con los tipos nuevos de Trabajo Profundo ni migra a V4. Antes de recuperar datos con el código actual hay que revisar esa transición y el destino real; los datos locales desechables de esta ronda no verifican una recuperación de datos reales.

La consulta del 23 de octubre de 2026 identifica producción como V2.
`src/Evergreen/Migrate/V3.elm` conserva tablero, archivo histórico, sesiones,
identificadores, versiones, orden, aprobaciones, revisiones, vínculos y estados de
procesos; añade `OnBoard` a los registros existentes sin convertir `y` en `z`.
El frontend pide volver a entrar y descarta mensajes V2 en tránsito: un arrastre
antiguo significaba cercanía en vertical y no debe reinterpretarse como potencial.
No se ha desplegado V3. La migración V2 con reinicio pertenece a la versión
histórica ya publicada; no se utiliza para la transición V2 → V3.

**La migración Evergreen no convierte el snapshot de `lamdera live`.** El primer
arranque con un snapshot local anterior a Box queda bloqueado por `scripts/live.sh`;
no se modifica ese archivo. La marca privada `.local/box-schema-v1` solo se crea
al arrancar sin snapshot anterior, restaurar una copia con los mismos tipos o
activar una conversión binaria verificada.
No crear esa marca manualmente para saltarse el bloqueo ni usar `lamdera reset`.
La conversión local usa `scripts/convert-box.mjs` y el worker privado
`scripts/SnapshotBox.elm`; no usa el respaldo JSON, que omite ciertos avisos.
El worker decodifica V2 con los codecs generados por Lamdera, aplica la migración
V3 y vuelve a decodificar el resultado con los tipos actuales. Compara todos los
campos anteriores (incluidos revisiones, sesiones, historial, orden, vínculos y
`x`/`y`/`z`), las representaciones binarias de ida y vuelta y los recuentos.
Solo admite `OnBoard` como ubicación inicial. Si alguna comparación falla, no
emite un snapshot convertido. No cambiar la autenticación ni instalar paquetes
para ejecutar esta herramienta.

Preparación sin reemplazar datos ni arrancar servidores:

```sh
node scripts/convert-box.mjs
```

La herramienta muestra una carpeta privada nueva en `.local/box-conversion-*`.
Contiene `snapshot.original`, `snapshot.converted`, `comparison.json` y el código
con el que se compiló el conversor. No sobrescribe carpetas existentes. El informe
incluye IDs y huellas; estos archivos son privados y no deben copiarse a `public/`
ni incorporarse a Git. Puede indicarse otro archivo con `--snapshot` para trabajar
exclusivamente sobre una copia. No se tocan los respaldos de `respaldos/`.

Procedimiento de activación **pendiente de autorización**:

1. Revisar `comparison.json` y conservar el código anterior compatible. La copia
   preparada para esta actualización incluye `code-before-box.tar.gz`; corresponde
   al código Git anterior a Box, que estaba sin cambios de código al empezar.
   El cambio previo de README permanece en el repositorio actual.
2. Cerrar normalmente cualquier instancia del proyecto y sus pestañas antiguas.
   Si el snapshot cambió desde la preparación, volver a ejecutar la conversión.
3. Comprobar, sin activar, usando la ruta exacta mostrada por el conversor:

   ```sh
   node scripts/activate-box.mjs .local/box-conversion-<fecha>
   ```

4. Solo después de aprobar el reemplazo local:

   ```sh
   node scripts/activate-box.mjs .local/box-conversion-<fecha> --activate
   npm start
   ```

El activador comparte `.local/persistence.lock`, exige que Lamdera esté detenido,
comprueba el original, el candidato y las huellas de los tipos, y conserva una
copia adicional del snapshot y del código actual en `.local/box-activation-*`.
No rota los respaldos anteriores. Reemplaza el snapshot mediante un archivo
preparado y un renombrado, y crea la marca de compatibilidad. No inicia el servidor.
Si falta la marca tras una interrupción, el arranque queda bloqueado.
La comprobación de `lamdera login` es independiente de esta activación local.

Reversión: cerrar normalmente el servidor nuevo y conservar también el snapshot
con cualquier trabajo posterior. Extraer `code-before-box.tar.gz` en **otra carpeta
privada**, nunca encima del repositorio actual; allí colocar `snapshot.original`
en `elm-stuff/lamdera/.lamdera-bem-dev` y reutilizar las dependencias ya instaladas
mediante un enlace `node_modules` al del proyecto (sin instalar otras). Arrancar
esa copia con `ELM_HOME` apuntando a la caché existente y `npm start` recupera el
punto anterior a Box. No mezclar un snapshot V2 con el código V3 ni extraer el
README antiguo sobre el actual. Una vez cerrado el servidor nuevo y conservado
su snapshot, la recuperación en otra carpeta se prepara así (sustituir la fecha):

```sh
proyecto="$PWD"
copia="$proyecto/.local/box-conversion-<fecha>"
recuperacion=$(mktemp -d "$proyecto/.local/box-recovery.XXXXXX")
tar -xzf "$copia/code-before-box.tar.gz" -C "$recuperacion"
mkdir -p "$recuperacion/elm-stuff/lamdera"
cp -p "$copia/snapshot.original" "$recuperacion/elm-stuff/lamdera/.lamdera-bem-dev"
ln -s "$proyecto/node_modules" "$recuperacion/node_modules"
cd "$recuperacion"
ELM_HOME="$proyecto/node_modules/.cache/elm" npm start
```

Estos comandos no reemplazan el código ni los datos de la carpeta original. El trabajo posterior a la activación solo queda
en la copia nueva que se conservó; revertir no lo convierte de vuelta a V2.
No arrancar directamente `lamdera live` sobre los datos previos ni usar
`lamdera reset`.

### Verificación de Box

Se ejecutó `lamdera check` en una copia temporal: pasaron la aplicación,
la migración V3 y la compilación optimizada. Se detuvo en configuración por
`No CLI auth, please run lamdera login`; no se desplegó ni se hizo push.
También pasaron `npm run build:css`, `elm-format`, `bash -n` de los tres scripts
y `git diff --check`. No se instaló ninguna dependencia ni se añadió una suite
de tests, de acuerdo con las instrucciones del proyecto.

Se revisaron recorridos en Chromium con credenciales y registros ficticios:
Box individual y total para pendientes y mapa, exclusión en vistas y filtros,
retorno conservando aprobación/sugerencia y posiciones reservadas, movimiento
numérico y arrastre, edición desde Completados y reapertura, aprobación y revisión
de cumplimiento con espera de tres segundos, y casillas/vínculos de Entregas.
Box y el proceso persistieron al cerrar y reiniciar esa copia. Se revisaron
etiquetas coincidentes sin solapamiento, colores claros/oscuros y vista de 390 px
sin desbordamiento de página (el mapa tiene desplazamiento horizontal).
Los recorridos de interfaz solo utilizaron datos ficticios. Se completaron además
el arrastre de etiquetas (cambia facilidad/potencial, conserva cercanía/color),
la concurrencia entre Rolo y Dot (edición obsoleta rechazada tras enviar a Box),
un temporizador invalidado por otra edición y otro cancelado que no adelantó una
revisión nueva. Esa revisión nueva terminó después de su propio plazo de tres
segundos.

La copia del snapshot local anterior pasó la conversión binaria y la comparación
íntegra; el original y los respaldos permanecieron intactos. Otro snapshot
sintético cubrió cinco oportunidades y varios estados de pendientes, procesos,
revisiones y vínculos para comprobar también campos ausentes en los datos reales.
La activación y la restitución del snapshot se ensayaron únicamente en un clon
con datos ficticios, conservando tanto el original como el convertido. El activador
real solo se ejecutó en modo de comprobación: no se activó el candidato ni se
arrancó el entorno de uso real. Producción no se modificó.

## Candidata V6: tablero, requisitos y agenda (sin publicar)

La ronda del 20 de noviembre de 2026 integra Activos en tres columnas,
requisitos por ID, conversiones atómicas, orden de trabajos y agendado por
cantidad, con «Elegir celda inicial» separado. Terminar conserva los bloques ya
empezados sin declararlos realizados y libera los futuros;
convertir en pendiente retira todos los bloques; borrar definitivamente retira
el registro y su historial. Solo Rolo confirma impactos sobre dependientes.
El respaldo y la API distinguen `iniciado` de `realizado`; restaurar conserva
las revisiones del respaldo sin retroceder las del receptor.

El [diseño y mapeo V5→V6](docs/plan_context/candidata-v6.md) explica los módulos,
los gestos, el respaldo v7 y los límites. Se conservaron los formatos anteriores
y el contrato de escritura de la API. No hay dependencias nuevas.

Las correcciones y recorridos reales con datos ficticios están en
`HANDOFF-CORRECCIONES.md`: historial en cuatro vistas y arranques secuenciales
V5/V6 estables con puertos libres. Frontend, Backend, RPC y migración compilan.
El nuevo `lamdera check` se detuvo en HTTP525 al consultar producción, antes de
comprobar autenticación; el anterior había registrado `No CLI auth`.
No es una validación completa de entrega. La última versión comprobada fue V5. No se publicó, no se activaron datos reales y no se
verificó todavía un respaldo recuperable de la nube.

## Candidata V7: respaldo con reemplazo, rediseño compacto, atajos Emacs y procesos con plantillas editables (sin publicar)

La ronda de noviembre de 2026 incorpora sobre V6:

- **Importación desde respaldo sobre tableros con datos:** valida archivo (≤ 5 MB y decodificación completa), muestra diálogo de confirmación con resumen de registros y notificación final con botón OK; reemplaza el tablero atómicamente conservando `revision`, `pendingOrderRevision` y `nextId` monótonos.
- **Validación por defecto en Oportunidades y Responsabilidades:** las creadas por Rolo nacen validadas (`proposed = False`, `Reviewed`) y las de Dot nacen por validar (`proposed = True`, `NeedsReview UserOne`). Solo Rolo puede validar/confirmar, incluido clic directo en `!` sobre la etiqueta del mapa.
- **Rediseño compacto con Iosevka y mapa XY dinámico:** tipografía monoespaciada (`Iosevka` / variantes locales) en la interfaz y proporcional para notas/cuadros de texto; mapa 5×5 con cuadrícula CSS real cuya altura parte del mínimo de un elemento y crece solo al apilarse etiquetas.
- **Navegación estilo Emacs:** `n`/`p` cambian la sección enfocada cuando las secciones están cerradas; `Tab` abre la sección enfocada; `Shift+Tab` colapsa y vuelve a la lista de secciones; `Alt+n`/`Alt+p` recorren ítems; `Alt+f`/`Alt+b` cambian columnas; `Ctrl+o` crea pendiente; `Enter` edita o selecciona; `Ctrl+c Ctrl+c` completa el elemento enfocado; `Ctrl+a`/`Ctrl+e`/`Ctrl+k` en campos de texto (`public/keyboard.js`).
- **Procesos simplificados, plantillas editables y filtrado unificado:** los procesos se listan por fecha de inicio/creación con avance dinámico `(completadas/total)`, selección que filtra Pendientes y Trabajo Profundo (preseleccionando el proceso al crear nuevos elementos), y acciones Completar / Borrar para Rolo (borrar un proceso completado depura también sus pendientes y trabajos vinculados). Las plantillas (`Nueva OTI` y `Entregas` como base inicial editable) permiten a Rolo definir pendientes, responsables y secuencia (`requires`), que se materializan automáticamente como pendientes vinculados y requisitos previos en `board.activity.requirements` al crear un proceso.
- **Respaldo v8 y migración Evergreen V6→V7:** el respaldo exporta plantillas y procesos simplificados y admite archivos D1 v1 y Lamdera v2–v7. La importación de esos archivos y la migración conservan los registros de procesos y sus pendientes y trabajos vinculados cuando existen, pero omiten el detalle que se guardaba dentro de cada proceso antiguo: notas, evidencia, aplicabilidad, cumplimiento por responsable, avisos de revisión, cierre personal y resumen anterior. No crean pendientes para esos pasos. Conserva el respaldo original si necesitas consultar ese detalle.

### Checklist de promoción (tras aprobar Revisión 3)

La promoción está en pausa; la revisión actual es solo en desarrollo local.

1. Desde el tablero de producción local actual, descargar un respaldo JSON («Descargar respaldo»).
2. Detener producción local y ejecutar `npm run backup`.
3. Verificar `lamdera check` autenticado (`lamdera login` si falta).
4. Integrar `dev` en `main` en el repositorio principal y comprobar producción local (importando el respaldo JSON en V7 si el snapshot local anterior tenía tipos V6).
5. Solo tras validar en producción local, publicar a Lamdera nube (`lamdera deploy`) con respaldo previo de la nube.

## Candidata Etapa 7 (en copia aislada, sin publicar): actividades con ID estable, citas, vistas compactas y migración selectiva

Esta candidata evoluciona el tablero local en una copia aislada (sin commits, sin Evergreen, sin promoción a `main` ni despliegue):

- **Modelo unificado (`src/Domain.elm`, `src/WorkPlan.elm`, `src/BoardStore.elm`, `src/Activity.elm`):** sustituye las colecciones separadas de pendientes y trabajos por `Board.activities : Dict String Actividad`, manteniendo `schedule` para disponibilidad, comida, propuestas y contador de agenda. Cada `Actividad` conserva ID estable, título, responsable, versión, origen, orden, ubicación y estado, con modalidad `Simple (Maybe Link) | Trabajo Link (List Block) | Cita (Maybe Link) (List Block) | Separador`. Convertir simple ↔ trabajo conserva el mismo ID, vínculo, origen de plantilla y requisitos; pasar a trabajo exige vínculo si falta y volver a simple retira sus bloques. El avance de un proceso cuenta una vez por actividad vinculada (incluidas citas con vínculo) y cualquier actividad vinculada abierta bloquea el cierre del proceso.
- **Vistas compactas, tres columnas alineadas y citas (`src/Pending.elm`, `src/DeepWork.elm`, `src/ActivityUi.elm`, `src/Dashboard.elm`, `src/Calendar.elm`, `src/styles.css`):**
  - Barra superior unificada: filtro de estado enmarcado a la izquierda (`Activos`, `Completados`, `Descartados`, `Box`) aplicado a las tres columnas a la vez, y altas a la derecha (`Nuevo trabajo`, `Añadir pendiente`, `Añadir separador`). Las tres columnas (`Rolo`, `Trabajos y citas`, `Dot/Otros`) usan contenedores `<div>` homologados (`role="region"` e `inert` al guardar en la columna central) con encabezados alineados.
  - Foco diferido al siguiente `animationFrame` sobre `#pending-content` al abrir «Añadir pendiente» por botón o atajo `Ctrl+O` (incluso con el acordeón cerrado). Se retiraron el pie de atajos/Lamdera y las leyendas redundantes «Pendientes · N por resolver» y «N abiertos».
  - Filas en una sola línea con botón `R/C` («Requisitos / convertir») al final, estado de bloqueo únicamente en tooltip al pasar el cursor (`Bloqueado por: …`, sin repetir el título ni agregar líneas extra), indicadores de agendado (`●` total, `◐` parcial, `○` sin agendar), botones cortos (`↗`, `▦`, `Ed`, `✓`, `R/C`) y «Mover posiciones» trasladado al editor de trabajo. El editor de pendientes incluye `R` y estado de aprobación, permitiendo aprobar únicamente al usuario designado.
  - Calendario simplificado a **Semana · 6 días** por defecto y **Mes** (sin vistas Día ni Año). Alta, edición y filtrado («Sin vínculo» y por oportunidad/proceso) de citas con o sin vínculo, diferenciadas visualmente con etiqueta `Cita` y acento propio en claro y oscuro.
- **Respaldo JSON v9 y API (`src/Backup.elm`, `src/ActivityCodec.elm`, `src/WorkCodec.elm`, `src/BoardApi.elm`, `src/WorkApi.elm`, `docs/API_LLM.md`):** exporta JSON v9 con `activities`, `agenda`, `activity` (requisitos por ID estable y orden manual), oportunidades, procesos y plantillas; mantiene lectura retrocompatible de D1 v1 y Lamdera v2–v8. La API expone `modalidad`, `relacion: null` en citas sin vínculo y `actividadesVinculadas` en procesos sin ampliar permisos de Dot.
- **Alcance exacto de la migración selectiva (`scripts/MigrateActivities.elm` / `Backup.migrateLegacy`):**
  - Es una herramienta Elm independiente de una sola ejecución que lee un JSON anterior (v1–v8) sin modificar el archivo original ni conectarse al tablero y genera `seguimiento-migrado-v9.json`.
  - **Conserva íntegros:** todas las oportunidades y responsabilidades (IDs, campos, estados, revisiones, ubicación y coordenadas), procesos existentes, plantillas editables, disponibilidad/comida, revisiones del tablero y contadores (`nextId`).
  - **Inicia vacíos:** todos los pendientes y trabajos anteriores (sin importar estado o ubicación), junto con sus bloques, propuestas, requisitos, vínculos y orden manual, **sin regenerar** pendientes de procesos existentes ni reiniciar el tablero completo.
  - **Idempotencia y seguridad:** rechaza cualquier respaldo v9 o posterior para evitar que el borrado se repita al restaurar o reiniciar. La importación normal en la aplicación nunca ejecuta este borrado.
- **Recuperación y precaución con el snapshot local:**
  - El formato persistido (`BackendModel`) cambió. **No arranques esta candidata encima de un snapshot local `.lamdera-bem-dev` de una versión anterior ni uses `npm run restore` como migración de tipos.**
  - Antes de aplicar cualquier cambio al tablero real (solo con autorización explícita de Rolo): 1) descarga un respaldo JSON desde el tablero en uso y guárdalo en un lugar privado; 2) detén el tablero en uso y ejecuta `npm run backup` verificando que la copia privada y el código anterior compatible sean recuperables; 3) al aplicar en un entorno nuevo/limpio, importa el JSON migrado y coteja por ID y contenido que todas las oportunidades y responsabilidades coincidan y que pendientes y trabajos inicien vacíos. Para revertir, cierra el servidor nuevo y arranca en otra carpeta privada el código anterior compatible con su snapshot original (`respaldos/`) o su respaldo JSON original.
- **Estado de comprobación local y límites:** compilaron `src/Frontend.elm`, `src/Backend.elm`, `src/RPC.elm` y `scripts/MigrateActivities.elm`, y se regeneró `public/styles.css`. Se verificaron con Playwright (Chromium, claro y oscuro, datos ficticios en copia aislada): foco de alta por atajo y botón, tres columnas y encabezados alineados, cuatro estados simultáneos y selector `Dot`/`Otros`, editor de pendientes con `R` y aprobación restringida a quien corresponda (probado como Rolo y como Dot), recorrido completo simple → trabajo (3 bloques, 2 agendados) → proceso bloqueado → vuelta a simple conservando ID/vínculo/origen/requisito, trabajo sin agendar, movimiento numérico desde editor, citas con y sin vínculo (alta desde formulario y celda, edición, filtros y bloqueo de cierre de proceso) y exportación/restauración íntegra de respaldo v9. Quedan abiertos la revisión y aprobación de Rolo, la decisión de aplicación real y cualquier paso de Evergreen (`/_i`, `lamdera check`, commits, push o despliegue).

## Ronda 5 / Candidata V9 (en `seguimiento-dev`, rama `ronda-5`, sin publicar)

Implementada en Elm puro y CSS (sin JavaScript ni suites de pruebas automatizadas) sobre la base `V8`:

- **Acordeón de 3 secciones en orden:** `Trabajo Profundo y Pendientes` → `Oportunidades y responsabilidades` → `Procesos` (retirada la sección separada de Pendientes y el enlace superior correspondiente), con ancho máximo fijo (`max-w-[90rem]`) constante entre colapsado y desplegado.
- **Vista unificada de Pendientes y Calendario:** panel lateral izquierdo de pendientes (`Rolo | Dot | Otros`, filtros compactos `Activos | Box | Completados | Descartados`, ancho acotado `minmax(18rem, 23rem)`) pegado al calendario semanal de **3 días** (`hoy`, `+1`, `+2`) en horario **`07:30–22:30`** (30 bloques de media hora, conservando `slot.index = 0` para compatibilidad histórica) con columna **«Pendientes hoy»** visible únicamente cuando `hoy` está en pantalla. La columna alinea `07:30–08:00` y `22:00–22:30` en media hora y `08:00–22:00` en bloques de 1 hora (hasta 4 pendientes por hora); arrastrar un pendiente a una hora de hoy lo oculta del listado activo izquierdo (y `×` lo devuelve). Palomear un pendiente lo registra en hoy (conservando su hora si ya estaba colocado o usando la hora actual).
- **Cabecera de 3 columnas y Box para trabajos:** `Nuevo trabajo o cita` / edición (con `Completar`, `Mandar a Box`, `Descartar` y formulario completo de relación nueva: Facilidad, Caliente, Potencial, Por validar y Notas), `Trabajos no agendados` (clic simple abre edición, acepta arrastre Pendiente → Trabajo incluso cerrado) y `Trabajos rezagados` (salta al día más antiguo y resalta el bloque). Los trabajos/citas en Box conservan bloques realizados, liberan los futuros y reaparecen en `Trabajos no agendados` al reactivarse desde el filtro `Box` del panel lateral. Un trabajo con bloques realizados no puede convertirse en pendiente (regla aplicada a todos los usuarios en backend, `R/C`, arrastre y API).
- **Oportunidades, purga > 1 mes y API HTTP ampliada para Dot:** clic simple en el mapa filtra y salta a Trabajo Profundo (debounce puro en Elm de `260 ms` para no romper el doble clic real que abre Detalle sin cerrar la sección); `Escape` cancela el filtro fuera de inputs/modales; tres botones con recuadro en Detalle y etiqueta `Cercanía` → `Caliente` (conservando la clave JSON `cercania`). Purga de completados con más de 30 días mediante botón con confirmación. En la API ([docs/API_LLM.md](docs/API_LLM.md), [docs/DOT_INSTRUCTIVO.md](docs/DOT_INSTRUCTIVO.md)): corrección de `POST /_r/completar-pendiente` y validación temprana en `checkWrite`; operación `terminar` en `POST /_r/gestionar-agenda` con `avisoDot: true` en terminados y confirmable con `!` por Rolo; `ubicacion` en `POST /_r/trabajo-profundo`; separadores (`tipo: "separador"`) y `revisionOrden` en `POST /_r/pendientes`; y rutas `mover-pendiente`, `crear-separador`, `editar-separador`, `borrar-separador`, `mover-a-box` y `reactivar-box` (con alias `cita`/`responsabilidad`).
- **Respaldo v11 y migración Evergreen `V8 → V9`:** exporta JSON **v11** (`activity.slotsDiarios`) y lee v1–v10 de forma retrocompatible. La consulta a `https://seguimiento.lamdera.app/_i` confirmó producción en `v: 8`. Se generó y ajustó `src/Evergreen/V9/` y `src/Evergreen/Migrate/V9.elm` sin `ModelReset` ni `Debug.todo`: `backendModel` preserva el 100 % de los datos e inicializa `activity.dailySlots = Dict.empty`, y `frontendModel` conserva `key`, `nextRequest + 1` y `theme` pidiendo volver a entrar. Compilación de `Frontend`, `Backend`, `RPC` y `Evergreen.Migrate.V9` con `Success!`. En copia desechable, `lamdera check` compiló proyecto y migración Evergreen sin errores, deteniéndose únicamente en `Checking config...` con `No CLI auth, please run lamdera login` (pendiente autenticar CLI y repetir `lamdera check` antes de `lamdera deploy`).

## Auditoría de dependencias

La última auditoría, realizada al retirar Elm Land, pasó de 19 a **5 alertas
altas**, todas derivadas de `braces` 3.0.3:
[GHSA-vfj7-8cjw-p6xm](https://github.com/advisories/GHSA-vfj7-8cjw-p6xm).
Los paquetes señalados fueron `braces`, `chokidar`, `micromatch`, `fast-glob` y
`tailwindcss`. En esa revisión no había parche publicado de `braces`.

Se conservan Tailwind 3 y los overrides PostCSS 8.5.30 y
postcss-selector-parser 7.1.6. Esta modificación no cambió las dependencias npm.
