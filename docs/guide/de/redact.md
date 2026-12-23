<!-- keywords: schwärzen, Schwärzung, Schwärzungen, entfernen, vertraulich, Sozialversicherungsnummer, Kreditkarte, E-Mail, Telefon, Datum, suchen und schwärzen, Metadaten, Lesezeichen, Anhänge, redact, redaction, redactions, remove, black out, sensitive, SSN, credit card, email, phone, date, find and redact, metadata, bookmarks, attachments, PDF -->
<!-- source: 8691ebfa50dc -->

# Vertrauliche Inhalte schwärzen

Beim Schwärzen werden Inhalte dauerhaft aus einem PDF entfernt. VectorPDF löscht Text, Bildpixel und Vektorgrafiken unter dem geschwärzten Bereich aus der Datei, außerdem alle Anmerkungen und Formularfelder, die ihn berühren. Die Inhalte werden nicht nur mit einem Kasten abgedeckt, und frühere Versionen werden beim Sichern nicht behalten. Wenn ein Formularfeld an mehreren Stellen vorkommt, löscht das Schwärzen einer davon den Wert des Feldes an allen.

Wenn du in einem Dokument zum ersten Mal schwärzt, erklärt ein Hinweis, was sich sonst noch ändert:

- **Aus dem gesamten Dokument entfernt:** Metadaten wie Titel und Autor, Anhänge, Seitenminiaturen, Alternativtext für die Bedienungshilfen und XFA-Formulardaten. Wenn du diese behalten möchtest, schwärze eine Kopie.
- **Lesezeichen bleiben erhalten,** und jedes geschwärzte Wort in ihren Titeln wird durch [Redacted] ersetzt. Text in Bildern und Scans kann nicht abgeglichen werden. Prüfe die Lesezeichen daher selbst, nachdem du solche Stellen geschwärzt hast.
- **Nicht entfernt:** alles, was von einer Seite [abgeschnitten](crop-pages.md) wurde, außer Treffern, die du schwärzt, benannte Ziele, Seitenbeschriftungen, Ebenennamen und JavaScript. Diese könnten den Text weiterhin enthalten.

> **Warnung:** Eine Schwärzung wird sofort wirksam, sobald du sie anwendest, und es gibt kein Undo. Deine Originaldatei ändert sich erst, wenn du sicherst. Um neu zu beginnen, schließe das Dokument also ohne zu sichern. Bewahre eine Kopie des Originals auf und verwende „Save As“, um die geschwärzte Version unter einem neuen Namen zu sichern. Auch Änderungen, die du vor dem Schwärzen vorgenommen hast, lassen sich danach nicht mehr rückgängig machen.

Drücke ⌥⌘R oder wähle View > Show Redact Toolbar.

## Einen Bereich schwärzen

1. Wähle **Redact Region**.
2. Wähle „Black“ oder „White“ als Schwärzungsfarbe.
3. Ziehe über den Bereich, den du schwärzen möchtest.

## Suchen und schwärzen

1. Wähle **Find & Redact**.
2. Wähle aus, wonach gesucht werden soll:
   - **Text / Phrase**, mit den Optionen „Match Case“ und „Whole Word“.
   - **Custom Regular Expression**, zum Beispiel `[A-Z]{3}-\d{5}`.
   - **Social Security Number (SSN)**, **Credit Card Number**, **Email Address**, **Phone Number** oder **Date**. Damit werden gängige Formate automatisch gefunden.
3. Klicke auf „Find“.
4. Prüfe die Treffer. Klicke auf einen Treffer, um ihn auf seiner Seite zu sehen, und hebe die Auswahl aller Treffer auf, die du behalten möchtest.
5. Wähle eine Aktion aus:
   - **Redact** entfernt den Inhalt und hinterlässt einen schwarzen oder weißen Kasten.
   - **Remove** entfernt den Inhalt und hinterlässt keinen Kasten.
6. Klicke auf **Redact Selected** oder **Remove Selected**.

> **Warnung:** Die automatische Erkennung kann etwas übersehen, besonders ungewöhnliche Formate oder Text in Bildern. Prüfe das Dokument, bevor du es weitergibst. Text auf gescannten Seiten muss mit „Redact Region“ geschwärzt werden.

> **Wichtig:** Find & Redact findet auch Text, der von Seiten abgeschnitten ist, und kennzeichnet ihn in der Liste mit „Off page“. Text in den verborgenen Teilen von Bildern wird nicht gefunden, und **Redact Region** erreicht nur, was angezeigt wird. Um Abgeschnittenes zu prüfen, zeige die ganzen Seiten: Wähle Edit > Crop Pages, klicke auf **Whole Page**, wähle All pages und klicke dann auf Show Whole Pages.

Wenn du Seiten zuschneidest, drehst, verschiebst, hinzufügst oder löschst, wird die Trefferliste geleert. Klicke dann erneut auf Find.

## Das Ergebnis sichern

Drücke ⇧⌘S, um das geschwärzte Dokument unter einem neuen Namen zu sichern. Beim Sichern wird auch der Suchindex des [Agenten](agent.md) für das Dokument gelöscht, da er den entfernten Text enthalten könnte.
