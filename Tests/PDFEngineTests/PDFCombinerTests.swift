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
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import PDFEngine

@Suite struct PDFCombinerTests {
    /// A picture whose quarters are red, green, blue and white (from the top left, by rows).
    private func quarters(width: Int = 120, height: Int = 80) -> CGImage {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let w = CGFloat(width) / 2, h = CGFloat(height) / 2
        for (x, y, color) in [(0, h, NSColor.red), (w, h, .green), (0, 0, .blue), (w, 0, .white)] as [(CGFloat, CGFloat, NSColor)] {
            context.setFillColor(color.cgColor)
            context.fill(CGRect(x: x, y: y, width: w, height: h))
        }
        return context.makeImage()!
    }

    private func write(_ images: [CGImage], _ type: UTType, to url: URL, orientation: Int = 1, dpi: Int? = nil) throws {
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, images.count, nil))
        var properties: [CFString: Any] = [kCGImagePropertyOrientation: orientation, kCGImageDestinationLossyCompressionQuality: 1]
        if let dpi { properties[kCGImagePropertyDPIWidth] = dpi; properties[kCGImagePropertyDPIHeight] = dpi }
        for image in images { CGImageDestinationAddImage(destination, image, properties as CFDictionary) }
        try #require(CGImageDestinationFinalize(destination))
    }

    /// The colors a quarter of the way in from each corner of a picture filling `size`, by name.
    private func corners(of image: CGImage) throws -> [String] {
        let rep = NSBitmapImageRep(cgImage: image)
        return try [(1, 1), (3, 1), (1, 3), (3, 3)].map { x, y in
            let color = try #require(rep.colorAt(x: image.width * x / 4, y: image.height * y / 4)?.usingColorSpace(.sRGB))
            let parts = [color.redComponent, color.greenComponent, color.blueComponent].map { $0 > 0.6 }
            switch parts {
            case [true, true, true]: return "white"
            case [true, false, false]: return "red"
            case [false, false, true]: return "blue"
            case [false, false, false], [false, true, false]: return "green"
            default: return "\(color)"
            }
        }
    }

    @Test(arguments: 1...8)
    func aPictureIsTurnedAsItsMetadataSays(orientation: Int) throws {
        let folder = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("photo.jpg"), out = folder.appendingPathComponent("out.pdf")
        try write([quarters()], .jpeg, to: file, orientation: orientation, dpi: 144)
        var options = PDFCombiner.Options()
        options.pictureSize = .picture
        #expect(try PDFCombiner.combine([.init(url: file)], options: options, to: out) == 1)

        let doc = try PDFDocumentCore(filePath: out.path)
        #expect(doc.pageBounds[0].size == (orientation < 5 ? CGSize(width: 60, height: 40) : CGSize(width: 40, height: 60)))
        // As macOS itself shows it.
        let source = try #require(CGImageSourceCreateWithURL(file as CFURL, nil))
        let upright = try #require(CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 120
        ] as CFDictionary))
        let page = try #require(doc.uncroppedPicture(pageIndex: 0, scale: 2))
        #expect(try corners(of: page) == corners(of: upright))
    }

    @Test func picturesGoOnPaperTurnedToSuitThem() {
        let photo = PicturePage(data: Data(), width: 4000, height: 3000, orientation: 1, dpi: 300)
        let (page, m) = photo.layout(.letter)
        #expect(page == CGSize(width: 792, height: 612))
        #expect(m.a == 792 && m.d == 594 && m.tx == 0 && m.ty == 9)
        // The same photo taken upright.
        #expect(PicturePage(data: Data(), width: 4000, height: 3000, orientation: 6, dpi: 300).layout(.letter).page == CGSize(width: 612, height: 792))
        // An icon isn't blown up.
        let icon = PicturePage(data: Data(), width: 64, height: 64, orientation: 1, dpi: 72).layout(.letter)
        #expect(icon.placement.a == 64 && icon.placement.tx == 274)
        #expect(photo.layout(.picture).page == CGSize(width: 960, height: 720))
    }

    @Test func jpegsAreKeptAsTheyAreAndTransparencyIsWhite() throws {
        let folder = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let jpeg = folder.appendingPathComponent("a.jpg"), png = folder.appendingPathComponent("b.png")
        try write([quarters()], .jpeg, to: jpeg)
        let clear = CGContext(data: nil, width: 40, height: 40, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        try write([clear.makeImage()!], .png, to: png)
        #expect(PictureFile(url: jpeg)?.page(0)?.data == (try Data(contentsOf: jpeg)))
        let flat = try #require(PictureFile(url: png)?.page(0))
        #expect(try corners(of: #require(NSBitmapImageRep(data: flat.data)?.cgImage)) == ["white", "white", "white", "white"])
    }

    @Test func everyPageOfATIFFIsAdded() throws {
        let folder = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let tiff = folder.appendingPathComponent("scan.tiff"), out = folder.appendingPathComponent("out.pdf")
        try write([quarters(), quarters(width: 60), quarters()], .tiff, to: tiff)
        #expect(PDFCombiner.inspect(.init(url: tiff)) == .picture(pages: 3))
        #expect(try PDFCombiner.combine([.init(url: tiff)], to: out) == 3)
    }

    @Test func filesKeepTheirOrderOutlinesAndLinks() throws {
        let folder = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = folder.appendingPathComponent("First.pdf"), out = folder.appendingPathComponent("out.pdf")
        makeLabelledPDF(at: first, labels: ["one", "two", "three"])
        let rfc = try PDFDocumentCore(filePath: Fixture.url("rfc9457.pdf").path)
        let count = try PDFCombiner.combine([.init(url: first), .init(url: Fixture.url("rfc9457.pdf"))], to: out)
        #expect(count == 3 + rfc.pageCount)

        let doc = try PDFDocumentCore(filePath: out.path)
        #expect(doc.outline.map(\.title) == ["First", "rfc9457"])
        #expect(doc.outline.map(\.targetPage) == [0, 3])
        let own = try #require(doc.outline.last?.children)
        func flat(_ nodes: [PDFOutlineNode]) -> [PDFOutlineNode] { nodes.flatMap { [$0] + flat($0.children) } }
        let before = flat(rfc.outline), after = flat(own)
        #expect(!before.isEmpty && after.map(\.title) == before.map(\.title))
        #expect(after.map(\.targetPage) == before.map { $0.targetPage.map { $0 + 3 } })
        for (a, b) in zip(after, before) { #expect(abs((a.targetY ?? 0) - (b.targetY ?? 0)) < 1) }

        // A link inside the second file goes to its own page there.
        var checked = 0
        for page in 0..<rfc.pageCount {
            let was = rfc.loadLinks(for: page).filter { $0.uri?.hasPrefix("http") != true }
            guard !was.isEmpty else { continue }
            let now = doc.loadLinks(for: page + 3).filter { $0.uri?.hasPrefix("http") != true }
            #expect(now.map(\.targetPage) == was.map { $0.targetPage < 0 ? $0.targetPage : $0.targetPage + 3 }, "page \(page + 1)")
            checked += was.count
        }
        #expect(checked > 0)

        var options = PDFCombiner.Options()
        options.addsOutlineEntries = false
        try PDFCombiner.combine([.init(url: first), .init(url: Fixture.url("rfc9457.pdf"))], options: options, to: out)
        #expect(try PDFDocumentCore(filePath: out.path).outline.map(\.title) == rfc.outline.map(\.title))
    }

    @Test func aFormKeepsItsFields() throws {
        let folder = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let out = folder.appendingPathComponent("out.pdf")
        let form = try PDFDocumentCore(filePath: Fixture.form1040.path)
        try PDFCombiner.combine([.init(url: Fixture.form1040), .init(url: Fixture.form1040)], to: out)
        let doc = try PDFDocumentCore(filePath: out.path)
        let fields = form.loadFormWidgets(for: 0).count
        #expect(fields > 0)
        #expect(doc.loadFormWidgets(for: 0).count == fields)
        #expect(doc.loadFormWidgets(for: form.pageCount).count == fields)
    }

    @Test func aLockedFileNeedsItsPassword() throws {
        let folder = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let plain = folder.appendingPathComponent("plain.pdf"), locked = folder.appendingPathComponent("locked.pdf"), out = folder.appendingPathComponent("out.pdf")
        makeLabelledPDF(at: plain, labels: ["secret"])
        try PDFDocumentCore(filePath: plain.path).saveEncrypted(to: locked.path, password: "right")
        #expect(PDFCombiner.inspect(.init(url: locked)) == .locked)
        #expect(PDFCombiner.inspect(.init(url: locked, password: "wrong")) == .locked)
        #expect(PDFCombiner.inspect(.init(url: locked, password: "right")) == .document(pages: 1))
        #expect(throws: PDFCombiner.Failure.self) { try PDFCombiner.combine([.init(url: plain), .init(url: locked)], to: out) }
        #expect(!FileManager.default.fileExists(atPath: out.path))
        #expect(try PDFCombiner.combine([.init(url: plain), .init(url: locked, password: "right")], to: out) == 2)
        #expect(try PDFDocumentCore(filePath: out.path).pageCount == 2)
    }

    @Test func aFileCanBeReplacedByTheResultButNotByAFailedOrCancelledOne() throws {
        let folder = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let a = folder.appendingPathComponent("a.pdf"), bad = folder.appendingPathComponent("bad.png")
        makeLabelledPDF(at: a, labels: ["one", "two"])
        try Data("not a picture".utf8).write(to: bad)
        let original = try Data(contentsOf: a)
        #expect(PDFCombiner.inspect(.init(url: bad)) == .unreadable)
        #expect(throws: PDFCombiner.Failure.self) { try PDFCombiner.combine([.init(url: a), .init(url: bad)], to: a) }
        #expect(throws: CancellationError.self) { try PDFCombiner.combine([.init(url: a), .init(url: a)], to: a, isCancelled: { true }) }
        #expect(try Data(contentsOf: a) == original)
        #expect(try PDFCombiner.combine([.init(url: a), .init(url: a)], to: a) == 4)
        #expect(try PDFDocumentCore(filePath: a.path).pageCount == 4)
    }

    @MainActor
    @Test func theListTakesFilesInOrderOfNameAndReportsOthers() async throws {
        let folder = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let files = ["Page 10.pdf", "Page 2.pdf"].map(folder.appendingPathComponent)
        for file in files { makeLabelledPDF(at: file, labels: ["x"]) }
        let model = CombineFilesModel()
        model.add(files + [folder.appendingPathComponent("notes.txt")])
        #expect(model.entries.map(\.item.url.lastPathComponent) == ["Page 2.pdf", "Page 10.pdf"])
        #expect(model.message?.contains("notes.txt") == true)
        #expect(!model.isReady)
        for _ in 0..<200 where !model.isReady { try await Task.sleep(for: .milliseconds(20)) }
        #expect(model.isReady && model.pageCount == 2 && !model.hasPictures)
        let out = folder.appendingPathComponent("out.pdf")
        let done: URL? = await withCheckedContinuation { continuation in model.combine(to: out) { continuation.resume(returning: $0) } }
        #expect(done == out && model.filesDone == nil)
        #expect(try PDFDocumentCore(filePath: out.path).pageCount == 2)
    }
}
