<!-- keywords: ventana, barra de herramientas, barras de herramientas, barra lateral, pestañas, pantalla de inicio, interfaz, indicador de página, controles, adjuntos, window, toolbar, toolbars, sidebar, tabs, start screen, interface, page indicator, controls, attachments, barra de estado, Inspector, status bar -->
<!-- source: a5880cff677d -->

# La ventana de VectorPDF

Cada ventana de VectorPDF tiene una barra de herramientas, una barra lateral y el propio documento. Las ventanas pueden contener varios documentos como [pestañas](tabs-and-windows.md).

## Barra de herramientas

| Control | Qué hace |
| --- | --- |
| Título del documento | Muestra el nombre del documento. Haz clic en él con el botón derecho para ver los favoritos y los grupos de pestañas. |
| Zoom | Los botones − y + cambian el zoom por pasos. Haz clic en el porcentaje para escribir el tuyo. |
| Rotate Left y Rotate Right | Giran la vista. Esto no modifica el PDF guardado. |
| Two-Page Mode | Muestra las páginas una al lado de la otra, como un libro abierto. |
| Horizontal Scrolling | Dispone las páginas de izquierda a derecha, tantas como quepan en la ventana. |
| Markup Toolbar | Muestra las [herramientas de anotación](text-markup.md). |
| Measurement Toolbar | Muestra las [herramientas de medición](measure.md). |
| Page | Las flechas avanzan de página en página. Haz clic en el número de página para escribir la que quieras. |

Consulta [Zoom, rotación y disposición de página](zoom-and-layout.md) para obtener más información sobre estos controles.

## Barra lateral

Las pestañas de la parte superior de la barra lateral permiten pasar de una vista a otra:

- **Outline & Thumbnails:** la [tabla de contenido, o una miniatura de cada página](outline-and-thumbnails.md).
- **Search:** los [resultados del documento actual](search.md). Puedes mover Search al lado derecho de la ventana para verla [junto al esquema](search.md#see-results-beside-the-outline). Para buscar en todas las pestañas de la ventana, pulsa ⇧⌘F: consulta [Buscar en todas las pestañas de una ventana](search.md#search-all-the-tabs-in-a-window).
- **Anchors:** los [lugares que has guardado](anchors.md).
- **Document:** lo que contiene el documento además de sus páginas: sus [capas](layers.md), sus [archivos adjuntos](attachments.md), sus [firmas digitales](digital-signatures.md) y, si los activas en Ajustes, sus [campos de formulario, enlaces y destinos](document-tab.md). Elige qué mostrar en el menú de la parte superior de la pestaña. Esta pestaña solo aparece cuando el documento tiene al menos uno de ellos.
- **Comments:** [todas las anotaciones, con sus respuestas y su estado](draw-and-notes.md#see-all-annotations).
- **Ask About This Document:** el [Agent](agent.md). Esta pestaña aparece en macOS 26 o posterior, a menos que hayas desactivado [Use Agent](settings.md) en Settings.

Usa el botón de la barra lateral de la barra de herramientas para mostrar u ocultar la barra lateral. VectorPDF recuerda si la mostraste u ocultaste para cada documento. La primera vez que abres un documento, la barra lateral se muestra salvo que el documento tenga solo una o dos páginas y nada para la barra lateral: ni índice, ni capas, anotaciones o archivos adjuntos. Un documento corto con archivos adjuntos o capas se abre en la pestaña Document mostrándolos, y uno con anotaciones, en la pestaña Comments.

## Barras de herramientas adicionales

Debajo de la barra de herramientas principal aparecen tres barras de herramientas cuando las necesitas. Elígelas en el menú View:

- **Markup** (⇧⌘A) contiene las [herramientas de anotación](text-markup.md).
- **Measurement** (⇧⌘M) contiene las [herramientas de medición](measure.md).
- **Redact** (⌥⌘R) contiene las [herramientas de censura](redact.md).

El menú View también puede mostrar una barra de estado bajo la página, reglas, una cuadrícula, el Inspector junto a la página y un navegador en la esquina. Consulta [Reglas, barra de estado e Inspector](rulers-and-inspector.md).

## Menús de clic derecho

Muchos comandos también están en los menús que aparecen al hacer clic con el botón derecho, o con la tecla Control pulsada, en el documento, la barra lateral o la barra de herramientas. Consulta [Menús de clic derecho](right-click-menus.md).

## Indicador de página

Cuando cambias de página, aparece por un momento un pequeño indicador de página sobre el documento, con flechas para ir a la página anterior y a la siguiente. Mientras se muestra la barra de herramientas Measurement, también indica la escala del plano de la página.

## Pantalla de inicio

Una ventana o pestaña vacía muestra la pantalla de inicio, con la zona para soltar archivos y, a continuación, Tab Groups, Favorites y Recent Documents. Haz clic en una fila para abrirla. Mantén el puntero sobre una fila y haz clic en el botón •••, o haz clic en la fila con el botón derecho, para abrirla en una pestaña o ventana nueva, mostrarla en el Finder o quitarla.

La pantalla de inicio muestra hasta tres grupos de pestañas y cinco favoritos. El menú Favorites los muestra todos.
