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

private func stream(_ content: String) -> String { "<< /Length \(content.utf8.count) >>\nstream\n\(content)\nendstream" }
private let helvetica = "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"

/// Writes a PDF of `objects`, numbered from 1, the first its catalog.
private func writePDF(_ objects: [String], to url: URL) throws {
    var pdf = "%PDF-1.7\n", offsets: [Int] = []
    for (index, body) in objects.enumerated() {
        offsets.append(pdf.utf8.count)
        pdf += "\(index + 1) 0 obj\n\(body)\nendobj\n"
    }
    let start = pdf.utf8.count
    pdf += "xref\n0 \(objects.count + 1)\n0000000000 65535 f \n" + offsets.map { String(format: "%010d 00000 n \n", $0) }.joined()
    pdf += "trailer\n<< /Size \(objects.count + 1) /Root 1 0 R >>\nstartxref\n\(start)\n%%EOF\n"
    try Data(pdf.utf8).write(to: url)
}

/// Appends a save to the file, as another app could, that writes `objects`.
private func appendSave(_ objects: [(Int, String)], trailer: String, to url: URL) throws {
    var data = try Data(contentsOf: url)
    let text = String(decoding: data, as: Unicode.ASCII.self)
    let mark = try #require(text.range(of: "startxref", options: .backwards))
    let previous = try #require(text[mark.upperBound...].split(whereSeparator: \.isWhitespace).first)
    data.append(0x0A)
    var table = "xref\n"
    for (number, body) in objects {
        table += "\(number) 1\n" + String(format: "%010d 00000 n \n", data.count)
        data.append(Data("\(number) 0 obj\n\(body)\nendobj\n".utf8))
    }
    let start = data.count
    data.append(Data((table + "trailer\n<< \(trailer) /Prev \(previous) >>\nstartxref\n\(start)\n%%EOF\n").utf8))
    try data.write(to: url)
}

/// The part of a page, in page space, that isn't white.
private func inked(_ doc: PDFDocumentCore, page: Int = 0) -> CGRect? {
    guard let data = doc.renderPageRect(pageIndex: page, rect: doc.pageBounds[page], scale: 1), let image = NSBitmapImageRep(data: data) else { return nil }
    var found: CGRect?
    for y in 0..<image.pixelsHigh {
        for x in 0..<image.pixelsWide {
            guard let color = image.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB), color.greenComponent < 0.6 else { continue }
            let pixel = CGRect(x: x, y: y, width: 1, height: 1)
            found = found?.union(pixel) ?? pixel
        }
    }
    return found
}

/// Changes made to a signed document that a signature doesn't allow, dressed up as ones it does.
@Suite(.serialized) struct ForgedSignatureTests {
    /// A signed page saying "Pay 100 dollars", in object 5.
    private func signedDocument(in directory: URL, content: String = "[5 0 R]") throws -> (url: URL, signer: TestSigner) {
        let signer = try TestSigner(in: directory)
        let url = directory.appendingPathComponent("signed.pdf")
        try writePDF(["<< /Type /Catalog /Pages 2 0 R >>", "<< /Type /Pages /Kids [4 0 R] /Count 1 >>", helvetica,
                      "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents \(content) /Resources << /Font << /F1 3 0 R >> >> >>",
                      stream("BT /F1 24 Tf 72 700 Td (Pay 100 dollars) Tj ET")], to: url)
        let doc = try PDFDocumentCore(filePath: url.path)
        try doc.sign(page: 0, rect: CGRect(x: 72, y: 600, width: 200, height: 60), with: signer.identity())
        try doc.save(to: url.path)
        return (url, signer)
    }

    private func isIntact(_ url: URL, _ signer: TestSigner) throws -> Bool {
        let results = try PDFDocumentCore(filePath: url.path).validateSignatures(extraAnchors: [signer.authority])
        #expect(results.count == 1)
        return results.allSatisfy { $0.statusLine.hasPrefix("Valid") }
    }

    private func root(of url: URL) throws -> String {
        let text = String(decoding: try Data(contentsOf: url), as: Unicode.ASCII.self)
        let mark = try #require(text.range(of: "/Root ", options: .backwards))
        return String(text[mark.upperBound...].prefix { $0.isNumber })
    }

    private let forged = stream("BT /F1 24 Tf 72 700 Td (Pay 999999 dollars) Tj ET")

    @Test func anotherCatalogBreaksTheSignature() throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let (url, signer) = try signedDocument(in: directory)
        #expect(try isIntact(url, signer))
        let widget = try #require(PDFDocumentCore(filePath: url.path).signedSignatureObjectNumbers().first)
        try appendSave([(900, "<< /Type /Catalog /Pages 901 0 R /AcroForm << /Fields [\(widget) 0 R] /SigFlags 3 >> >>"),
                        (901, "<< /Type /Pages /Kids [902 0 R] /Count 1 >>"),
                        (902, "<< /Type /Page /Parent 901 0 R /MediaBox [0 0 612 792] /Contents 903 0 R /Annots [\(widget) 0 R] /Resources << /Font << /F1 3 0 R >> >> >>"),
                        (903, forged)], trailer: "/Size 904 /Root 900 0 R", to: url)
        #expect(try PDFDocumentCore(filePath: url.path).extractText(pageIndex: 0)?.contains("999999") == true)
        #expect(try !isIntact(url, signer))
    }

    /// The page's contents, called the document's information.
    @Test(arguments: [false, true]) func changedContentsBreakTheSignature(asInfo: Bool) throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let (url, signer) = try signedDocument(in: directory)
        let text = String(decoding: try Data(contentsOf: url), as: Unicode.ASCII.self)
        let contents = try #require(text.range(of: "Pay 100").flatMap { text[..<$0.lowerBound].range(of: " 0 obj", options: .backwards) })
        let number = try #require(text[..<contents.lowerBound].split(whereSeparator: \.isWhitespace).last.flatMap { Int($0) })
        try appendSave([(number, forged)], trailer: "/Size 100 /Root \(root(of: url)) 0 R" + (asInfo ? " /Info \(number) 0 R" : ""), to: url)
        #expect(try PDFDocumentCore(filePath: url.path).extractText(pageIndex: 0)?.contains("999999") == true)
        #expect(try !isIntact(url, signer))
    }

    /// The signature's field written again too, so that it seems to be from the last save.
    @Test func rewritingTheFieldDoesntHideTheChange() throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let (url, signer) = try signedDocument(in: directory)
        let widget = try #require(PDFDocumentCore(filePath: url.path).signedSignatureObjectNumbers().first)
        let text = String(decoding: try Data(contentsOf: url), as: Unicode.ASCII.self)
        let start = try #require(text.range(of: "\n\(widget) 0 obj", options: .backwards)), end = try #require(text[start.upperBound...].range(of: "endobj"))
        let contents = try #require(text.range(of: "Pay 100").flatMap { text[..<$0.lowerBound].range(of: " 0 obj", options: .backwards) })
        let number = try #require(text[..<contents.lowerBound].split(whereSeparator: \.isWhitespace).last.flatMap { Int($0) })
        try appendSave([(widget, String(text[start.upperBound..<end.lowerBound])), (number, forged)], trailer: "/Size 100 /Root \(root(of: url)) 0 R", to: url)
        #expect(try PDFDocumentCore(filePath: url.path).extractText(pageIndex: 0)?.contains("999999") == true)
        #expect(try !isIntact(url, signer))
        // Nor does a damaged file, whose saves can't be told apart.
        var damaged = try Data(contentsOf: url)
        damaged.append(Data("startxref\n7\n%%EOF\n".utf8))
        try damaged.write(to: url)
        #expect(try !isIntact(url, signer))
    }

    /// The signed page asked for contents that weren't there, until a later save made them.
    @Test func fillingInWhatWasMissingBreaksTheSignature() throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let (url, signer) = try signedDocument(in: directory, content: "[5 0 R 60 0 R]")
        let page = String(decoding: try Data(contentsOf: url), as: Unicode.ASCII.self)
        try #require(page.contains("60 0 R"), "signing dropped the reference this is about")
        try appendSave([(60, stream("BT /F1 24 Tf 72 500 Td (and 999999 more) Tj ET"))], trailer: "/Size 100 /Root \(root(of: url)) 0 R", to: url)
        #expect(try PDFDocumentCore(filePath: url.path).extractText(pageIndex: 0)?.contains("999999") == true)
        #expect(try !isIntact(url, signer))
    }

    /// What Acrobat and others do write after signing.
    @Test func aNewTitleAndACommentDontBreakTheSignature() throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let (url, signer) = try signedDocument(in: directory)
        try appendSave([(800, "<< /Title (Agreement) /Producer (Another app) >>")], trailer: "/Size 801 /Root \(root(of: url)) 0 R /Info 800 0 R", to: url)
        #expect(try isIntact(url, signer))
        try appendSave([(800, "<< /Title (The agreement) /Trapped /False >>")], trailer: "/Size 801 /Root \(root(of: url)) 0 R /Info 800 0 R", to: url)
        #expect(try isIntact(url, signer))
        let doc = try PDFDocumentCore(filePath: url.path)
        try doc.addNote(pageIndex: 0, rect: CGRect(x: 300, y: 100, width: 20, height: 20), text: "Seen", red: 1, green: 0, blue: 0)
        try doc.save(to: url.path)
        #expect(try isIntact(url, signer))
    }

    @Test func aMalformedCertificateIsRefused() {
        for bytes: [UInt8] in [[0x30, 0x80, 0x24, 0x80, 0x1F, 0x85, 0x01, 0, 0, 0, 0, 0], [0x30, 0x80, 0x24, 0x02, 0x04]] {
            #expect(BERToDER.convert(Data(bytes)) == nil)
        }
    }
}

/// Saving, exporting and moving pages without losing anything.
@Suite struct KeepingDocumentsWholeTests {
    private let note = CGRect(x: 100, y: 100, width: 20, height: 20)

    @Test func savingThroughAnAliasWritesTheFileItLeadsTo() throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("real.pdf"), link = directory.appendingPathComponent("link.pdf")
        makeLabelledPDF(at: url, labels: ["Alpha"])
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: url)
        let doc = try PDFDocumentCore(filePath: link.path)
        try doc.addNote(pageIndex: 0, rect: note, text: "x", red: 1, green: 0, blue: 0)
        try doc.save(to: link.path)
        #expect(try PDFDocumentCore(filePath: url.path).annotationThreads(pageIndex: 0).count == 1)
        #expect((try? FileManager.default.destinationOfSymbolicLink(atPath: link.path)) != nil)
    }

    /// Needs a folder on another volume, such as a disk image, in VECTORPDF_OTHER_VOLUME.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["VECTORPDF_OTHER_VOLUME"] != nil))
    func savingToAnotherVolume() throws {
        let url = URL(fileURLWithPath: ProcessInfo.processInfo.environment["VECTORPDF_OTHER_VOLUME"]!).appendingPathComponent("vpdf-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        makeLabelledPDF(at: url, labels: ["Alpha"])
        let doc = try PDFDocumentCore(filePath: url.path)
        for count in 1...2 {
            try doc.addNote(pageIndex: 0, rect: note.offsetBy(dx: CGFloat(count) * 40, dy: 0), text: "x", red: 1, green: 0, blue: 0)
            try doc.save(to: url.path)
            #expect(try PDFDocumentCore(filePath: url.path).annotationThreads(pageIndex: 0).count == count)
        }
    }

    @Test func anEncryptedCopyLeavesTheOriginalUnprotected() throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("a.pdf"), copy = directory.appendingPathComponent("b.pdf")
        makeLabelledPDF(at: url, labels: ["Alpha"])
        let doc = try PDFDocumentCore(filePath: url.path)
        try doc.addNote(pageIndex: 0, rect: note, text: "x", red: 1, green: 0, blue: 0)
        try doc.saveEncrypted(to: copy.path, password: "pw")
        try doc.save(to: url.path)
        #expect(throws: (any Error).self) { try PDFDocumentCore(filePath: copy.path) }
        #expect(try PDFDocumentCore(filePath: copy.path, password: "pw").annotationThreads(pageIndex: 0).count == 1)
        #expect(try PDFDocumentCore(filePath: url.path).annotationThreads(pageIndex: 0).count == 1)
    }

    @Test func aMovedPageKeepsTheSizeAndRotationItInherits() throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("a.pdf")
        try writePDF(["<< /Type /Catalog /Pages 2 0 R >>", "<< /Type /Pages /Kids [6 0 R 7 0 R] /Count 2 >>", helvetica,
                      "<< /Type /Page /Parent 6 0 R /Contents 5 0 R >>", stream("BT /F1 24 Tf 40 150 Td (Alpha) Tj ET"),
                      "<< /Type /Pages /Parent 2 0 R /Kids [4 0 R] /Count 1 /MediaBox [0 0 300 200] /Rotate 90 /Resources << /Font << /F1 3 0 R >> >> >>",
                      "<< /Type /Pages /Parent 2 0 R /Kids [8 0 R] /Count 1 /MediaBox [0 0 612 792] >>",
                      "<< /Type /Page /Parent 7 0 R >>"], to: url)
        for several in [false, true] {
            let doc = try PDFDocumentCore(filePath: url.path)
            #expect(doc.pageBounds[0].size == CGSize(width: 200, height: 300))
            if several { try doc.reorderPages(from: [0], toSlot: 2) } else { try doc.reorderPage(from: 0, to: 1) }
            #expect(doc.pageBounds[1].size == CGSize(width: 200, height: 300))
            #expect(inked(doc, page: 1) != nil)
        }
    }

    @Test func pagesOfALockedFileArentInsertedBlank() throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("a.pdf"), locked = directory.appendingPathComponent("b.pdf")
        makeLabelledPDF(at: url, labels: ["Alpha"])
        let doc = try PDFDocumentCore(filePath: url.path)
        try doc.saveEncrypted(to: locked.path, password: "pw")
        #expect(throws: (any Error).self) { try doc.importPages(from: locked, atSlot: 1) }
        #expect(doc.pageCount == 1)
    }

    @Test func extractedPagesKeepTheirMarkupsFieldsAndHiddenLayers() throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("a.pdf"), extracted = directory.appendingPathComponent("b.pdf")
        try writePDF(["<< /Type /Catalog /Pages 2 0 R /OCProperties << /OCGs [6 0 R] /D << /OFF [6 0 R] >> >> /AcroForm << /Fields [8 0 R] /DR << /Font << /Helv 3 0 R >> >> >> >>",
                      "<< /Type /Pages /Kids [7 0 R 4 0 R] /Count 2 >>", helvetica,
                      "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 5 0 R /Annots [8 0 R] /Resources << /Font << /F1 3 0 R >> /Properties << /A 6 0 R >> >> >>",
                      stream("/OC /A BDC BT /F1 24 Tf 72 700 Td (HIDDEN) Tj ET EMC"), "<< /Type /OCG /Name (Prices) >>",
                      "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] >>",
                      "<< /Type /Annot /Subtype /Widget /FT /Tx /T (name) /V (Bob) /Rect [100 100 300 130] /P 4 0 R /DA (/Helv 12 Tf 0 g) >>"], to: url)
        let doc = try PDFDocumentCore(filePath: url.path)
        try doc.addNote(pageIndex: 1, rect: note, text: "hello", red: 1, green: 0, blue: 0)
        try doc.extractPages([1], to: extracted)
        let result = try PDFDocumentCore(filePath: extracted.path)
        #expect(result.pageCount == 1 && result.annotationThreads(pageIndex: 0).count == 1)
        #expect(result.loadFormWidgets(for: 0).map(\.value) == ["Bob"])
        #expect(result.extractText(pageIndex: 0)?.contains("HIDDEN") != true)
        #expect(result.layers().count == 1)
        // The document it came from is as it was.
        #expect(doc.pageCount == 2 && doc.annotationThreads(pageIndex: 1).count == 1)
    }

    @Test func markingFilesNeverReplacesOthers() throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let folder = directory.appendingPathComponent("out")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("Report.pdf"), other = folder.appendingPathComponent("Report.pdf")
        makeLabelledPDF(at: url, labels: ["Alpha"])
        makeLabelledPDF(at: other, labels: ["One", "Two", "Three"])
        var settings = PageMarkSettings()
        settings.header.texts[0] = "x"
        let result = PageMarksBatch.mark([url], with: settings, into: folder)
        #expect(result.written.map(\.lastPathComponent) == ["Report 2.pdf"])
        #expect(try PDFDocumentCore(filePath: other.path).pageCount == 3)
    }

    @Test func aRedactedFieldsValueGoesFromItsParentToo() throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("a.pdf")
        try writePDF(["<< /Type /Catalog /Pages 2 0 R /AcroForm << /Fields [6 0 R] /DA (/Helv 12 Tf 0 g) /DR << /Font << /Helv 5 0 R >> >> >> >>",
                      "<< /Type /Pages /Kids [3 0 R] /Count 1 >>", "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Annots [4 0 R] >>",
                      "<< /Type /Annot /Subtype /Widget /Parent 6 0 R /Rect [72 600 300 624] /P 3 0 R /DA (/Helv 12 Tf 0 g) /F 4 >>", helvetica,
                      "<< /FT /Tx /T (Applicant) /V (TOPSECRET) /DV (TOPSECRET) /Kids [4 0 R] >>"], to: url)
        let doc = try PDFDocumentCore(filePath: url.path)
        try doc.applyRedactions(pageIndex: 0, rects: [CGRect(x: 60, y: 160, width: 300, height: 40)], mode: 1)
        try doc.save(to: url.path)
        #expect(try !String(decoding: Data(contentsOf: url), as: Unicode.ASCII.self).contains("TOPSECRET"))
    }

    @Test(arguments: ["", "/Rotate 90", "/Rotate 180", "/Rotate 270", "/CropBox [100 100 500 700]"])
    func textIsUprightOnATurnedPage(extra: String) throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("a.pdf")
        try writePDF(["<< /Type /Catalog /Pages 2 0 R >>", "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
                      "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] \(extra) >>"], to: url)
        let doc = try PDFDocumentCore(filePath: url.path)
        let rect = CGRect(x: 200, y: 100, width: 150, height: 30)
        try doc.addFreeText(pageIndex: 0, rect: rect, text: "Hello there world", fontSize: 13, red: 0, green: 0, blue: 0)
        try doc.save(to: url.path)
        let ink = try #require(inked(PDFDocumentCore(filePath: url.path)))
        #expect(rect.insetBy(dx: -2, dy: -2).contains(ink) && ink.width > 80 && ink.height < 20 && ink.minX < 205, "\(ink)")
    }

    /// 1:1 in millimeters and 1:10 in centimeters are as many points per unit.
    @Test func aScaleIsMatchedWithItsPreset() {
        for preset in ScalePreset.standardPresets {
            let config = PDFScaleConfiguration(name: preset.name, pointsPerUnit: preset.pointsPerUnit, linearUnit: preset.linearUnit, areaUnit: preset.areaUnit)
            #expect(ScalePreset.matching(config)?.id == preset.id)
        }
    }

    @Test(.timeLimit(.minutes(1))) func linesFarLongerThanThePageAreCutToIt() throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("a.pdf")
        for length in ["2000000000", "100000000000000000000000"] {
            var content = "BT /F1 24 Tf 72 700 Td (Pay 100) Tj ET 1 w "
            for y in [690, 720] { content += "-\(length) \(y) m \(length) \(y) l S " }
            for x in [60, 300] { content += "\(x) 600 m \(x) 740 l S " }
            try writePDF(["<< /Type /Catalog /Pages 2 0 R >>", "<< /Type /Pages /Kids [4 0 R] /Count 1 >>", helvetica,
                          "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 5 0 R /Resources << /Font << /F1 3 0 R >> >> >>", stream(content)], to: url)
            let page = try #require(PDFDocumentCore(filePath: url.path).loadStructuredPage(for: 0))
            _ = PDFLayoutEngine().detectRuledTables(in: page)
        }
    }

    @MainActor @Test func undoDoesntBringBackARedactedMarkup() async throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("a.pdf")
        makeLabelledPDF(at: url, labels: ["Alpha"])
        let vm = PDFViewerViewModel()
        vm.isTransientWindow = true
        await vm.loadDocument(from: url.path)
        vm.addFreeTextAnnotation(pageIndex: 0, rect: CGRect(x: 72, y: 90, width: 200, height: 30), text: "SECRETNOTE")
        vm.addFreeTextAnnotation(pageIndex: 0, rect: CGRect(x: 72, y: 500, width: 200, height: 30), text: "KEPT")
        vm.applyRedactionRegion(pageIndex: 0, rect: CGRect(x: 60, y: 60, width: 300, height: 100))
        #expect(!vm.undoManager.canUndo)
        #expect(vm.pageAnnotations[0]?.contains { $0.text == "SECRETNOTE" } != true)
        vm.saveDocument()
        let file = try String(decoding: Data(contentsOf: url), as: Unicode.ASCII.self)
        #expect(!file.contains("SECRETNOTE") && file.contains("KEPT"))
    }

    @MainActor @Test func aRenamedFileIsStillWatched() async throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("a.pdf"), renamed = directory.appendingPathComponent("b.pdf")
        makeLabelledPDF(at: url, labels: ["Alpha"])
        let vm = PDFViewerViewModel()
        vm.isTransientWindow = true
        await vm.loadDocument(from: url.path)
        func wait(_ condition: () -> Bool) async { for _ in 0..<100 where !condition() { try? await Task.sleep(for: .milliseconds(100)) } }
        try await Task.sleep(for: .milliseconds(500))
        try FileManager.default.moveItem(at: url, to: renamed)
        await wait { vm.document?.filePath.hasSuffix("b.pdf") == true }
        #expect(vm.document?.filePath.hasSuffix("b.pdf") == true)
        try await Task.sleep(for: .milliseconds(500))
        makeLabelledPDF(at: renamed, labels: ["Alpha", "Bravo"])
        await wait { vm.document?.pageCount == 2 }
        #expect(vm.document?.pageCount == 2)
    }

    @MainActor @Test func aFailedInsertionIsReported() async throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("a.pdf")
        makeLabelledPDF(at: url, labels: ["Alpha"])
        let vm = PDFViewerViewModel()
        await vm.loadDocument(from: url.path)
        vm.importPages(from: directory.appendingPathComponent("missing.pdf"))
        #expect(vm.lastReportedFailure?.contains("missing.pdf") == true && !vm.isDocumentEdited)
    }
}
