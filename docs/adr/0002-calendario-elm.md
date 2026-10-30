# ADR 0002: reutilizar y adaptar wolfadex/elm-calendar

Fecha de registro: 29 de octubre de 2026. Estado: aceptado e implementado localmente; sin despliegue.

## Contexto

Rolo pidió aprovechar [wolfadex/elm-calendar](https://github.com/wolfadex/elm-calendar). Su módulo ofrece cuatro vistas y personalización de celdas de mes/año y encabezados. Las filas originales de día/semana recorren 24 horas enteras y construyen internamente sus celdas.

Trabajo Profundo necesita posiciones de media hora entre 07:00 y 23:00, arrastre, bloqueos y propuestas. La vista de varios días debe mostrar seis fechas: una anterior a la seleccionada, esa fecha y cuatro posteriores, con flechas que avanzan un día. Mes y año resumen únicamente trabajo realizado mediante cinco colores. La API pública original no cubre esas celdas ni reglas.

## Decisión

Adaptar el módulo en `src/Calendar.elm` a partir de la versión 1.0.1, revisión fijada [`15735c5cdd0ebe0ca72c05e39b7a70faa9dd6d5a`](https://github.com/wolfadex/elm-calendar/tree/15735c5cdd0ebe0ca72c05e39b7a70faa9dd6d5a). Conservar la atribución y la licencia BSD de tres cláusulas en [public/licenses](../../public/licenses/README.txt), junto al aviso completo.

Se mantienen configuración, utilidades de fecha y renderizadores de mes/año. Se añade personalización de celdas de media hora y se adapta día/semana a 07:00–23:00 y a la ventana móvil de seis fechas. `DeepWork` aporta bloques, marcas de realizado y eventos; `WorkPlan` conserva las reglas de disponibilidad, propuestas y aceptación.

Una fecha de referencia válida determina todas las columnas `-1, 0, +1, +2, +3, +4`. Navegar cambia esa referencia; el reloj real del dominio se calcula aparte. Las fechas civiles se gestionan con `justinmimbs/date` 4.1.0, incorporado desde la caché disponible, y su dependencia indirecta `elm/parser` 1.1.0.

La ronda visual del mismo día añade `withWindowDays`: `DeepWork` elige 1 fecha hasta 640 px, 3 fechas hasta 1023 px y 6 en escritorio. Con tres fechas se muestra `-1, 0, +1`; con una, solo la seleccionada. El calendario sigue siendo una vista sin reglas de negocio. El menú compacto sigue el patrón de [disclosure de W3C](https://www.w3.org/WAI/ARIA/apg/patterns/disclosure/), con botón accesible y `aria-expanded`; el estado del borrador y de sus acciones permanece en Elm.

## Consecuencias y alternativas

La adaptación conserva la base solicitada y permite modificar las celdas internas. Obliga a mantener las diferencias locales y su atribución. Usar únicamente la API pública original no cubría las medias horas y el rango requerido; reescribir todo aprovecharía menos el código indicado. No se incorpora un calendario JavaScript.

La compilación local de la integración está comprobada. Los recorridos visuales y sus límites se registran en [PLAN.md](../../PLAN.md); este ADR no acredita todos los gestos ni una publicación. [Diseño implementado](../plan_context/trabajo-profundo-diseno.md).
