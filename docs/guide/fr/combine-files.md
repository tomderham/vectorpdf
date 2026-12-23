<!-- keywords: combiner, fusionner, assembler, joindre, plusieurs fichiers, un seul PDF, images en PDF, photos, convertir, créer un PDF, combine, merge, join, append, several files, one PDF, images to PDF, pictures, photos, JPEG, PNG, HEIC, TIFF, convert, create PDF, bind -->
<!-- source: a4db8125f1cb -->

# Combiner des fichiers en un seul PDF

Vous pouvez créer un seul PDF à partir de plusieurs PDF et images, ou convertir une seule image en PDF. Les fichiers combinés ne sont pas modifiés.

1. Choisissez File > Combine Files into PDF. Il n’est pas nécessaire qu’un document soit ouvert.
2. Faites glisser des PDF et des images dans la liste, ou cliquez sur Add Files.
3. Faites glisser les fichiers dans l’ordre voulu. Pour déplacer ou retirer des fichiers, vous pouvez aussi cliquer dessus avec le bouton droit.
4. Si un PDF est verrouillé, cliquez sur Enter Password. Le PDF combiné n’aura pas de mot de passe. Pour en ajouter un, consultez [Mots de passe et chiffrement](passwords.md).
5. Cliquez sur Combine, puis choisissez où enregistrer. Le nouveau PDF s’ouvre dès qu’il est prêt.

Pour ajouter des pages à un document déjà ouvert, utilisez [Insert Pages from PDF](pages.md#other-page-commands).

## Images

Vous pouvez ajouter des images JPEG, PNG, HEIC, TIFF et de la plupart des autres formats. Chacune devient une page, et un TIFF de plusieurs pages en donne plusieurs.

Sous **Page size for pictures**, choisissez :

- **A4 ou US Letter :** l’image est centrée et aussi grande que possible, et la page est orientée en fonction d’elle. Les petites images ne sont pas agrandies.
- **Same as Picture :** la page a la taille de l’image.

Les images JPEG sont intégrées telles quelles, sans perte de qualité. Si vos images sont des numérisations, VectorPDF peut [reconnaître leur texte](scanned-pages.md) une fois le PDF ouvert.

## Le plan

**Add each file's name to the outline** donne à chaque fichier une entrée dans le [plan](outline-and-thumbnails.md), sous laquelle se trouve le plan du fichier. Désactivez cette option pour ne garder que les plans des fichiers, les uns à la suite des autres.

## Ce qui est conservé

Les liens, commentaires, annotations, champs de formulaire et calques de chaque PDF sont repris. Si deux formulaires ont un champ du même nom, l’un est renommé afin que chacun garde sa propre valeur.

Ces éléments ne sont pas repris :

- **Signatures numériques :** une signature ne couvre que le fichier dans lequel elle a été faite ; elle n’est donc pas valide dans le fichier combiné.
- **Étiquettes de page :** par exemple i, ii, iii. Les pages sont numérotées à partir de 1.
- **Fichiers joints,** sauf s’ils sont joints à une page.
- **Modifications non enregistrées** dans un document ouvert. Enregistrez-le d’abord.
