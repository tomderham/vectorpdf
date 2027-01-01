# VectorPDF

A PDF reader for Mac, for documents that refer to other documents. Hold Command over a reference in one specification to see the section it cites in another, without losing your page.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="site/images/cross-document-dark.webp">
  <img src="site/images/cross-document-light.webp" alt="Holding Command over a reference in RFC 9111 to Section 5.6.1 of HTTP previews that section of RFC 9110, which is open in the next tab">
</picture>

**[Download](https://github.com/tomderham/vectorpdf/releases/latest)** (signed and notarized DMG) · [Website](https://tomderham.github.io/vectorpdf/) · [User Guide](docs/guide/README.md) · [Privacy](PRIVACY.md) · [Report a bug](https://github.com/tomderham/vectorpdf/issues)

Free and open source ([AGPL-3.0](LICENSE)). Requires macOS 15 or later on Apple silicon. Public beta.

## What it's for

VectorPDF isn't trying to be another Acrobat. It concentrates on reading and checking long technical documents, and aims to be better at the first four things here:

- **Following references.** Hold Command over a link to an equation, figure, table or section to preview it, and let go to close it. Open related documents as tabs, and references between them work too, including plain-text ones like “Section 8.8.3 of [HTTP]” that aren't links.
- **Searching across documents.** Search every open tab at once. Matches aren't missed because of a line break, a hyphen or a different style of quote.
- **Comparing versions.** See the words that changed side by side, without text that only moved or was renumbered. For drawings, lay one revision over the other.
- **Staying fast in long documents.** In Intel's 5,364-page [processor manual](https://www.intel.com/content/www/us/en/developer/articles/technical/intel-sdm.html) (325462-093US, September 2026), the first search of the whole document takes under 2 seconds, and later ones about 0.3 seconds. A full search in Acrobat Reader took about 6 seconds each time. (VectorPDF 0.9.2 and Acrobat Reader 2026.003.22210, timed in the apps on the same model of Mac, an M4 Pro with 24 GB; Acrobat's by hand. [The benchmark](Tests/PDFEngineTests/SearchBenchmarkTests.swift) times VectorPDF's search engine alone, on any PDF.)
- **Reading LaTeX output.** SyncTeX in both directions, and the document reloads after each build without losing your place.
- **Marking up, measuring and redacting.** Annotations are standard PDF ones that other apps can show. Redaction deletes the content from the file rather than covering it.

There's more in the [full feature list](#all-features).

## Known limitations

- It doesn't edit a PDF's existing text, design forms, send documents out for signature, or check PDF/A or accessibility. Acrobat Pro is the better choice for those.
- There's no version for Intel Macs, Windows, Linux or iOS.
- Plain-text references are previewed for sections, clauses and annexes. Equations, figures, tables and citations need a link in the PDF.
- Finding a section in another document relies on that document's outline, or on recognizing its headings if it has none.
- Checking a digital signature doesn't include whether the certificate was revoked, and document timestamps aren't checked.
- E-books, comics and XPS files open read-only.
- The interface is in English only, though the guide is translated.

## How it's developed

VectorPDF's design is determined by engineers who work with technical documents all day, every day, some of them more than 5,000 pages long. It has one maintainer, and a small group of testers whose feedback has led to several recent changes.

AI coding tools are used extensively to develop it, and all changes are reviewed by the maintainer. The architecture has been carefully engineered to stay fast and stable in very large documents: only the pages near the one being read are drawn, and drawing and searching run in the background, separately from each other. PDF parsing and rendering are done by [MuPDF](https://mupdf.com), a long-established library from Artifex. About 1,000 automated tests cover the app, including stress tests of documents being used from several threads at once, and checks that redacted content is gone from the saved file's bytes.

It's still new software, so keep a copy of anything important before you edit or redact it. If a PDF doesn't work properly, [an issue with the file attached](CONTRIBUTING.md#reporting-bugs) is the most useful thing you can send.

---

## All features

**Reading & navigation**
- **Virtualized scrolling:** Only pages near the viewport are rendered; very long documents open without laying out every page up front. Single-page, two-page, and book (cover-offset) layouts, page rotation, and fit-width / fit-window zoom.
- **Display-list caching:** Compiled page display lists (`fz_display_list`) are replayed when re-rendering at a new zoom instead of re-parsing content streams.
- **Outline, thumbnails & history:** Table-of-contents tree, thumbnail grid (with drag-and-drop page reordering), and Back/Forward navigation history. Edit the outline, or build one from the document's headings.
- **Column-aware text selection** using structured text geometry (`fz_stext_page`), so selections in multi-column layouts don't pick up adjacent columns or margin line numbers.
- **Reading themes:** Light, dark (luminance inversion that preserves hues), and sepia, using MuPDF pixmap operations.
- **What a document holds:** Show and hide layers and choose layer configurations, open and save attachments (including e-invoice data), and list form fields, links, and named destinations.
- **Rulers, guides, grid, status bar & Inspector:** Show positions and sizes on the page in real units, and what the things on it are made of. Shapes, callouts and measurements snap to guides and the grid.
- **Resume where you left off:** Last page and zoom are remembered per document, and can sync through iCloud.
- **Live reload:** Open documents reload when the file changes on disk, keeping your place.
- **Other formats:** Reads EPUB and FB2 e-books, CBZ comics, and XPS documents.
- **Cloud-aware opening:** Detects iCloud Drive and third-party cloud-storage files (Google Drive, Dropbox, OneDrive, Box) and downloads evicted files before opening.
- **Text-to-speech and translation** of selected text, and Handoff of the current reading position.

**Search**
- **Smart Search:** Streaming full-text search that matches across spaces, hyphens, dashes, line breaks, and quote styles, and can look past text you set as ignored patterns (regular expressions in Settings), such as comment tags inside technical documents. Match case and whole word options.
- **Find in All Tabs:** Searches every document in the window, grouped by section with the most relevant first. Results can sit on the right, beside the outline.
- **On-device OCR** of scanned pages, and of scans on pages with other text, using Apple Vision, making them searchable; highlights follow slanted text on skewed scans. The recognized text can be saved in the PDF for other apps.

**Cross-references**
- **Link peek:** Hold Command over an internal link (or Force Click it) to preview its target in a chrome-less popup that closes when you let go. The preview shows context suited to the target — a few lines for equations, the opening paragraph for sections, the top of a table or figure — identified from LaTeX (hyperref) destination names and the document outline.
- **References across documents:** Open related documents as tabs in one window, such as a standard and the specification it builds on, or a contract and its schedules. Hold Command over a plain-text reference like “Section 8.8.3 of [HTTP]” or “Clause 4.2 of the Master Agreement” to preview that section from the other tab, or right-click it to jump there, matched against that document's outline (or its headings if it has none). Web links into an open document, such as IETF RFC links to rfc-editor.org, preview it there on Command-hover or Force Click.
- **Open in New Window:** Command-click a link, citation, equation, table, or figure reference (or choose Open in New Window from its context menu) to open its target in a separate window without losing your place.
- **Anchors:** Save text, areas, link targets, search results, or outline entries, see those from every open tab together in the sidebar, and open one in a window of its own.

**Comparing**
- **Compare Documents:** Two versions side by side, scrolling together, with removed and added words highlighted and every change listed. Text that only moved, and clause numbers and cross-references that were only renumbered, aren't counted as changes.
- **Overlay for drawings:** One revision drawn over the other, with what was removed in red and what was added in green. Pages are paired and lined up automatically, even when a sheet was added or plotted slightly off, and you can adjust them by hand. The pages that changed are listed, so you can go straight to them in a large set.

**Workspace**
- **Native tabs and saved Tab Groups:** macOS window tabs, session restoration, and named groups that reopen several documents together. Favorites and recent documents.
- **LaTeX:** SyncTeX in both directions: Shift-Command-click the page to open the source line in your editor, or have the editor show a line in the PDF with the included `displayline` tool.
- **Shortcuts and Siri:** Actions to open and search documents, extract pages, and ask the Agent.
- **Crash recovery:** Unsaved changes are offered back if the app quits unexpectedly.

**Markup, forms & signatures**
- **Annotations:** Highlight, underline, strikethrough, freehand ink, shapes, arrows, polygons, revision clouds, text boxes, callouts, sticky notes, and stamps, optionally on layers of their own. Replies and review statuses, and an annotations summary you can export.
- **Forms:** Fill in AcroForm text fields, checkboxes, and comboboxes.
- **Digital signatures:** Sign or certify with a certificate from your keychain or a file, with an optional timestamp, and check the signatures in documents you receive. Or place a handwritten signature as a picture.

**Engineering tools**
- **Measurement & takeoff:** Scale presets and calibration; length, perimeter, area, circle, arc, and angle measurements stored in the PDF (ISO 32000 viewport); snapping to the drawing; counting by group; and a takeoff table that exports to CSV.

**Editing & security**
- **Page management:** Rotate, crop, delete, reorder, duplicate, insert blank or imported pages, extract pages, and split a PDF by page count, page ranges, or outline sections.
- **Combine files:** Make one PDF from several PDFs and pictures (JPEG, PNG, HEIC, TIFF), keeping their outlines, links and form fields.
- **Headers, footers, Bates numbers & watermarks:** On one document, or on many files with the numbering running on.
- **Redaction:** Region and find-and-redact (text, regex, SSN, credit card, email, phone, date) with true content removal: text, image pixels, and line art under the region are deleted from the file, along with any annotations and form fields that touch it, and earlier revisions are not kept on save.
- **Encryption:** Open password-protected PDFs and save copies encrypted with AES-256.

**Export & print**
- **Export:** Plain text, Word (.docx), SVG (one file per page, text as vector paths), images (PNG, JPEG, TIFF), and flattened, optimized (smaller), or searchable PDF. Printing goes through MuPDF, so output matches the on-screen rendering.

**Agent (optional)**
- **Document Q&A:** On-device semantic search over the open document using Apple's NaturalLanguage embeddings. Answer synthesis uses Apple Intelligence on-device (macOS 26 or later), Private Cloud Compute (macOS 27, selectable in Settings, in builds signed with Apple's Private Cloud Compute entitlement), or an online model from OpenAI, Google Gemini, or OpenRouter with your own API key (macOS 27); without any of these, the best-matching passages are shown instead. See [PRIVACY.md](PRIVACY.md) for what leaves your Mac.

---

## Architecture

```
+---------------------------------------------------------------------------------+
|                                macOS App Layer                                  |
|   SwiftUI App Chrome • Multi-Window / Tabs • Session Manager • Settings         |
+---------------------------------------------------------------------------------+
          |                                                   |
+------------------------------+             +------------------------------------+
|     Navigation & Tools       |             |         Viewport & Canvas          |
|  - Table of Contents Tree    |             |  - NSViewRepresentable Canvas      |
|  - Interactive Thumbnails    |             |  - Quartz 2D Page Rendering        |
|  - Form Controls & Signing   |             |  - Spatial Column Selection Tool   |
|  - Link Peek & Anchors       |             |  - Search Highlight Overlays       |
+------------------------------+             +------------------------------------+
          |                                                   |
+---------------------------------------------------------------------------------+
|                       Core Engine & Services (Swift 6)                          |
|  - PDFDocumentCore (Document lifecycle, page geometry, AcroForm state)          |
|  - PDFRenderActor (Dedicated fz_context for tile rasterization)                 |
|  - PDFSearchActor (Dedicated fz_context for streaming async search)             |
|  - SpatialTextSelector (Column detection & character quad mapping)              |
|  - CrossReferenceResolver (Link destination resolution & target capture)       |
+---------------------------------------------------------------------------------+
                                         |
+---------------------------------------------------------------------------------+
|                          MuPDF C-Bridge (Fitz Core)                             |
|  - Vendored libmupdf (Self-contained static library / XCFramework)              |
|  - fz_context (Cloned for background actors; independent ones for search)       |
|  - fz_display_list (Pre-parsed vector display list replay for fast re-rendering)   |
|  - fz_stext_page (Structured text hierarchy: blocks, lines, chars, quads)       |
|  - pdf_annot & pdf_widget (AcroForms & standard PDF annotations)                |
+---------------------------------------------------------------------------------+
```

---

## System Requirements

**To run:**
- **Operating System:** macOS 15 (Sequoia) or later. The Agent tab needs macOS 26 or later; Private Cloud Compute answers need macOS 27.
- **Architecture:** Apple Silicon (arm64)

**To build:**
- **Toolchain:** Xcode 27 (macOS 27 SDK, Swift 6). Older SDKs should build without the Private Cloud Compute option, but are not routinely tested.

---

## Building and Running

### 1. Initial Setup (Compile Vendored MuPDF)

On a fresh clone, run the vendor build script to compile MuPDF from its official source tarball:

```bash
./Vendor/build-mupdf.sh
```

*(This downloads the official source tarball, validates the pinned SHA-256 checksum, and compiles `Vendor/MuPDF.xcframework` in ~1–2 minutes).*

### 2. Build via Swift Package Manager

```bash
# Build the executable
swift build -c release

# Run automated tests
swift test
```

### 3. Build macOS Application Bundle

To assemble a signed `.app` bundle with application icon and metadata:

```bash
./Scripts/build_app_bundle.sh release
```

With the macOS 27 SDK (Xcode 27) the build includes the Private Cloud Compute and online model options for the Agent tab, as do `swift build` and `swift run`. Answering with Private Cloud Compute also needs a build signed with Apple's managed entitlement (see section 5); without it the app answers on-device.

The output bundle will be generated at `./VectorPDF.app`.

### 4. Signed & Notarized DMG (maintainers)

```bash
./Scripts/build_dmg.sh
```

Signs with a Developer ID certificate, builds the DMG, notarizes it, and staples the ticket. Certificates and notarization credentials are read from the macOS Keychain (create a profile with `xcrun notarytool store-credentials`). Copy `Scripts/release.env.example` to `Scripts/release.env` (untracked) and set `SIGNING_IDENTITY` and `NOTARY_PROFILE`; the same variables can also be set in the environment to switch accounts. Set `PROVISIONING_PROFILE` to a Developer ID provisioning profile to enable the capabilities it grants, such as iCloud key-value storage for syncing reading positions.

Developer ID profiles don't include the Private Cloud Compute entitlement, so the DMG answers on-device (see section 5).

### 5. Build with Private Cloud Compute (your own Apple Developer account)

The released DMG answers on-device, because Apple grants the Private Cloud Compute entitlement only for App Store distribution and for TestFlight, ad hoc, and development builds. If your account has the [PCC entitlement](https://developer.apple.com/private-cloud-compute/), you can build a copy that uses it on your own Macs:

1. In Certificates, Identifiers & Profiles, create an explicit App ID (for example `com.example.vectorpdf`) with **Access to models on Private Cloud Compute** enabled, and register your Mac as a device.
2. Create a **macOS App Development** profile for that App ID, your Apple Development certificate, and your Mac, and download it.
3. Run:

```bash
./Scripts/build_pcc_dev.sh ~/Downloads/YourProfile.provisionprofile
```

The script checks that the profile grants PCC and includes this Mac, builds under the profile's bundle identifier, and signs with the matching certificate from your keychain. Then choose Private Cloud Compute in **Settings → AI Synthesis Engine**.


---

## Vendored Dependencies

This project relies on **MuPDF** (version 1.28.6, plus upstream fixes in `Vendor/patches/`). To avoid committing a ~60MB binary to Git, `Vendor/MuPDF.xcframework` is built locally from source using `Vendor/build-mupdf.sh`.

To rebuild or update the vendored MuPDF version:

```bash
./Vendor/build-mupdf.sh [version]
```

See [Vendor/README.md](Vendor/README.md) for details on build options, version bumping, and Clang module configuration.

---

## Privacy

VectorPDF has no accounts, analytics, or telemetry. Documents are processed on your Mac. The exceptions (such as update checks, iCloud sync of reading positions, a timestamp server if you name one when signing, and Private Cloud Compute or an online model if you choose one) are described in [PRIVACY.md](PRIVACY.md).

---

## Contributing

Bug reports with a sample PDF are the most useful contribution. See [CONTRIBUTING.md](CONTRIBUTING.md) for building, testing, and code layout.

---

## License

VectorPDF is free software released under the **[GNU Affero General Public License v3.0 (AGPL-3.0)](LICENSE)**.

### Third-Party Attribution

- **MuPDF:** © Artifex Software, Inc. MuPDF is licensed under the GNU Affero General Public License (AGPL-3.0). Visit [https://mupdf.com](https://mupdf.com) for more information.
- **PDF Association test files:** `Resources/test-files/pdf-differences/` holds unmodified files from [pdf-association/pdf-differences](https://github.com/pdf-association/pdf-differences) under the Apache License 2.0, copied alongside them. They're used only for testing and aren't part of the app.
- **Foundation Models framework utilities:** © Apple Inc. and the Foundation Models project authors. `Sources/PDFEngine/ChatCompletionsLanguageModel.swift` is adapted from [apple/foundation-models-utilities](https://github.com/apple/foundation-models-utilities) under the Apache License 2.0; changes are marked in the file.
