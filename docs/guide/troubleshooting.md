<!-- keywords: damaged, corrupt, unreadable, troubleshooting, problem, problems, not working, help, fix, support -->

# Troubleshooting

## I can't select text, follow links or use markup tools

Check that a Markup or Measurement tool isn't active. Press Escape, or click the selected tool again, to return to selecting text.

## A search finds nothing

- The pages may be scanned. See [Search and select text on scanned pages](scanned-pages.md).
- Check that Match Case and Whole Word are turned off in the [search options](search.md#search-options), and that Smart Search is on.
- If markers interrupt the text, add an [ignored pattern](search.md#ignore-clutter-in-the-text).

## Holding ⌘ doesn't show a preview

Link Peek works on links in the document, on web links to documents open in another tab, and on plain-text references to sections, clauses and annexes. For a plain-text reference, a preview appears only if it's clear which section is meant. If the reference names another document, that document needs to be open in a tab, with the name in its file name or title. Otherwise, right-click the reference to look for it. See [References across documents](cross-document-references.md).

The VectorPDF window also needs to be the active window.

## A reference to another document isn't found

Open the other document as a tab in the same window. Separate windows aren't searched.

## A document says it's damaged

If VectorPDF can't find any pages in a file, it says the file couldn't be opened. The file may be damaged or incomplete, or it may use features VectorPDF can't read. Try downloading it again, or opening it in another PDF app.

## A cloud document won't open

Check your connection, and that the file downloads in the Finder, then try again.

## The Agent is unavailable or shows only passages

The Agent needs macOS 26 or later, and writing answers on-device needs Apple Intelligence to be turned on and ready. If indexing fails, click Retry in the Ask About This Document tab. See [Choose how the Agent answers](agent-engines.md).

## An online model isn't answering

Check the API key and model in [Settings](settings.md), and that your account with the service has credit. VectorPDF answers on-device if the service fails.

## My changes disappeared

Changes need to be [saved](save.md). If another app changed the file while you had unsaved changes, choosing Reload from Disk discards them.

## Help doesn't show this guide

Tips can only show this guide when VectorPDF is in your Applications folder. Move it there, then choose Help > VectorPDF Help again.

## Get more help

Report a problem or ask a question on [GitHub](https://github.com/tomderham/vectorpdf/issues). A sample PDF helps, if you can share one.
