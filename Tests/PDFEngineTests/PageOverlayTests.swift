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
import MuPDFBridge
import PDFKit
import SwiftUI
import Testing
@testable import PDFEngine

/// Compare Documents' overlay: pairing the pages, lining them up and drawing them over each other.
@Suite struct PageOverlayTests {
    /// How many pixels of a picture are red (only in the original) and green (only in the revision).
    private func colored(_ image: CGImage) throws -> (red: Int, green: Int) {
        // As 8 bits a channel, whatever it is: AppKit can give 16, depending on the display.
        let width = image.width, height = image.height
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                             space: image.colorSpace ?? CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let pixels = try #require(context.data).assumingMemoryBound(to: UInt8.self)
        var red = 0, green = 0
        for i in stride(from: 0, to: width * height * 4, by: 4) {
            let r = Int(pixels[i]), g = Int(pixels[i + 1])
            if r > g + 60 { red += 1 } else if g > r + 60 { green += 1 }
        }
        return (red, green)
    }

    /// The overlay of two documents' first pages.
    private func overlay(_ original: URL, _ revised: URL, nudge: CGVector? = nil) async throws -> (image: CGImage, placement: OverlayPlacement) {
        let a = try PDFDocumentCore(filePath: original.path), b = try PDFDocumentCore(filePath: revised.path)
        let comparison = DocumentComparison(original: try #require(try ComparedText.load(filePath: original.path)),
                                            revised: try #require(try ComparedText.load(filePath: revised.path)))
        let actors = (PDFRenderActor(), PDFRenderActor())
        try await actors.0.openDocument(filePath: original.path)
        try await actors.1.openDocument(filePath: revised.path)
        let overlay = PageOverlay(original: actors.0, revised: actors.1, originalBounds: a.pageBounds, revisedBounds: b.pageBounds, pairs: [0], comparison: comparison)
        if let nudge { await overlay.setNudge(nudge, on: 0) }
        let page = try await actors.1.renderPage(pageIndex: 0, scale: 1)
        return (await overlay.overlaid(page.image, page: 0, rect: page.nativeBounds, scale: 1), await overlay.placement(on: 0, original: 0))
    }

    @Test func whatIsInOnlyOneIsColored() {
        // White, but for a block in both, one in the original and one in the revision.
        let width = 24, height = 8
        func page(_ blocks: [Range<Int>]) -> [UInt8] {
            (0..<height).flatMap { y in (0..<width).flatMap { x in [UInt8](repeating: (2..<6).contains(y) && blocks.contains { $0.contains(x) } ? 0 : 255, count: 3) } }
        }
        let original = page([2..<6, 10..<14]), revised = page([2..<6, 18..<22])
        var out = [UInt8](repeating: 0, count: width * height * 4)
        #expect(vp_overlay_pages(original, Int32(width * 3), 3, revised, Int32(width * 3), 3, Int32(width), Int32(height), &out, Int32(width * 4)) == 0)
        func pixel(_ x: Int, _ y: Int) -> [UInt8] { Array(out[(y * width + x) * 4..<(y * width + x) * 4 + 4]) }
        #expect(pixel(0, 0) == [255, 255, 255, 255])
        #expect(pixel(4, 4) == [130, 130, 130, 255])
        #expect(pixel(12, 4) == [224, 36, 36, 255])
        #expect(pixel(20, 4) == [0, 150, 60, 255])
    }

    @Test func aSheetAddedLeavesTheOthersWithTheirOwn() {
        func anchor(_ original: Int, _ revised: Int) -> CompareAnchor {
            CompareAnchor(original: ComparePoint(pageIndex: original, y: 0), revised: ComparePoint(pageIndex: revised, y: 0))
        }
        // Page 2 added in the revision; a word of it matches the original's page 1.
        let anchors = [anchor(0, 0), anchor(0, 0), anchor(0, 1), anchor(1, 2), anchor(1, 2), anchor(2, 3)]
        #expect(PageOverlay.pairs(anchors: anchors, originalCount: 3, revisedCount: 4) == [0, nil, 1, 2])
        // A page without text goes with the one between the same two.
        #expect(PageOverlay.pairs(anchors: [anchor(0, 0), anchor(2, 2)], originalCount: 3, revisedCount: 3) == [0, 1, 2])
        // Nothing to go by: by number.
        #expect(PageOverlay.pairs(anchors: [], originalCount: 2, revisedCount: 3) == [0, 1, nil])
        #expect(PageOverlay.pairs(anchors: [], originalCount: 3, revisedCount: 2) == [0, 1])
        #expect(PageOverlay.pairs(anchors: [anchor(1, 0)], originalCount: 2, revisedCount: 1) == [1])
    }

    @Test func theSamePageHasNothingColored() async throws {
        let dir = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let a = dir.appendingPathComponent("a.pdf"), b = dir.appendingPathComponent("b.pdf")
        try SiteSamples.writePlan(to: a)
        try SiteSamples.writePlan(to: b)
        let result = try await overlay(a, b)
        #expect(result.placement == OverlayPlacement())
        #expect(try colored(result.image) == (0, 0))
    }

    /// Plotted again a little across and down: lined up by the words, or, in a drawing with none,
    /// by its lines, and only what really changed is coloured.
    @Test(arguments: [true, false]) func aShiftedSheetIsLinedUp(text: Bool) async throws {
        let dir = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let a = dir.appendingPathComponent("a.pdf"), same = dir.appendingPathComponent("same.pdf"), changed = dir.appendingPathComponent("changed.pdf")
        let shift = CGVector(dx: 12, dy: -7)
        try SiteSamples.writePlan(to: a, text: text)
        try SiteSamples.writePlan(to: same, shift: shift, text: text)
        try SiteSamples.writePlan(to: changed, revised: true, shift: shift, text: text)

        let shifted = try await overlay(a, same)
        #expect(abs(shifted.placement.offset.dx - 12) < 0.3 && abs(shifted.placement.offset.dy - 7) < 0.3, "\(shifted.placement)")
        let nothing = try colored(shifted.image)
        let result = try await overlay(a, changed)
        #expect(abs(result.placement.offset.dx - 12) < 0.3 && abs(result.placement.offset.dy - 7) < 0.3, "\(result.placement)")
        let differences = try colored(result.image)
        // The wall moved by half a metre, and is 7 pixels thick and over 200 long.
        #expect(differences.red > 1000 && differences.green > 1000, "\(differences)")
        #expect(nothing.red + nothing.green < 100, "\(nothing)")

        // Moved by hand, off its place: everything's coloured.
        let nudged = try colored(try await overlay(a, same, nudge: CGVector(dx: 20, dy: 0)).image)
        #expect(nudged.red > 5000 && nudged.green > 5000, "\(nudged)")
    }

    /// Zoomed in, a part of the page is drawn at a time, whose lines meet the original's as exactly.
    @Test func aPartOfThePageZoomedInIsLinedUpToo() async throws {
        let dir = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let a = dir.appendingPathComponent("a.pdf"), same = dir.appendingPathComponent("same.pdf"), changed = dir.appendingPathComponent("changed.pdf")
        try SiteSamples.writePlan(to: a)
        try SiteSamples.writePlan(to: same, shift: CGVector(dx: 12, dy: -7))
        try SiteSamples.writePlan(to: changed, revised: true, shift: CGVector(dx: 12, dy: -7))
        func part(_ revised: URL) async throws -> (red: Int, green: Int) {
            let bounds = (try PDFDocumentCore(filePath: a.path).pageBounds, try PDFDocumentCore(filePath: revised.path).pageBounds)
            let comparison = DocumentComparison(original: try #require(try ComparedText.load(filePath: a.path)),
                                                revised: try #require(try ComparedText.load(filePath: revised.path)))
            let actors = (PDFRenderActor(), PDFRenderActor())
            try await actors.0.openDocument(filePath: a.path)
            try await actors.1.openDocument(filePath: revised.path)
            let overlay = PageOverlay(original: actors.0, revised: actors.1, originalBounds: bounds.0, revisedBounds: bounds.1, pairs: [0], comparison: comparison)
            // The meeting rooms.
            let detail = try await actors.1.renderPageDetail(pageIndex: 0, rect: CGRect(x: 660.3, y: 60.7, width: 460, height: 300), scale: 4)
            return try colored(await overlay.overlaid(detail.image, page: 0, rect: detail.rect, scale: 4))
        }
        let nothing = try await part(same), differences = try await part(changed)
        #expect(nothing.red + nothing.green < 200, "\(nothing)")
        #expect(differences.red > 16000 && differences.green > 16000, "\(differences)")
    }

    /// In a window: the revision takes the whole of it, zooms in with the overlay, and goes back
    /// beside the original.
    @MainActor @Test(.showsWindows) func theWindowSwitchesToAnOverlayAndBack() async throws {
        _ = NSApplication.shared
        let dir = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let a = dir.appendingPathComponent("a.pdf"), b = dir.appendingPathComponent("b.pdf")
        try SiteSamples.writePlan(to: a)
        try SiteSamples.writePlan(to: b, revised: true)
        let window = DocumentWindowing.openComparison(original: a, revised: b, besides: nil)
        defer { window.close() }
        let viewModel = try #require((window.contentViewController as? NSHostingController<PDFViewerMainView>)?.rootView.viewModel)
        let session = try #require(viewModel.compareSession)
        func eventually(_ condition: () throws -> Bool) async throws -> Bool {
            for _ in 0..<500 where !(try condition()) { try await Task.sleep(for: .milliseconds(10)) }
            return try condition()
        }
        #expect(try await eventually { session.status == .done && session.original.hostScrollView?.window != nil && session.revised.hostScrollView != nil })
        try await Task.sleep(for: .milliseconds(300))
        let half = try #require(session.revised.hostScrollView).frame.width

        session.layout = .overlay
        #expect(try await eventually { (session.revised.hostScrollView?.frame.width ?? 0) > half * 1.8 })
        viewModel.setZoom(8)
        func detail() -> NSImage? { (session.revised.hostScrollView?.documentView as? PDFCanvasView)?.pageDetails[0]?.image }
        #expect(try await eventually { detail() != nil })
        // Moving it draws the part shown again too.
        let before = detail()
        session.nudgeOverlay(on: 0, by: CGVector(dx: 3, dy: 0))
        #expect(try await eventually { detail() != nil && detail() !== before })

        session.layout = .sideBySide
        #expect(try await eventually { session.original.hostScrollView?.window != nil && abs((session.revised.hostScrollView?.frame.width ?? 0) - half) < 2 })
        #expect(try await eventually { abs(session.original.zoomScale - session.revised.zoomScale) < 0.001 })
    }

    /// A set of plans, as a file with each one's page.
    private func writeSet(to url: URL, _ plans: [(revised: Bool, shift: CGVector, letter: String)]) throws {
        let set = PDFDocument()
        for (index, plan) in plans.enumerated() {
            let part = url.deletingLastPathComponent().appendingPathComponent("part-\(UUID().uuidString).pdf")
            try SiteSamples.writePlan(to: part, revised: plan.revised, shift: plan.shift, letter: plan.letter)
            set.insert(try #require(PDFDocument(url: part)?.page(at: 0)), at: index)
        }
        #expect(set.write(to: url))
    }

    @MainActor private func eventually(_ condition: () throws -> Bool) async throws -> Bool {
        for _ in 0..<1000 where !(try condition()) { try await Task.sleep(for: .milliseconds(10)) }
        return try condition()
    }

    /// The pages whose drawing changed are found, not those only plotted again a little off, and those
    /// with only words changed are told apart.
    @MainActor @Test func theChangedPagesAreFound() async throws {
        let dir = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let a = dir.appendingPathComponent("a.pdf"), b = dir.appendingPathComponent("b.pdf")
        try writeSet(to: a, [(false, .zero, "A"), (false, .zero, "B"), (false, .zero, "E"), (false, .zero, "F"), (false, .zero, "G")])
        try writeSet(to: b, [(false, .zero, "A"), (false, CGVector(dx: 5.37, dy: -3.81), "B"), (false, .zero, "X"), (true, CGVector(dx: 2.5, dy: 0.4), "F"),
                             (false, CGVector(dx: 0.33, dy: 0.71), "G"), (true, .zero, "H")])
        let viewModel = PDFViewerViewModel()
        let session = DocumentCompareSession(original: a, revised: viewModel)
        viewModel.compareSession = session
        defer { session.end() }
        await viewModel.loadDocument(from: b.path)
        #expect(try await eventually { session.status == .done })
        session.layout = .overlay
        #expect(session.overlayPairs == [0, 1, 2, 3, 4, nil])
        #expect(try await eventually { session.isChecked })
        #expect(session.pageChanges == [2: .text, 3: .drawing, 5: .added])

        // Next and Previous Change go from one to the next.
        viewModel.jumpToPage(0)
        session.nextChange()
        #expect(viewModel.currentPageIndex == 2)
        session.nextChange()
        session.nextChange()
        #expect(viewModel.currentPageIndex == 5)
        session.nextChange()
        #expect(viewModel.currentPageIndex == 5)
        session.previousChange()
        #expect(viewModel.currentPageIndex == 3)

        // Moved out of place, a page differs; put back, it doesn't.
        session.nudgeOverlay(on: 0, by: CGVector(dx: 20, dy: 0))
        #expect(try await eventually { session.pageChanges[0] == .drawing })
        // Left and come back to, it's as it was.
        session.layout = .sideBySide
        session.layout = .overlay
        #expect(session.overlayNudges[0] == CGVector(dx: 20, dy: 0) && session.pageChanges[3] == .drawing)
        session.nudgeOverlay(on: 0, by: nil)
        #expect(try await eventually { session.pageChanges[0] == nil })

        // Side by side, they go through the text.
        session.layout = .sideBySide
        session.nextChange()
        #expect(session.currentChange != nil)
    }

    /// Sheets with the same title block, on some of which it has a new revision letter: only those are
    /// listed, with just the letter changed, not the whole title block.
    @MainActor @Test func sheetsThatLookTheSameArentListed() async throws {
        let dir = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let a = dir.appendingPathComponent("a.pdf"), b = dir.appendingPathComponent("b.pdf")
        try writeSet(to: a, [(false, .zero, "C"), (false, .zero, "C"), (false, .zero, "C"), (false, .zero, "C")])
        try writeSet(to: b, [(true, .zero, "D"), (false, .zero, "C"), (false, .zero, "D"), (false, .zero, "C")])
        let viewModel = PDFViewerViewModel()
        let session = DocumentCompareSession(original: a, revised: viewModel)
        viewModel.compareSession = session
        defer { session.end() }
        await viewModel.loadDocument(from: b.path)
        #expect(try await eventually { session.status == .done })
        session.layout = .overlay
        #expect(try await eventually { session.isChecked })
        #expect(session.pageChanges == [0: .drawing, 2: .text])
        let comparison = try #require(session.comparison)
        func text(_ side: CompareSide) -> [String] {
            comparison.changes.map { $0.words(on: side).map { comparison.text(on: side).words[$0].text }.joined(separator: " ") }
        }
        #expect(text(.original) == ["C", "C"] && text(.revised) == ["D", "D"])
    }

    @Test func aSheetPrintedAtAnotherSizeIsScaled() {
        let a1 = CGRect(x: 0, y: 0, width: 2384, height: 1684), a3 = CGRect(x: 0, y: 0, width: 1191, height: 842)
        let placement = OverlayPlacement(original: a3, revised: a1)
        #expect(abs(placement.scale - 2) < 0.01)
        let rect = CGRect(x: 100, y: 200, width: 30, height: 40)
        let back = placement.original(placement.revised(rect))
        #expect(abs(back.minX - 100) < 0.001 && abs(back.width - 30) < 0.001)
        // Another shape of page is another layout, not the same one scaled.
        #expect(OverlayPlacement(original: CGRect(x: 0, y: 0, width: 612, height: 792), revised: a3).scale == 1)
    }

    /// The overlay chosen before the original could be drawn: drawn again once it can.
    @MainActor @Test func theOverlayIsDrawnOnceTheOriginalCanBe() async throws {
        let dir = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let a = dir.appendingPathComponent("a.pdf"), b = dir.appendingPathComponent("b.pdf")
        try SiteSamples.writePlan(to: a)
        try SiteSamples.writePlan(to: b, revised: true)
        let viewModel = PDFViewerViewModel()
        let session = DocumentCompareSession(original: a, revised: viewModel)
        viewModel.compareSession = session
        defer { session.end() }
        await viewModel.loadDocument(from: b.path)
        #expect(try await eventually { session.status == .done && session.original.isRenderActorReady && viewModel.renderedPages[0] != nil })
        session.original.isRenderActorReady = false
        let plain = viewModel.renderedPages[0]
        session.layout = .overlay
        #expect(try await eventually { viewModel.renderedPages[0] !== plain })
        try await Task.sleep(for: .milliseconds(200))
        let before = viewModel.renderedPages[0]
        session.original.isRenderActorReady = true
        #expect(try await eventually { viewModel.renderedPages[0] !== before })
    }

    /// In a comparison: the revision's pages are drawn with the original over them, and on their own
    /// again side by side.
    @MainActor @Test func theLayoutChangesWhatIsDrawn() async throws {
        let dir = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let a = dir.appendingPathComponent("a.pdf"), b = dir.appendingPathComponent("b.pdf")
        try SiteSamples.writePlan(to: a)
        try SiteSamples.writePlan(to: b, revised: true)
        let viewModel = PDFViewerViewModel()
        let session = DocumentCompareSession(original: a, revised: viewModel)
        viewModel.compareSession = session
        defer { session.end() }
        await viewModel.loadDocument(from: b.path)
        func eventually(_ condition: () -> Bool) async throws -> Bool {
            for _ in 0..<1000 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
            return condition()
        }
        #expect(try await eventually { session.status == .done && viewModel.renderedPages[0] != nil })
        // Counted once for each picture of the page.
        var counted: (image: NSImage, green: Int)?
        func green() -> Int {
            guard let page = viewModel.renderedPages[0] else { return 0 }
            if let counted, counted.image === page { return counted.green }
            guard let image = page.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return 0 }
            let green = (try? colored(image).green) ?? 0
            counted = (page, green)
            return green
        }
        let before = green()
        session.layout = .overlay
        #expect(session.overlayPairs == [0])
        #expect(viewModel.compareMarks.showsOnlyActive)
        #expect(try await eventually { green() > before + 1000 })

        session.nudgeOverlay(on: 0, by: CGVector(dx: 1, dy: 0))
        session.nudgeOverlay(on: 0, by: CGVector(dx: 10, dy: 0))
        #expect(session.overlayNudges[0] == CGVector(dx: 11, dy: 0))
        session.nudgeOverlay(on: 0, by: nil)
        #expect(session.overlayNudges[0] == nil)
        session.setOriginalPage(nil, over: 0)
        #expect(session.originalPagesLeftOut == [0])

        session.layout = .sideBySide
        #expect(!viewModel.compareMarks.showsOnlyActive)
        #expect(try await eventually { green() <= before + 10 })
    }
}
