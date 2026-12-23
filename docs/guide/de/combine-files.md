<!-- keywords: kombinieren, zusammenfügen, verbinden, anhängen, mehrere Dateien, ein PDF, Bilder in PDF, Fotos, umwandeln, PDF erstellen, combine, merge, join, append, several files, one PDF, images to PDF, pictures, photos, JPEG, PNG, HEIC, TIFF, convert, create PDF, bind -->
<!-- source: a4db8125f1cb -->

# Dateien zu einem PDF zusammenfügen

Du kannst aus mehreren PDFs und Bildern ein PDF erstellen oder ein einzelnes Bild in ein PDF umwandeln. Die zusammengefügten Dateien selbst werden nicht verändert.

1. Wähle File > Combine Files into PDF. Dafür muss kein Dokument geöffnet sein.
2. Ziehe PDFs und Bilder in die Liste oder klicke auf „Add Files“.
3. Ziehe die Dateien in die gewünschte Reihenfolge. Zum Bewegen oder Entfernen kannst du sie auch mit der rechten Maustaste anklicken.
4. Wenn ein PDF gesperrt ist, klicke auf „Enter Password“. Das zusammengefügte PDF hat kein Passwort. Wie du eines hinzufügst, erfährst du unter [Passwörter und Verschlüsselung](passwords.md).
5. Klicke auf „Combine“ und wähle dann den Speicherort. Das neue PDF wird geöffnet, sobald es fertig ist.

Um Seiten zu einem bereits geöffneten Dokument hinzuzufügen, verwende [Insert Pages from PDF](pages.md#other-page-commands).

## Bilder

Du kannst JPEG-, PNG-, HEIC- und TIFF-Bilder sowie die meisten anderen Bildformate hinzufügen. Aus jedem Bild wird eine Seite, aus einem TIFF mit mehreren Seiten werden mehrere.

Wähle unter **Page size for pictures**:

- **A4 oder US Letter:** Das Bild wird zentriert und so groß wie möglich eingesetzt, und die Seite wird passend zum Bild gedreht. Kleine Bilder werden nicht vergrößert.
- **Same as Picture:** Die Seite ist so groß wie das Bild.

JPEG-Bilder werden unverändert und ohne Qualitätsverlust übernommen. Wenn deine Bilder Scans sind, kann VectorPDF [ihren Text erkennen](scanned-pages.md), sobald das PDF geöffnet ist.

## Die Gliederung

**Add each file's name to the outline** gibt jeder Datei einen Eintrag in der [Gliederung](outline-and-thumbnails.md), unter dem ihre eigene Gliederung steht. Schalte die Option aus, um nur die Gliederungen der Dateien nacheinander zu übernehmen.

## Was erhalten bleibt

Links, Kommentare, Markierungen, Formularfelder und Ebenen werden aus jedem PDF übernommen. Wenn zwei Formulare ein Feld mit demselben Namen haben, wird eines umbenannt, damit jedes seinen eigenen Wert behält.

Nicht übernommen werden:

- **Digitale Signaturen:** Eine Signatur gilt nur für die Datei, in der sie erstellt wurde, und ist daher in der zusammengefügten Datei nicht gültig.
- **Seitenbezeichnungen:** zum Beispiel i, ii, iii. Die Seiten werden ab 1 nummeriert.
- **Angehängte Dateien,** außer sie sind an eine Seite angehängt.
- **Nicht gesicherte Änderungen** in einem geöffneten Dokument. Sichere es zuerst.
