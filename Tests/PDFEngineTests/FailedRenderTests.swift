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

/// A page that can't be drawn isn't tried again and again, which kept the app busy for as long as the
/// page was on screen.
@MainActor @Suite struct FailedRenderTests {
    @Test func aPageThatCantBeDrawnIsTriedOnceUntilSomethingChanges() async throws {
        let dir = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("plan.pdf")
        try SiteSamples.writePlan(to: url)
        let viewModel = PDFViewerViewModel()
        viewModel.isTransientWindow = true
        // As if the document had been opened but not for drawing, so every try fails.
        viewModel.document = try PDFDocumentCore(filePath: url.path)
        viewModel.recomputeEffectiveLayout()
        viewModel.isRenderActorReady = true

        let canvas = PDFCanvasView(viewModel: viewModel)
        canvas.frame = NSRect(x: 0, y: 0, width: 1400, height: 1000)
        #expect(canvas.pages(in: canvas.bounds) != nil)
        let window = NSWindow(contentRect: canvas.frame, styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = canvas
        func draw() throws {
            let picture = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1400, pixelsHigh: 1000, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                                        isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: picture)
            canvas.draw(canvas.bounds)
        }
        try draw()
        for _ in 0..<200 where !viewModel.hasFailedRender(of: 0) { try await Task.sleep(for: .milliseconds(10)) }
        #expect(viewModel.hasFailedRender(of: 0))
        try await Task.sleep(for: .milliseconds(50))

        // Drawing the canvas again doesn't try again.
        for _ in 0..<5 {
            try draw()
            try await Task.sleep(for: .milliseconds(20))
        }
        let tries = viewModel.failedRenderCount
        #expect(tries == 1)

        // At another zoom, it's worth another try; and once the document is opened again, it's drawn.
        viewModel.zoomScale *= 1.5
        #expect(!viewModel.hasFailedRender(of: 0))
        await viewModel.renderPage(0)
        #expect(viewModel.hasFailedRender(of: 0))
        #expect(await viewModel.reopenActors(at: url.path))
        for _ in 0..<200 where viewModel.renderedPages[0] == nil { try await Task.sleep(for: .milliseconds(10)) }
        #expect(viewModel.renderedPages[0] != nil && !viewModel.hasFailedRender(of: 0))
    }
}
