import Foundation
import AppKit
import CoreGraphics
import Testing
@testable import PDFEngine

/// A one-page, 612x792 PDF written by hand with an *uncompressed* content stream, so a test can
/// search the saved file's raw bytes for a specific string.
private func writePlainTextPDF(at url: URL, lines: [String]) {
    var content = ""
    var y = 700
    for line in lines {
        content += "BT /F1 24 Tf 72 \(y) Td (\(line)) Tj ET\n"
        y -= 100
    }
    let objects = [
        "1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n",
        "2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n",
        "3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>\nendobj\n",
        "4 0 obj\n<< /Length \(content.utf8.count) >>\nstream\n\(content)endstream\nendobj\n",
        "5 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj\n"
    ]
    var pdf = "%PDF-1.4\n"
    var offsets: [Int] = []
    for object in objects {
        offsets.append(pdf.utf8.count)
        pdf += object
    }
    let xrefOffset = pdf.utf8.count
    pdf += "xref\n0 \(objects.count + 1)\n0000000000 65535 f \n"
    for offset in offsets {
        pdf += String(format: "%010d 00000 n \n", offset)
    }
    pdf += "trailer\n<< /Size \(objects.count + 1) /Root 1 0 R >>\nstartxref\n\(xrefOffset)\n%%EOF\n"
    try! Data(pdf.utf8).write(to: url)
}

private func scratchURL(_ name: String) -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("vpdf_regression_\(UUID().uuidString)_\(name)")
}

private func rawText(of url: URL) throws -> String {
    String(data: try Data(contentsOf: url), encoding: .isoLatin1) ?? ""
}

/// Like writePlainTextPDF, but with each line placed at its own (x, y) in PDF space, 8 pt.
private func writePositionedTextPDF(at url: URL, lines: [(x: Int, y: Int, text: String)]) {
    var content = ""
    for line in lines {
        content += "BT /F1 8 Tf \(line.x) \(line.y) Td (\(line.text)) Tj ET\n"
    }
    let objects = [
        "1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n",
        "2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n",
        "3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>\nendobj\n",
        "4 0 obj\n<< /Length \(content.utf8.count) >>\nstream\n\(content)endstream\nendobj\n",
        "5 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj\n"
    ]
    var pdf = "%PDF-1.4\n"
    var offsets: [Int] = []
    for object in objects {
        offsets.append(pdf.utf8.count)
        pdf += object
    }
    let xrefOffset = pdf.utf8.count
    pdf += "xref\n0 \(objects.count + 1)\n0000000000 65535 f \n"
    for offset in offsets {
        pdf += String(format: "%010d 00000 n \n", offset)
    }
    pdf += "trailer\n<< /Size \(objects.count + 1) /Root 1 0 R >>\nstartxref\n\(xrefOffset)\n%%EOF\n"
    try! Data(pdf.utf8).write(to: url)
}

/// A two-page sample PDF whose first page carries a file-resident highlight over (60,60)–(320,110).
private func writePDFWithHighlight(at url: URL) throws {
    let seed = scratchURL("seed.pdf")
    defer { try? FileManager.default.removeItem(at: seed) }
    createSamplePDF(at: seed)
    let core = try PDFDocumentCore(filePath: seed.path)
    try core.addHighlight(
        pageIndex: 0,
        quad: PDFQuad(ul: CGPoint(x: 60, y: 60), ur: CGPoint(x: 320, y: 60), ll: CGPoint(x: 60, y: 110), lr: CGPoint(x: 320, y: 110)),
        red: 1, green: 1, blue: 0
    )
    try core.save(to: url.path)
}

@MainActor
private func keyEvent(_ characters: String, keyCode: UInt16, modifiers: NSEvent.ModifierFlags = []) -> NSEvent {
    NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0,
        context: nil, characters: characters, charactersIgnoringModifiers: characters,
        isARepeat: false, keyCode: keyCode
    )!
}

@Suite(.serialized)
struct ReviewRegressionTests {

    // MARK: - Redaction

    @Test func redactedTextIsNotRecoverableFromSavedFile() throws {
        let src = scratchURL("redact_src.pdf")
        let out = scratchURL("redact_out.pdf")
        defer {
            try? FileManager.default.removeItem(at: src)
            try? FileManager.default.removeItem(at: out)
        }
        writePlainTextPDF(at: src, lines: ["SECRETTOKEN alpha", "PUBLIC beta"])

        let doc = try PDFDocumentCore(filePath: src.path)
        let line = try #require(doc.loadStructuredPage(for: 0)?.allLines.first { $0.text.contains("SECRETTOKEN") })
        try doc.applyRedactions(pageIndex: 0, rects: [line.bbox.insetBy(dx: -1, dy: -1)], mode: 1)
        try doc.save(to: out.path)

        // Not just "no longer extractable": the original content stream must be gone from the bytes.
        let raw = try rawText(of: out)
        #expect(!raw.contains("SECRETTOKEN"))
        #expect(raw.contains("PUBLIC beta"))

        let reopened = try PDFDocumentCore(filePath: out.path)
        #expect(reopened.extractText(pageIndex: 0)?.contains("PUBLIC") == true)
    }

    // MARK: - Encrypted working copies

    @Test func actorsReopenEncryptedWorkingCopyWithPassword() async throws {
        let plain = scratchURL("enc_plain.pdf")
        let encrypted = scratchURL("enc.pdf")
        let working = scratchURL("enc_working.pdf")
        defer {
            for url in [plain, encrypted, working] { try? FileManager.default.removeItem(at: url) }
        }
        createSamplePDF(at: plain)
        try PDFDocumentCore(filePath: plain.path).saveEncrypted(to: encrypted.path, password: "pw123")

        let doc = try PDFDocumentCore(filePath: encrypted.path, password: "pw123")
        try doc.rotatePage(0, by: 90)
        try doc.save(to: working.path)

        let renderActor = PDFRenderActor()
        try await renderActor.openDocument(filePath: encrypted.path, password: "pw123")

        // A reopen that fails must leave the actor on the document it already had.
        await #expect(throws: PDFError.passwordRequired) {
            try await renderActor.openDocument(filePath: working.path)
        }
        _ = try await renderActor.renderPage(pageIndex: 0, scale: 1.0)

        // With the password, the (still encrypted) working copy opens and renders.
        try await renderActor.openDocument(filePath: working.path, password: "pw123")
        _ = try await renderActor.renderPage(pageIndex: 0, scale: 1.0)
    }

    // MARK: - Annotation appearance streams

    @Test func calloutAppearanceIsInPDFSpaceAndKeepsItsCalloutLine() throws {
        let src = scratchURL("callout_src.pdf")
        let out = scratchURL("callout_out.pdf")
        defer {
            try? FileManager.default.removeItem(at: src)
            try? FileManager.default.removeItem(at: out)
        }
        writePlainTextPDF(at: src, lines: ["body"])
        let doc = try PDFDocumentCore(filePath: src.path)
        // Page space is top-down: target near the top, text box further down the page.
        try doc.addCallout(
            pageIndex: 0,
            targetPoint: CGPoint(x: 100, y: 100),
            kneePoint: CGPoint(x: 200, y: 150),
            textBoxRect: CGRect(x: 250, y: 180, width: 150, height: 40),
            text: "CALLOUTTXT",
            red: 1, green: 0, blue: 0
        )
        try doc.save(to: out.path)
        let raw = try rawText(of: out)

        // In PDF (bottom-up) space on a 792pt page: target y = 792 - 100, box bottom = 792 - 220.
        #expect(raw.contains("100 692 m"))
        #expect(raw.contains("250 572 150 40 re"))
        // A callout without /CL is just a text box.
        #expect(raw.contains("/CL"))
        #expect(raw.contains("(CALLOUTTXT) Tj"))
    }

    @Test func measurementAppearancesAreValidContentStreams() throws {
        let src = scratchURL("measure_src.pdf")
        let out = scratchURL("measure_out.pdf")
        defer {
            try? FileManager.default.removeItem(at: src)
            try? FileManager.default.removeItem(at: out)
        }
        writePlainTextPDF(at: src, lines: ["body"])
        let doc = try PDFDocumentCore(filePath: src.path)
        try doc.addPolylineDimension(
            pageIndex: 0,
            vertices: [CGPoint(x: 100, y: 400), CGPoint(x: 200, y: 420), CGPoint(x: 300, y: 400)],
            text: "POLYLINE", red: 0, green: 1, blue: 0
        )
        try doc.addPolygonDimension(
            pageIndex: 0,
            vertices: [CGPoint(x: 100, y: 500), CGPoint(x: 200, y: 500), CGPoint(x: 200, y: 600), CGPoint(x: 100, y: 600)],
            text: "POLYGON", red: 1, green: 0, blue: 1
        )
        try doc.addAngleMeasurement(
            pageIndex: 0,
            points: [CGPoint(x: 400, y: 300), CGPoint(x: 350, y: 350), CGPoint(x: 450, y: 350)],
            text: "ANGLE45", red: 0, green: 0, blue: 1
        )
        try doc.save(to: out.path)
        let raw = try rawText(of: out)

        // `arc` is PostScript, not a PDF operator.
        #expect(!raw.contains(" arc\n"))
        // Polyline vertex (200, 420) top-down is (200, 372) bottom-up.
        #expect(raw.contains("200 372 l"))
        // The label font must actually be declared by the stream that uses it.
        #expect(raw.contains("/BaseFont/Helvetica"))
        // The polygon's fill is applied through a transparency graphics state.
        #expect(raw.contains("/GSa gs"))
        // Angle measurements are written to the file at all.
        #expect(raw.contains("(ANGLE45) Tj"))
        #expect(raw.contains("(POLYLINE) Tj"))
        #expect(raw.contains("(POLYGON) Tj"))
    }

    @Test func annotationAppearanceBBoxMatchesRect() throws {
        let src = scratchURL("bbox_src.pdf")
        let out = scratchURL("bbox_out.pdf")
        defer {
            try? FileManager.default.removeItem(at: src)
            try? FileManager.default.removeItem(at: out)
        }
        writePlainTextPDF(at: src, lines: ["body"])
        let doc = try PDFDocumentCore(filePath: src.path)
        try doc.addLineDimension(
            pageIndex: 0,
            startPoint: CGPoint(x: 100, y: 300),
            endPoint: CGPoint(x: 300, y: 300),
            leaderOffset: 20,
            text: "LINEDIM", red: 0, green: 0, blue: 1
        )
        try doc.save(to: out.path)
        let raw = try rawText(of: out)

        // A stream whose /BBox differs from the annotation's /Rect gets stretched to fit by viewers.
        let rect = try #require(raw.firstMatch(of: /\/Subtype\/Line[^\n]*?\/Rect\[([^\]]+)\]/)?.1)
        #expect(raw.contains("/BBox[\(rect)]"))
        // /L carries the measured endpoints (y = 792 - 300), not the offset dimension line.
        #expect(raw.contains("/L[100 492 300 492]"))
    }

    @Test func freeTextHandlesLongAndNonASCIILines() throws {
        let src = scratchURL("text_src.pdf")
        let out = scratchURL("text_out.pdf")
        defer {
            try? FileManager.default.removeItem(at: src)
            try? FileManager.default.removeItem(at: out)
        }
        writePlainTextPDF(at: src, lines: ["body"])
        let doc = try PDFDocumentCore(filePath: src.path)
        let longLine = String(repeating: "x", count: 1500)
        try doc.addFreeText(
            pageIndex: 0,
            rect: CGRect(x: 50, y: 50, width: 200, height: 40),
            text: longLine + "\ncafé",
            fontSize: 12, red: 0, green: 0, blue: 0
        )
        try doc.save(to: out.path)
        let raw = try rawText(of: out)

        // Verify long lines are preserved.
        #expect(raw.contains("(\(longLine)) Tj"))
        // é is 0xE9 in WinAnsi, written as an octal escape rather than two raw UTF-8 bytes.
        #expect(raw.contains("(caf\\351) Tj"))
    }

    // MARK: - Page scale

    @Test func pageScaleRoundTripsAndDoesNotAccumulate() throws {
        let src = scratchURL("scale_src.pdf")
        let out = scratchURL("scale_out.pdf")
        defer {
            try? FileManager.default.removeItem(at: src)
            try? FileManager.default.removeItem(at: out)
        }
        writePlainTextPDF(at: src, lines: ["body"])
        let doc = try PDFDocumentCore(filePath: src.path)
        #expect(doc.loadPageScale(pageIndex: 0) == nil)

        let quarterInch = PDFScaleConfiguration.standardArchitecturalQuarterInch
        let first = PDFScaleConfiguration.standardMetricOneToOneHundred
        for config in [first, quarterInch] {
            try doc.setPageScale(
                pageIndex: 0,
                ratioString: config.ratioString,
                unitString: config.linearUnit.shortSymbol,
                pointsPerUnit: config.pointsPerUnit
            )
        }
        try doc.save(to: out.path)

        // Setting the scale twice leaves one viewport, not two.
        let raw = try rawText(of: out)
        #expect(raw.components(separatedBy: "(Drawing Scale)").count - 1 == 1)

        let restored = try #require(try PDFDocumentCore(filePath: out.path).loadPageScale(pageIndex: 0))
        #expect(restored.linearUnit == .footInch)
        #expect(abs(restored.pointsPerUnit - 18.0) < 0.001)
        #expect(restored.ratioString == quarterInch.ratioString)
    }

    @Test func metricPresetsMeasureInTheirOwnUnit() throws {
        let oneToOne = try #require(ScalePreset.standardPresets.first { $0.id == "met_1_1" })
        let oneToTen = try #require(ScalePreset.standardPresets.first { $0.id == "met_1_10" })
        let oneToHundred = try #require(ScalePreset.standardPresets.first { $0.id == "met_1_100" })
        // 72pt is one inch of paper: 25.4 mm at 1:1, 25.4 cm at 1:10, 2.54 m at 1:100.
        #expect(PDFScaleConfiguration(preset: oneToOne).formatLength(points: 72) == "25 mm")
        #expect(PDFScaleConfiguration(preset: oneToTen).formatLength(points: 72) == "25.4 cm")
        #expect(PDFScaleConfiguration(preset: oneToHundred).formatLength(points: 72) == "2.54 m")
        // One square inch of paper at 1:1 is 0.00064516 m².
        let area = PDFScaleConfiguration(preset: oneToOne).convertAreaPointsToReal(pointsArea: 72 * 72)
        #expect(abs(area - 0.00064516) < 1e-8)
    }

    @Test func areaConversionHonoursTheLinearUnit() {
        // 10 pt per millimetre: a 100pt x 100pt square is 10mm x 10mm = 100 mm².
        let squareInches = PDFScaleConfiguration(pointsPerUnit: 10, linearUnit: .millimeters, areaUnit: .squareInches)
        #expect(abs(squareInches.convertAreaPointsToReal(pointsArea: 10_000) - 100.0 / 645.16) < 1e-6)
        let squareYards = PDFScaleConfiguration(pointsPerUnit: 10, linearUnit: .centimeters, areaUnit: .squareYards)
        // 10cm x 10cm = 0.01 m² = 0.01 / 0.83612736 sq yd.
        #expect(abs(squareYards.convertAreaPointsToReal(pointsArea: 10_000) - 0.01 / 0.83612736) < 1e-9)
    }

    // MARK: - MuPDF exception stack

    @Test func repeatedNoOpReorderDoesNotExhaustTheContext() throws {
        let src = scratchURL("reorder.pdf")
        defer { try? FileManager.default.removeItem(at: src) }
        createSamplePDF(at: src)
        let doc = try PDFDocumentCore(filePath: src.path)
        for _ in 0..<400 {
            try doc.reorderPage(from: 0, to: 0)
        }
        #expect(doc.pageCount == 2)
        try doc.rotatePage(0, by: 90)
    }

    // MARK: - View model

    @MainActor
    @Test func pageOperationsDropStaleFormWidgetCache() async throws {
        let src = scratchURL("widgets.pdf")
        defer { try? FileManager.default.removeItem(at: src) }
        createSamplePDF(at: src)

        let vm = PDFViewerViewModel()
        await vm.loadDocument(from: src.path)
        vm.loadPageMetadata(0)
        vm.loadPageMetadata(1)
        #expect(vm.pageFormWidgets[1] != nil)

        vm.deletePage(0)
        // The cache is keyed by page index, and every index after the deleted page just shifted.
        for _ in 0..<200 where vm.pageFormWidgets[1] != nil {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        #expect(vm.pageFormWidgets[1] == nil)
        #expect(vm.document?.pageCount == 1)
    }

    @MainActor
    @Test func angleMeasurementIsSavedToTheDocument() async throws {
        let src = scratchURL("angle.pdf")
        defer { try? FileManager.default.removeItem(at: src) }
        writePlainTextPDF(at: src, lines: ["body"])

        let vm = PDFViewerViewModel()
        await vm.loadDocument(from: src.path)
        let annot = vm.addMeasurementAnnotation(
            pageIndex: 0,
            type: .measureAngle,
            points: [CGPoint(x: 400, y: 300), CGPoint(x: 350, y: 350), CGPoint(x: 450, y: 350)],
            value: 90,
            formattedText: "90.0 deg"
        )
        #expect(annot != nil)
        vm.saveDocument()
        #expect(vm.isDocumentEdited == false)
        #expect(try rawText(of: src).contains("(90.0 deg) Tj"))
    }

    // MARK: - Anchors and page edits

    @MainActor
    @Test func pageEditsOnlyFlagAnchorsTheyWouldMove() async throws {
        let src = scratchURL("anchors_range.pdf")
        defer { try? FileManager.default.removeItem(at: src) }
        createSamplePDF(at: src)

        let vm = PDFViewerViewModel()
        vm.isTransientWindow = true   // keep this test's anchors out of the stored reading state
        await vm.loadDocument(from: src.path)
        vm.activeSnapshots = [
            SnapshotTarget(label: "first", targetPage: 0),
            SnapshotTarget(label: "second", targetPage: 1)
        ]
        // Deleting or inserting at page 1 shifts everything from there on; page 0 is untouched.
        #expect(vm.anchorsAffected(byPageEditFrom: 1).map(\.label) == ["second"])
        #expect(vm.anchorsAffected(byPageEditFrom: 0).count == 2)
        // A move only disturbs the pages between its two ends.
        #expect(vm.anchorsAffected(byPageEditFrom: 0, through: 0).map(\.label) == ["first"])
        #expect(vm.anchorsAffected(byPageEditFrom: 2).isEmpty)
    }

    @MainActor
    @Test func pageEditCanContinueInACopyWithoutAnchors() async throws {
        let src = scratchURL("anchors_src.pdf")
        let copy = scratchURL("anchors_copy.pdf")
        defer {
            try? FileManager.default.removeItem(at: src)
            try? FileManager.default.removeItem(at: copy)
        }
        createSamplePDF(at: src)

        let vm = PDFViewerViewModel()
        await vm.loadDocument(from: src.path)
        vm.addSnapshotTarget(SnapshotTarget(label: "keep me", targetPage: 1))
        defer { ReadingStateManager.shared.updateState(for: src.path, lastPageIndex: 0, zoomScale: 1, snapshots: []) }

        // Saving over the original would keep its anchors, so it is refused.
        let refused = await vm.continuePageEdit(onCopyAt: src) { vm.deletePage(0) }
        #expect(refused == false)
        #expect(vm.document?.pageCount == 2)

        let applied = await vm.continuePageEdit(onCopyAt: copy) { vm.deletePage(0) }
        #expect(applied)
        #expect(vm.activeSnapshots.isEmpty)
        #expect(vm.document?.pageCount == 1)
        #expect(vm.document.map { URL(fileURLWithPath: $0.filePath).lastPathComponent } == copy.lastPathComponent)

        // The original keeps both its pages and its anchor.
        #expect(try PDFDocumentCore(filePath: src.path).pageCount == 2)
        #expect(ReadingStateManager.shared.state(for: src.path)?.snapshots.map(\.label) == ["keep me"])
    }

    @MainActor
    @Test func pageEditsResetBackForwardHistory() async throws {
        let src = scratchURL("history.pdf")
        defer { try? FileManager.default.removeItem(at: src) }
        createSamplePDF(at: src)

        let vm = PDFViewerViewModel()
        vm.isTransientWindow = true
        await vm.loadDocument(from: src.path)
        vm.jumpToPage(1)
        #expect(vm.canGoBack)

        vm.deletePage(1)
        for _ in 0..<200 where vm.canGoBack {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        #expect(vm.canGoBack == false)
    }

    // MARK: - Annotation identity

    @MainActor
    @Test func removingAnInSessionAnnotationLeavesTheFileAnnotationBeneathIt() async throws {
        let src = scratchURL("identity.pdf")
        defer { try? FileManager.default.removeItem(at: src) }
        try writePDFWithHighlight(at: src)

        let vm = PDFViewerViewModel()
        vm.isTransientWindow = true
        await vm.loadDocument(from: src.path)
        let note = try #require(vm.addFreeTextAnnotation(pageIndex: 0, rect: CGRect(x: 100, y: 75, width: 80, height: 20), text: "probenote"))
        #expect(note.documentObjectNumber != nil)

        vm.removeAnnotation(note)
        vm.saveDocument()
        let raw = try rawText(of: src)
        #expect(raw.contains("/Highlight"))
        #expect(!raw.contains("probenote"))
    }

    @MainActor
    @Test func clickingATextBoxDoesNotRecreateIt() async throws {
        let src = scratchURL("click.pdf")
        defer { try? FileManager.default.removeItem(at: src) }
        try writePDFWithHighlight(at: src)

        let vm = PDFViewerViewModel()
        vm.isTransientWindow = true
        await vm.loadDocument(from: src.path)
        vm.selectedFontSize = 11
        let note = try #require(vm.addFreeTextAnnotation(pageIndex: 0, rect: CGRect(x: 100, y: 75, width: 80, height: 20), text: "probenote", fontSize: 13))

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 1200), styleMask: [.titled], backing: .buffered, defer: true)
        let canvas = PDFCanvasView(viewModel: vm)
        canvas.frame = NSRect(x: 0, y: 0, width: 1000, height: 1200)
        window.contentView = canvas
        let pFrame = try #require(canvas.pageFrame(for: 0))
        let pb = try #require(vm.document?.pageBounds[0])
        let local = NSPoint(x: pFrame.minX + (140 - pb.minX) * vm.effectiveZoom, y: pFrame.minY + (85 - pb.minY) * vm.effectiveZoom)
        let winPt = canvas.convert(local, to: nil)
        func mouse(_ type: NSEvent.EventType) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: winPt, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        canvas.mouseDown(with: mouse(.leftMouseDown))
        try await Task.sleep(nanoseconds: 100_000_000)
        canvas.mouseUp(with: mouse(.leftMouseUp))
        try await Task.sleep(nanoseconds: 100_000_000)

        // Selecting it sets the font-size control to 13; that must not re-create the annotation.
        #expect(vm.pageAnnotations[0]?.map(\.id) == [note.id])
        vm.saveDocument()
        #expect(try rawText(of: src).contains("/Highlight"))
    }

    @MainActor
    @Test func arrowKeysDoNotDeleteASelectedMeasurement() async throws {
        let src = scratchURL("measure_keys.pdf")
        defer { try? FileManager.default.removeItem(at: src) }
        createSamplePDF(at: src)

        let vm = PDFViewerViewModel()
        vm.isTransientWindow = true
        await vm.loadDocument(from: src.path)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 1200), styleMask: [.titled], backing: .buffered, defer: true)
        let canvas = PDFCanvasView(viewModel: vm)
        canvas.frame = NSRect(x: 0, y: 0, width: 1000, height: 1200)
        window.contentView = canvas
        // Return is ignored here on purpose; don't let it reach the top of the chain and beep.
        let keySink = KeySinkResponder()
        canvas.nextResponder = keySink
        vm.canvasMode = .measureLength
        try await Task.sleep(nanoseconds: 50_000_000)

        let pFrame = try #require(canvas.pageFrame(for: 0))
        func mouse(_ type: NSEvent.EventType, pageX: CGFloat) -> NSEvent {
            let local = NSPoint(x: pFrame.minX + pageX * vm.effectiveZoom, y: pFrame.minY + 300 * vm.effectiveZoom)
            return NSEvent.mouseEvent(with: type, location: canvas.convert(local, to: nil), modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        canvas.mouseDown(with: mouse(.leftMouseDown, pageX: 100))
        canvas.mouseDragged(with: mouse(.leftMouseDragged, pageX: 250))
        canvas.mouseUp(with: mouse(.leftMouseUp, pageX: 250))
        #expect(vm.pageAnnotations[0]?.count == 1)

        canvas.keyDown(with: keyEvent("\u{F703}", keyCode: 124))
        canvas.keyDown(with: keyEvent("\r", keyCode: 36))
        #expect(vm.pageAnnotations[0]?.first?.type == .measureLength)
        #expect(vm.document?.measurementAnnotations(pageIndex: 0).count == 1)
    }

    // MARK: - Links

    @MainActor
    @Test(.showsWindows) func commandClickOpensLinkInNewWindowAndPlainClickJumps() async throws {
        let src = scratchURL("link_click.pdf")
        defer { try? FileManager.default.removeItem(at: src) }
        createSamplePDF(at: src)

        let vm = PDFViewerViewModel()
        vm.isTransientWindow = true
        await vm.loadDocument(from: src.path)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 1200), styleMask: [.titled], backing: .buffered, defer: true)
        let canvas = PDFCanvasView(viewModel: vm)
        canvas.frame = NSRect(x: 0, y: 0, width: 1000, height: 1200)
        window.contentView = canvas
        try await Task.sleep(nanoseconds: 50_000_000)

        let link = SnapshotTarget(label: "Eq. 1", targetPage: 0, targetPoint: CGPoint(x: 72, y: 400), sourceRect: CGRect(x: 100, y: 75, width: 80, height: 20), sourcePage: 0)
        vm.pageLinks[0] = [link]

        let pFrame = try #require(canvas.pageFrame(for: 0))
        let pb = try #require(vm.document?.pageBounds[0])
        let local = NSPoint(x: pFrame.minX + (140 - pb.minX) * vm.effectiveZoom, y: pFrame.minY + (85 - pb.minY) * vm.effectiveZoom)
        func mouse(_ type: NSEvent.EventType, _ modifiers: NSEvent.ModifierFlags) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: canvas.convert(local, to: nil), modifierFlags: modifiers, timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        defer { SnapshotWindowManager.shared.close(link.id) }

        canvas.mouseDown(with: mouse(.leftMouseDown, .command))
        canvas.mouseUp(with: mouse(.leftMouseUp, .command))
        #expect(SnapshotWindowManager.shared.isOpen(link.id))
        #expect(vm.activeSnapshotTarget == nil)
        SnapshotWindowManager.shared.close(link.id)

        // Option-click no longer opens a window; it follows the link like a plain click.
        canvas.mouseDown(with: mouse(.leftMouseDown, .option))
        canvas.mouseUp(with: mouse(.leftMouseUp, .option))
        #expect(!SnapshotWindowManager.shared.isOpen(link.id))
        #expect(vm.activeSnapshotTarget?.id == link.id)
    }

    @MainActor
    @Test func linkPeekSitsBelowLinkOrFlipsAboveNearScreenBottom() {
        let screen = NSRect(x: 0, y: 0, width: 1440, height: 900)
        let size = NSSize(width: 400, height: 120)

        let below = LinkPeekController.panelFrame(size: size, linkRect: NSRect(x: 200, y: 600, width: 60, height: 14), screenFrame: screen)
        #expect(below.maxY == 594)
        #expect(below.minX == 200)

        let above = LinkPeekController.panelFrame(size: size, linkRect: NSRect(x: 200, y: 50, width: 60, height: 14), screenFrame: screen)
        #expect(above.minY == 70)

        // Kept on screen horizontally near the right edge.
        let clamped = LinkPeekController.panelFrame(size: size, linkRect: NSRect(x: 1300, y: 600, width: 60, height: 14), screenFrame: screen)
        #expect(clamped.maxX == 1432)
    }

    /// Peek images are rendered at zoom × backing scale (floored at 1.5), which on a 1x display
    /// isn't a screen scale — the layer must use the image's real density or content mis-sizes.
    @Test @MainActor func linkPeekUsesImagePixelDensity() {
        let ctx = CGContext(data: nil, width: 300, height: 150, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let image = NSImage(cgImage: ctx.makeImage()!, size: NSSize(width: 200, height: 100))
        #expect(LinkPeekController.pixelDensity(of: image) == 1.5)
    }

    @Test func linkTargetKindComesFromDestinationNamesAndOutline() {
        func kind(_ uri: String?, outline: [String] = []) -> LinkTargetKind {
            LinkTargetKind(uri: uri, outlineDestinationKeys: Set(outline.compactMap { LinkTargetKind.destinationKey(for: $0) }))
        }
        #expect(kind("#nameddest=equation.2.3") == .equation)
        #expect(kind("#nameddest=AMS.4") == .equation)
        #expect(kind("#nameddest=subsection.3.1") == .heading)
        #expect(kind("#nameddest=table.1") == .table)
        #expect(kind("#nameddest=figure.5") == .figure)
        #expect(kind("#nameddest=cite.author2020") == .citation)
        #expect(kind("#nameddest=theorem.2") == .statement)
        #expect(kind("#nameddest=someanchor") == .unknown)

        // An explicit destination is a heading only when an outline entry shares it.
        let explicit = "#page=4&zoom=nan,72,140.4"
        #expect(kind(explicit) == .unknown)
        #expect(kind(explicit, outline: ["#page=4&zoom=100,72,140"]) == .heading)
        #expect(kind(explicit, outline: ["#page=4&zoom=nan,72,300"]) == .unknown)
        // Whole-page destinations never match.
        #expect(kind("#page=4", outline: ["#page=4"]) == .unknown)
    }

    @MainActor
    @Test func linkPeekShowsMoreContextForEquationsThanCitations() async throws {
        let src = scratchURL("link_peek_rect.pdf")
        defer { try? FileManager.default.removeItem(at: src) }
        createSamplePDF(at: src)

        let vm = PDFViewerViewModel()
        vm.isTransientWindow = true
        await vm.loadDocument(from: src.path)

        func link(_ uri: String) -> SnapshotTarget {
            SnapshotTarget(label: "ref", targetPage: 0, targetPoint: CGPoint(x: 72, y: 300), sourceRect: CGRect(x: 100, y: 75, width: 40, height: 12), sourcePage: 0, uri: uri)
        }
        let citation = vm.linkPeekRect(for: link("#nameddest=cite.a"))
        let equation = vm.linkPeekRect(for: link("#nameddest=equation.1"))
        #expect(citation == vm.resolvedTargetRect(for: link("#nameddest=cite.a")))
        #expect(equation.height > citation.height)
        #expect(equation.minY <= 300)

        // Unrecognised destinations (e.g. headings too deep to have a bookmark) get heading context.
        let unknown = vm.linkPeekRect(for: link("#page=1&zoom=nan,72,300"))
        #expect(unknown.height > citation.height)
    }

    // MARK: - OCR geometry

    @Test func ocrLineQuadFollowsSlantedText() {
        // A line rising to the right in Vision's normalized, bottom-left-origin space.
        let page = CGRect(x: 0, y: 0, width: 600, height: 800)
        let quad = PDFOCREngine.pageQuad(
            topLeft: CGPoint(x: 0.1, y: 0.52), topRight: CGPoint(x: 0.9, y: 0.60),
            bottomLeft: CGPoint(x: 0.1, y: 0.50), bottomRight: CGPoint(x: 0.9, y: 0.58),
            pageBounds: page
        )
        #expect(abs(quad.ul.x - 60) < 0.001 && abs(quad.ul.y - 384) < 0.001)
        #expect(abs(quad.lr.x - 540) < 0.001 && abs(quad.lr.y - 336) < 0.001)
        #expect(!quad.isAxisAligned())

        let line = PDFOCRLine(text: "slanted", confidence: 1, quad: quad)
        #expect(line.boundingBox == quad.boundingRect)

        // The middle half of the line follows the slant rather than spanning the full box height.
        let middle = quad.slice(from: 0.25, to: 0.75)
        #expect(abs(middle.ul.x - 180) < 0.001 && abs(middle.ul.y - 368) < 0.001)
        #expect(abs(middle.ur.x - 420) < 0.001 && abs(middle.ur.y - 336) < 0.001)
        #expect(middle.boundingRect.height < quad.boundingRect.height)

        #expect(PDFQuad(rect: CGRect(x: 10, y: 10, width: 50, height: 12)).isAxisAligned())
    }

    // MARK: - Forms

    @MainActor
    @Test func combFieldKeyHandling() {
        let vm = PDFViewerViewModel()
        let widget = PDFFormWidget(pageIndex: 0, widgetIndex: 0, type: .text, rect: CGRect(x: 0, y: 0, width: 100, height: 20), name: "PIN", value: "", maxLen: 4, isComb: true)
        let field = PDFFormCombTextField(widget: widget, viewModel: vm, frame: NSRect(x: 0, y: 0, width: 100, height: 20))
        // Some keys below are ignored on purpose; don't let them reach the top of the chain and beep.
        let keySink = KeySinkResponder()
        field.nextResponder = keySink
        for (ch, code) in [("a", UInt16(0)), ("b", 11), ("c", 8), ("d", 2)] {
            field.keyDown(with: keyEvent(ch, keyCode: code))
        }
        #expect(field.stringValue == "abcd")

        // Escape, an up arrow and ⌘C type nothing.
        field.keyDown(with: keyEvent("\u{1B}", keyCode: 53))
        field.keyDown(with: keyEvent("\u{F700}", keyCode: 126))
        field.keyDown(with: keyEvent("c", keyCode: 8, modifiers: .command))
        #expect(field.stringValue == "abcd")

        // Backspace on a full field removes the last character.
        field.keyDown(with: keyEvent("\u{7F}", keyCode: 51))
        #expect(field.stringValue == "abc")
    }

    @MainActor
    @Test func committingAnUnchangedFieldDoesNotMarkTheDocumentEdited() async throws {
        let src = scratchURL("form_unchanged.pdf")
        defer { try? FileManager.default.removeItem(at: src) }
        PDFEngineTests().createFormSamplePDF(at: src)

        let vm = PDFViewerViewModel()
        vm.isTransientWindow = true
        await vm.loadDocument(from: src.path)
        vm.loadPageMetadata(0)
        let field = try #require(vm.pageFormWidgets[0]?.first { $0.type == .text })

        vm.updateWidgetValue(pageIndex: 0, widgetIndex: field.widgetIndex, value: field.value)
        #expect(vm.isDocumentEdited == false)
        vm.updateWidgetValue(pageIndex: 0, widgetIndex: field.widgetIndex, value: field.value + "!")
        #expect(vm.isDocumentEdited == true)
    }

    // MARK: - Redaction presets

    @Test func redactionPresetsCatchAmexAndLabelledPhoneNumbers() throws {
        func count(_ preset: RedactionPreset, in text: String) throws -> Int {
            let regex = try NSRegularExpression(pattern: try #require(preset.regexPattern))
            return regex.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
        }
        #expect(try count(.creditCard, in: "Amex 3782 822463 10005 on file") == 1)
        #expect(try count(.creditCard, in: "Visa 4111-2222-3333-4444.") == 1)
        #expect(try count(.creditCard, in: "SSN 123-45-6789") == 0)
        #expect(try count(.phone, in: "Tel:555-123-4567") == 1)
    }

    // MARK: - Export

    @Test func twoColumnPagesExportColumnByColumn() throws {
        let src = scratchURL("two_column.pdf")
        defer { try? FileManager.default.removeItem(at: src) }
        // Prose-length lines: short side-by-side lines would rightly read as a two-column table.
        var lines: [(x: Int, y: Int, text: String)] = [(x: 160, y: 740, text: "A Title Spanning Both Columns Of This Page Here")]
        for i in 1...8 {
            lines.append((x: 40, y: 700 - i * 12, text: "Left column line \(i) carries ordinary running prose text"))
            lines.append((x: 330, y: 700 - i * 12, text: "Right column line \(i) carries ordinary running prose text"))
        }
        writePositionedTextPDF(at: src, lines: lines)

        let text = PDFDocumentExporter().exportPlainText(from: try PDFDocumentCore(filePath: src.path))
        let lastLeft = try #require(text.range(of: "Left column line 8"))
        let firstRight = try #require(text.range(of: "Right column line 1"))
        #expect(lastLeft.lowerBound < firstRight.lowerBound)
        #expect(try #require(text.range(of: "Title")).lowerBound < lastLeft.lowerBound)
    }

    // MARK: - Agent index

    @MainActor
    @Test func redactionResetsTheAgentIndex() async throws {
        let src = scratchURL("agent_redact.pdf")
        defer { try? FileManager.default.removeItem(at: src) }
        writePlainTextPDF(at: src, lines: ["SECRETTOKEN alpha", "PUBLIC beta"])

        let vm = PDFViewerViewModel()
        vm.isTransientWindow = true
        await vm.loadDocument(from: src.path)
        vm.agentIndexState = .ready
        vm.applyRedactionRegion(pageIndex: 0, rect: CGRect(x: 60, y: 60, width: 300, height: 40))
        // Redaction invalidates the semantic index.
        #expect(vm.agentIndexState == .idle)
    }
}

// MARK: - Reading-order selection columns

@Suite struct ReadingOrderColumnTests {
    /// One single-line block, 5pt per character, 12pt tall.
    private func block(_ text: String, x: CGFloat, y: CGFloat) -> TextBlock {
        let chars = text.enumerated().map { i, ch in
            TextCharacter(char: ch, quad: PDFQuad(rect: CGRect(x: x + CGFloat(i) * 5, y: y, width: 5, height: 12)),
                          origin: CGPoint(x: x + CGFloat(i) * 5, y: y + 10), size: 10, fontName: "Helvetica")
        }
        let bbox = CGRect(x: x, y: y, width: CGFloat(text.count) * 5, height: 12)
        return TextBlock(type: .text, bbox: bbox, lines: [TextLine(bbox: bbox, characters: chars)])
    }

    private func page(_ blocks: [TextBlock]) -> StructuredPage {
        StructuredPage(pageIndex: 0, bounds: CGRect(x: 0, y: 0, width: 612, height: 792), blocks: blocks)
    }

    private func collapsed(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    @Test func definitionListKeepsItsTerms() {
        // Terms in a narrow left column, definitions to their right, and a wide offset line
        // elsewhere on the page that once made the page look multi-column.
        let blocks = [
            block("where", x: 90, y: 100),
            block("HASH", x: 100, y: 115),
            block("is the hash algorithm from the key derivation type", x: 198, y: 115),
            block("AA", x: 100, y: 130),
            block("is the authenticator address.", x: 198, y: 130),
            block("M", x: 100, y: 145),
            block("is half of the output length for the hash algorithm used.", x: 198, y: 145),
            block("the following Authentication frame, an originator shall:", x: 90, y: 300)
        ]
        let result = SpatialTextSelector().selectText(on: page(blocks), from: CGPoint(x: 91, y: 106), to: CGPoint(x: 198 + 57 * 5, y: 151))
        #expect(result.text.hasPrefix("where"))
        for term in ["HASH", "AA", "M is half"] {
            #expect(result.text.contains(term), "missing \(term) in \(result.text)")
        }
        #expect(result.text.hasSuffix("algorithm used."))
    }

    @Test func hangingClauseNumbersAreNotLineNumbers() {
        // Clause numbers at x = 72, their text indented to x = 108: the numbers are left of every
        // line with letters, as margin line numbers are, but they number clauses.
        var blocks: [TextBlock] = []
        for (i, y) in [100, 130, 175, 205].enumerated() {
            blocks.append(block("4.\(i + 1)", x: 72, y: CGFloat(y)))
            blocks.append(block("The Supplier shall deliver goods", x: 108, y: CGFloat(y)))
        }
        let result = SpatialTextSelector().selectText(on: page(blocks), from: CGPoint(x: 71, y: 105), to: CGPoint(x: 108 + 32 * 5, y: 211))
        #expect(result.text.hasPrefix("4.1 The Supplier"), "got \(result.text)")
        #expect(result.text.contains("4.4 The Supplier"))
        #expect(collapsed(page(blocks).searchableIndex.text).contains("4.2 The Supplier"))

        // Plain numbers hanging at uneven spacing are section numbers too.
        let sections = [100, 160, 190, 280].enumerated().flatMap { i, y in
            [block("\(i + 1)", x: 72, y: CGFloat(y)), block("Clause text that runs on here", x: 108, y: CGFloat(y))]
        }
        #expect(collapsed(page(sections).searchableIndex.text).contains("3 Clause text"))
    }

    @Test func evenlySpacedMarginNumbersAreLineNumbers() {
        let blocks = (0..<6).flatMap { i in
            [block("\(i + 1)", x: 50, y: 100 + CGFloat(i) * 24), block("Body text of a numbered line", x: 108, y: 100 + CGFloat(i) * 24)]
        }
        let index = collapsed(page(blocks).searchableIndex.text)
        #expect(index.hasPrefix("Body text of a numbered line Body text"), "got \(index)")
        #expect(index.hasSuffix("1 2 3 4 5 6"))
    }

    /// The numbers 1... down the left margin, as on a draft that numbers its lines.
    private func lineNumbers(_ count: Int) -> [TextBlock] {
        (0..<count).map { block("\($0 + 1)", x: $0 < 9 ? 55 : 50, y: 90 + CGFloat($0) * 14) }
    }

    /// A table of codes whose rows are one or two lines high, with nothing else on the page
    /// starting at the text margin: the leftmost aligned text is the table's second column.
    private func codeTable(firstCode: Int, rowHeights: [CGFloat]) -> [TextBlock] {
        var blocks = [block("Status codes (continued)", x: 215, y: 70),
                      block("Code", x: 105, y: 90), block("Name", x: 155, y: 90), block("Meaning", x: 310, y: 90)]
        var y: CGFloat = 110
        for (i, height) in rowHeights.enumerated() {
            blocks += [block("\(firstCode + i)", x: 115, y: y), block("NAME_OF_CODE", x: 155, y: y),
                       block("What the code means", x: 310, y: y)]
            y += height
        }
        return blocks
    }

    /// On a page that is all table, its numbers and the margin's are both left of the aligned
    /// text. Only the margin's are line numbers.
    @Test func tableFillingANumberedPageKeepsItsNumbersOnly() {
        let table = codeTable(firstCode: 13, rowHeights: [28, 28, 18, 28, 28, 46, 28, 18, 18, 28])
        let result = SpatialTextSelector().selectText(on: page(lineNumbers(30) + table),
                                                      from: CGPoint(x: 105, y: 96), to: CGPoint(x: 310 + 19 * 5, y: 360))
        #expect(result.highlightQuads.allSatisfy { $0.boundingRect.minX >= 100 }, "line numbers in \(result.text)")
        for code in 13...22 {
            #expect(collapsed(result.text).contains("\(code) NAME_OF_CODE"), "missing \(code) in \(result.text)")
        }
    }

    /// The same table without line numbers, its rows evenly spaced: the codes count up like line
    /// numbers do, but text starts left of them.
    @Test func evenlySpacedTableNumbersAreNotLineNumbers() {
        let table = codeTable(firstCode: 13, rowHeights: Array(repeating: 18, count: 10))
        let index = collapsed(page(table).searchableIndex.text)
        for code in 13...22 { #expect(index.contains("\(code) NAME_OF_CODE")) }
    }

    /// A numbered page with too little text for a margin to show, such as a figure's.
    @Test func numberedPageWithHardlyAnyTextHasLineNumbers() {
        let blocks = lineNumbers(30) + [block("Figure 9-1", x: 260, y: 300)]
        #expect(collapsed(page(blocks).searchableIndex.text).hasPrefix("Figure 9-1 1 2 3"))
        // Channel numbers four apart on successive rows aren't counting lines.
        let channels = (0..<12).map { block("\(436 + $0 * 4)", x: 95, y: 120 + CGFloat($0) * 18) } + [block("MHz", x: 200, y: 120)]
        let lines = channels.flatMap(\.lines)
        #expect(!lines.contains(where: SpatialTextSelector.lineNumberTest(for: lines)))
    }

    /// Numbered references aligned with the text aren't line numbers, though the page has them.
    @Test func numberedReferencesOnANumberedPageAreKept() {
        let references = (0..<4).flatMap { i in
            [block("\(i + 7).", x: 90, y: 118 + CGFloat(i) * 56), block("Title of the referenced standard", x: 119, y: 118 + CGFloat(i) * 56)]
        }
        let index = collapsed(page(lineNumbers(30) + references).searchableIndex.text)
        for number in 7...10 { #expect(index.contains("\(number). Title of")) }
    }

    /// A preprint server's banner over the page, a few rows of small print, doesn't stop the
    /// numbers under it being line numbers.
    @Test func smallPrintLeftOfLineNumbersIsIgnored() {
        let banner = (0..<3).map { row -> TextBlock in
            let chars = "preprint made available under a license".enumerated().map { i, ch in
                TextCharacter(char: ch, quad: PDFQuad(rect: CGRect(x: 20 + CGFloat(i) * 3, y: 10 + CGFloat(row) * 8, width: 3, height: 7)),
                              origin: CGPoint(x: 20 + CGFloat(i) * 3, y: 16 + CGFloat(row) * 8), size: 6, fontName: "Helvetica")
            }
            let bbox = CGRect(x: 20, y: 10 + CGFloat(row) * 8, width: CGFloat(chars.count) * 3, height: 7)
            return TextBlock(type: .text, bbox: bbox, lines: [TextLine(bbox: bbox, characters: chars)])
        }
        let body = (0..<20).map { block("Body text of a numbered line", x: 80, y: 90 + CGFloat($0) * 14) }
        let lines = (banner + lineNumbers(20) + body).flatMap(\.lines)
        #expect(lines.filter(SpatialTextSelector.lineNumberTest(for: lines)).count == 20)
    }

    /// A table continued from the page before, with only the running header and footer left of its
    /// numbers. Selecting past them leaves them out but keeps the numbers.
    @Test func continuedTableKeepsItsNumbersWithoutTheRunningLines() {
        let header = block("Running header", x: 60, y: 40), footer = block("Copyright notice", x: 60, y: 740)
        let rows = (0..<28).flatMap { [block("\(13 + $0)", x: 90, y: 100 + CGFloat($0) * 18), block("NAME_OF_CODE", x: 200, y: 100 + CGFloat($0) * 18)] }
        let result = SpatialTextSelector().selectText(on: page([header] + rows + [footer]), from: .zero, to: CGPoint(x: 612, y: 792),
                                                      leavingOut: [header.bbox, footer.bbox])
        let text = collapsed(result.text)
        for code in 13...40 { #expect(text.contains("\(code) NAME_OF_CODE"), "missing \(code)") }
        #expect(!text.contains("Running") && !text.contains("Copyright"))
    }

    /// A header and a footer further left than the numbers don't stop them being line numbers,
    /// whether every line is numbered or every fifth.
    @Test func lineNumbersAreFoundBesideAHeaderAndFooter() {
        let ends = [block("Draft header", x: 40, y: 40), block("Draft footer", x: 40, y: 740)]
        let body = (0..<40).map { block("Body text of a numbered line", x: 100, y: 90 + CGFloat($0) * 14) }
        let lines = (ends + lineNumbers(40) + body).flatMap(\.lines)
        #expect(lines.filter(SpatialTextSelector.lineNumberTest(for: lines)).count == 40)

        let longBody = (0..<60).map { block("Body text of a numbered line", x: 100, y: 90 + CGFloat($0) * 10) }
        let fifths = (1...12).map { block("\($0 * 5)", x: 50, y: 90 + CGFloat($0 * 5 - 1) * 10) }
        let everyFifth = (ends + fifths + longBody).flatMap(\.lines)
        #expect(everyFifth.filter(SpatialTextSelector.lineNumberTest(for: everyFifth)).count == 12)

        // Text left of the numbers among them still makes them the page's own.
        let amid = lines + block("Left of them", x: 40, y: 300).lines
        #expect(!amid.contains(where: SpatialTextSelector.lineNumberTest(for: amid)))
    }

    /// A MIB object's description between two short lines: the narrow span from the first to the
    /// last isn't a column that the full-width paragraph between them is outside.
    @Test func wideParagraphBetweenShortLinesIsSelected() {
        let blocks = lineNumbers(5) + [
            block("JOIN.request primitive.", x: 126, y: 90),
            block("When this object is true, this indicates that the feature is enabled on this", x: 126, y: 104),
            block("::= { dot11StationConfigEntry 255 }", x: 90, y: 118),
        ]
        // From the page's corner, as when the selection comes from the page before.
        for start in [CGPoint.zero, CGPoint(x: 127, y: 96)] {
            let result = SpatialTextSelector().selectText(on: page(blocks), from: start, to: CGPoint(x: 90 + 35 * 5, y: 124))
            #expect(collapsed(result.text) == "JOIN.request primitive. When this object is true, this indicates that the feature is enabled on this ::= { dot11StationConfigEntry 255 }")
        }
    }

    @Test func twoColumnSelectionStaysInItsColumn() {
        let blocks = [
            block("Left column first line of text here", x: 50, y: 100),
            block("Left column second line of text here", x: 50, y: 115),
            block("Right column first line of text here", x: 320, y: 100),
            block("Right column second line of text here", x: 320, y: 115)
        ]
        let result = SpatialTextSelector().selectText(on: page(blocks), from: CGPoint(x: 51, y: 106), to: CGPoint(x: 50 + 37 * 5, y: 121))
        #expect(result.text.contains("Left column first"))
        #expect(result.text.contains("Left column second"))
        #expect(!result.text.contains("Right"))
    }
}
