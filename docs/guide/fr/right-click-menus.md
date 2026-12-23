<!-- keywords: clic droit, clic secondaire, Contrôle-clic, menu contextuel, menus contextuels, menu de raccourcis, right-click, right click, Control-click, context menu, context menus, shortcut menu -->
<!-- source: 4b4d9042bc50 -->

# Menus du clic droit

Cliquez avec le bouton droit, ou en maintenant la touche Contrôle enfoncée, pour afficher les commandes concernant ce qui se trouve sous le pointeur. Le menu affiché dépend de l’endroit où vous cliquez. Partout sur une page, le menu se termine par Inspect, qui ouvre l’[Inspector](rulers-and-inspector.md#the-inspector) sur ce qui y est dessiné.

## Dans le document

| Clic droit sur | Commandes |
| --- | --- |
| Du texte sélectionné | Copy Text, Look Up, Translate Selection, Start Speaking ou Stop Speaking, Highlight, Underline, Strikethrough, Create Anchor, Create Anchor and Open in New Window, Open in New Window |
| Une zone sélectionnée | Highlight Area, Copy Extracted Text, Copy Screenshot, Save Screenshot As, Crop Page to Area, Create Anchor, Create Anchor and Open in New Window, Open in New Window |
| Un lien | Create Anchor, Create Anchor and Open in New Window, Open in New Window |
| Un surlignage, un soulignement ou un texte barré | Comments… et la commande Remove correspondante |
| Une zone de texte | Comments…, Edit Text Box et la commande de suppression |
| Une bulle | Comments…, Edit Callout Note, Line Ending et la commande de suppression |
| Une note, ou le contour d’un rectangle, d’un ovale ou d’un nuage de révision | Comments… et la commande de suppression |
| Une ligne ou une flèche | Comments…, Line Ending et la commande de suppression |
| Un dessin, un tampon ou une mesure | Comments… et la commande de suppression |
| L’une de plusieurs annotations sélectionnées | Align (bords et centres ; Distribute à partir de trois), Delete avec le nombre |
| Une forme, un nuage, une ligne, une note, un tampon ou une zone de texte enregistré plus tôt dans le document, ou créé dans une autre app | Comments…, Line Ending pour une ligne, et la commande de suppression |
| Un surlignage, un dessin ou une mesure enregistré plus tôt dans le document, ou créé dans une autre app | Comments… et les commandes valables partout ailleurs sur la page |
| Partout ailleurs sur la page | Create Anchor, Create Anchor and Open in New Window, Open in New Window |

Si vous cliquez avec le bouton droit sur une référence en texte brut alors que des documents liés sont ouverts dans d’autres onglets, le menu propose aussi des commandes pour [y accéder ou la trouver](cross-document-references.md).

Dans un PDF produit par LaTeX avec SyncTeX activé, chaque menu du document commence par **Show in Editor**, qui ouvre la [ligne de code](latex.md) de l’endroit où vous avez cliqué.

Dans un document avec des [calques](layers.md), le menu d’une annotation propose aussi **Layer**, pour la déplacer vers un autre calque ou vers aucun.

## Dans la barre latérale

| Clic droit sur | Commandes |
| --- | --- |
| Une entrée du plan | Create Anchor, Create Anchor and Open in New Window, Open in New Window, Add Entry After, Add Entry Inside, Rename, Go Here Instead, Move Up, Move Down, Indent, Outdent, Delete Entry, Build Outline from Headings. Consultez [Modifier le plan](outline-and-thumbnails.md#edit-the-outline). |
| Une vignette | Rotate Clockwise, Rotate Counterclockwise, Rotate 180°, Crop Page, Duplicate Page, Insert Blank Page, Insert Pages from PDF, Save selected page as a PDF, Export Page as Image, Move Page Up, Move Page Down, Delete Page. Lorsque plusieurs pages sont sélectionnées, les commandes indiquent leur nombre, par exemple Delete 3 Pages. Consultez [Réorganiser les pages](pages.md) et [Rogner des pages](crop-pages.md). |
| Un résultat de recherche | Create Anchor, Create Anchor and Open in New Window, Open in New Window |
| Le nom d’une section dans les résultats de recherche | Les sections dont elle fait partie, pour aller à l’une d’elles, puis Show in Outline, Copy Section Path, et Hide Results ou Show Results. Consultez [Voir où se trouve une section](search.md#see-where-a-section-is). |
| Une ancre | Open in New Window ou Close Window, Copy Text, Copy Screenshot, Delete Anchor |
| Une annotation dans l’onglet Comments | Show on Page, Comments…, Delete |
| Un calque dans l’onglet Document | Put New Annotations Here, ou Stop Putting New Annotations Here. Voir [Afficher et masquer les calques](layers.md). |
| Une pièce jointe dans l’onglet Document | Quick Look, Open, Save As…, et Show on Page pour un fichier joint à une page. Voir [Fichiers joints à un PDF](attachments.md). |
| Un champ de formulaire dans l’onglet Document | Show on Page, Copy Name, Copy Value. Voir [Champs de formulaire, signatures, liens et destinations](document-tab.md). |
| Une signature dans l’onglet Document | Show on Page, Show Certificate. Consultez [Signer et vérifier des signatures numériques](digital-signatures.md). |
| Un lien dans l’onglet Document | Show on Page, Go to Destination ou Open Link, et Copy Address pour un lien web |
| Une destination dans l’onglet Document | Copy Name |

## Dans la fenêtre

| Clic droit sur | Commandes |
| --- | --- |
| Le titre du document ou une partie vide de la barre d’outils | Ajout à Favorites ou retrait de Favorites, Save All Open Tabs as a Group, Update Group “nom” with Open Tabs, Compare With (voir [Comparer deux documents](compare-documents.md)), ainsi que vos Tab Groups et Favorites |
| Une ligne de l’écran Start | Open, Open in New Tab, Open in New Window, Show in Finder, et Remove ou Delete |
| L’icône de VectorPDF dans le Dock | Vos fenêtres ouvertes et leurs onglets (voir [Trouver une fenêtre ouverte](tabs-and-windows.md#find-an-open-window)), New Window et Open Recent |

Certaines commandes n’apparaissent que lorsqu’elles s’appliquent. Par exemple, Save All Open Tabs as a Group nécessite plus d’un onglet, et les commandes d’ancre ne sont pas disponibles dans une fenêtre ouverte depuis une ancre.
