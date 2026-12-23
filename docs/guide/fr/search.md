<!-- keywords: rechercher, recherche, trouver, résultat suivant, casse, mot entier, recherche intelligente, motifs ignorés, expression régulière, balises, recherches récentes, historique de recherche, section, plan, table des matières, côté droit, à côté du plan, déplacer la recherche, tous les onglets, chaque onglet, autres onglets, section suivante, section précédente, sections uniquement, réduire, masquer les résultats, rechercher dans tous les onglets, pertinence, plus pertinents, combiner les sections, même numéro, résultats manquants, aucun résultat, chemin de section, hiérarchie, afficher dans le plan, amendement, norme, search, find, find next, match case, whole word, smart search, ignored patterns, regular expression, regex, tags, recent searches, search history, section, outline, table of contents, right side, beside the outline, move search, all tabs, every tab, other tabs, next section, previous section, sections only, collapse, hide results, find in all tabs, relevance, ranked, most relevant, combine sections, same number, missing results, no results, section path, breadcrumb, hierarchy, show in outline, amendment, standard, PDF -->
<!-- source: 11b488d9dd54 -->

# Rechercher dans un document

## Trouver du texte

1. Appuyez sur ⌘F. VectorPDF affiche l’onglet Search dans la barre latérale, ou à droite de la fenêtre si vous l’y avez [déplacé](#see-results-beside-the-outline).
2. Saisissez ce que vous cherchez. Les résultats apparaissent au fur et à mesure, à partir de la page où vous êtes.

Les résultats sont listés par page, chacun avec le texte qui l’entoure, et chaque occurrence est surlignée dans le document. Dans un document doté d’un [plan](outline-and-thumbnails.md), les résultats sont aussi regroupés par section. Le nom de la section reste en haut de la liste pendant que vous faites défiler ses résultats. Pour voir [de quelles sections plus larges elle fait partie](#see-where-a-section-is), placez le pointeur dessus ou cliquez dessus avec le bouton droit.

## Passer d’un résultat à l’autre

| Pour | Procédez ainsi |
| --- | --- |
| Passer au résultat suivant | Appuyez sur Return ou ⌘G, ou cliquez sur la flèche vers le bas |
| Passer au résultat précédent | Appuyez sur ⇧Return ou ⇧⌘G, ou cliquez sur la flèche vers le haut |
| Accéder à n’importe quel résultat | Cliquez dessus |
| Parcourir la liste | Cliquez sur un résultat, puis appuyez sur les touches fléchées |
| Passer au premier résultat de la section suivante | Appuyez sur ⌥⌘G ou ⌥Return, ou sur ⌥ avec une touche fléchée dans la liste |
| Passer au premier résultat de la section précédente | Appuyez sur ⇧⌥⌘G ou ⇧⌥Return |
| Accéder au premier résultat d’une section | Cliquez sur le nom de la section |

Cliquez avec le bouton droit sur un résultat pour [créer une ancre](anchors.md) à partir de celui-ci ou l’ouvrir dans une nouvelle fenêtre.

### Voir où se trouve une section {#see-where-a-section-is}

Dans les résultats, cliquez avec le bouton droit sur le nom d’une section pour voir où elle se trouve dans le plan : les sections dont elle fait partie, de haut en bas, puis la section elle-même. Choisissez-en une pour aller à son titre. Le menu contient aussi :

- **Show in Outline :** ouvre le plan dans la barre latérale et sélectionne la section, sans déplacer la page.
- **Copy Section Path :** copie les noms de tous les niveaux.
- **Hide Results** ou **Show Results :** replie ou déplie les résultats de la section dans la liste.

Vous pouvez aussi placer le pointeur sur le nom pour voir le même chemin. Lorsque des sections de plusieurs onglets sont [combinées](#standards-and-their-amendments), le menu affiche le chemin de chaque onglet.

### Voir uniquement les sections {#see-just-the-sections}

Lorsqu’une recherche trouve beaucoup de résultats, il peut être plus simple de passer d’une section à l’autre. Cliquez sur le triangle à côté du nom d’une section pour masquer ou afficher ses résultats ; le nombre à côté du nom indique combien elle en a. Pour masquer les résultats de toutes les sections, cliquez sur le bouton d’options à côté du champ de recherche et choisissez Show Sections Only, puis ouvrez les sections voulues. La section du résultat actuel est mise en évidence tant que ses résultats sont masqués.

## Voir les résultats à côté du plan {#see-results-beside-the-outline}

Pour voir les résultats et le plan en même temps, cliquez sur le bouton d’options à côté du champ de recherche et choisissez Show Search on Right. La recherche passe sur le côté droit de la fenêtre et la barre latérale affiche le plan, ou les vignettes des pages si le document n’a pas de plan. Chaque entrée du plan qui contient des résultats indique combien elle en a, et le nombre de la section du résultat actuel est mis en évidence. Une section dont les sous-sections sont masquées compte aussi leurs résultats. Cliquez sur une entrée du plan : la liste des résultats défile jusqu’aux résultats de cette section (ou de ses sous-sections, si elle n’en a aucun elle-même), tandis que la page affiche le titre de la section. Le résultat actuel ne change pas tant que vous n’en cliquez pas un.

Tous les onglets d’une fenêtre gardent la recherche du même côté : déplacez-la dans un onglet et elle se déplace dans les autres. Une nouvelle fenêtre la place là où vous l’avez déplacée en dernier, et un [Tab Group](favorites-and-tab-groups.md#tab-groups) mémorise le côté de sa fenêtre. Pour la remettre dans la barre latérale, choisissez de nouveau Show Search on Right pour désactiver l’option. Pour la masquer lorsqu’elle est à droite, cliquez sur le bouton de fermeture (×) à côté. Pour l’afficher de nouveau, appuyez sur ⌘F ou cliquez sur le bouton Search en haut de la barre latérale.

La recherche partage le côté droit avec l’[Inspector](rulers-and-inspector.md#the-inspector). Lorsque les deux sont ouverts, passez de l’un à l’autre avec les boutons Search et Inspector en haut.

## Rechercher dans tous les onglets d’une fenêtre {#search-all-the-tabs-in-a-window}

Pour rechercher dans tous les documents ouverts sous forme d’onglets dans la fenêtre :

1. Appuyez sur ⇧⌘F, ou choisissez Edit > Find > Find in All Tabs. Si la fenêtre a plusieurs onglets, vous pouvez aussi choisir All Tabs dans le menu local Search sous le champ de recherche.
2. Saisissez ce que vous cherchez. VectorPDF parcourt les onglets l’un après l’autre et affiche les résultats au fur et à mesure.

Une fois tous les onglets parcourus, les résultats sont classés par pertinence. Ils sont regroupés par section, comme dans un seul document, les sections les plus pertinentes en premier :

- Les sections où le texte est le plus fréquent, par rapport à leur longueur, viennent en premier.
- Parmi les sections où il est à peu près aussi fréquent, une section remonte lorsque d’autres sections contenant le texte y renvoient, par exemple avec « see 9.4.2.1 ». La section qui spécifie quelque chose passe ainsi généralement avant celles qui ne font que le mentionner.

Dans une section, les résultats restent dans l’ordre des pages. L’onglet où se trouve chaque section est indiqué sous son nom. Dans un document sans plan, les résultats sont regroupés par page.

La recherche affiche les mêmes résultats dans tous les onglets de la fenêtre, quel que soit son emplacement : ils restent donc affichés lorsque vous changez d’onglet. Cliquez sur un résultat pour amener son onglet au premier plan et y aller. Return et ⌘G passent au résultat suivant de la liste, et ⌥⌘G à la section suivante, en changeant d’onglet si nécessaire. Pour parcourir les sections les plus pertinentes l’une après l’autre, choisissez Show Sections Only à partir du bouton d’options et appuyez sur ⌥⌘G. Chaque onglet surligne aussi ses propres résultats, et son onglet Search en donne la liste.

Si vous ajoutez un onglet à la fenêtre, ou si le document d’un onglet change, VectorPDF relance la recherche dans tous les onglets. Lorsque vous fermez un onglet, ses résultats sont supprimés.

Le texte reconnu sur les pages numérisées est également pris en compte. Les numérisations et les images qui n’ont pas encore été reconnues le sont en arrière-plan après la recherche, et leurs occurrences s’ajoutent aux résultats à mesure qu’elles sont trouvées. Si le document d’un onglet est encore en cours d’ouverture, VectorPDF l’attend quelques secondes, puis vous prévient s’il n’a pas été parcouru. Cliquez sur Search Again une fois qu’il est ouvert.

La première recherche dans un long document est un peu plus longue à classer, le temps que VectorPDF lise comment ses sections renvoient les unes aux autres. Les recherches suivantes réutilisent ce qu’il a lu.

### Les normes et leurs amendements {#standards-and-their-amendments}

Les amendements d’une norme numérotent leurs modifications d’après les articles qu’ils modifient : 9.4.2.1 dans un amendement est donc une modification de 9.4.2.1 dans la norme. Pour les voir ensemble, cliquez sur le bouton d’options à côté du champ de recherche et choisissez Combine Sections with the Same Number. Les sections portant le même numéro dans différents onglets n’en forment alors plus qu’une, avec les résultats de chaque onglet en dessous, et les renvois d’un onglet comptent pour les sections d’un autre.

Cette option est désactivée sauf si vous l’activez, car des sections portant le même numéro dans des documents sans rapport ne correspondent pas à la même chose. La fenêtre la mémorise, tout comme un [Tab Group](favorites-and-tab-groups.md#tab-groups) enregistré à partir de celle-ci.

### Revenir à la recherche dans un seul document

Appuyez sur ⌘F, ou choisissez This Document dans le menu local Search. Chaque onglet de la fenêtre recherche de nouveau le même texte dans son propre document, avec les résultats dans l’ordre des pages.

## Relancer une recherche déjà faite

Chaque document mémorise les 10 dernières recherches pour lesquelles vous êtes allé à un résultat. Pour en relancer une :

- Cliquez sur la loupe du champ de recherche et choisissez-la, ou
- Le champ de recherche étant vide, cliquez dessus dans la liste Recent Searches, sous le champ.

VectorPDF va au résultat le plus proche. Pour oublier les recherches d'un document, choisissez Clear Recent Searches dans la loupe, ou cliquez sur Clear au-dessus de la liste. Appliquer des caviardages à un document efface aussi ses recherches récentes.

## Options de recherche {#search-options}

Les boutons sous le champ de recherche modifient la façon dont le texte est comparé. Chacun est mis en évidence lorsqu’il est activé :

- **Match Case :** trouve uniquement le texte qui a la même casse.
- **Whole Word :** ignore les correspondances à l’intérieur de mots plus longs.
- **Smart Search :** cette option est activée sauf si vous la désactivez. Les espaces, les traits d’union, les tirets et les sauts de ligne sont considérés comme équivalents : « end-to-end » trouve donc aussi « end to end », même sur deux lignes. Les guillemets droits et courbes sont également équivalents.

Si vous ne trouvez pas quelque chose, vérifiez d’abord ceci : Match Case et Whole Word écartent des résultats lorsqu’ils sont activés, tout comme le fait de désactiver Smart.

Pour modifier la façon dont les résultats sont listés, cliquez sur le bouton d’options à côté du champ de recherche :

- **Show Sections Only :** masque les résultats de chaque section pour ne laisser que la liste des sections. Consultez [Voir uniquement les sections](#see-just-the-sections).
- **Show Search on Right :** déplace la recherche de la barre latérale vers la droite de la fenêtre, pour que vous puissiez la voir [à côté du plan](#see-results-beside-the-outline).

## Ignorer les éléments parasites du texte {#ignore-clutter-in-the-text}

Certains documents placent des marqueurs au milieu des phrases, comme des numéros de citation, ce qui empêche de trouver une expression. Smart Search peut les ignorer.

1. Choisissez VectorPDF > Settings, puis cliquez sur Advanced.
2. À côté d’Ignored Search Patterns, cliquez sur Edit.
3. Ajoutez l’un des motifs prédéfinis ou votre propre expression régulière, puis activez-le.

Les motifs prédéfinis couvrent les citations numériques comme [12], les symboles de marque, la pagination par astérisque comme *123 et les balises de commentaire IEEE 802.11.

## Documents numérisés

Les pages numérisées ne contiennent aucun texte consultable tant qu’elles n’ont pas été reconnues. Consultez [Rechercher et sélectionner du texte dans des pages numérisées](scanned-pages.md).
