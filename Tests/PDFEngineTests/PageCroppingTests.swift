//
// VectorPDF
// Copyright (c) 2026 Thomas Derham
//
// This program is free software: you can redistribute it and/or modify it
// under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or (at your
// option) any later version.
//
// This application links to and incorporates the MuPDF framework, which is
// Copyright (c) 2006-2026 Artifex Software, Inc.
//
// VECTORPDF IS PROVIDED "AS IS" WITHOUT ANY WARRANTY, AND ALL
// WARRANTIES, WHETHER EXPRESSED OR IMPLIED, INCLUDING WARRANTY OF
// MERCHANTABILITY OR FITNESS FOR A PARTICULAR PURPOSE, ARE DISCLAIMED.
//


import AppKit
import Foundation
import Testing
@testable import PDFEngine

@MainActor
@Suite struct PageCroppingTests {
    /// One page, with "HEADER" near its top, "body text" in the middle and "FOOTER" near its
    /// bottom; `extra` goes in the page's dictionary.
    private func makePDF(pages: Int = 1, mediaBox: String = "0 0 612 792", extra: String = "") throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("crop-\(UUID().uuidString).pdf")
        let content = "BT /F1 24 Tf 72 750 Td (HEADER) Tj 0 -350 Td (body text) Tj 0 -370 Td (FOOTER) Tj ET\n"
        let kids = (0..<pages).map { "\($0 + 10) 0 R" }.joined(separator: " ")
        var body = "1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n2 0 obj\n<< /Type /Pages /Kids [\(kids)] /Count \(pages) >>\nendobj\n"
            + "4 0 obj\n<< /Length \(content.utf8.count) >>\nstream\n\(content)endstream\nendobj\n5 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj\n"
        for page in 0..<pages {
            body += "\(page + 10) 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [\(mediaBox)] \(extra) /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>\nendobj\n"
        }
        try Data(("%PDF-1.4\n" + body + "trailer\n<< /Root 1 0 R >>\n%%EOF\n").utf8).write(to: url)
        return url
    }

    private func words(_ doc: PDFDocumentCore, _ page: Int = 0) -> String {
        doc.loadStructuredPage(for: page)?.blocks.flatMap(\.lines)
            .map { $0.characters.map { String($0.char) }.joined() }.joined(separator: " ")
            .trimmingCharacters(in: .whitespaces) ?? ""
    }

    @Test func croppingHidesTheMarginsAndCanBeUndone() throws {
        let url = try makePDF(), saved = url.deletingPathExtension().appendingPathExtension("cropped.pdf")
        defer { for u in [url, saved] { try? FileManager.default.removeItem(at: u) } }
        let doc = try PDFDocumentCore(filePath: url.path)
        #expect(doc.cropMargins(pageIndex: 0)?.isEmpty == true)
        let moved = try doc.cropPages([0], to: PageMargins(top: 100, left: 50, bottom: 120, right: 30))
        #expect(moved == [0: CGVector(dx: -50, dy: -100)])
        try doc.save(to: saved.path)

        let cropped = try PDFDocumentCore(filePath: saved.path)
        #expect(cropped.pageBounds[0].size == CGSize(width: 532, height: 572))
        #expect(cropped.cropMargins(pageIndex: 0) == PageMargins(top: 100, left: 50, bottom: 120, right: 30))
        // The text cut off isn't found or selected: no one could see what it matched.
        #expect(words(cropped) == "body text")

        // Margins are of the whole page, so the same again changes nothing.
        #expect(try cropped.cropPages([0], to: PageMargins(top: 100, left: 50, bottom: 120, right: 30)) == [0: .zero])
        try cropped.cropPages([0], to: PageMargins())
        #expect(cropped.pageBounds[0].size == CGSize(width: 612, height: 792))
        #expect(words(cropped) == "HEADER body text FOOTER")
    }

    @Test func aRotatedPageIsCroppedAsItsShown() throws {
        // Turned a quarter clockwise, its bottom left is at the top left.
        let url = try makePDF(mediaBox: "10 20 622 812", extra: "/Rotate 90")
        defer { try? FileManager.default.removeItem(at: url) }
        let doc = try PDFDocumentCore(filePath: url.path)
        #expect(doc.pageBounds[0].size == CGSize(width: 792, height: 612))
        // The footer is at the left: 60 points cut it off, the header stays.
        try doc.cropPages([0], to: PageMargins(left: 60))
        #expect(doc.pageBounds[0].size == CGSize(width: 732, height: 612))
        #expect(words(doc).contains("HEADER"))
        #expect(!words(doc).contains("FOOTER"))
    }

    @Test func marginsTooLargeForAPageChangeNothing() throws {
        let url = try makePDF(pages: 2)
        defer { try? FileManager.default.removeItem(at: url) }
        let doc = try PDFDocumentCore(filePath: url.path)
        #expect(throws: (any Error).self) { try doc.cropPages([0, 1], to: PageMargins(top: 400, bottom: 390)) }
        #expect(doc.pageBounds.allSatisfy { $0.height == 792 })
        #expect(doc.unsavedCropShifts.isEmpty)
    }

    @Test func fittingKeepsEverythingOnThePage() throws {
        let url = try makePDF()
        defer { try? FileManager.default.removeItem(at: url) }
        let doc = try PDFDocumentCore(filePath: url.path)
        let whole = CGRect(x: 0, y: 0, width: 612, height: 792)
        let margins = try #require(doc.contentMargins(pageIndex: 0))
        let kept = margins.rect(in: whole)
        // Capitals 24 points tall from the baseline at y 750, and at 30, less 6 points around.
        #expect(abs(kept.minY - 19) < 4 && abs(kept.maxY - 768) < 4, "\(kept)")
        #expect(abs(kept.minX - 67) < 4 && kept.maxX > 160 && kept.maxX < 200, "\(kept)")
        // Fits what's on the whole page even once it's cropped.
        try doc.cropPages([0], to: PageMargins(top: 200))
        let again = try #require(doc.contentMargins(pageIndex: 0))
        #expect(abs(again.top - margins.top) < 1.5 && abs(again.left - margins.left) < 1.5)
        // Looking at the whole page leaves it cropped.
        #expect(doc.cropMargins(pageIndex: 0)?.top == 200)
        #expect(words(doc) == "body text FOOTER")
    }

    @Test func specksArentContentAndPaperNeednotBeWhite() {
        let width = 120, height = 90
        var pixels = [UInt8](repeating: 0, count: width * height * 3)
        func set(_ x: Int, _ y: Int, _ v: (UInt8, UInt8, UInt8)) {
            let i = (y * width + x) * 3
            pixels[i] = v.0; pixels[i + 1] = v.1; pixels[i + 2] = v.2
        }
        for y in 0..<height { for x in 0..<width { set(x, y, (236, 228, 205)) } }
        #expect(PageContentFinder.contentBounds(pixels: pixels, width: width, height: height, stride: width * 3, components: 3) == nil)
        set(3, 3, (0, 0, 0))
        set(110, 80, (0, 0, 0))
        for y in 30..<50 { for x in 40..<70 { set(x, y, (20, 20, 20)) } }
        #expect(PageContentFinder.contentBounds(pixels: pixels, width: width, height: height, stride: width * 3, components: 3)
            == CGRect(x: 40, y: 30, width: 30, height: 20))
    }

    @Test func draggingThePreview() {
        let page = CGRect(x: 0, y: 0, width: 600, height: 800), crop = CGRect(x: 100, y: 100, width: 300, height: 400)
        func drag(_ from: CGPoint, _ to: CGPoint, crop: CGRect = crop) -> CGRect {
            CropDrag(from: from, crop: crop, page: page, reach: 10).crop(at: to)
        }
        #expect(drag(CGPoint(x: 102, y: 300), CGPoint(x: 52, y: 350)) == CGRect(x: 50, y: 100, width: 350, height: 400))
        #expect(drag(CGPoint(x: 400, y: 500), CGPoint(x: 450, y: 900)) == CGRect(x: 100, y: 100, width: 350, height: 700))
        #expect(drag(CGPoint(x: 400, y: 300), CGPoint(x: 0, y: 300)).width == PDFDocumentCore.smallestPageSide)
        #expect(drag(CGPoint(x: 250, y: 300), CGPoint(x: 900, y: 310)) == CGRect(x: 300, y: 110, width: 300, height: 400))
        #expect(drag(CGPoint(x: 500, y: 600), CGPoint(x: 550, y: 700)) == CGRect(x: 500, y: 600, width: 50, height: 100))
        // On an uncropped page, dragging across it draws a crop.
        #expect(drag(CGPoint(x: 200, y: 200), CGPoint(x: 400, y: 500), crop: page) == CGRect(x: 200, y: 200, width: 200, height: 300))
        // A click leaves it alone.
        #expect(drag(CGPoint(x: 500, y: 600), CGPoint(x: 501, y: 600)) == crop)
    }

    @Test func anchorsAndGuidesStayOnWhatTheyMark() async throws {
        let url = try makePDF(pages: 2)
        defer {
            try? FileManager.default.removeItem(at: url)
        }
        let vm = PDFViewerViewModel()
        await vm.loadDocument(from: url.path)
        let anchor = SnapshotTarget(label: "Body", targetPage: 0, targetPoint: CGPoint(x: 72, y: 380), targetRect: CGRect(x: 72, y: 370, width: 90, height: 30))
        let other = SnapshotTarget(label: "Other", targetPage: 1, targetPoint: CGPoint(x: 72, y: 380))
        vm.activeSnapshots = [anchor, other]
        vm.addGuide(onPage: 0, isVertical: true, position: 72)
        vm.addGuide(onPage: 0, isVertical: false, position: 380)
        vm.saveReadingStateIfNeeded()

        #expect(vm.cropPages([0], to: PageMargins(top: 100, left: 50)) == nil)
        #expect(vm.isDocumentEdited)
        #expect(vm.activeSnapshots.map(\.id) == [anchor.id, other.id])
        #expect(vm.activeSnapshots[0].targetPoint == CGPoint(x: 22, y: 280))
        #expect(vm.activeSnapshots[0].targetRect == CGRect(x: 22, y: 270, width: 90, height: 30))
        #expect(vm.activeSnapshots[1] == other)
        #expect(vm.guides(onPage: 0).map(\.position) == [22, 280])

        // Until the crop is saved, what's stored fits the file as it is.
        vm.saveReadingStateIfNeeded()
        #expect(ReadingStateManager.shared.state(for: url.path)?.snapshots.first?.targetPoint == CGPoint(x: 72, y: 380))
        await vm.revertToSaved()
        #expect(vm.activeSnapshots.first?.targetPoint == CGPoint(x: 72, y: 380))
        #expect(vm.document?.pageBounds[0].height == 792)

        #expect(vm.cropPages([0], to: PageMargins(top: 100, left: 50)) == nil)
        vm.saveDocument()
        #expect(ReadingStateManager.shared.state(for: url.path)?.snapshots.first?.targetPoint == CGPoint(x: 22, y: 280))
        await vm.loadDocument(from: url.path)
        #expect(vm.activeSnapshots.first?.targetPoint == CGPoint(x: 22, y: 280))
        #expect(vm.document?.pageBounds[0].height == 692)
    }

    @Test func cropPagesOffersTheSelectedPagesUnlessAnAreaWasChosen() async throws {
        let url = try makePDF(pages: 3)
        defer { try? FileManager.default.removeItem(at: url) }
        let vm = PDFViewerViewModel()
        await vm.loadDocument(from: url.path)
        vm.showCropPages()
        #expect(vm.cropRequest?.page == 0 && vm.cropRequest?.selectedPages == [])
        vm.selectedThumbnailPageIndices = [2, 1]
        vm.showCropPages(page: 2)
        #expect(vm.cropRequest?.page == 2 && vm.cropRequest?.selectedPages == [1, 2])
        vm.showCropPages(page: 1, area: CGRect(x: 10, y: 10, width: 100, height: 100))
        #expect(vm.cropRequest?.selectedPages == [])
    }
}
