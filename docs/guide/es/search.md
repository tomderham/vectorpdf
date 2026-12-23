<!-- keywords: buscar, búsqueda, buscar siguiente, mayúsculas y minúsculas, palabra completa, búsqueda inteligente, patrones ignorados, expresión regular, etiquetas, búsquedas recientes, historial de búsqueda, sección, esquema, tabla de contenido, lado derecho, junto al esquema, mover la búsqueda, todas las pestañas, cada pestaña, otras pestañas, sección siguiente, sección anterior, solo secciones, contraer, ocultar resultados, buscar en todas las pestañas, relevancia, más relevantes, combinar secciones, mismo número, faltan resultados, sin resultados, ruta de la sección, jerarquía, mostrar en el esquema, enmienda, norma, search, find, find next, match case, whole word, smart search, ignored patterns, regular expression, regex, tags, recent searches, search history, section, outline, table of contents, right side, beside the outline, move search, all tabs, every tab, other tabs, next section, previous section, sections only, collapse, hide results, find in all tabs, relevance, ranked, most relevant, combine sections, same number, missing results, no results, section path, breadcrumb, hierarchy, show in outline, amendment, standard, PDF -->
<!-- source: 11b488d9dd54 -->

# Buscar en un documento

## Buscar texto

1. Pulsa ⌘F. VectorPDF muestra la pestaña Search en la barra lateral, o a la derecha de la ventana si la [has movido allí](#see-results-beside-the-outline).
2. Escribe lo que buscas. Los resultados aparecen a medida que se encuentran, empezando por la página en la que estás.

Los resultados se muestran por página, cada uno con el texto que lo rodea, y todas las coincidencias se resaltan en el documento. En un documento con [esquema](outline-and-thumbnails.md), los resultados también se agrupan por la sección en la que están. El nombre de la sección se queda en la parte superior de la lista mientras recorres sus resultados. Para ver [de qué secciones más amplias forma parte](#see-where-a-section-is), coloca el puntero sobre él o haz clic en él con el botón derecho.

## Moverse entre los resultados

| Para | Haz esto |
| --- | --- |
| Ir al resultado siguiente | Pulsa Return o ⌘G, o haz clic en la flecha hacia abajo |
| Ir al resultado anterior | Pulsa ⇧Return o ⇧⌘G, o haz clic en la flecha hacia arriba |
| Ir a cualquier resultado | Haz clic en él |
| Recorrer la lista | Haz clic en un resultado y pulsa las teclas de flecha |
| Ir al primer resultado de la sección siguiente | Pulsa ⌥⌘G o ⌥Return, o ⌥ con una tecla de flecha en la lista |
| Ir al primer resultado de la sección anterior | Pulsa ⇧⌥⌘G o ⇧⌥Return |
| Ir al primer resultado de una sección | Haz clic en el nombre de la sección |

Haz clic con el botón derecho en un resultado para [crear un ancla](anchors.md) a partir de él o abrirlo en una ventana nueva.

### Ver dónde está una sección {#see-where-a-section-is}

Haz clic con el botón derecho en el nombre de una sección en los resultados para ver dónde está en el esquema: las secciones de las que forma parte, de arriba abajo, y después la propia sección. Elige una para ir a su título. El menú también incluye:

- **Show in Outline:** abre el esquema en la barra lateral y selecciona la sección, sin mover la página.
- **Copy Section Path:** copia los nombres de todos los niveles.
- **Hide Results** o **Show Results:** contrae o despliega los resultados de la sección en la lista.

También puedes colocar el puntero sobre el nombre para ver la misma ruta. Cuando se [combinan](#standards-and-their-amendments) secciones de varias pestañas, el menú muestra la ruta de cada pestaña.

### Ver solo las secciones {#see-just-the-sections}

Cuando una búsqueda encuentra muchos resultados, puede ser más fácil moverse entre las secciones que los contienen. Haz clic en el triángulo que hay junto al nombre de una sección para ocultar o mostrar sus resultados; el número que hay junto al nombre indica cuántos tiene. Para ocultar los resultados de todas las secciones, haz clic en el botón de opciones que hay junto al campo de búsqueda y elige Show Sections Only; después abre las secciones que quieras. La sección del resultado actual aparece resaltada mientras sus resultados están ocultos.

## Ver los resultados junto al esquema {#see-results-beside-the-outline}

Para ver los resultados y el esquema a la vez, haz clic en el botón de opciones que hay junto al campo de búsqueda y elige Show Search on Right. La búsqueda pasa al lado derecho de la ventana y la barra lateral muestra el esquema, o las miniaturas de las páginas si el documento no tiene esquema. Cada entrada del esquema con resultados muestra cuántos tiene, y el recuento de la sección del resultado actual aparece resaltado. Una sección con sus subsecciones ocultas cuenta también los resultados que hay en ellas. Haz clic en una entrada del esquema y la lista de resultados se desplaza hasta los resultados de esa sección (o los de sus subsecciones, si no tiene ninguno propio), mientras la página muestra el título de la sección; el resultado actual no cambia hasta que hagas clic en uno.

Todas las pestañas de una ventana tienen la búsqueda en el mismo lado: si la mueves en una pestaña, se mueve en las demás. Una ventana nueva la coloca donde la moviste por última vez, y un [grupo de pestañas](favorites-and-tab-groups.md#tab-groups) recuerda el lado de su ventana. Para devolverla a la barra lateral, vuelve a elegir Show Search on Right para desactivarla. Para ocultarla mientras está a la derecha, haz clic en el botón de cerrar (×) que hay a su lado. Para volver a mostrarla, pulsa ⌘F o haz clic en el botón Search de la parte superior de la barra lateral.

La búsqueda comparte el lado derecho con el [Inspector](rulers-and-inspector.md#the-inspector). Cuando los dos están abiertos, cambia de uno a otro con los botones Search e Inspector de la parte superior.

## Buscar en todas las pestañas de una ventana {#search-all-the-tabs-in-a-window}

Para buscar en todos los documentos abiertos como pestañas en la ventana:

1. Pulsa ⇧⌘F, o elige Edit > Find > Find in All Tabs. Si la ventana tiene más de una pestaña, también puedes elegir All Tabs en el menú desplegable Search que hay debajo del campo de búsqueda.
2. Escribe lo que buscas. VectorPDF busca en las pestañas una tras otra y muestra los resultados a medida que los encuentra.

Cuando se ha buscado en todas las pestañas, los resultados se ordenan por relevancia. Se agrupan por sección, como en un solo documento, con las secciones más relevantes primero:

- Primero aparecen las secciones donde el texto es más frecuente en proporción a su longitud.
- Entre las secciones con una frecuencia parecida, una sube cuando otras secciones que contienen el texto remiten a ella, por ejemplo con “see 9.4.2.1”. Así, la sección que especifica algo suele quedar por delante de las que solo lo mencionan.

Dentro de una sección, los resultados siguen el orden de las páginas. Debajo del nombre de cada sección aparece la pestaña en la que está. En un documento sin esquema, los resultados se agrupan por página.

La búsqueda muestra los mismos resultados en todas las pestañas de la ventana, esté en el lado que esté, así que se mantienen al cambiar de pestaña. Haz clic en un resultado para traer su pestaña al frente e ir a él. Return y ⌘G van al resultado siguiente de la lista, y ⌥⌘G a la sección siguiente, cambiando de pestaña cuando hace falta. Para recorrer las secciones más relevantes una a una, elige Show Sections Only en el botón de opciones y pulsa ⌥⌘G. Cada pestaña también resalta sus propios resultados, y su pestaña Search los muestra en una lista.

Si añades una pestaña a la ventana, o si cambia el documento de una pestaña, VectorPDF vuelve a buscar en todas las pestañas. Al cerrar una pestaña, se eliminan sus resultados.

También se busca en el texto reconocido de las páginas escaneadas. Los escaneos y las imágenes que aún no se han reconocido se reconocen en segundo plano después de la búsqueda, y sus coincidencias se añaden a los resultados a medida que se encuentran. Si el documento de una pestaña aún se está abriendo, VectorPDF lo espera unos segundos y después te avisa si no se ha buscado en él. Haz clic en Search Again cuando esté abierto.

La primera búsqueda en un documento largo tarda un poco más en ordenarse, mientras VectorPDF lee cómo sus secciones remiten unas a otras. Las búsquedas posteriores usan lo que ya leyó.

### Las normas y sus enmiendas {#standards-and-their-amendments}

Las enmiendas de una norma numeran sus cambios según las cláusulas que modifican, así que 9.4.2.1 en una enmienda es un cambio en 9.4.2.1 de la norma. Para verlas juntas, haz clic en el botón de opciones que hay junto al campo de búsqueda y elige Combine Sections with the Same Number. Las secciones con el mismo número en distintas pestañas aparecen entonces como una sola, con los resultados de cada pestaña debajo, y las referencias de una pestaña cuentan para las secciones de otra.

Esta opción está desactivada a menos que la actives, ya que las secciones con el mismo número en documentos sin relación no son lo mismo. La ventana la recuerda, y también un [grupo de pestañas](favorites-and-tab-groups.md#tab-groups) guardado a partir de ella.

### Volver a buscar en un solo documento

Pulsa ⌘F, o elige This Document en el menú desplegable Search. Todas las pestañas de la ventana vuelven a buscar en su propio documento, el mismo texto, con los resultados en el orden de las páginas.

## Volver a buscar algo que ya buscaste

Cada documento recuerda las últimas 10 búsquedas en las que fuiste a un resultado. Para volver a buscar una:

- Haz clic en la lupa del campo de búsqueda y elígela, o
- Con el campo de búsqueda vacío, haz clic en ella en la lista Recent Searches, debajo del campo.

VectorPDF va al resultado más cercano. Para olvidar las búsquedas de un documento, elige Clear Recent Searches en la lupa o haz clic en Clear encima de la lista. Aplicar censuras a un documento también borra sus búsquedas recientes.

## Opciones de búsqueda {#search-options}

Los botones que hay debajo del campo de búsqueda cambian cómo se buscan las coincidencias. Cada uno aparece resaltado mientras está activado:

- **Match Case:** solo encuentra texto con las mismas mayúsculas y minúsculas.
- **Whole Word:** no busca coincidencias dentro de palabras más largas.
- **Smart** (Smart Search): está activada a menos que la desactives. Los espacios, guiones, rayas y saltos de línea coinciden entre sí, de modo que “end-to-end” también encuentra “end to end”, incluso en un salto de línea. Las comillas rectas y las tipográficas también coinciden entre sí.

Si no encuentras algo, comprueba esto primero: Match Case y Whole Word omiten resultados mientras están activados, y lo mismo ocurre al desactivar Smart.

Para cambiar cómo se muestran los resultados, haz clic en el botón de opciones que hay junto al campo de búsqueda:

- **Show Sections Only:** oculta los resultados de cada sección y deja la lista de secciones. Consulta [Ver solo las secciones](#see-just-the-sections).
- **Show Search on Right:** mueve la búsqueda de la barra lateral a la derecha de la ventana, para que puedas verla [junto al esquema](#see-results-beside-the-outline).

## Ignorar marcas que interrumpen el texto {#ignore-clutter-in-the-text}

Algunos documentos colocan marcas en medio de las frases, como números de cita, lo que impide encontrar una expresión. Smart Search puede pasarlas por alto.

1. Elige VectorPDF > Settings y haz clic en Advanced.
2. Junto a Ignored Search Patterns, haz clic en Edit.
3. Añade uno de los patrones predefinidos o tu propia expresión regular, y actívalo.

Los patrones predefinidos cubren citas numéricas como [12], símbolos de marca registrada, paginación con asterisco como *123 y etiquetas de comentarios de IEEE 802.11.

## Documentos escaneados

Las páginas escaneadas no tienen texto en el que buscar hasta que se reconocen. Consulta [Buscar y seleccionar texto en páginas escaneadas](scanned-pages.md).
