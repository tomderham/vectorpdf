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
import CoreGraphics
import Foundation
import Testing
@testable import PDFEngine

/// Pages with text of their own and a scan too: a typed heading over a scanned form, a stamp or
/// Bates number on a scan, a scanned table pasted into a report.
@MainActor
@Suite struct PartlyScannedPageTests {
    private static let size = CGSize(width: 612, height: 792)

    /// One page: `picture` in `box` (top-down), under `text` drawn as text near the top.
    private func makePage(at url: URL, picture: CGImage, in box: CGRect, text: String) {
        var media = CGRect(origin: .zero, size: Self.size)
        let context = CGContext(url as CFURL, mediaBox: &media, nil)!
        context.beginPDFPage(nil)
        context.draw(picture, in: CGRect(x: box.minX, y: Self.size.height - box.maxY, width: box.width, height: box.height))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        (text as NSString).draw(at: NSPoint(x: 72, y: 740), withAttributes: [.font: NSFont.systemFont(ofSize: 14)])
        NSGraphicsContext.restoreGraphicsState()
        context.endPDFPage()
        context.closePDF()
    }

    /// Shapes and shading, without text.
    private func makePhoto() -> CGImage {
        let context = CGContext(data: nil, width: 800, height: 800, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let colors = [CGColor(red: 0.2, green: 0.4, blue: 0.8, alpha: 1), CGColor(red: 0.9, green: 0.7, blue: 0.4, alpha: 1)]
        let gradient = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: nil)!
        context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 800, y: 800), options: [])
        context.setFillColor(CGColor(red: 0.1, green: 0.5, blue: 0.2, alpha: 1))
        context.fillEllipse(in: CGRect(x: 200, y: 100, width: 420, height: 300))
        return context.makeImage()!
    }

    private var scan: CGImage { makeTextImage(lines: ["Delivery receipt for the turbine", "Signed by the harbour master"], pageSize: Self.size) }

    private func pageScan(_ url: URL) throws -> PageScan {
        try PDFDocumentCore(filePath: url.path).pageScan(pageIndex: 0)
    }

    private func withPage(_ picture: CGImage, in box: CGRect = CGRect(origin: .zero, size: size), text: String = "Exhibit 12 stamped",
                          _ body: @MainActor (URL) async throws -> Void) async throws {
        let dir = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("Page.pdf")
        makePage(at: url, picture: picture, in: box, text: text)
        try await body(url)
    }

    @Test func aStampedScanMayHaveTextToRead() async throws {
        try await withPage(scan) { try #expect(pageScan($0) == .part) }
        // Half the page.
        try await withPage(scan, in: CGRect(x: 100, y: 300, width: 400, height: 450)) {
            try #expect(pageScan($0) == .part)
        }
        // A logo doesn't count, nor do ordinary pages of text and scans without any.
        try await withPage(scan, in: CGRect(x: 72, y: 30, width: 100, height: 40)) {
            try #expect(pageScan($0) == .none)
        }
        let bill = try PDFDocumentCore(filePath: Fixture.url("hr1968-ih.pdf").path)
        #expect((0..<bill.pageCount).allSatisfy { bill.pageScan(pageIndex: $0) == .none })
        let dir = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        makeScannedPDF(at: dir.appendingPathComponent("s.pdf"), images: [scan])
        try #expect(pageScan(dir.appendingPathComponent("s.pdf")) == .whole)
    }

    private func open(_ url: URL, waitingFor condition: (PDFViewerViewModel) -> Bool) async throws -> PDFViewerViewModel {
        let vm = PDFViewerViewModel()
        await vm.loadDocument(from: url.path)
        let deadline = Date().addingTimeInterval(60)
        while !condition(vm), Date() < deadline { try await Task.sleep(for: .milliseconds(50)) }
        #expect(condition(vm))
        return vm
    }

    @Test func theScannedPartIsFoundSelectedAndSaved() async throws {
        try await withPage(scan) { url in
            let vm = try await open(url) { $0.ocrResults[0] != nil }
            // Recognition reads the stamp too; it's on the page already.
            let read = try #require(vm.ocrResults[0]).fullText
            #expect(read.contains("harbour master") && !read.contains("Exhibit"))

            let options = SearchOptions()
            #expect(await vm.searchWholeDocument("turbine", options: options).count == 1)
            #expect(await vm.searchWholeDocument("Exhibit", options: options).count == 1)
            // Over a line's end, as in the page's own text.
            #expect(await vm.searchWholeDocument("turbine Signed", options: options).count == 1)

            let page = try #require(vm.selectablePage(0))
            #expect(page.plainText.contains("Exhibit 12 stamped") && page.plainText.contains("Delivery receipt"))
            let exhibit = try #require(page.plainText.range(of: "Exhibit")), receipt = try #require(page.plainText.range(of: "Delivery"))
            #expect(exhibit.lowerBound < receipt.lowerBound)

            #expect(vm.canSaveRecognizedText)
            await vm.saveWithRecognizedText()
            let saved = try PDFDocumentCore(filePath: url.path)
            let text = try #require(saved.extractText(pageIndex: 0))
            #expect(text.contains("harbour master"))
            #expect(text.components(separatedBy: "Exhibit").count == 2)
            // Read now, so not again.
            #expect(saved.pageScan(pageIndex: 0) == .none)
        }
    }

    @Test func aPhotoIsntTakenForAScan() async throws {
        try await withPage(makePhoto(), in: CGRect(x: 72, y: 200, width: 468, height: 468)) { url in
            try #expect(pageScan(url) == .part)
            let vm = try await open(url) { $0.checkedPartlyScannedPages.contains(0) }
            #expect(vm.ocrResults.isEmpty && vm.detectedScannedPages.isEmpty && !vm.canSaveRecognizedText)
        }
    }

    @Test func recognitionWaitsForASearchToFinish() async throws {
        try await withPage(scan) { url in
            let vm = PDFViewerViewModel()
            vm.isSearching = true
            await vm.loadDocument(from: url.path)
            vm.isSearching = true
            // Asked twice, as by two searches in a row: the second joins the first.
            let first = Task { await vm.runOCROnAllScannedPages() }, second = Task { await vm.runOCROnAllScannedPages() }
            try await Task.sleep(for: .seconds(1))
            #expect(vm.ocrResults.isEmpty && vm.recognitionTasks.isEmpty)

            vm.isSearching = false
            await first.value
            await second.value
            #expect(vm.ocrResults[0]?.fullText.contains("harbour master") == true)
            #expect(vm.backgroundRecognition == nil)
        }
    }

    /// Pages after the 50 looked at when the document opens are found by the first search.
    @Test func aSearchRecognizesScansItGoesPast() async throws {
        let dir = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let text = dir.appendingPathComponent("text.pdf"), scanned = dir.appendingPathComponent("scan.pdf")
        makeLabelledPDF(at: text, labels: (0..<51).map { "Label \($0)" })
        makeScannedPDF(at: scanned, images: [scan])
        let doc = try PDFDocumentCore(filePath: text.path)
        _ = try doc.importPages(from: scanned, atSlot: 51)
        let url = dir.appendingPathComponent("both.pdf")
        try doc.save(to: url.path)

        let vm = try await open(url) { $0.document != nil }
        vm.searchQuery = "turbine"
        vm.performSearch()
        let deadline = Date().addingTimeInterval(60)
        while vm.searchResults.isEmpty, Date() < deadline { try await Task.sleep(for: .milliseconds(50)) }
        #expect(vm.searchResults.map(\.pageIndex) == [51])
        #expect(vm.activeSearchMatchId == vm.searchResults.first?.id)
    }

    @Test func ownWordsAreTakenOutOfALine() {
        func quad(_ x: CGFloat) -> PDFQuad { PDFQuad(rect: CGRect(x: x, y: 100, width: 50, height: 12)) }
        let line = PDFOCRLine(text: "Name: Ada Lovelace Date:", confidence: 1, quad: PDFQuad(rect: CGRect(x: 0, y: 100, width: 230, height: 12)),
                              wordQuads: [quad(0), quad(60), quad(120), quad(180)])
        func own(_ text: String, x: CGFloat) -> TextLine {
            let characters = text.enumerated().map { i, c in
                let box = CGRect(x: x + CGFloat(i) * 10, y: 99, width: 10, height: 14)
                return TextCharacter(char: c, quad: PDFQuad(rect: box), origin: CGPoint(x: box.minX, y: box.maxY), size: 12)
            }
            return TextLine(bbox: CGRect(x: x, y: 99, width: 50, height: 14), characters: characters)
        }
        let lines = [own("Name:", x: 0), own("Date:", x: 180)]
        let page = StructuredPage(pageIndex: 0, bounds: CGRect(x: 0, y: 0, width: 300, height: 300), blocks: [
            TextBlock(type: .text, bbox: CGRect(x: 0, y: 99, width: 230, height: 14), lines: lines)])
        let left = PDFOCRPageResult(pageIndex: 0, lines: [line], fullText: line.text).removingText(of: page)
        #expect(left.lines.map(\.text) == ["Ada Lovelace"])
        #expect(left.lines.first?.boundingBox == CGRect(x: 60, y: 100, width: 110, height: 12))
    }
}
