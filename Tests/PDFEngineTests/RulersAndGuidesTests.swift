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
import Testing
@testable import PDFEngine

/// Rulers' marks, guides, the grid and snapping to them.
@Suite(.serialized)
struct RulersAndGuidesTests {
    @Test func pointsSnapToTheNearestGuideOrGridLineWithinReach() {
        // Guides win over a grid line as near.
        #expect(GuideSnapping.snap(103, guides: [100], gridSpacing: 10, gridOrigin: 0, threshold: 4) == 100)
        #expect(GuideSnapping.snap(108, guides: [100], gridSpacing: 10, gridOrigin: 0, threshold: 4) == 110)
        #expect(GuideSnapping.snap(105, guides: [], gridSpacing: 10, gridOrigin: 0, threshold: 4) == nil)
        // The grid is drawn from the page's corner.
        #expect(GuideSnapping.snap(13, guides: [], gridSpacing: 10, gridOrigin: 2, threshold: 2) == 12)
        let snapped = GuideSnapping.snap(CGPoint(x: 51, y: 77), guides: [PageGuide(isVertical: true, position: 50)], gridSpacing: nil, pageOrigin: .zero, threshold: 3)
        #expect(snapped.didSnap && snapped.point == CGPoint(x: 50, y: 77))
    }

    @Test func rulerMarksAreSpacedForTheZoom() {
        // At 100%, a millimetre is 2.83 pixels: numbers every 50 mm would crowd less than 20.
        let mm = RulerSteps.choose(unit: .millimeters, pixelsPerUnit: 72 / 25.4)
        #expect(mm.major == 50 && mm.minorCount == 5)
        let zoomed = RulerSteps.choose(unit: .millimeters, pixelsPerUnit: 72 / 25.4 * 8)
        #expect(zoomed.major == 5 && zoomed.minorCount == 5)
        let inches = RulerSteps.choose(unit: .inches, pixelsPerUnit: 72)
        #expect(inches.major == 1 && inches.minorCount == 8)
        // Never more minor marks than fit.
        let far = RulerSteps.choose(unit: .inches, pixelsPerUnit: 4)
        #expect(far.major * 4 >= 60)
        #expect(far.major / Double(far.minorCount) * 4 >= 4)
        #expect(PageRulerView.label(0.5) == "0.5" && PageRulerView.label(20) == "20")
    }

    @Test func gridSpacingsAreOfferedInTheChosenUnits() {
        let mm = GridSpacingChoice.choices(for: .millimeters)
        #expect(mm.contains { $0.title == "10 mm" && abs($0.points - 72 / 25.4 * 10) < 0.0001 })
        #expect(GridSpacingChoice.choices(for: .inches).contains { $0.title == "1/4 in" && $0.points == 18 })
    }

    /// Shapes and callouts snap to guides as they're drawn, moved and resized.
    @MainActor
    @Test func shapesAndCalloutsSnapToGuides() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("vpdf_guides_\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        makeLabelledPDF(at: url, labels: ["One"])
        let vm = PDFViewerViewModel()
        vm.isTransientWindow = true
        await vm.loadDocument(from: url.path)
        let coordinator = PDFViewerAppCoordinator.shared
        let saved = (coordinator.snapsToGuidesAndGrid, coordinator.showsGrid)
        defer { (coordinator.snapsToGuidesAndGrid, coordinator.showsGrid) = saved }
        coordinator.snapsToGuidesAndGrid = true
        coordinator.showsGrid = false
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 1200), styleMask: [.titled], backing: .buffered, defer: true)
        let canvas = PDFCanvasView(viewModel: vm)
        canvas.frame = NSRect(x: 0, y: 0, width: 1000, height: 1200)
        window.contentView = canvas
        defer { withExtendedLifetime(window) {} }
        for x in [100, 300, 420.0] { _ = vm.addGuide(onPage: 0, isVertical: true, position: x) }
        for y in [150, 250.0] { _ = vm.addGuide(onPage: 0, isVertical: false, position: y) }
        // Near enough to snap, at any zoom.
        let near = 3 / vm.effectiveZoom

        func drag(from start: CGPoint, to end: CGPoint, flags: NSEvent.ModifierFlags = []) throws {
            func event(_ type: NSEvent.EventType, _ p: CGPoint) throws -> NSEvent {
                let geometry = try #require(canvas.pageGeometry(for: 0))
                return try #require(NSEvent.mouseEvent(with: type, location: canvas.convert(geometry.canvasPoint(forPagePoint: p), to: nil), modifierFlags: flags, timestamp: 0,
                                                       windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
            }
            canvas.mouseDown(with: try event(.leftMouseDown, start))
            canvas.mouseDragged(with: try event(.leftMouseDragged, end))
            canvas.mouseUp(with: try event(.leftMouseUp, end))
        }
        func last() throws -> PDFAnnotation { try #require(vm.pageAnnotations[0]?.last) }
        func isAt(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) < 0.01 }

        vm.isMarkupBarVisible = true
        vm.canvasMode = .shape
        vm.selectedShape = .rectangle
        try drag(from: CGPoint(x: 100 + near, y: 150 - near), to: CGPoint(x: 300 - near, y: 250 + near))
        var rect = try #require(try last().rect)
        #expect(isAt(rect.minX, 100) && isAt(rect.minY, 150) && isAt(rect.maxX, 300) && isAt(rect.maxY, 250), "\(rect)")

        // Moved by its left edge, its right edge is the one that meets a guide.
        try drag(from: CGPoint(x: 100, y: 200), to: CGPoint(x: 220 + near, y: 330))
        rect = try #require(try last().rect)
        #expect(isAt(rect.maxX, 420) && isAt(rect.width, 200) && isAt(rect.height, 100), "\(rect)")
        #expect(abs(rect.minY - 280) < 0.5, "\(rect)")

        // A click that slips isn't a move, though a guide is near.
        let id = try last().id
        try drag(from: CGPoint(x: rect.minX, y: rect.midY), to: CGPoint(x: rect.minX + near / 3, y: rect.midY))
        #expect(try last().id == id)

        // Resized by a corner.
        try drag(from: CGPoint(x: rect.minX, y: rect.minY), to: CGPoint(x: 300 + near, y: 250 + near))
        let resized = try #require(try last().rect)
        #expect(isAt(resized.minX, 300) && isAt(resized.minY, 250) && isAt(resized.maxX, 420) && isAt(resized.maxY, rect.maxY), "\(resized)")
        canvas.selectedAnnotation = nil

        // A square stays square, and its side reaches the guide.
        try drag(from: CGPoint(x: 340, y: 500), to: CGPoint(x: 420 - near, y: 540), flags: .shift)
        let square = try #require(try last().rect)
        #expect(isAt(square.maxX, 420) && isAt(square.width, square.height), "\(square)")
        canvas.selectedAnnotation = nil

        // A line at 45° meets the guide at 45°.
        vm.selectedShape = .line
        try drag(from: CGPoint(x: 200, y: 600), to: CGPoint(x: 300 - near, y: 700 - near), flags: .shift)
        let ends = try last().inkPoints
        #expect(isAt(ends[1].x, 300) && abs(ends[1].x - ends[0].x - (ends[1].y - ends[0].y)) < 0.01, "\(ends)")
        canvas.selectedAnnotation = nil

        // A callout's arrow, and its note's left edge.
        vm.canvasMode = .callout
        try drag(from: CGPoint(x: 100 + near, y: 150 + near), to: CGPoint(x: 300 + near, y: 400))
        canvas.commitActiveInlineTextField()
        let callout = try #require(vm.pageAnnotations[0]?.last { $0.type == .callout })
        #expect(callout.targetPoint.map { isAt($0.x, 100) && isAt($0.y, 150) } == true, "\(String(describing: callout.targetPoint))")
        #expect(isAt(callout.rect?.minX ?? 0, 300), "\(String(describing: callout.rect))")

        // Turned off, everything goes where it's put.
        coordinator.snapsToGuidesAndGrid = false
        canvas.selectedAnnotation = nil
        vm.canvasMode = .shape
        vm.selectedShape = .oval
        try drag(from: CGPoint(x: 100 + near, y: 600), to: CGPoint(x: 180, y: 680))
        #expect(!isAt(try last().rect?.minX ?? 100, 100))
    }

    @MainActor
    @Test func guidesAreKeptPerPageAndMeasurementsSnapToThem() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("vpdf_guides_\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        makeLabelledPDF(at: url, labels: ["One", "Two"])
        let vm = PDFViewerViewModel()
        vm.isTransientWindow = true
        await vm.loadDocument(from: url.path)
        let coordinator = PDFViewerAppCoordinator.shared
        let saved = (coordinator.snapsToGuidesAndGrid, coordinator.showsGrid)
        defer { (coordinator.snapsToGuidesAndGrid, coordinator.showsGrid) = saved }
        coordinator.snapsToGuidesAndGrid = true
        coordinator.showsGrid = false

        let guide = vm.addGuide(onPage: 0, isVertical: false, position: 200)
        #expect(vm.guides(onPage: 0) == [guide])
        #expect(vm.guides(onPage: 1).isEmpty)
        let reach = 6 / vm.effectiveZoom
        #expect(vm.snapToGuidesAndGrid(CGPoint(x: 80, y: 200 + reach / 2), onPage: 0) == CGPoint(x: 80, y: 200))
        #expect(vm.snapToGuidesAndGrid(CGPoint(x: 80, y: 200 + reach * 2), onPage: 0) == nil)
        #expect(vm.snapToGuidesAndGrid(CGPoint(x: 80, y: 201), onPage: 1) == nil)

        coordinator.snapsToGuidesAndGrid = false
        #expect(vm.snapToGuidesAndGrid(CGPoint(x: 80, y: 201), onPage: 0) == nil)
        coordinator.snapsToGuidesAndGrid = true

        vm.moveGuide(guide.id, onPage: 0, to: 300)
        #expect(vm.guides(onPage: 0).first?.position == 300)
        vm.removeGuide(guide.id, onPage: 0)
        #expect(vm.pageGuides.isEmpty)
        vm.addGuide(onPage: 1, isVertical: true, position: 10)
        vm.clearGuides()
        #expect(vm.pageGuides.isEmpty)
    }
}
