# Continuidad de Box y gráfica de oportunidades

Documento de entrega para Rolo y para continuar en otra sesión. Fecha de registro: 23 de octubre de 2026. Proyecto: `/home/a1rolo/Documents/dev/Seg/seguimiento-lamdera`.

**Decisión posterior a esta entrega:** los datos de uso real están en la nube de Lamdera. La activación local descrita aquí es opcional, no un requisito para publicar ni el siguiente paso obligatorio. `npm start` ya no crea respaldos adicionales al cerrar; `npm run backup` permite hacerlos manualmente con el servidor local detenido y conserva las cinco copias más recientes. Estos scripts no respaldan ni migran la nube.

Los dos cambios están implementados y se verificaron en un entorno aislado. La copia de los datos locales anteriores ya se convirtió y comparó, pero **no se ha activado sobre los datos de uso real**. No se hicieron commits, push ni despliegues. La autorización para activar sigue pendiente.

## Qué se pidió y qué se aprobó

Rolo necesita apartar temporalmente los pendientes en los que ya trabajó y que están esperando respuesta, sin darlos por terminados. Box debe admitir pendientes, oportunidades y responsabilidades; ocultarlos de las vistas activas y gráficas; conservar sus datos y devolverlos manualmente a su sección, uno por uno o todos juntos. No debe haber reactivación por temporizadores.

También pidió cambiar la gráfica: facilidad en horizontal, potencial o beneficio potencial en vertical y cercanía expresada por color. Los proyectos deben aparecer como etiquetas con su nombre, en lugar de círculos de distintos tamaños.

Se inspeccionaron los datos antes de cambiar la gráfica. Ya existían tres valoraciones independientes: `x` era facilidad, `y` cercanía y `z` potencial, usado anteriormente para el tamaño de las burbujas. Se conservan las tres; no se inventaron valoraciones ni se convirtió cercanía en potencial.

El usuario aprobó expresamente este diseño:

- Box es una pausa independiente que conserva estado, responsable, vínculos y orden al reactivar.
- Cercanía de 1–2: verde, hay tiempo. De 3–4: amarillo, se acerca. Valor 5: rojo, crítico.
- Usar `x` para facilidad horizontal, `z` para potencial vertical y `y` para color.

Esta aprobación no incluye activar los datos reales ni publicar. No hace falta volver a preguntar por el mismo diseño.

## Cómo se implementó Box y por qué

Se añadió `Location = OnBoard | InBox` a oportunidades y pendientes. La ubicación está separada del estado de trabajo: enviar algo a Box no lo completa, descarta ni cambia su aprobación. Las responsabilidades comparten el modelo de oportunidades, por lo que usan el mismo mecanismo.

El tablero muestra una sección plegable Box con contador, tipo de registro y acción «Reactivar». «Reactivar todos» realiza una sola operación validada contra la revisión del tablero. La acción de enviar a Box está separada de completar. Para editar o completar un registro que está en Box, primero se reactiva.

Las consultas de las vistas activas, los filtros y la gráfica excluyen Box. El orden completo de pendientes sigue conservando sus posiciones: al ordenar los visibles se respetan los espacios reservados de los que están en Box. Reactivar no los añade simplemente al final.

El backend valida las transiciones y las versiones de los registros. Cambiar de ubicación incrementa la versión; así una edición, un arrastre o un temporizador anterior no puede aplicarse sobre una revisión distinta. No se permite enviar separadores ni pendientes plenamente completados a Box. Un cumplimiento aún pendiente de revisión conserva ese estado.

Los vínculos con procesos se conservan. Pausar un pendiente vinculado no cambia el avance de sus casillas ni permite completar el proceso mientras ese pendiente siga sin terminar.

## Cómo cambió la gráfica y por qué

Ahora mover una etiqueta cambia facilidad y potencial (`x`, `z`). La cercanía (`y`) solo cambia al editar esa valoración y determina el color. Arrastrar hacia arriba no convierte un proyecto en más urgente.

Las etiquetas tienen tamaño fijo de 200 × 32 px. Los nombres largos se recortan visualmente, pero quedan completos en el título, el nombre accesible y el detalle. Las etiquetas de una misma fila de potencial se distribuyen en carriles; la altura de la gráfica crece según su cantidad para evitar solapamientos.

La gráfica mantiene un ancho mínimo de 840 px y desplazamiento horizontal interno en móviles. Es una decisión de legibilidad: en una pantalla estrecha se desplaza el mapa sin desbordar toda la página. Los colores tienen variantes para los temas claro y oscuro existentes.

## Archivos cambiados

| Archivo | Cambio y motivo |
| --- | --- |
| [src/Domain.elm](src/Domain.elm) | Ubicación, nuevas operaciones y consultas de elementos visibles. Separa pausa de estado y conserva el orden completo. |
| [src/BoardStore.elm](src/BoardStore.elm) | Validaciones de Box y reactivación, control de versiones, orden con posiciones reservadas y movimiento de gráfica sobre `x`/`z`. Las reglas se aplican en backend. |
| [src/Box.elm](src/Box.elm) | Nuevo módulo de interfaz para contador, lista y reactivación individual o total. |
| [src/Dashboard.elm](src/Dashboard.elm) | Integra Box y sus mensajes con los bloqueos y avisos de guardado del tablero. |
| [src/Pending.elm](src/Pending.elm) | Acción discreta de Box, exclusión de listas activas y protección de revisiones obsoletas. |
| [src/Opportunities.elm](src/Opportunities.elm) | Etiquetas, posiciones, colores, filtros y acción de Box para oportunidades y responsabilidades. |
| [src/Backup.elm](src/Backup.elm) | Respaldo JSON formato 5 con ubicación. Los formatos anteriores 1–4 inician en `OnBoard`. |
| [src/styles.css](src/styles.css) y [public/styles.css](public/styles.css) | Paletas de cercanía para claro y oscuro; el segundo archivo es CSS generado. |
| [src/Evergreen/V3/](src/Evergreen/V3/) | Tipos V3 congelados generados por Lamdera para la evolución del modelo. |
| [src/Evergreen/Migrate/V3.elm](src/Evergreen/Migrate/V3.elm) | Conversión explícita V2 → V3 que conserva los datos existentes. |
| [scripts/](scripts/) | Herramientas de protección, conversión y activación local descritas abajo. |
| [README.md](README.md) | Comportamiento, verificación, conversión y recuperación. Se preservó la modificación que ya tenía antes de este trabajo. |

## Por qué existe la carpeta scripts

La carpeta ya existía. Contenía las herramientas de arranque, respaldo y restauración: `live.sh`, `persistence.sh`, `restore.sh` y también `setup-access.mjs`. No es otra aplicación ni un servicio externo.

Se modificaron los tres scripts de persistencia para impedir que un arranque interprete el snapshot antiguo con los tipos nuevos. Comparten el bloqueo `.local/persistence.lock` y usan una marca privada de compatibilidad, `.local/box-schema-v1`. No crear esa marca a mano para saltarse la protección.

Se añadieron estas herramientas:

- `SnapshotBox.elm`: worker de conversión, fuera de `src` y del paquete de la aplicación. Decodifica el modelo V2, aplica la migración V3 y verifica el resultado con los tipos actuales.
- `convert-box.mjs`: lee el snapshot anterior, conserva una copia y produce un candidato en una carpeta privada nueva. Compara todos los campos anteriores y la codificación binaria de ida y vuelta. No reemplaza los datos de uso real ni arranca un servidor.
- `activate-box.mjs`: por defecto solo comprueba si una conversión está lista. Únicamente con `--activate` respalda y reemplaza el snapshot local. Exige Lamdera detenido, toma el bloqueo y verifica huellas de datos y tipos. Tampoco arranca el servidor.

Estas herramientas nuevas no se ejecutan automáticamente por abrir la aplicación. `npm start` sí utiliza el `live.sh` ya existente, ahora con la protección de compatibilidad.

## Migración y conservación de datos

La consulta realizada durante la implementación identificó producción como V2. La nueva migración V3 conserva tablero, historial, sesiones, clientes, identificadores, responsables, versiones, orden, relaciones, valoraciones, aprobaciones, revisiones y estados de procesos. Los registros existentes empiezan en `OnBoard`.

El frontend pide iniciar sesión otra vez y descarta mensajes V2 en tránsito. Esto evita reinterpretar un arrastre antiguo —que cambiaba cercanía en vertical— como un cambio de potencial, o reaplicar temporizadores anteriores.

La migración histórica `Migrate/V2.elm` contiene un reinicio que pertenecía a la transición anterior V1 → V2. No se modificó ni se debe reutilizar para V3. **La migración V3 no reinicia el backend.**

Evergreen no convierte por sí solo el snapshot de `lamdera live`. Por eso se preparó además la conversión binaria local. No se utilizó una exportación JSON para esta operación: ese respaldo tiene una limitación previa y omite algunos avisos de revisión que el snapshot binario sí conserva.

### Copia privada preparada

Ruta dentro del proyecto:

```text
.local/box-conversion-2026-10-23T05-09-28-860Z/
```

Contiene `snapshot.original`, `snapshot.converted`, `comparison.json`, `verification.json`, `synthetic-comparison.json`, el código de construcción y `code-before-box.tar.gz`. El archivo de código anterior corresponde a `HEAD` antes de Box; la modificación previa del README sigue en el checkout actual.

La comparación dio igualdad de todos los campos anteriores y de las representaciones binarias de ida y vuelta. Los recuentos antes/después fueron iguales: 0 oportunidades, 3 pendientes, 1 proceso, 1 sesión y 7 clientes. Todos los registros convertidos empiezan en tablero.

Al preparar este documento se volvió a comprobar que el snapshot de uso real y `snapshot.original` tienen la misma huella SHA256:

```text
ec592dd5db979d1630315dbc30a271ca40bca16590e97dc0e5b4e06ba0d1e6d7
```

La marca `.local/box-schema-v1` sigue ausente. La conversión está preparada, no activada. Estos archivos son privados: no añadirlos a Git ni copiarlos a `public/`. No se rotaron ni reemplazaron los respaldos anteriores.

## Verificaciones realizadas

Los siguientes resultados corresponden a la implementación anterior a este documento. En esta solicitud solo se revisaron archivos, estado Git, informes y huellas; no se volvieron a ejecutar recorridos ni servidores.

### Compilación y revisión

- Compilación de la aplicación normal y optimizada: aprobada.
- `lamdera check` en copia aislada: compilación de aplicación, migración V3 y compilación optimizada aprobadas. El comando completo terminó con error en configuración: `No CLI auth, please run lamdera login`.
- Generación de CSS, validación de formato Elm, sintaxis de scripts y `git diff --check`: aprobadas durante la implementación.
- No se instalaron dependencias ni se añadió o ejecutó una suite de tests. Se respetó la instrucción del proyecto y se realizaron comprobaciones manuales en navegador con datos ficticios.

El bloqueo de autenticación de la CLI sigue pendiente. Es independiente de la conversión y activación local; no se cambió la autenticación de la aplicación para resolverlo.

### Recorridos manuales en el entorno aislado

- Box individual y total; exclusión en listas, filtros y gráfica; retorno con aprobación, sugerencias, responsable y orden conservados.
- Orden numérico y arrastre de pendientes con posiciones de Box reservadas.
- Edición desde Completados, reapertura y aprobación; revisión del cumplimiento respetando los tres segundos.
- Procesos de Entregas: casillas, avance y vínculo del pendiente conservados al enviarlo a Box y reactivarlo.
- Persistencia de Box y proceso después de cerrar y reiniciar la copia aislada.
- Gráfica: etiquetas coincidentes separadas, nombres largos, temas claro/oscuro y pantalla de 390 px con desplazamiento interno.
- Movimiento de etiquetas con teclado y ratón. Un arrastre comprobado cambió `(x,y,z)` de `(3,3,4)` a `(4,3,3)` y conservó el color.
- Concurrencia entre dos clientes: guardar una edición obsoleta después de que el otro enviara el registro a Box fue rechazado sin sobrescribirlo.
- Temporizadores obsoletos: una edición invalidó la revisión en espera; un temporizador cancelado no confirmó una revisión nueva. La nueva terminó tras su propio plazo, medido en 3388 ms.

Se convirtió también un snapshot sintético con cinco oportunidades, cinco pendientes y un proceso para cubrir estados, valoraciones y revisiones ausentes del snapshot real. La activación y posterior restitución se ensayaron solo en un clon con datos ficticios, conservando el original y el convertido. El activador del proyecto real se ejecutó únicamente en modo de comprobación.

Estas comprobaciones no equivalen a haber probado la interfaz con los datos reales ni a una activación real. Las capturas de revisión y algunas copias de navegador están en `/tmp`; pueden desaparecer. Los informes principales permanecen en la carpeta privada indicada arriba.

## Estado de Git y límites para continuar

Los cambios están sin commit y sin preparar en el checkout original de la rama `main`. No se creó una rama ni un worktree. Git indica un commit por delante de `origin/main`; ese commit ya existía antes de este trabajo.

El usuario está revisando los archivos antes de hacer su commit. Esto no autoriza al agente a preparar ni ejecutar uno. Conservar los cambios existentes, especialmente los del README. Este documento se añadió como otro archivo de documentación.

No instalar dependencias, cambiar credenciales, ejecutar `lamdera reset`, importar el respaldo privado antiguo ni arrancar directamente el código nuevo sobre el snapshot anterior. No ejecutar arranque/restauración sobre datos reales como prueba ni detener el servidor del usuario.

## Cómo retomar en otra sesión

1. Leer este documento, `../AGENTS.md`, las normas globales indicadas allí y la sección «Box y nueva gráfica (V3)» del README. Las secciones antiguas del README describen etapas previas; no confundir su reinicio V2 ni sus verificaciones históricas con esta evolución V3.
2. Revisar `git status` y el diff actual antes de editar: el usuario puede haber cambiado archivos desde esta entrega. No asumir que las huellas o el snapshot siguen siendo los mismos.
3. Continuar la revisión de código con Rolo. El diseño de Box y de los ejes/colores ya está aprobado. Si cambia el modelo, volver a preparar y comparar la conversión.
4. Mantener separadas las autorizaciones: revisar/compilar no autoriza activación; activar localmente no autoriza publicación. No reconfirmar el diseño ya aprobado.

### Activación local propuesta, aún pendiente

La acción que falta aprobar es reemplazar el snapshot local anterior por el candidato verificado y después arrancar la aplicación actualizada. No afecta a producción. Requiere cerrar normalmente el servidor de este proyecto y sus pestañas antiguas; si los datos cambiaron, primero debe prepararse una conversión nueva.

Desde el directorio del proyecto, la comprobación sin reemplazo es:

```sh
node scripts/activate-box.mjs .local/box-conversion-2026-10-23T05-09-28-860Z
```

Solo tras autorización explícita y una comprobación satisfactoria:

```sh
node scripts/activate-box.mjs .local/box-conversion-2026-10-23T05-09-28-860Z --activate
npm start
```

El activador crea un respaldo adicional privado del snapshot y del código en `.local/box-activation-*`, verifica original y candidato y reemplaza el snapshot mediante renombrado. Si el original o los tipos cambiaron, debe rechazar la operación. No saltarse ese rechazo creando la marca manualmente.

Para volver al punto anterior, cerrar normalmente el servidor nuevo y conservar sus datos posteriores. Recuperar el código de `code-before-box.tar.gz` y `snapshot.original` en **otra carpeta privada**, siguiendo el procedimiento del README. No extraer encima del checkout actual ni mezclar snapshot V2 con código V3. La vuelta a V2 no traduce el trabajo nuevo realizado después de activar; hay que conservar por separado ese snapshot V3.

### Pendientes concretos

- Revisión de código del usuario antes de su commit.
- Autorización de activación local y posterior comprobación de arranque con los datos migrados reales.
- Resolver `lamdera login` y repetir `lamdera check` completo antes de cualquier futura publicación autorizada. No hacer login ni desplegar por iniciativa propia.
- Cualquier commit, push o despliegue requiere la autorización que corresponda; ninguno se hizo en esta tarea.

No falta una decisión sobre el significado de las escalas ni los colores. El siguiente paso operativo es decidir sobre la activación local, después de terminar la revisión que Rolo está haciendo.
