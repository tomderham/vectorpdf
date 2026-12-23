<!-- keywords: Rechtsklick, Sekundärklick, ctrl-Klick, Kontextmenü, Kontextmenüs, right-click, right click, Control-click, context menu, context menus, shortcut menu -->
<!-- source: 4b4d9042bc50 -->

# Kontextmenüs

Klicke mit der rechten Maustaste oder bei gedrückter Taste „ctrl“, um Befehle für das Objekt unter dem Zeiger zu sehen. Welches Menü angezeigt wird, hängt davon ab, wohin du klickst. Überall auf einer Seite endet das Menü mit „Inspect“, das den [Inspector](rulers-and-inspector.md#the-inspector) für das öffnet, was dort gezeichnet ist.

## Im Dokument

| Rechtsklick auf | Befehle |
| --- | --- |
| Ausgewählter Text | Copy Text, Look Up, Translate Selection, Start Speaking oder Stop Speaking, Highlight, Underline, Strikethrough, Create Anchor, Create Anchor and Open in New Window, Open in New Window |
| Ein ausgewählter Bereich | Highlight Area, Copy Extracted Text, Copy Screenshot, Save Screenshot As, Crop Page to Area, Create Anchor, Create Anchor and Open in New Window, Open in New Window |
| Ein Link | Create Anchor, Create Anchor and Open in New Window, Open in New Window |
| Eine Hervorhebung, Unterstreichung oder Durchstreichung | Comments… und der passende Befehl „Remove“ |
| Ein Textfeld | Comments…, Edit Text Box und der Löschbefehl |
| Eine Legende | Comments…, Edit Callout Note, Line Ending und der Löschbefehl |
| Eine Notiz oder der Umriss eines Rechtecks, Ovals oder einer Revisionswolke | „Comments…“ und der Löschbefehl |
| Eine Linie oder ein Pfeil | „Comments…“, „Line Ending“ und der Löschbefehl |
| Eine Zeichnung, ein Stempel oder eine Messung | Comments… und der Löschbefehl |
| Eine von mehreren ausgewählten Anmerkungen | Align (Kanten und Mitten; Distribute bei drei oder mehr), Delete mit der Anzahl |
| Eine Form, Wolke, Linie, Notiz, ein Stempel oder Textfeld, das früher im Dokument gesichert oder in einer anderen App erstellt wurde | „Comments…“, „Line Ending“ bei einer Linie und der Löschbefehl |
| Eine Hervorhebung, Zeichnung oder Messung, die früher im Dokument gesichert oder in einer anderen App erstellt wurde | „Comments…“ und die Befehle für jede andere Stelle der Seite |
| Eine andere Stelle auf der Seite | Create Anchor, Create Anchor and Open in New Window, Open in New Window |

Wenn du mit der rechten Maustaste auf einen Verweis im Text klickst und zugehörige Dokumente in anderen Tabs geöffnet sind, enthält das Menü außerdem Befehle, um [zu ihm zu gehen oder ihn zu finden](cross-document-references.md).

In einem PDF, das aus LaTeX mit eingeschaltetem SyncTeX erstellt wurde, beginnt jedes Menü im Dokument mit **Show in Editor**. Damit öffnest du die [Quelltextzeile](latex.md) zur angeklickten Stelle.

In einem Dokument mit [Ebenen](layers.md) enthält das Menü einer Anmerkung außerdem **Layer**, um sie auf eine andere Ebene oder auf keine zu verschieben.

## In der Seitenleiste

| Rechtsklick auf | Befehle |
| --- | --- |
| Ein Eintrag der Gliederung | Create Anchor, Create Anchor and Open in New Window, Open in New Window, Add Entry After, Add Entry Inside, Rename, Go Here Instead, Move Up, Move Down, Indent, Outdent, Delete Entry, Build Outline from Headings. Siehe [Die Gliederung bearbeiten](outline-and-thumbnails.md#edit-the-outline). |
| Eine Miniatur | Rotate Clockwise, Rotate Counterclockwise, Rotate 180°, Crop Page, Duplicate Page, Insert Blank Page, Insert Pages from PDF, Save selected page as a PDF, Export Page as Image, Move Page Up, Move Page Down, Delete Page. Wenn mehrere Seiten ausgewählt sind, nennen die Befehle deren Anzahl, z. B. Delete 3 Pages. Weitere Informationen findest du unter [Seiten neu anordnen](pages.md) und [Seiten zuschneiden](crop-pages.md). |
| Ein Suchergebnis | Create Anchor, Create Anchor and Open in New Window, Open in New Window |
| Der Name eines Abschnitts in den Suchergebnissen | Die Abschnitte, zu denen er gehört, um zu einem davon zu gehen, dann Show in Outline, Copy Section Path und Hide Results oder Show Results. Siehe [Sehen, wo ein Abschnitt steht](search.md#see-where-a-section-is). |
| Ein Anker | Open in New Window oder Close Window, Copy Text, Copy Screenshot, Delete Anchor |
| Eine Anmerkung im Tab „Comments“ | „Show on Page“, „Comments…“, „Delete“ |
| Eine Ebene im Tab „Document“ | „Put New Annotations Here“ oder „Stop Putting New Annotations Here“. Siehe [Ebenen ein- und ausblenden](layers.md). |
| Ein Anhang im Tab „Document“ | „Quick Look“, „Open“, „Save As…“ und bei einer an eine Seite angehängten Datei „Show on Page“. Siehe [An ein PDF angehängte Dateien](attachments.md). |
| Ein Formularfeld im Tab „Document“ | „Show on Page“, „Copy Name“, „Copy Value“. Siehe [Formularfelder, Signaturen, Links und Ziele](document-tab.md). |
| Eine Signatur im Tab „Document“ | Show on Page, Show Certificate. Siehe [Digitale Signaturen erstellen und prüfen](digital-signatures.md). |
| Ein Link im Tab „Document“ | „Show on Page“, „Go to Destination“ oder „Open Link“ und bei einem Weblink „Copy Address“ |
| Ein Ziel im Tab „Document“ | „Copy Name“ |

## Im Fenster

| Rechtsklick auf | Befehle |
| --- | --- |
| Den Titel des Dokuments oder einen leeren Bereich der Symbolleiste | Zu Favorites hinzufügen oder daraus entfernen, Save All Open Tabs as a Group, Update Group “Name” with Open Tabs, Compare With (siehe [Zwei Dokumente vergleichen](compare-documents.md)) sowie deine Tabgruppen und Favoriten |
| Eine Zeile auf dem Start-Bildschirm | Open, Open in New Tab, Open in New Window, Show in Finder und Remove oder Delete |
| Das VectorPDF-Symbol im Dock | Deine geöffneten Fenster und ihre Tabs (siehe [Ein geöffnetes Fenster finden](tabs-and-windows.md#find-an-open-window)), New Window und Open Recent |

Manche Befehle werden nur angezeigt, wenn sie zutreffen. So erfordert „Save All Open Tabs as a Group“ mehr als einen Tab, und in einem aus einem Anker geöffneten Fenster sind keine Ankerbefehle verfügbar.
