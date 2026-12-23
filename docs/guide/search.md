<!-- keywords: search, find, find next, match case, whole word, smart search, ignored patterns, regular expression, regex, tags, recent searches, search history, section, outline, table of contents, right side, beside the outline, move search, all tabs, every tab, other tabs, next section, previous section, sections only, collapse, hide results, find in all tabs, relevance, ranked, most relevant, combine sections, same number, missing results, no results, section path, breadcrumb, hierarchy, show in outline, amendment, standard, PDF -->

# Search a document

## Find text

1. Press ⌘F. VectorPDF shows the Search tab in the sidebar, or on the right of the window if you've [moved it there](#see-results-beside-the-outline).
2. Type what you're looking for. Results appear as they're found, starting from the page you're on.

Results are listed by page, each with the text around it, and every match is highlighted in the document. In a document with an [outline](outline-and-thumbnails.md), results are also grouped by the section they're in. The section's name stays at the top of the list while you scroll through its results. To see [which larger sections it's part of](#see-where-a-section-is), hold the pointer over it or right-click it.

## Move between results

| To | Do this |
| --- | --- |
| Go to the next result | Press Return or ⌘G, or click the down arrow |
| Go to the previous result | Press ⇧Return or ⇧⌘G, or click the up arrow |
| Go to any result | Click it |
| Step through the list | Click a result, then press the arrow keys |
| Go to the next section's first result | Press ⌥⌘G or ⌥Return, or ⌥ with an arrow key in the list |
| Go to the previous section's first result | Press ⇧⌥⌘G or ⇧⌥Return |
| Go to a section's first result | Click the section's name |

Right-click a result to [create an anchor](anchors.md) from it, or to open it in a new window.

### See where a section is

Right-click a section's name in the results to see where it is in the outline: the sections it's part of, from the top down, then the section itself. Choose one to go to its heading. The menu also has:

- **Show in Outline:** opens the outline in the sidebar and selects the section, without moving the page.
- **Copy Section Path:** copies the names of all the levels.
- **Hide Results** or **Show Results:** closes or opens the section's results in the list.

You can also hold the pointer over the name to see the same path. When sections from several tabs are [combined](#standards-and-their-amendments), the menu has each tab's path.

### See just the sections

When a search finds many results, it can be easier to move between the sections that hold them. Click the triangle beside a section's name to hide or show its results; the number beside the name is how many it has. To hide every section's results, click the options button beside the search field and choose Show Sections Only, then open the sections you want. The section with the current result is highlighted while its results are hidden.

## See results beside the outline

To see the results and the outline at the same time, click the options button beside the search field and choose Show Search on Right. Search moves to the right side of the window and the sidebar shows the outline, or the page thumbnails if the document has no outline. Each outline entry with results shows how many it has, and the count for the section with the current result is highlighted. A section with its subsections hidden counts the results in them too. Click an outline entry and the results list scrolls to that section's results (or its subsections', if it has none of its own), while the page shows the section's heading; the current result stays where it was until you click one.

All the tabs in a window keep Search on the same side: move it in one tab and it moves in the others. A new window puts Search where you last moved it, and a [Tab Group](favorites-and-tab-groups.md#tab-groups) remembers its window's side. To put it back in the sidebar, choose Show Search on Right again to turn it off. To hide it while it's on the right, click the close button (×) beside it. To show it again, press ⌘F or click the Search button at the top of the sidebar.

Search shares the right side with the [Inspector](rulers-and-inspector.md#the-inspector). When both are open, switch between them with the Search and Inspector buttons at the top.

## Search all the tabs in a window

To search every document open as a tab in the window:

1. Press ⇧⌘F, or choose Edit > Find > Find in All Tabs. If the window has more than one tab, you can also choose All Tabs from the Search pop-up menu under the search field.
2. Type what you're looking for. VectorPDF searches the tabs one after another and shows results as it finds them.

When every tab has been searched, the results are put in order of relevance. They're grouped by section, as in one document, with the most relevant sections first:

- Sections where the text appears most densely, for their length, come first.
- Among sections that hold it about as densely, a section moves up when other sections that hold the text refer to it, for example with “see 9.4.2.1”. That usually brings the section that specifies something ahead of those that only mention it.

Results within a section stay in page order. Under each section's name is the tab it's in. A document without an outline has its results grouped by page.

Search shows the same results in every tab of the window, wherever Search is, so they stay as you switch tabs. Click a result to bring its tab to the front and go to it. Return and ⌘G go to the next result in the list, and ⌥⌘G to the next section, switching tabs as they need to. To go through the most relevant sections in turn, choose Show Sections Only from the options button and press ⌥⌘G. Each tab also highlights its own results, and its Search tab lists them.

If you add a tab to the window, or a tab's document changes, VectorPDF searches all the tabs again. When you close a tab, its results are removed.

Text recognized on scanned pages is searched too. Scans and pictures that haven't been recognized yet are recognized in the background after the search, and their matches are added to the results as they're found. If a tab's document is still opening, VectorPDF waits a few seconds for it, then tells you if it wasn't searched. Click Search Again when it's open.

The first search of a long document takes a little longer to put in order, while VectorPDF reads how its sections refer to each other. Later searches use what it read.

### Standards and their amendments

A standard's amendments number their changes by the clauses they change, so 9.4.2.1 in an amendment is a change to 9.4.2.1 in the standard. To see them together, click the options button beside the search field and choose Combine Sections with the Same Number. Sections with the same number in different tabs then show as one, with each tab's results under it, and references in one tab count towards sections in another.

This is off unless you turn it on, since sections with the same number in unrelated documents aren't the same thing. The window remembers it, and so does a [Tab Group](favorites-and-tab-groups.md#tab-groups) saved from it.

### Go back to searching one document

Press ⌘F, or choose This Document from the Search pop-up menu. Every tab in the window goes back to searching its own document, for the same text, with its results in page order.

## Search again for something you searched before

Each document remembers the last 10 searches you went to a result for. To search for one again:

- Click the magnifying glass in the search field and choose it, or
- With the search field empty, click it in the Recent Searches list below the field.

VectorPDF goes to the nearest result. To forget a document's searches, choose Clear Recent Searches from the magnifying glass, or click Clear above the list. Applying redactions to a document also clears its recent searches.

## Search options

The buttons under the search field change how text is matched. Each is highlighted while it's on:

- **Match Case:** finds only text with the same capitalization.
- **Whole Word:** doesn't match inside longer words.
- **Smart** (Smart Search): this is on unless you turn it off. Spaces, hyphens, dashes and line breaks match each other, so “end-to-end” also finds “end to end”, even across a line break. Straight and curly quotes match each other too.

If you can't find something, check these first: Match Case and Whole Word leave results out while they're on, and so does turning Smart off.

To change how results are listed, click the options button beside the search field:

- **Show Sections Only:** hides each section's results, leaving the list of sections. See [See just the sections](#see-just-the-sections).
- **Show Search on Right:** moves Search out of the sidebar to the right of the window, so you can see it [beside the outline](#see-results-beside-the-outline).

## Ignore clutter in the text

Some documents put markers in the middle of sentences, such as citation numbers, which stops a phrase from being found. Smart Search can look past them.

1. Choose VectorPDF > Settings, then click Advanced.
2. Next to Ignored Search Patterns, click Edit.
3. Add one of the ready-made patterns, or your own regular expression, and turn it on.

The ready-made patterns cover numeric citations like [12], trademark symbols, star paging like *123, and IEEE 802.11 comment tags.

## Scanned documents

Scanned pages have no text to search until they've been recognized. See [Search and select text on scanned pages](scanned-pages.md).
