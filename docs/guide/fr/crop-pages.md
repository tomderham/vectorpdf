<!-- keywords: rogner, recadrer, rogner les pages, marges, marges blanches, couper, taille de page, numérisation, crop, crop pages, trim, margins, cut, white space, blank margins, CropBox, page size, fit to content, uncrop, scan -->
<!-- source: 8dbfa8cf3ea9 -->

# Rogner des pages

Rogner coupe les bords des pages, comme des marges larges ou le contour sombre d’une numérisation, afin que le reste remplisse la fenêtre. Le rognage est intégré au fichier lorsque vous [enregistrez](save.md).

> **Important :** Ce que vous rognez est masqué, pas supprimé. Le contenu reste dans le fichier, et n’importe qui peut le faire réapparaître. Pour supprimer définitivement un élément, [caviardez-le](redact.md).

1. Choisissez Edit > Crop Pages. Vous pouvez aussi cliquer avec le bouton droit sur une vignette de la barre latérale, puis choisir Crop Page. Pour rogner plusieurs pages, sélectionnez d’abord leurs vignettes.
2. Définissez ce qu’il faut garder. Dans l’aperçu :
   - Faites glisser un bord ou un coin.
   - Faites glisser l’intérieur du cadre pour le déplacer.
   - Faites glisser sur la page pour recommencer.

   Vous pouvez aussi saisir la quantité à couper de chaque côté, ou cliquer sur **Fit to Content** pour couper les marges vides.
3. Sous Pages, choisissez cette page, les pages sélectionnées, toutes les pages ou une partie d’entre elles, comme les pages impaires ou paires.
4. Cliquez sur Crop.

Les valeurs sont mesurées à partir des bords de la page entière, dans l’unité choisie pour la [barre d’état](rulers-and-inspector.md). Lorsque vous rognez plusieurs pages, la même quantité est coupée sur chacune, et Fit to Content conserve tout le contenu de chacune d’elles.

## Rogner selon une zone

Maintenez la touche ⌥ enfoncée et faites glisser sur la partie de la page à garder, cliquez dessus avec le bouton droit, puis choisissez Crop Page to Area. Crop Pages s’ouvre avec cette zone déjà définie, et vous pouvez l’ajuster.

## Faire réapparaître ce qui a été rogné

Choisissez Edit > Crop Pages, cliquez sur **Whole Page**, choisissez les pages, puis cliquez sur Show Whole Page. Cela fonctionne aussi pour les pages rognées dans d’autres apps.

## Autres conséquences

- Edit > Undo n’annule pas le rognage, ni les modifications effectuées avant. Pour annuler un rognage, rétablissez la page entière comme indiqué ci-dessus.
- La recherche et la sélection de texte ignorent le texte rogné. Find & Redact le trouve en revanche, pour que vous puissiez [le supprimer](redact.md).
- Vos [ancres](anchors.md) et vos repères restent sur ce qu’ils marquent.
- Rogner un document signé numériquement compte comme une modification. Consultez [Vérifier des signatures numériques](digital-signatures.md).
