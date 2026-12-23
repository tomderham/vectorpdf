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

/// What changing pages does to things found or placed on them.
@MainActor
@Suite struct ChangedPagesTests {
    private let content = "BT /F1 24 Tf 72 750 Td (HEADER Smith) Tj 0 -350 Td (SECRET code) Tj 0 -100 Td (KEEPME text) Tj 0 -270 Td (FOOTER) Tj ET"

    private func write(_ objects: [String], to url: URL) throws {
        let body = objects.enumerated().map { "\($0 + 1) 0 obj\n\($1)\nendobj\n" }.joined()
        try Data(("%PDF-1.5\n" + body + "trailer\n<< /Root 1 0 R >>\n%%EOF\n").utf8).write(to: url)
    }

    private func writeText(_ content: String, to url: URL, extra: String = "") throws {
        try write(["<< /Type /Catalog /Pages 2 0 R >>", "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
                   "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] \(extra) /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>",
                   "<< /Length \(content.utf8.count) >>\nstream\n\(content)\nendstream",
                   "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"], to: url)
    }

    private func wait(_ condition: () -> Bool) async {
        for _ in 0..<500 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
        #expect(condition())
    }

    private func find(_ text: String, in vm: PDFViewerViewModel) async {
        vm.redactionSearchQuery = text
        vm.performRedactionSearch()
        await wait { !vm.isRedactionSearching }
    }

    /// Runs `edit` and waits for the search workers to have the changed pages.
    private func edit(_ vm: PDFViewerViewModel, _ edit: () -> Void) async {
        let version = vm.searchContentVersion
        edit()
        await wait { vm.searchContentVersion != version }
    }

    @Test func redactingAfterACropRemovesWhatWasFoundAndNothingElse() async throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("a.pdf"), saved = directory.appendingPathComponent("b.pdf")
        try writeText(content, to: url)
        let vm = PDFViewerViewModel()
        await vm.loadDocument(from: url.path)
        await find("SECRET", in: vm)
        #expect(vm.redactionMatches.count == 1)
        await edit(vm) {
            #expect(vm.cropPages([0], to: PageMargins(top: 100)) == nil)
            // At once, not when the file has been opened again.
            #expect(vm.redactionMatches.isEmpty)
            // A search of the pages as they were is made again on the new ones.
            vm.performRedactionSearch()
        }
        await wait { !vm.isRedactionSearching && !vm.redactionMatches.isEmpty }
        vm.applySelectedMatches()
        try vm.document?.save(to: saved.path)
        let text = try #require(PDFDocumentCore(filePath: saved.path).extractText(pageIndex: 0))
        #expect(!text.contains("SECRET") && text.contains("KEEPME"), "\(text)")
    }

    @Test func pageEditsAndOpeningAnotherDocumentForgetRedactionMatches() async throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("a.pdf"), other = directory.appendingPathComponent("b.pdf")
        makeLabelledPDF(at: url, labels: ["Alpha", "Beacon", "Gamma"])
        makeLabelledPDF(at: other, labels: ["Delta"])
        let edits: [(String, (PDFViewerViewModel) -> Void)] = [
            ("rotate", { $0.rotatePage(1) }), ("delete", { $0.deletePage(0) }), ("move", { $0.reorderPage(from: 1, to: 0) }),
            ("insert", { $0.insertBlankPage(atSlot: 0) }), ("duplicate", { $0.duplicatePage(0) }),
        ]
        for (name, change) in edits {
            let vm = PDFViewerViewModel()
            await vm.loadDocument(from: url.path)
            await find("Beacon", in: vm)
            #expect(vm.redactionMatches.count == 1)
            await edit(vm) { change(vm) }
            #expect(vm.redactionMatches.isEmpty, "\(name)")
        }
        let vm = PDFViewerViewModel()
        await vm.loadDocument(from: url.path)
        await find("Beacon", in: vm)
        await vm.loadDocument(from: other.path)
        #expect(vm.redactionMatches.isEmpty)
    }

    /// Whatever the page's rotation, crop and unit: found where it is, removed, and nothing else.
    @Test(arguments: ["", "/Rotate 90", "/Rotate 180", "/Rotate 270", "/UserUnit 2"], [0, 1, 2])
    func textCroppedOffIsFoundAndRedacted(extra: String, action: Int) async throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("a.pdf"), saved = directory.appendingPathComponent("b.pdf")
        // HEADER Smith and FOOTER are outside; in the text shown, there's another Smith.
        try writeText(content + " BT /F1 24 Tf 72 500 Td (Smith shown) Tj ET", to: url, extra: "/CropBox [50 60 500 700] \(extra)")
        let vm = PDFViewerViewModel()
        await vm.loadDocument(from: url.path)
        await find("Smith", in: vm)
        #expect(vm.redactionMatches.count == 2 && vm.redactionMatches.filter(\.result.isOffPage).count == 1)
        #expect(!vm.redactionMissesCroppedPictures)
        await find("HEADER Smith", in: vm)
        #expect(vm.redactionMatches.map(\.result.isOffPage) == [true])
        vm.replaceAction = action == 0 ? .remove : .redact
        vm.redactionColor = action == 1 ? .black : .white
        await edit(vm) { vm.applySelectedMatches() }
        #expect(vm.redactionMatches.isEmpty)
        try vm.document?.save(to: saved.path)
        let doc = try PDFDocumentCore(filePath: saved.path)
        #expect(doc.pageBounds[0].size == vm.document?.pageBounds[0].size)
        #expect(doc.extractText(pageIndex: 0)?.contains("HEADER") == false)
        try doc.cropPages([0], to: PageMargins())
        let text = try #require(doc.extractText(pageIndex: 0))
        #expect(!text.contains("HEADER") && ["Smith shown", "SECRET code", "KEEPME text", "FOOTER"].allSatisfy(text.contains), "\(text)")
    }

    @Test func aWordTheCropCutsThroughIsFoundWhole() async throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("a.pdf")
        try writeText(content, to: url, extra: "/CropBox [120 0 612 792]")
        let vm = PDFViewerViewModel()
        await vm.loadDocument(from: url.path)
        await find("SECRET", in: vm)
        #expect(vm.redactionMatches.map(\.result.isOffPage) == [false])
        // Ordinary searches still find only what's shown.
        var found = 0
        for await _ in await vm.searchActor.searchStream(query: "SECRET") { found += 1 }
        #expect(found == 0)
    }

    @Test(arguments: ["/CropBox [0 0 612 600]", "/CropBox [0 0 612 790]", ""])
    func aPictureCroppedOffIsMentioned(extra: String) async throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("a.pdf")
        let picture = " q 100 0 0 100 300 650 cm BI /W 2 /H 2 /CS /G /BPC 8 /F /AHx ID 00FF00FF> EI Q"
        try writeText(content + picture, to: url, extra: extra)
        let vm = PDFViewerViewModel()
        await vm.loadDocument(from: url.path)
        await find("HEADER", in: vm)
        #expect(vm.redactionMatches.count == 1)
        #expect(vm.redactionMissesCroppedPictures == extra.contains("600"))
    }

    /// A long document's page sizes are learned as pages are drawn; those must survive.
    @Test func croppingOrRotatingAPageOfALongDocumentLeavesTheOthersSizes() async throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("a.pdf")
        makeLabelledPDF(at: url, labels: (0..<70).map { "P\($0)" })
        let doc = try PDFDocumentCore(filePath: url.path)
        try doc.cropPages([0, 65], to: PageMargins(top: 200, left: 100, bottom: 200, right: 100))
        #expect(doc.pageBounds[0].size == CGSize(width: 412, height: 392) && doc.pageBounds[65].size == doc.pageBounds[0].size)
        #expect(doc.pageBounds[1].size == CGSize(width: 612, height: 792) && doc.pageBounds[69].height == 792)
        #expect(doc.pageYOffsets[1] == 392 + PDFDocumentCore.pageSpacing)
        try doc.rotatePage(1)
        #expect(doc.pageBounds[1].size == CGSize(width: 792, height: 612))
        #expect(doc.pageBounds[0].height == 392 && doc.pageBounds[2].height == 792)
        #expect(doc.totalHeight == doc.pageBounds.reduce(0) { $0 + $1.height + PDFDocumentCore.pageSpacing })
    }

    @Test(arguments: [("", PageMargins()), ("", PageMargins(left: 100, bottom: 150)), ("/Rotate 90", PageMargins(top: 60, left: 80)),
                      ("/CropBox [30 40 600 700]", PageMargins(top: 120, left: 50))])
    func aStampGoesWhereItWasPut(extra: String, crop: PageMargins) async throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("a.pdf"), saved = directory.appendingPathComponent("b.pdf")
        try writeText("", to: url, extra: extra)
        let context = try #require(CGContext(data: nil, width: 20, height: 20, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        // Red, with its top half blue, to tell which way up it is.
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
        context.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 10, width: 20, height: 10))
        let drawn = try #require(context.makeImage())
        let picture = try #require(NSBitmapImageRep(cgImage: drawn).representation(using: .png, properties: [:]))
        let doc = try PDFDocumentCore(filePath: url.path)
        try doc.cropPages([0], to: crop)
        let rect = CGRect(x: 200, y: 300, width: 50, height: 50)
        try doc.stampImage(pageIndex: 0, rect: rect, imageData: picture)
        try doc.save(to: saved.path)

        #expect(try PDFDocumentCore(filePath: saved.path).hasSignatureStamp(pageIndex: 0, widgetRect: rect))
        #expect(try !PDFDocumentCore(filePath: saved.path).hasSignatureStamp(pageIndex: 0, widgetRect: rect.offsetBy(dx: 100, dy: -150)))
        let renderer = PDFRenderActor()
        try await renderer.openDocument(filePath: saved.path)
        let page = NSBitmapImageRep(cgImage: try await renderer.renderPage(pageIndex: 0, scale: 1).image)
        func color(_ x: Int, _ y: Int) -> String {
            guard let c = page.colorAt(x: x, y: y) else { return "none" }
            return c.redComponent > 0.8 && c.greenComponent < 0.3 ? "red" : c.blueComponent > 0.8 && c.greenComponent < 0.3 ? "blue" : "other"
        }
        #expect(color(225, 312) == "blue" && color(225, 338) == "red", "\(color(225, 312)) \(color(225, 338)) \(color(212, 325)) \(color(238, 325))")
        #expect(color(195, 325) == "other" && color(255, 325) == "other" && color(225, 295) == "other" && color(225, 355) == "other")
    }

    @Test func linksToACroppedPageGoToTheSamePlace() async throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("a.pdf")
        try write(["<< /Type /Catalog /Pages 2 0 R >>", "<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>",
                   "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Annots [<< /Type /Annot /Subtype /Link /Rect [50 50 100 100] /Dest [4 0 R /XYZ 0 400 0] >>] >>",
                   "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] >>"], to: url)
        let vm = PDFViewerViewModel()
        await vm.loadDocument(from: url.path)
        await wait { vm.pageLinks[0]?.first?.targetPoint?.y == 392 }
        vm.cropPages([1], to: PageMargins(top: 200))
        await wait { vm.pageLinks[0]?.first?.targetPoint?.y == 192 }
    }

    /// The second page is as large as the first, but in units of ten points.
    @Test func cropsAreMeasuredInPointsAndAllFailTogether() throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("a.pdf")
        try write(["<< /Type /Catalog /Pages 2 0 R >>", "<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>",
                   "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] >>",
                   "<< /Type /Page /Parent 2 0 R /UserUnit 10 /MediaBox [0 0 61.2 79.2] >>"], to: url)
        let doc = try PDFDocumentCore(filePath: url.path)
        try doc.cropPages([0, 1], to: PageMargins(top: 386, bottom: 386))
        #expect(doc.pageBounds.allSatisfy { abs($0.height - 20) < 0.1 })
        doc.restoreCrops([0: PageMargins(), 1: PageMargins(top: 100)])
        #expect(abs(doc.pageBounds[0].height - 792) < 0.1 && abs(doc.pageBounds[1].height - 692) < 0.1)
    }

    @Test func cancellingACombineLeavesTheFileThere() throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("a.pdf"), destination = directory.appendingPathComponent("b.pdf")
        makeLabelledPDF(at: url, labels: ["Alpha"])
        try Data("already here".utf8).write(to: destination)
        // Not until the last time it's asked, just before saving.
        nonisolated(unsafe) let count = UnsafeMutablePointer<Int>.allocate(capacity: 1)
        count.initialize(to: 0)
        defer { count.deallocate() }
        try PDFCombiner.combine([.init(url: url)], to: directory.appendingPathComponent("c.pdf"), isCancelled: { count.pointee += 1; return false })
        let asked = count.pointee
        count.pointee = 0
        #expect(throws: CancellationError.self) {
            try PDFCombiner.combine([.init(url: url)], to: destination, isCancelled: { count.pointee += 1; return count.pointee == asked })
        }
        #expect(try Data(contentsOf: destination) == Data("already here".utf8))
    }

    @Test func aTabClosedDuringASearchIsNotInItsResults() async throws {
        let first = PDFViewerViewModel(), second = PDFViewerViewModel()
        await first.loadDocument(from: Fixture.url("rfc9457.pdf").path)
        await second.loadDocument(from: Fixture.url("lcms2-tutorial.pdf").path)
        var tabs = [first, second]
        let search = WindowSearch(members: { tabs })
        first.attach(to: search)
        second.attach(to: search)
        search.searchAllTabs()
        search.query = "the"
        search.search(debounce: .zero)
        await wait { !first.searchResults.isEmpty }
        tabs = [second]
        await wait { !search.isSearching && !search.orderedResults.isEmpty && search.orderedResults.allSatisfy { $0.document.viewModel === second } }
        // With nothing to search, the last search's sections don't stay.
        tabs = []
        search.query = "of"
        search.search(debounce: .zero)
        await wait { !search.isSearching }
        #expect(search.groups.isEmpty)
    }
}
