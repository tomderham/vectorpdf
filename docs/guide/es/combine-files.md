<!-- keywords: combinar, unir, fusionar, juntar, varios archivos, un solo PDF, imágenes a PDF, fotos, convertir, crear PDF, combine, merge, join, append, several files, one PDF, images to PDF, pictures, photos, JPEG, PNG, HEIC, TIFF, convert, create PDF, bind -->
<!-- source: a4db8125f1cb -->

# Combinar archivos en un solo PDF

Puedes crear un PDF a partir de varios PDF e imágenes, o convertir una sola imagen en PDF. Los archivos que combinas no cambian.

1. Elige File > Combine Files into PDF. No hace falta tener ningún documento abierto.
2. Arrastra PDF e imágenes a la lista, o haz clic en Add Files.
3. Arrastra los archivos hasta ponerlos en el orden que quieras. Para mover o quitar archivos, también puedes hacer clic derecho en ellos.
4. Si un PDF está bloqueado, haz clic en Enter Password. El PDF combinado no tendrá contraseña. Para añadir una, consulta [Contraseñas y cifrado](passwords.md).
5. Haz clic en Combine y elige dónde guardar. El nuevo PDF se abre cuando está listo.

Para añadir páginas a un documento que ya está abierto, usa [Insert Pages from PDF](pages.md#other-page-commands).

## Imágenes

Puedes añadir imágenes JPEG, PNG, HEIC, TIFF y de la mayoría de los demás formatos. Cada una se convierte en una página, y un TIFF de varias páginas se convierte en varias.

En **Page size for pictures**, elige:

- **A4 o US Letter:** la imagen se centra y ocupa todo lo posible, y la página se orienta según la imagen. Las imágenes pequeñas no se amplían.
- **Same as Picture:** la página tiene el tamaño de la imagen.

Las imágenes JPEG se incluyen tal cual, sin pérdida de calidad. Si tus imágenes son escaneos, VectorPDF puede [reconocer su texto](scanned-pages.md) una vez abierto el PDF.

## El esquema

**Add each file's name to the outline** da a cada archivo una entrada en el [esquema](outline-and-thumbnails.md), con el propio esquema del archivo debajo. Desactívalo para conservar solo los esquemas de los archivos, uno tras otro.

## Qué se conserva

Los enlaces, comentarios, marcas, campos de formulario y capas se incluyen con cada PDF. Si dos formularios tienen un campo con el mismo nombre, se cambia el nombre de uno para que cada uno conserve su propio valor.

Esto no se conserva:

- **Firmas digitales:** una firma solo cubre el archivo en el que se hizo, así que no es válida en el combinado.
- **Etiquetas de página:** como i, ii, iii. Las páginas se numeran desde 1.
- **Archivos adjuntos,** salvo que estén adjuntos a una página.
- **Cambios sin guardar** en un documento abierto. Guárdalo antes.
