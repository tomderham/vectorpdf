<!-- keywords: combine, merge, join, append, several files, one PDF, images to PDF, pictures, photos, JPEG, PNG, HEIC, TIFF, convert, create PDF, bind -->

# Combine files into one PDF

You can make one PDF from several PDFs and pictures, or turn a single picture into a PDF. The files you combine aren't changed.

1. Choose File > Combine Files into PDF. No document needs to be open.
2. Drag PDFs and pictures into the list, or click Add Files.
3. Drag the files into the order you want. To move or remove files, you can also right-click them.
4. If a PDF is locked, click Enter Password. The combined PDF won't have a password. To add one, see [Passwords and encryption](passwords.md).
5. Click Combine, then choose where to save. The new PDF opens when it's ready.

To add pages to a document that's already open, use [Insert Pages from PDF](pages.md#other-page-commands).

## Pictures

You can add JPEG, PNG, HEIC, TIFF and most other kinds of picture. Each becomes a page, and a TIFF with several pages becomes several.

Under **Page size for pictures**, choose:

- **A4 or US Letter:** the picture is centered and as large as fits, and the page is turned to suit it. Small pictures aren't enlarged.
- **Same as Picture:** the page is the size of the picture.

JPEG pictures go in as they are, with no loss of quality. If your pictures are scans, VectorPDF can [recognize their text](scanned-pages.md) once the PDF is open.

## The outline

**Add each file's name to the outline** gives every file an entry in the [outline](outline-and-thumbnails.md), with the file's own outline under it. Turn it off to keep just the files' own outlines, one after another.

## What's kept

Links, comments, markups, form fields and layers come with each PDF. If two forms have a field with the same name, one is renamed so that each keeps its own value.

These don't carry over:

- **Digital signatures:** a signature covers only the file it was made in, so it isn't valid in the combined one.
- **Page labels:** such as i, ii, iii. The pages are numbered from 1.
- **Attached files,** unless they're attached to a page.
- **Changes you haven't saved** in a document that's open. Save it first.
