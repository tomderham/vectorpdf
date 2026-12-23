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


import CoreGraphics
import Foundation
import ImageIO
import MuPDFBridge
import UniformTypeIdentifiers

/// How large the page made for a picture is.
public enum PicturePageSize: String, CaseIterable, Sendable {
    /// A sheet of paper, turned to suit the picture, which is centered and as large as fits.
    case a4, letter
    /// As large as the picture, at its own resolution.
    case picture

    public var displayName: String {
        switch self {
        case .a4: return "A4"
        case .letter: return "US Letter"
        case .picture: return "Same as Picture"
        }
    }

    /// The paper used here.
    public static var paperHere: PicturePageSize {
        ["US", "CA", "MX", "PH", "CL", "CO", "VE"].contains(Locale.current.region?.identifier ?? "") ? .letter : .a4
    }

    var paper: CGSize? {
        switch self {
        case .a4: return CGSize(width: 595.28, height: 841.89)
        case .letter: return CGSize(width: 612, height: 792)
        case .picture: return nil
        }
    }
}

/// One picture as it goes in a PDF: a file MuPDF reads, how it's turned (EXIF), and its size.
struct PicturePage {
    var data: Data
    /// As stored, before `orientation` turns it.
    var width: Int
    var height: Int
    var orientation: Int
    var dpi: CGFloat

    /// The page for it, and where it's drawn: the matrix taking the unit square there, bottom-up.
    func layout(_ size: PicturePageSize) -> (page: CGSize, placement: CGAffineTransform) {
        let isTurned = orientation >= 5
        let shown = CGSize(width: CGFloat(isTurned ? height : width), height: CGFloat(isTurned ? width : height))
        let page: CGSize, box: CGRect
        if let paper = size.paper {
            page = shown.width > shown.height ? CGSize(width: paper.height, height: paper.width) : paper
            // Not enlarged past a pixel a point, where a small icon would be a blur.
            let scale = min(page.width / shown.width, page.height / shown.height, 1)
            let drawn = CGSize(width: shown.width * scale, height: shown.height * scale)
            box = CGRect(x: (page.width - drawn.width) / 2, y: (page.height - drawn.height) / 2, width: drawn.width, height: drawn.height)
        } else {
            // PDF's limits are 3 and 14,400 points a side.
            let longest = max(shown.width, shown.height), shortest = min(shown.width, shown.height)
            let scale = max(min(72 / dpi, 14_400 / longest), 3 / shortest)
            page = CGSize(width: shown.width * scale, height: shown.height * scale)
            box = CGRect(origin: .zero, size: page)
        }
        return (page, Self.placement(orientation: orientation, in: box))
    }

    /// The matrix drawing a picture stored with this EXIF orientation upright in `box`.
    static func placement(orientation: Int, in box: CGRect) -> CGAffineTransform {
        let w = box.width, h = box.height, x = box.minX, y = box.minY
        switch orientation {
        case 2: return CGAffineTransform(a: -w, b: 0, c: 0, d: h, tx: x + w, ty: y)
        case 3: return CGAffineTransform(a: -w, b: 0, c: 0, d: -h, tx: x + w, ty: y + h)
        case 4: return CGAffineTransform(a: w, b: 0, c: 0, d: -h, tx: x, ty: y + h)
        case 5: return CGAffineTransform(a: 0, b: -h, c: -w, d: 0, tx: x + w, ty: y + h)
        case 6: return CGAffineTransform(a: 0, b: -h, c: w, d: 0, tx: x, ty: y + h)
        case 7: return CGAffineTransform(a: 0, b: h, c: w, d: 0, tx: x, ty: y)
        case 8: return CGAffineTransform(a: 0, b: h, c: -w, d: 0, tx: x + w, ty: y)
        default: return CGAffineTransform(a: w, b: 0, c: 0, d: h, tx: x, ty: y)
        }
    }
}

/// A picture file and the pages it makes: several for a TIFF, one for any other.
struct PictureFile {
    private let source: CGImageSource
    private let data: Data
    private let type: UTType?
    private let indices: [Int]
    var pageCount: Int { indices.count }

    init?(url: URL) {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe),
              let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0 else { return nil }
        self.data = data
        self.source = source
        type = (CGImageSourceGetType(source) as String?).flatMap { UTType($0) }
        // The other images in a HEIC or GIF are thumbnails, depth maps and frames, not pages.
        indices = type == .tiff ? Array(0..<CGImageSourceGetCount(source)) : [CGImageSourceGetPrimaryImageIndex(source)]
        // Dimensions are read from the header: a file that isn't really a picture has none.
        guard size(at: indices[0]) != nil else { return nil }
    }

    private func properties(at index: Int) -> [CFString: Any] {
        CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any] ?? [:]
    }

    private func size(at index: Int) -> (width: Int, height: Int)? {
        let properties = properties(at: index)
        guard let width = properties[kCGImagePropertyPixelWidth] as? Int, let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0 else { return nil }
        return (width, height)
    }

    func page(_ number: Int) -> PicturePage? {
        let index = indices[number]
        guard let size = size(at: index) else { return nil }
        let properties = properties(at: index)
        let orientation = (properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        var dpi = CGFloat((properties[kCGImagePropertyDPIWidth] as? NSNumber)?.doubleValue ?? 0)
        // Cameras write 72, or nothing, which would make a photo's page the size of a wall.
        if dpi < 1 || dpi <= 72 && max(size.width, size.height) > 1440 { dpi = max(size.width, size.height) > 1440 ? 300 : 72 }

        func made(_ data: Data?, width: Int? = nil, height: Int? = nil) -> PicturePage? {
            data.map { PicturePage(data: $0, width: width ?? size.width, height: height ?? size.height, orientation: (1...8).contains(orientation) ? orientation : 1, dpi: dpi) }
        }
        let model = properties[kCGImagePropertyColorModel] as? String
        let isPlainColor = model == kCGImagePropertyColorModelRGB as String || model == kCGImagePropertyColorModelGray as String
        let hasAlpha = properties[kCGImagePropertyHasAlpha] as? Bool ?? false
        // Kept as they are: no quality lost, and no larger. A CMYK JPEG's colors may be stored
        // inverted, so it's converted.
        if isPlainColor, type == .jpeg || type == .png && !hasAlpha { return made(data) }

        guard let image = CGImageSourceCreateImageAtIndex(source, index, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        // Already compressed with loss, and far larger as PNG.
        let photoTypes: Set<String> = ["public.heic", "public.heif", "public.heics", "public.avif", "public.jpeg", "public.jpeg-2000", "org.webmproject.webp"]
        let isPhoto = photoTypes.contains(type?.identifier ?? "")
        guard let flat = hasAlpha || !isPlainColor || image.bitsPerComponent > 8 ? Self.flattened(image) : image else { return nil }
        return made(Self.encoded(flat, as: isPhoto ? .jpeg : .png), width: flat.width, height: flat.height)
    }

    /// The picture on white, in sRGB.
    private static func flattened(_ image: CGImage) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let all = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        context.fill(all)
        context.draw(image, in: all)
        return context.makeImage()
    }

    private static func encoded(_ image: CGImage, as type: UTType) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}

/// Makes one PDF of several PDFs and pictures.
public enum PDFCombiner {
    public struct Item: Sendable, Equatable {
        public var url: URL
        public var password: String?

        public init(url: URL, password: String? = nil) {
            self.url = url
            self.password = password
        }
    }

    public struct Options: Sendable, Equatable {
        public var pictureSize = PicturePageSize.paperHere
        /// An outline entry for each file, with the file's own outline under it; without, the
        /// files' outlines follow one another.
        public var addsOutlineEntries = true

        public init() {}
    }

    /// What a file is, for the list.
    public enum Contents: Sendable, Equatable {
        case document(pages: Int)
        case picture(pages: Int)
        /// A PDF that needs a password, or a different one from the one given.
        case locked
        case unreadable
    }

    public struct Failure: LocalizedError {
        let file: String
        let reason: String
        public var errorDescription: String? { "“\(file)” couldn’t be added. \(reason)" }
    }

    public static var contentTypes: [UTType] { [.pdf, .image] }

    public static func canAdd(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return type.conforms(to: .pdf) || type.conforms(to: .image)
    }

    private static func isPDF(_ url: URL) -> Bool {
        UTType(filenameExtension: url.pathExtension)?.conforms(to: .pdf) == true
    }

    /// Slow for a large file, so not for the main thread.
    public static func inspect(_ item: Item) -> Contents {
        guard isPDF(item.url) else { return PictureFile(url: item.url).map { .picture(pages: $0.pageCount) } ?? .unreadable }
        guard let ctx = mupdf_context_create_independent(8 << 20) else { return .unreadable }
        defer { mupdf_context_drop_independent(ctx) }
        do {
            let document = try open(item, ctx)
            defer { mupdf_document_drop(ctx, document) }
            var count: Int32 = 0
            guard mupdf_document_count_pages(ctx, document, &count, nil) == 0, count > 0 else { return .unreadable }
            return .document(pages: Int(count))
        } catch PDFError.passwordRequired, PDFError.incorrectPassword {
            return .locked
        } catch {
            return .unreadable
        }
    }

    private static func open(_ item: Item, _ ctx: FZContext) throws -> FZDocument {
        var document: FZDocument?
        var message: UnsafePointer<CChar>?
        guard mupdf_document_open(ctx, item.url.path, &document, &message) == 0, let document else {
            throw PDFError.openFailed(message.map { String(cString: $0) } ?? "Unknown error")
        }
        do {
            guard mupdf_document_is_pdf(ctx, document) != 0 else { throw PDFError.unreadable }
            var needsPassword: Int32 = 0
            mupdf_document_needs_password(ctx, document, &needsPassword, nil)
            if needsPassword != 0 {
                guard let password = item.password else { throw PDFError.passwordRequired }
                var authenticated: Int32 = 0
                mupdf_document_authenticate_password(ctx, document, password, &authenticated, nil)
                guard authenticated != 0 else { throw PDFError.incorrectPassword }
            }
            return document
        } catch {
            mupdf_document_drop(ctx, document)
            throw error
        }
    }

    /// Writes the files' pages, in order, to a new PDF at `destination`, which may be one of
    /// them: nothing is written there until all is done. The files aren't changed. Returns the
    /// number of pages. Not for the main thread.
    @discardableResult
    public static func combine(_ items: [Item], options: Options = Options(), to destination: URL,
                               progress: (@Sendable (_ filesDone: Int) -> Void)? = nil,
                               isCancelled: @Sendable () -> Bool = { false }) throws -> Int {
        guard !items.isEmpty else { throw PDFError.operationFailed("There are no files to combine.") }
        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent("VectorPDF-combine-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: temporary) }
        let parts = try writePages(of: items, options: options, to: temporary, progress: progress, isCancelled: isCancelled)
        if isCancelled() { throw CancellationError() }

        // The outline needs the finished pages, to point at them.
        let combined = try PDFDocumentCore(filePath: temporary.path)
        var entries: [OutlineEntryCopy] = []
        func add(_ nodes: [PDFOutlineNode], level: Int, firstPage: Int) throws {
            for node in nodes {
                var uri = node.uri
                if let page = node.targetPage {
                    uri = try combined.outlinePageURI(page: firstPage + page, y: node.targetY ?? 0)
                }
                entries.append(OutlineEntryCopy(level: level, title: node.title, uri: uri, isOpen: false, flags: 0, color: (0, 0, 0)))
                try add(node.children, level: level + 1, firstPage: firstPage)
            }
        }
        for (item, part) in zip(items, parts) {
            if options.addsOutlineEntries {
                entries.append(OutlineEntryCopy(level: 0, title: item.url.deletingPathExtension().lastPathComponent,
                                                uri: try combined.outlinePageURI(page: part.firstPage, y: 0), isOpen: false, flags: 0, color: (0, 0, 0)))
            }
            try add(part.outline, level: options.addsOutlineEntries ? 1 : 0, firstPage: part.firstPage)
        }
        if !entries.isEmpty { _ = try combined.applyOutlineEdit(.insert([0], entries)) }
        if isCancelled() { throw CancellationError() }
        try combined.save(to: destination.path)
        return combined.pageCount
    }

    private static func writePages(of items: [Item], options: Options, to url: URL, progress: (@Sendable (Int) -> Void)?,
                                   isCancelled: @Sendable () -> Bool) throws -> [(firstPage: Int, outline: [PDFOutlineNode])] {
        guard let ctx = mupdf_context_create_independent(64 << 20) else { throw PDFError.operationFailed("Out of memory") }
        defer { mupdf_context_drop_independent(ctx) }
        var made: FZDocument?
        guard mupdf_pdf_create(ctx, &made, nil) == 0, let target = made else { throw PDFError.operationFailed("Out of memory") }
        defer { mupdf_document_drop(ctx, target) }

        var parts: [(firstPage: Int, outline: [PDFOutlineNode])] = []
        var pageCount = 0
        for (index, item) in items.enumerated() {
            func failure(_ reason: String) -> Failure { Failure(file: item.url.lastPathComponent, reason: reason) }
            var message: UnsafePointer<CChar>?
            var outline: [PDFOutlineNode] = []
            let firstPage = pageCount
            if isPDF(item.url) {
                let source: FZDocument
                do { source = try open(item, ctx) } catch { throw failure(error.localizedDescription) }
                defer { mupdf_document_drop(ctx, source) }
                var loaded: FZOutline?
                if mupdf_document_load_outline(ctx, source, &loaded, nil) == 0, let loaded {
                    outline = PDFDocumentCore.parseOutline(loaded)
                    mupdf_outline_drop(ctx, loaded)
                }
                var count: Int32 = 0
                guard mupdf_pdf_append_document(ctx, target, source, &count, &message) == 0 else {
                    throw failure(message.map { String(cString: $0) } ?? "Its pages couldn’t be copied.")
                }
                guard count > 0 else { throw failure(PDFError.unreadable.localizedDescription) }
                pageCount += Int(count)
            } else {
                guard let file = PictureFile(url: item.url) else { throw failure("It isn’t a picture that can be read.") }
                for number in 0..<file.pageCount {
                    if isCancelled() { throw CancellationError() }
                    try autoreleasepool {
                        guard let picture = file.page(number) else { throw failure("The picture is damaged.") }
                        let (page, m) = picture.layout(options.pictureSize)
                        let placement = fz_matrix(a: Float(m.a), b: Float(m.b), c: Float(m.c), d: Float(m.d), e: Float(m.tx), f: Float(m.ty))
                        let status = picture.data.withUnsafeBytes { bytes in
                            mupdf_pdf_append_image_page(ctx, target, bytes.bindMemory(to: UInt8.self).baseAddress, bytes.count,
                                                        Float(page.width), Float(page.height), placement, &message)
                        }
                        guard status == 0 else { throw failure(message.map { String(cString: $0) } ?? "The picture is damaged.") }
                    }
                    pageCount += 1
                }
            }
            parts.append((firstPage, outline))
            progress?(index + 1)
            if isCancelled() { throw CancellationError() }
        }
        var message: UnsafePointer<CChar>?
        guard mupdf_pdf_save(ctx, target, url.path, &message) == 0 else {
            throw PDFError.saveFailed(message.map { String(cString: $0) } ?? "Unknown error")
        }
        return parts
    }
}
