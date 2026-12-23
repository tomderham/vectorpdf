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

import Foundation
import CoreGraphics
import AppKit
import MuPDFBridge

public enum PDFError: Error, LocalizedError, Equatable {
    case openFailed(String)
    case pageLoadFailed(Int, String)
    case renderFailed(String)
    case stextFailed(String)
    case saveFailed(String)
    case operationFailed(String)
    case outOfBounds(Int)
    /// The document is encrypted and no password was supplied yet — distinct from
    /// `incorrectPassword` so the caller knows to prompt for the first time rather than show a
    /// "wrong password" message.
    case passwordRequired
    /// A password was supplied but didn't authenticate.
    case incorrectPassword
    /// The file opened, but no pages could be found in it.
    case unreadable

    public var errorDescription: String? {
        switch self {
        case .openFailed(let msg): return "Failed to open document: \(msg)"
        case .pageLoadFailed(let p, let msg): return "Failed to load page \(p): \(msg)"
        case .renderFailed(let msg): return "Failed to render: \(msg)"
        case .stextFailed(let msg): return "Failed to extract structured text: \(msg)"
        case .saveFailed(let msg): return "Failed to save document: \(msg)"
        case .operationFailed(let msg): return "Operation failed: \(msg)"
        case .outOfBounds(let p): return "Page index \(p) is out of bounds"
        case .passwordRequired: return "This document requires a password."
        case .incorrectPassword: return "Incorrect password."
        case .unreadable: return "The file is damaged, or uses features VectorPDF can't read."
        }
    }
}

/// Represents a loaded document, providing thread-safe metadata, layout geometry, and outline access.
/// Note: Concurrency safety with background actors (PDFRenderActor, PDFSearchActor) is maintained
/// by isolating each actor to its own cloned context and document instance. PDFDocumentCore guards
/// its internal MuPDF pointers with `lock` for any concurrent access.
public final class PDFDocumentCore: @unchecked Sendable {
    public private(set) var filePath: String
    private let ctx: FZContext
    private let doc: FZDocument
    public private(set) var pageCount: Int
    // Mutable to allow updating placeholder bounds once exact geometry is known. MainActor only.
    public private(set) var pageBounds: [CGRect]
    public private(set) var pageYOffsets: [CGFloat]
    public private(set) var totalHeight: CGFloat
    public internal(set) var outline: [PDFOutlineNode] {
        didSet { outlineSections = OutlineSections(outline: outline) }
    }
    /// Where each outline entry starts, to tell which section a place on a page is in.
    public private(set) var outlineSections = OutlineSections(outline: [])
    /// False for EPUB, XPS, CBZ and FB2 documents, which can be read but not edited or saved:
    /// they have no annotations, form fields, page labels or drawing scales to read either.
    public let isPDF: Bool
    /// The document's own name for each page, such as `iv` or `A-101`. Nil when it has none, or
    /// when they match the page's position, so nothing needs to tell the two apart.
    public private(set) var pageLabels: [String]?
    private var hasStrippedDocumentData = false

    /// Whether pageBounds[i] reflects exact inspected dimensions rather than a placeholder.
    private var hasExactBounds: [Bool]
    static let pageSpacing: CGFloat = 16.0

    private let lock = NSLock()
    /// See `unsavedCropShifts`; under `lock`.
    private var cropShifts: [Int: CGVector] = [:]
    /// How far cropping has moved what's on each page since the file was last saved: a place on
    /// a page kept outside the document, such as an anchor, has to be moved as much.
    var unsavedCropShifts: [Int: CGVector] { lock.withLock { cropShifts } }
    /// The layer configuration chosen (`PDFLayerConfiguration.id`), -1 for the default. Under `lock`.
    private var chosenLayerConfiguration = -1
    /// Copies of deleted and edited annotations, for Undo; never saved. Made when first needed.
    private var holdingDocument: FZDocument?
    private let openedPassword: String?
    
    /// Runs `body` with the document locked, for extensions in other files (which can't see
    /// the lock, context or document themselves).
    func withLockedDocument<T>(_ body: (FZContext, FZDocument) throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try body(ctx, doc)
    }

    public init(filePath: String, password: String? = nil) throws {
        self.filePath = filePath
        self.openedPassword = password
        let ctx = PDFContextManager.shared.makeClonedContext()
        self.ctx = ctx

        var docPtr: FZDocument?
        var errorMsg: UnsafePointer<CChar>?
        let ret = mupdf_document_open(ctx, filePath, &docPtr, &errorMsg)
        guard ret == 0, let doc = docPtr else {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Unknown error"
            PDFContextManager.shared.dropContext(ctx)
            throw PDFError.openFailed(msg)
        }

        // Must happen before any other document access (page count, rendering, etc.) — those can
        // fail or return incorrect results on an unauthenticated encrypted document.
        var needsPassword: Int32 = 0
        mupdf_document_needs_password(ctx, doc, &needsPassword, &errorMsg)
        if needsPassword != 0 {
            guard let password else {
                mupdf_document_drop(ctx, doc)
                PDFContextManager.shared.dropContext(ctx)
                throw PDFError.passwordRequired
            }
            var authenticated: Int32 = 0
            mupdf_document_authenticate_password(ctx, doc, password, &authenticated, &errorMsg)
            guard authenticated != 0 else {
                mupdf_document_drop(ctx, doc)
                PDFContextManager.shared.dropContext(ctx)
                throw PDFError.incorrectPassword
            }
        }

        self.doc = doc
        self.isPDF = mupdf_document_is_pdf(ctx, doc) != 0
        self.pageCount = 0
        self.pageBounds = []
        self.pageYOffsets = []
        self.totalHeight = 0
        self.hasExactBounds = []
        self.outline = []

        rebuildPageLayoutAndOutline()
        // MuPDF's repair of a file it can't read can succeed with nothing in it.
        guard pageCount > 0 else { throw PDFError.unreadable }
    }

    /// Recomputes page count, layout coordinates, page bounds, and outline after document modifications.
    private func rebuildPageLayoutAndOutline() {
        var count: Int32 = 0
        mupdf_document_count_pages(ctx, doc, &count, nil)
        let totalPages = Int(count)
        self.pageCount = totalPages

        var bounds: [CGRect] = []
        var yOffsets: [CGFloat] = []
        var hasExact: [Bool] = []
        var currentY: CGFloat = 0.0
        let pageSpacing = Self.pageSpacing

        var baselineRect = CGRect(x: 0, y: 0, width: 612, height: 792)
        if totalPages > 0 {
            autoreleasepool {
                var page0Ptr: FZPage?
                if mupdf_page_load(ctx, doc, 0, &page0Ptr, nil) == 0, let page0 = page0Ptr {
                    var rect = fz_rect()
                    mupdf_page_bounds(ctx, page0, &rect, nil)
                    let w = CGFloat(rect.x1 - rect.x0)
                    let h = CGFloat(rect.y1 - rect.y0)
                    baselineRect = CGRect(x: CGFloat(rect.x0), y: CGFloat(rect.y0), width: max(w, Self.smallestPageSide), height: max(h, Self.smallestPageSide))
                    mupdf_page_drop(ctx, page0)
                }
            }
        }

        if totalPages <= 60 {
            bounds.reserveCapacity(totalPages)
            yOffsets.reserveCapacity(totalPages)
            hasExact.reserveCapacity(totalPages)
            for i in 0..<totalPages {
                autoreleasepool {
                    var pagePtr: FZPage?
                    if mupdf_page_load(ctx, doc, Int32(i), &pagePtr, nil) == 0, let page = pagePtr {
                        var rect = fz_rect()
                        mupdf_page_bounds(ctx, page, &rect, nil)
                        let w = CGFloat(rect.x1 - rect.x0)
                        let h = CGFloat(rect.y1 - rect.y0)
                        let pageRect = CGRect(x: CGFloat(rect.x0), y: CGFloat(rect.y0), width: max(w, Self.smallestPageSide), height: max(h, Self.smallestPageSide))
                        bounds.append(pageRect)
                        yOffsets.append(currentY)
                        hasExact.append(true)
                        currentY += pageRect.height + pageSpacing
                        mupdf_page_drop(ctx, page)
                    } else {
                        bounds.append(baselineRect)
                        yOffsets.append(currentY)
                        hasExact.append(true)
                        currentY += baselineRect.height + pageSpacing
                    }
                }
            }
        } else {
            bounds.reserveCapacity(totalPages)
            yOffsets.reserveCapacity(totalPages)
            hasExact.reserveCapacity(totalPages)
            let pageHeightWithSpacing = baselineRect.height + pageSpacing
            for i in 0..<totalPages {
                bounds.append(baselineRect)
                yOffsets.append(currentY)
                hasExact.append(i == 0)
                currentY += pageHeightWithSpacing
            }
        }
        self.pageBounds = bounds
        self.pageYOffsets = yOffsets
        self.totalHeight = currentY
        self.hasExactBounds = hasExact

        var outlinePtr: FZOutline?
        if mupdf_document_load_outline(ctx, doc, &outlinePtr, nil) == 0, let out = outlinePtr {
            self.outline = PDFDocumentCore.parseOutline(out)
            mupdf_outline_drop(ctx, out)
        } else {
            self.outline = []
        }
        self.outlineSections = OutlineSections(outline: outline)
        self.pageLabels = readPageLabels(pageCount: totalPages)
    }

    /// As `rebuildPageLayoutAndOutline`, when only the shape of `pages` changed: the others keep
    /// the sizes known for them. A long document's are only learned as its pages are drawn, and
    /// pages already drawn aren't measured again. Call with `lock` held.
    private func updateLayout(ofPages pages: some Sequence<Int>) {
        let bounds = pageBounds, exact = hasExactBounds
        rebuildPageLayoutAndOutline()
        guard bounds.count == pageCount, exact.count == pageCount, pageCount > 60 else { return }
        pageBounds = bounds
        hasExactBounds = exact
        for index in Set(pages) where pageBounds.indices.contains(index) {
            autoreleasepool {
                var loaded: FZPage?
                guard mupdf_page_load(ctx, doc, Int32(index), &loaded, nil) == 0, let page = loaded else { return }
                defer { mupdf_page_drop(ctx, page) }
                var rect = fz_rect()
                mupdf_page_bounds(ctx, page, &rect, nil)
                pageBounds[index] = CGRect(x: CGFloat(rect.x0), y: CGFloat(rect.y0),
                                           width: max(CGFloat(rect.x1 - rect.x0), Self.smallestPageSide),
                                           height: max(CGFloat(rect.y1 - rect.y0), Self.smallestPageSide))
                hasExactBounds[index] = true
            }
        }
        var y: CGFloat = 0
        for index in pageBounds.indices {
            pageYOffsets[index] = y
            y += pageBounds[index].height + Self.pageSpacing
        }
        totalHeight = y
    }

    private func readPageLabels(pageCount: Int) -> [String]? {
        guard isPDF, mupdf_pdf_has_page_labels(ctx, doc) != 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: 256)
        let labels = (0..<pageCount).map { index -> String in
            // A range can give pages an empty label, which leaves nothing to show.
            buffer[0] = 0
            mupdf_pdf_page_label(ctx, doc, Int32(index), &buffer, Int32(buffer.count), nil)
            let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
            let label = String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            return label.isEmpty ? String(index + 1) : label
        }
        let matchPositions = labels.enumerated().allSatisfy { $0.element == String($0.offset + 1) }
        return matchPositions ? nil : labels
    }

    deinit {
        if let holdingDocument {
            mupdf_document_drop(ctx, holdingDocument)
        }
        mupdf_document_drop(ctx, doc)
        PDFContextManager.shared.dropContext(ctx)
    }
    
    /// Recursively converts MuPDF outline tree to Swift PDFOutlineNode array
    static func parseOutline(_ outline: FZOutline) -> [PDFOutlineNode] {
        var nodes: [PDFOutlineNode] = []
        var curr: FZOutline? = outline
        
        while let item = curr {
            let titleStr: String
            if let cTitle = mupdf_outline_title(item) {
                titleStr = String(cString: cTitle)
            } else {
                titleStr = "Untitled"
            }
            
            let uriStr: String?
            if let cUri = mupdf_outline_uri(item) {
                uriStr = String(cString: cUri)
            } else {
                uriStr = nil
            }
            
            let p = Int(mupdf_outline_page(item))
            let pageIndex = p >= 0 ? p : nil
            let y = mupdf_outline_y(item)
            let targetY: CGFloat? = pageIndex != nil && y.isFinite ? CGFloat(y) : nil
            
            let children: [PDFOutlineNode]
            if let down = mupdf_outline_down(item) {
                children = parseOutline(down)
            } else {
                children = []
            }
            
            nodes.append(PDFOutlineNode(title: titleStr, uri: uriStr, targetPage: pageIndex, targetY: targetY, children: children))
            curr = mupdf_outline_next(item)
        }
        
        return nodes
    }
    
    /// Finds which page index is located at a vertical scroll offset
    public func pageIndex(atYOffset y: CGFloat) -> Int {
        guard !pageYOffsets.isEmpty else { return 0 }
        var low = 0
        var high = pageYOffsets.count - 1
        var result = 0
        
        while low <= high {
            let mid = (low + high) / 2
            if pageYOffsets[mid] <= y {
                result = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return min(max(result, 0), pageCount - 1)
    }

    /// Updates a page's exact bounds and adjusts subsequent vertical page offsets.
    @discardableResult
    public func recordActualPageBounds(_ actualBounds: CGRect, forPage pageIndex: Int) -> Bool {
        guard pageBounds.indices.contains(pageIndex), hasExactBounds.indices.contains(pageIndex) else { return false }
        guard !hasExactBounds[pageIndex] else { return false }
        hasExactBounds[pageIndex] = true
        guard actualBounds.width > 0, actualBounds.height > 0 else { return false }
        // Same floor init applies to every page's bounds, so a pathologically tiny real page can't
        // produce a near-zero-size frame that breaks scale math elsewhere (thumbnail cropping,
        // widget positioning, etc.).
        let clampedBounds = CGRect(x: actualBounds.minX, y: actualBounds.minY, width: max(actualBounds.width, Self.smallestPageSide), height: max(actualBounds.height, Self.smallestPageSide))
        guard clampedBounds != pageBounds[pageIndex] else { return false }

        pageBounds[pageIndex] = clampedBounds
        var currentY = pageYOffsets[pageIndex]
        for i in pageIndex..<pageBounds.count {
            pageYOffsets[i] = currentY
            currentY += pageBounds[i].height + Self.pageSpacing
        }
        totalHeight = currentY
        return true
    }

    /// Thread-safe scoped page inspection using this core's context
    public func withPage<T>(pageIndex: Int, _ body: (FZPage) throws -> T) throws -> T {
        guard pageIndex >= 0 && pageIndex < pageCount else {
            throw PDFError.outOfBounds(pageIndex)
        }
        lock.lock()
        defer { lock.unlock() }
        
        var pagePtr: FZPage?
        var errorMsg: UnsafePointer<CChar>?
        let ret = mupdf_page_load(ctx, doc, Int32(pageIndex), &pagePtr, &errorMsg)
        guard ret == 0, let page = pagePtr else {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to load page"
            throw PDFError.pageLoadFailed(pageIndex, msg)
        }
        defer {
            mupdf_page_drop(ctx, page)
        }
        return try body(page)
    }

    /// Renders a specific rectangular sub-region of a page (in PDF points) into PNG data at the specified scale.
    public func renderPageRect(pageIndex: Int, rect: CGRect, scale: CGFloat = 2.0) -> Data? {
        lock.lock()
        defer { lock.unlock() }

        var pagePtr: FZPage?
        guard mupdf_page_load(ctx, doc, Int32(pageIndex), &pagePtr, nil) == 0, let page = pagePtr else {
            return nil
        }
        defer { mupdf_page_drop(ctx, page) }

        let scaleF = Float(scale)
        var pixmapPtr: FZPixmap?
        let ret = mupdf_render_page_rect(
            ctx, page, scaleF, scaleF,
            Float(rect.minX), Float(rect.minY), Float(rect.maxX), Float(rect.maxY),
            &pixmapPtr, nil
        )
        guard ret == 0, let pix = pixmapPtr else { return nil }
        defer { mupdf_pixmap_drop(ctx, pix) }

        let width = Int(mupdf_pixmap_width(pix))
        let height = Int(mupdf_pixmap_height(pix))
        guard width > 0, height > 0 else { return nil }

        let stride = Int(mupdf_pixmap_stride(pix))
        let n = Int(mupdf_pixmap_n(pix))
        guard let samples = mupdf_pixmap_samples(pix) else { return nil }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo: CGBitmapInfo = (n == 4) ? CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue) : CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue)

        guard let provider = CGDataProvider(data: Data(bytes: samples, count: stride * height) as CFData),
              let cgImage = CGImage(
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bitsPerPixel: n * 8,
                  bytesPerRow: stride,
                  space: colorSpace,
                  bitmapInfo: bitmapInfo,
                  provider: provider,
                  decode: nil,
                  shouldInterpolate: true,
                  intent: .defaultIntent
              ) else { return nil }

        let rep = NSBitmapImageRep(cgImage: cgImage)
        return rep.representation(using: .png, properties: [:])
    }
    
    /// Adds a text markup annotation (highlight, underline, or strikethrough) to a page across one or more text line quads
    public func addTextMarkup(pageIndex: Int, type: PDFAnnotationType, quads: [PDFQuad], red: Float, green: Float, blue: Float) throws {
        guard !quads.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }

        let markupType: Int32
        switch type {
        case .highlight: markupType = 0
        case .underline: markupType = 1
        case .strikeout: markupType = 2
        case .ink, .freeText, .callout, .stamp, .note, .cloud, .square, .circle, .line, .polygon, .polyline, .other, .measureLength, .measurePerimeter, .measureArea, .measureAngle, .measureCount: return
        }

        let fzQuads = quads.map { $0.toFZQuad() }
        var errorMsg: UnsafePointer<CChar>?
        let ret = fzQuads.withUnsafeBufferPointer { buf in
            mupdf_pdf_add_text_markup(ctx, doc, Int32(pageIndex), markupType, buf.baseAddress, Int32(buf.count), red, green, blue, &errorMsg)
        }
        if ret != 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to add text markup"
            throw PDFError.saveFailed(msg)
        }
    }

    /// Adds a highlight annotation to a page across one or more text line quads
    public func addHighlight(pageIndex: Int, quads: [PDFQuad], red: Float, green: Float, blue: Float) throws {
        try addTextMarkup(pageIndex: pageIndex, type: .highlight, quads: quads, red: red, green: green, blue: blue)
    }
    
    /// Single-quad highlight overload
    public func addHighlight(pageIndex: Int, quad: PDFQuad, red: Float, green: Float, blue: Float) throws {
        try addHighlight(pageIndex: pageIndex, quads: [quad], red: red, green: green, blue: blue)
    }

    /// Adds a freehand ink stroke annotation to a page
    public func addInkStroke(pageIndex: Int, points: [CGPoint], strokeWidth: CGFloat, red: Float, green: Float, blue: Float) throws {
        guard !points.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }

        let fzPoints = points.map { fz_point(x: Float($0.x), y: Float($0.y)) }
        var errorMsg: UnsafePointer<CChar>?
        let ret = fzPoints.withUnsafeBufferPointer { buf in
            mupdf_pdf_add_ink_stroke(ctx, doc, Int32(pageIndex), buf.baseAddress, Int32(buf.count), Float(strokeWidth), red, green, blue, &errorMsg)
        }
        if ret != 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to add ink stroke"
            throw PDFError.saveFailed(msg)
        }
    }

    /// Adds a FreeText (text box) annotation to a page
    public func addFreeText(pageIndex: Int, rect: CGRect, text: String, fontSize: CGFloat, red: Float, green: Float, blue: Float) throws {
        guard !text.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }

        var errorMsg: UnsafePointer<CChar>?
        let ret = text.withCString { cText in
            mupdf_pdf_add_free_text_annot(
                ctx,
                doc,
                Int32(pageIndex),
                Float(rect.origin.x),
                Float(rect.origin.y),
                Float(rect.origin.x + rect.width),
                Float(rect.origin.y + rect.height),
                cText,
                Float(fontSize),
                red,
                green,
                blue,
                &errorMsg
            )
        }
        if ret != 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to add free text annotation"
            throw PDFError.saveFailed(msg)
        }
    }

    /// Adds a technical leader-line callout annotation (/IT /FreeTextCallout) with an arrow pointer, knee elbow, and text note box.
    public func addCallout(
        pageIndex: Int,
        targetPoint: CGPoint,
        kneePoint: CGPoint,
        textBoxRect: CGRect,
        text: String,
        fontSize: CGFloat = 11.0,
        lineEnding: PDFLineEnding = .closedArrow,
        red: Float,
        green: Float,
        blue: Float
    ) throws {
        guard !text.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }

        var errorMsg: UnsafePointer<CChar>?
        let ret = text.withCString { cText in
            mupdf_pdf_add_callout_annot(
                ctx,
                doc,
                Int32(pageIndex),
                Float(targetPoint.x),
                Float(targetPoint.y),
                Float(kneePoint.x),
                Float(kneePoint.y),
                Float(textBoxRect.minX),
                Float(textBoxRect.minY),
                Float(textBoxRect.maxX),
                Float(textBoxRect.maxY),
                cText,
                Float(fontSize),
                lineEnding.rawValue,
                red,
                green,
                blue,
                &errorMsg
            )
        }
        if ret != 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to add callout annotation"
            throw PDFError.saveFailed(msg)
        }
    }

    /// Adds a revision cloud (a square annotation with a cloudy border, /BE << /S /C >>).
    public func addCloud(pageIndex: Int, rect: CGRect, intensity: CGFloat, red: Float, green: Float, blue: Float) throws {
        lock.lock()
        defer { lock.unlock() }
        var errorMsg: UnsafePointer<CChar>?
        let ret = mupdf_pdf_add_cloud_annot(
            ctx, doc, Int32(pageIndex),
            Float(rect.minX), Float(rect.minY), Float(rect.maxX), Float(rect.maxY),
            Float(intensity), red, green, blue, &errorMsg
        )
        if ret != 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to add revision cloud"
            throw PDFError.saveFailed(msg)
        }
    }

    /// Adds a revision cloud round the polygon `vertices` (a Polygon annotation, /BE << /S /C >>).
    public func addCloud(pageIndex: Int, vertices: [CGPoint], intensity: CGFloat, red: Float, green: Float, blue: Float) throws {
        lock.lock()
        defer { lock.unlock() }
        var errorMsg: UnsafePointer<CChar>?
        let points = vertices.map { fz_point(x: Float($0.x), y: Float($0.y)) }
        let ret = points.withUnsafeBufferPointer { buf in
            mupdf_pdf_add_cloud_polygon_annot(ctx, doc, Int32(pageIndex), buf.baseAddress, Int32(buf.count), Float(intensity), red, green, blue, &errorMsg)
        }
        if ret != 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to add revision cloud"
            throw PDFError.saveFailed(msg)
        }
    }

    /// Adds a rectangle or oval filling `rect`, or a line from `points[0]` to `points[1]` ending in
    /// `lineEnding`; `type` is `.square`, `.circle` or `.line`.
    public func addShape(pageIndex: Int, type: PDFAnnotationType, rect: CGRect, points: [CGPoint], strokeWidth: CGFloat, lineEnding: PDFLineEnding, red: Float, green: Float, blue: Float) throws {
        if type == .polygon || type == .polyline {
            let vertices = points.map { fz_point(x: Float($0.x), y: Float($0.y)) }
            lock.lock()
            defer { lock.unlock() }
            var errorMsg: UnsafePointer<CChar>?
            let ret = vertices.withUnsafeBufferPointer { buf in
                mupdf_pdf_add_poly_annot(ctx, doc, Int32(pageIndex), type == .polygon ? 1 : 0, buf.baseAddress, Int32(buf.count),
                                         Float(strokeWidth), lineEnding.rawValue, red, green, blue, &errorMsg)
            }
            if ret != 0 {
                throw PDFError.saveFailed(errorMsg != nil ? String(cString: errorMsg!) : "Failed to add \(type == .polygon ? "polygon" : "polyline")")
            }
            return
        }
        let kind: Int32
        let from: CGPoint
        let to: CGPoint
        switch type {
        case .square, .circle:
            kind = type == .square ? 0 : 1
            (from, to) = (CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY))
        case .line where points.count >= 2:
            kind = 2
            (from, to) = (points[0], points[1])
        default:
            throw PDFError.saveFailed("Not a shape")
        }
        lock.lock()
        defer { lock.unlock() }
        var errorMsg: UnsafePointer<CChar>?
        let ret = mupdf_pdf_add_shape_annot(
            ctx, doc, Int32(pageIndex), kind,
            Float(from.x), Float(from.y), Float(to.x), Float(to.y),
            Float(strokeWidth), lineEnding.rawValue, red, green, blue, &errorMsg
        )
        if ret != 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to add shape"
            throw PDFError.saveFailed(msg)
        }
    }

    /// Adds a sticky note (a Text annotation with a popup).
    public func addNote(pageIndex: Int, rect: CGRect, text: String, red: Float, green: Float, blue: Float) throws {
        lock.lock()
        defer { lock.unlock() }
        var errorMsg: UnsafePointer<CChar>?
        let ret = text.withCString { cText in
            mupdf_pdf_add_note_annot(
                ctx, doc, Int32(pageIndex),
                Float(rect.minX), Float(rect.minY), Float(rect.maxX), Float(rect.maxY),
                cText, red, green, blue, &errorMsg
            )
        }
        if ret != 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to add note"
            throw PDFError.saveFailed(msg)
        }
    }

    /// Records who made an annotation, and when if it doesn't say yet.
    public func setAnnotationAuthor(pageIndex: Int, objectNumber: Int, author: String) throws {
        lock.lock()
        defer { lock.unlock() }
        var errorMsg: UnsafePointer<CChar>?
        let ret = author.withCString {
            mupdf_pdf_set_annot_author(ctx, doc, Int32(pageIndex), Int32(objectNumber), $0, &errorMsg)
        }
        if ret < 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to set annotation author"
            throw PDFError.saveFailed(msg)
        }
    }

    /// Changes an annotation's comment (/Contents).
    public func setAnnotationComment(pageIndex: Int, objectNumber: Int, text: String) throws {
        lock.lock()
        defer { lock.unlock() }
        var errorMsg: UnsafePointer<CChar>?
        let ret = text.withCString {
            mupdf_pdf_set_annot_comment(ctx, doc, Int32(pageIndex), Int32(objectNumber), $0, &errorMsg)
        }
        if ret < 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to set annotation comment"
            throw PDFError.saveFailed(msg)
        }
    }

    /// Adds a reply to an annotation, or with `status` a review status.
    public func addAnnotationReply(pageIndex: Int, parentObjectNumber: Int, text: String, author: String, status: PDFReviewStatus? = nil) throws {
        lock.lock()
        defer { lock.unlock() }
        var errorMsg: UnsafePointer<CChar>?
        let ret = text.withCString { cText in
            author.withCString { cAuthor in
                func add(_ state: UnsafePointer<CChar>?, _ model: UnsafePointer<CChar>?) -> Int32 {
                    mupdf_pdf_add_annot_reply(ctx, doc, Int32(pageIndex), Int32(parentObjectNumber), cText, cAuthor, state, model, &errorMsg)
                }
                guard let status else { return add(nil, nil) }
                return status.rawValue.withCString { cState in
                    "Review".withCString { add(cState, $0) }
                }
            }
        }
        if ret != 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to add reply"
            throw PDFError.saveFailed(msg)
        }
    }

    /// Moves an annotation's author, creation date and replies to the object that replaces it.
    public func moveAnnotationThread(pageIndex: Int, from: Int, to: Int) throws {
        lock.lock()
        defer { lock.unlock() }
        var errorMsg: UnsafePointer<CChar>?
        if mupdf_pdf_move_annot_thread(ctx, doc, Int32(pageIndex), Int32(from), Int32(to), &errorMsg) != 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to move annotation replies"
            throw PDFError.saveFailed(msg)
        }
    }

    /// Everything on a page a reviewer would call an annotation, from this app or any other, with
    /// replies and statuses gathered under the annotation they belong to.
    public func annotationThreads(pageIndex: Int) -> [PDFAnnotationThread] {
        guard isPDF else { return [] }
        lock.lock()
        defer { lock.unlock() }
        var list: UnsafeMutablePointer<mupdf_review_annot>?
        var count: Int32 = 0
        guard mupdf_pdf_get_review_annots(ctx, doc, Int32(pageIndex), &list, &count, nil) == 0, let list else { return [] }
        defer { mupdf_pdf_free_review_annots(ctx, list, count) }
        let entries = UnsafeBufferPointer(start: list, count: Int(count)).map { raw -> PDFAnnotationComment in
            var raw = raw
            let subtype = withUnsafeBytes(of: &raw.subtype) { String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self) }
            return PDFAnnotationComment(
                objectNumber: Int(raw.objnum),
                parentObjectNumber: raw.parent_objnum > 0 ? Int(raw.parent_objnum) : nil,
                pageIndex: pageIndex,
                rect: CGRect(x: CGFloat(raw.x0), y: CGFloat(raw.y0), width: CGFloat(raw.x1 - raw.x0), height: CGFloat(raw.y1 - raw.y0)),
                color: AnnotationColor.nearest(red: raw.r, green: raw.g, blue: raw.b),
                subtype: subtype,
                isCallout: raw.is_callout != 0,
                isCloud: raw.is_cloud != 0,
                author: String(cString: raw.author),
                text: String(cString: raw.contents),
                created: raw.created > 0 ? Date(timeIntervalSince1970: TimeInterval(raw.created)) : nil,
                modified: raw.modified > 0 ? Date(timeIntervalSince1970: TimeInterval(raw.modified)) : nil,
                state: String(cString: raw.state),
                stateModel: String(cString: raw.state_model),
                layerObjectNumber: raw.layer > 0 ? Int(raw.layer) : nil,
                isOnHiddenLayer: raw.hidden != 0
            )
        }
        return PDFAnnotationThread.threads(from: entries)
    }

    /// Permanently redacts all content covered by the given rectangles on `pageIndex`, including
    /// annotations and form fields that touch them (their comments and values can repeat the text).
    /// The first redaction also removes the document's metadata, attachments and other data outside
    /// its pages, which can repeat the text too; see `mupdf_pdf_strip_document_data`. Bookmarks stay,
    /// with the redacted words replaced in their titles.
    /// - Parameters:
    ///   - mode: 1 = Blackout Region (burns black boxes, scrubs line art and images),
    ///           2 = Whiteout Region (burns white boxes, scrubs line art and images),
    ///           0 = Text Only (excises text, leaves surrounding line art and images intact).
    ///   - redactedText: Text known to be under `rects` that the page's own text may not have,
    ///     such as a match found by OCR.
    public func applyRedactions(pageIndex: Int, rects: [CGRect], mode: Int32 = 1, redactedText: [String] = []) throws {
        guard !rects.isEmpty else { return }
        // Read before the text is removed, and before taking the lock, which this also takes.
        let words = redactedWords(pageIndex: pageIndex, rects: rects, redactedText: redactedText)
        lock.lock()
        defer { lock.unlock() }

        if !hasStrippedDocumentData {
            var stripError: UnsafePointer<CChar>?
            if mupdf_pdf_strip_document_data(ctx, doc, &stripError) != 0 {
                let msg = stripError != nil ? String(cString: stripError!) : "Failed to remove document data"
                throw PDFError.saveFailed(msg)
            }
            hasStrippedDocumentData = true
        }
        try redactOutlineTitles(words: words)

        let fzRects = rects.map { r in
            fz_rect(
                x0: Float(r.minX),
                y0: Float(r.minY),
                x1: Float(r.maxX),
                y1: Float(r.maxY)
            )
        }

        var errorMsg: UnsafePointer<CChar>?
        let ret = fzRects.withUnsafeBufferPointer { buf in
            mupdf_page_apply_redaction_rects(
                ctx,
                doc,
                Int32(pageIndex),
                buf.baseAddress,
                Int32(buf.count),
                mode,
                &errorMsg
            )
        }
        if ret != 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to apply redactions"
            throw PDFError.saveFailed(msg)
        }
    }

    /// What replaces a redacted word in a bookmark's title.
    static let redactedTitlePlaceholder = "[Redacted]"

    /// `title` with every whole-word occurrence of `words` replaced, ignoring case.
    static func redactedTitle(_ title: String, words: Set<String>) -> String {
        guard !words.isEmpty else { return title }
        // Longest first, so a word that starts with another is replaced whole.
        let alternatives = words.sorted { $0.count > $1.count }.map(NSRegularExpression.escapedPattern(for:))
        let pattern = "(?<![\\p{L}\\p{N}])(?:" + alternatives.joined(separator: "|") + ")(?![\\p{L}\\p{N}])"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return redactedTitlePlaceholder
        }
        let range = NSRange(title.startIndex..., in: title)
        let template = NSRegularExpression.escapedTemplate(for: redactedTitlePlaceholder)
        return regex.stringByReplacingMatches(in: title, range: range, withTemplate: template)
    }

    /// The words under `rects`, whole even if a region only crosses part of one, plus those of
    /// `redactedText`. Words rather than the phrase, because a bookmark may read "Smith, John"
    /// where the page reads "John Smith".
    private func redactedWords(pageIndex: Int, rects: [CGRect], redactedText: [String]) -> Set<String> {
        let trimmed = CharacterSet.punctuationCharacters.union(.symbols)
        var words = Set(redactedText.flatMap { $0.split(whereSeparator: \.isWhitespace) }
            .map { $0.trimmingCharacters(in: trimmed) })
        // With what's cropped off, where Find & Redact also finds text.
        let page = loadUncroppedStructuredPage(for: pageIndex) ?? loadStructuredPage(for: pageIndex)
        for line in page?.allLines ?? [] {
            var word = ""
            var isRedacted = false
            for character in line.characters + [nil] {
                if let character, !character.char.isWhitespace {
                    word.append(character.char)
                    let box = character.quad.boundingRect
                    isRedacted = isRedacted || rects.contains { $0.contains(CGPoint(x: box.midX, y: box.midY)) }
                    continue
                }
                if isRedacted { words.insert(word.trimmingCharacters(in: trimmed)) }
                word = ""
                isRedacted = false
            }
        }
        words.remove("")
        return words
    }

    /// Call with `lock` held.
    private func redactOutlineTitles(words: Set<String>) throws {
        func titles(_ nodes: [PDFOutlineNode]) -> [String] {
            nodes.flatMap { [$0.title] + titles($0.children) }
        }
        var renamed = false
        for title in Set(titles(outline)) {
            let newTitle = Self.redactedTitle(title, words: words)
            guard newTitle != title else { continue }
            var errorMsg: UnsafePointer<CChar>?
            if mupdf_pdf_rename_outline_items(ctx, doc, title, newTitle, &errorMsg) != 0 {
                let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to edit bookmarks"
                throw PDFError.saveFailed(msg)
            }
            renamed = true
        }
        guard renamed else { return }
        var outlinePtr: FZOutline?
        if mupdf_document_load_outline(ctx, doc, &outlinePtr, nil) == 0, let out = outlinePtr {
            outline = PDFDocumentCore.parseOutline(out)
            mupdf_outline_drop(ctx, out)
        } else {
            outline = []
        }
    }

    public func applyRedactions(pageIndex: Int, rects: [CGRect], blackBoxes: Bool) throws {
        try applyRedactions(pageIndex: pageIndex, rects: rects, mode: blackBoxes ? 1 : 2)
    }

    // MARK: - Engineering Measurement & Takeoff Annotations

    public func addLineDimension(
        pageIndex: Int,
        startPoint: CGPoint,
        endPoint: CGPoint,
        leaderOffset: CGFloat = 0.0,
        text: String,
        red: Float,
        green: Float,
        blue: Float,
        strokeWidth: CGFloat = 0
    ) throws {
        guard !text.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }

        var errorMsg: UnsafePointer<CChar>?
        let ret = text.withCString { cText in
            mupdf_pdf_add_line_dimension_annot(
                ctx,
                doc,
                Int32(pageIndex),
                Float(startPoint.x),
                Float(startPoint.y),
                Float(endPoint.x),
                Float(endPoint.y),
                Float(leaderOffset),
                cText,
                red,
                green,
                blue,
                Float(strokeWidth),
                &errorMsg
            )
        }
        if ret != 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to add line dimension annotation"
            throw PDFError.saveFailed(msg)
        }
    }

    public func addPolylineDimension(
        pageIndex: Int,
        vertices: [CGPoint],
        text: String,
        red: Float,
        green: Float,
        blue: Float,
        strokeWidth: CGFloat = 0
    ) throws {
        guard !text.isEmpty, vertices.count >= 2 else { return }
        lock.lock()
        defer { lock.unlock() }

        let fzPts = vertices.map { fz_point(x: Float($0.x), y: Float($0.y)) }
        var errorMsg: UnsafePointer<CChar>?
        let ret = fzPts.withUnsafeBufferPointer { buf in
            text.withCString { cText in
                mupdf_pdf_add_polyline_dimension_annot(
                    ctx,
                    doc,
                    Int32(pageIndex),
                    buf.baseAddress,
                    Int32(buf.count),
                    cText,
                    red,
                    green,
                    blue,
                    Float(strokeWidth),
                    &errorMsg
                )
            }
        }
        if ret != 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to add polyline dimension annotation"
            throw PDFError.saveFailed(msg)
        }
    }

    public func addPolygonDimension(
        pageIndex: Int,
        vertices: [CGPoint],
        text: String,
        red: Float,
        green: Float,
        blue: Float,
        fillAlpha: Float = 0.22,
        strokeWidth: CGFloat = 0
    ) throws {
        guard !text.isEmpty, vertices.count >= 3 else { return }
        lock.lock()
        defer { lock.unlock() }

        let fzPts = vertices.map { fz_point(x: Float($0.x), y: Float($0.y)) }
        var errorMsg: UnsafePointer<CChar>?
        let ret = fzPts.withUnsafeBufferPointer { buf in
            text.withCString { cText in
                mupdf_pdf_add_polygon_dimension_annot(
                    ctx,
                    doc,
                    Int32(pageIndex),
                    buf.baseAddress,
                    Int32(buf.count),
                    cText,
                    red,
                    green,
                    blue,
                    fillAlpha,
                    Float(strokeWidth),
                    &errorMsg
                )
            }
        }
        if ret != 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to add polygon dimension annotation"
            throw PDFError.saveFailed(msg)
        }
    }

    /// Writes an angle measurement (rays `points[0]` and `points[2]` meeting at apex `points[1]`)
    /// as a PolyLine annotation labelled with `text`.
    /// A Count tool marker at `center` (page space) in `group`, such as "Outlets".
    public func addCountMarker(pageIndex: Int, center: CGPoint, group: String, red: Float, green: Float, blue: Float) throws {
        let name = group.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Count" : group
        lock.lock()
        defer { lock.unlock() }
        var errorMsg: UnsafePointer<CChar>?
        let ret = name.withCString { cName in
            mupdf_pdf_add_count_annot(ctx, doc, Int32(pageIndex), Float(center.x), Float(center.y),
                                      Float(PDFAnnotation.countMarkerRadius), cName, red, green, blue, &errorMsg)
        }
        if ret != 0 {
            throw PDFError.saveFailed(errorMsg != nil ? String(cString: errorMsg!) : "Failed to add count marker")
        }
    }

    public func addAngleMeasurement(
        pageIndex: Int,
        points: [CGPoint],
        text: String,
        red: Float,
        green: Float,
        blue: Float,
        strokeWidth: CGFloat = 0
    ) throws {
        guard !text.isEmpty, points.count == 3 else { return }
        lock.lock()
        defer { lock.unlock() }

        let fzPts = points.map { fz_point(x: Float($0.x), y: Float($0.y)) }
        var errorMsg: UnsafePointer<CChar>?
        let ret = fzPts.withUnsafeBufferPointer { buf in
            text.withCString { cText in
                mupdf_pdf_add_angle_annot(
                    ctx,
                    doc,
                    Int32(pageIndex),
                    buf.baseAddress,
                    Int32(buf.count),
                    cText,
                    red,
                    green,
                    blue,
                    Float(strokeWidth),
                    &errorMsg
                )
            }
        }
        if ret != 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to add angle annotation"
            throw PDFError.saveFailed(msg)
        }
    }

    // MARK: - Layers

    /// The layers to list, as the document lists them, or each layer in turn when it gives no
    /// list. Empty when it has no layers.
    public func layers() -> [PDFLayer] {
        guard isPDF else { return [] }
        lock.lock()
        defer { lock.unlock() }
        let layerCount = Int(mupdf_pdf_count_layers(ctx, doc))
        guard layerCount > 0 else { return [] }
        var text = [CChar](repeating: 0, count: 512)
        func string() -> String {
            let bytes = text.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
            return String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let entryCount = Int(mupdf_pdf_count_layer_ui(ctx, doc))
        if entryCount > 0 {
            return (0..<entryCount).compactMap { index in
                var entry = mupdf_layer_ui_entry()
                guard mupdf_pdf_layer_ui_entry(ctx, doc, Int32(chosenLayerConfiguration), Int32(index), &entry, &text, Int32(text.count)) == 0 else { return nil }
                let kind: PDFLayer.Kind = entry.type == 2 ? .radio : entry.type == 1 ? .checkbox : .heading
                return PDFLayer(id: index, name: string(), depth: Int(entry.depth), kind: kind,
                                isVisible: entry.selected != 0, isLocked: entry.locked != 0,
                                objectNumber: entry.object_number > 0 ? Int(entry.object_number) : nil)
            }
        }
        var states = [Int32](repeating: 1, count: layerCount)
        _ = mupdf_pdf_get_layer_states(ctx, doc, &states, Int32(layerCount))
        // In the document's order where it can be found, as other readers list them.
        let positions = (0..<layerCount).map { Int(mupdf_pdf_layer_at_position(ctx, doc, Int32($0))) }
        let order = Set(positions).count == layerCount && positions.allSatisfy { $0 >= 0 } ? positions : Array(0..<layerCount)
        return order.map { index in
            _ = mupdf_pdf_layer_name(ctx, doc, Int32(index), &text, Int32(text.count))
            let number = Int(mupdf_pdf_layer_object_number(ctx, doc, Int32(index)))
            return PDFLayer(id: index, name: string(), depth: 0, kind: .checkbox,
                            isVisible: states[index] != 0, isLocked: false,
                            objectNumber: number > 0 ? number : nil)
        }
    }

    /// Which layers are shown, and the configuration chosen, to give the other copies of the file
    /// that draw it or read its text (see `PDFRenderActor.setLayerStates`). Empty without layers.
    public func layerStates() -> PDFLayerStates {
        guard isPDF else { return PDFLayerStates() }
        lock.lock()
        defer { lock.unlock() }
        return PDFLayerStates(configuration: chosenLayerConfiguration, states: rawLayerStates())
    }

    /// Under `lock`.
    private func rawLayerStates() -> [Int32] {
        let count = Int(mupdf_pdf_count_layers(ctx, doc))
        guard count > 0 else { return [] }
        var states = [Int32](repeating: 1, count: count)
        guard mupdf_pdf_get_layer_states(ctx, doc, &states, Int32(count)) == 0 else { return [] }
        return states
    }

    /// Whether the layers are shown as the file opens them, so text read from them is what any
    /// other copy of the file would read.
    public func layersAreShownAsTheFileSays() -> Bool {
        guard isPDF else { return true }
        lock.lock()
        defer { lock.unlock() }
        let states = rawLayerStates()
        guard !states.isEmpty else { return true }
        guard chosenLayerConfiguration == -1 else { return false }
        var defaults = [Int32](repeating: 1, count: states.count)
        guard mupdf_pdf_default_layer_states(ctx, doc, &defaults, Int32(states.count)) == 0 else { return false }
        return defaults.map { $0 != 0 } == states.map { $0 != 0 }
    }

    // MARK: Layer configurations

    /// The ways the document offers its layers to be shown: its default, then the alternatives it
    /// lists. Empty when it offers no alternatives, or has no layers.
    public func layerConfigurations() -> [PDFLayerConfiguration] {
        guard isPDF else { return [] }
        lock.lock()
        defer { lock.unlock() }
        let count = Int(mupdf_pdf_count_layer_configs(ctx, doc))
        guard count > 0 else { return [] }
        var text = [CChar](repeating: 0, count: 512)
        return (-1..<count).map { id in
            if mupdf_pdf_layer_config_name(ctx, doc, Int32(id), &text, Int32(text.count)) != 0 { text[0] = 0 }
            let bytes = text.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
            let name = String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            return PDFLayerConfiguration(id: id, name: name)
        }
    }

    /// The configuration chosen with `chooseLayerConfiguration`, -1 for the default.
    public var layerConfiguration: Int {
        lock.lock()
        defer { lock.unlock() }
        return chosenLayerConfiguration
    }

    /// Shows and hides layers as a configuration says, and lists them as it does. Like showing and
    /// hiding layers, only this copy of the file changes, and nothing is saved.
    public func chooseLayerConfiguration(_ id: Int) throws {
        guard isPDF else { return }
        lock.lock()
        defer { lock.unlock() }
        var errorMsg: UnsafePointer<CChar>?
        guard mupdf_pdf_select_layer_config(ctx, doc, Int32(id), nil, 0, &errorMsg) == 0 else {
            throw PDFError.operationFailed(errorMsg.map { String(cString: $0) } ?? "Failed to choose the layer configuration")
        }
        chosenLayerConfiguration = id
    }

    /// After the list of layers changed, which takes MuPDF back to the default configuration:
    /// chooses the one that was chosen again, keeping the layers as they're shown. Under `lock`.
    private func keepChosenLayerConfiguration() {
        guard chosenLayerConfiguration != -1 else { return }
        let states = rawLayerStates()
        let configs = Int(mupdf_pdf_count_layer_configs(ctx, doc))
        if chosenLayerConfiguration < configs,
           mupdf_pdf_select_layer_config(ctx, doc, Int32(chosenLayerConfiguration), states, Int32(states.count), nil) == 0 {
            return
        }
        chosenLayerConfiguration = -1
    }

    /// Shows or hides the layer `layers()` listed with this id. Only this copy of the file changes,
    /// and nothing is saved.
    public func toggleLayer(id: Int) throws {
        guard isPDF else { return }
        lock.lock()
        defer { lock.unlock() }
        if mupdf_pdf_count_layer_ui(ctx, doc) > 0 {
            var errorMsg: UnsafePointer<CChar>?
            guard mupdf_pdf_toggle_layer_ui(ctx, doc, Int32(id), &errorMsg) == 0 else {
                throw PDFError.operationFailed(errorMsg.map { String(cString: $0) } ?? "Failed to change layer")
            }
            return
        }
        let count = Int(mupdf_pdf_count_layers(ctx, doc))
        guard id >= 0, id < count else { throw PDFError.operationFailed("No such layer") }
        var states = [Int32](repeating: 1, count: count)
        guard mupdf_pdf_get_layer_states(ctx, doc, &states, Int32(count)) == 0 else {
            throw PDFError.operationFailed("Failed to read layers")
        }
        states[id] = states[id] == 0 ? 1 : 0
        guard mupdf_pdf_set_layer_states(ctx, doc, states, Int32(count)) == 0 else {
            throw PDFError.operationFailed("Failed to change layer")
        }
    }

    /// Whether each layer is shown, by object number: every layer, including any the document
    /// doesn't list, for telling whether an annotation on it is shown.
    public func layerVisibility() -> [Int: Bool] {
        guard isPDF else { return [:] }
        lock.lock()
        defer { lock.unlock() }
        let count = Int(mupdf_pdf_count_layers(ctx, doc))
        guard count > 0 else { return [:] }
        var states = [Int32](repeating: 1, count: count)
        guard mupdf_pdf_get_layer_states(ctx, doc, &states, Int32(count)) == 0 else { return [:] }
        var visibility: [Int: Bool] = [:]
        for index in 0..<count {
            let number = Int(mupdf_pdf_layer_object_number(ctx, doc, Int32(index)))
            if number > 0 { visibility[number] = states[index] != 0 }
        }
        return visibility
    }

    /// Adds a shown layer named `name` after the others, and returns its object number. This
    /// changes the file, unlike showing and hiding layers; the other copies of it see the new
    /// layer once they open it again.
    public func addLayer(named name: String) throws -> Int {
        guard isPDF else { throw PDFError.operationFailed("Only a PDF can have layers") }
        lock.lock()
        defer { lock.unlock() }
        var number: Int32 = 0
        var errorMsg: UnsafePointer<CChar>?
        defer { keepChosenLayerConfiguration() }
        guard mupdf_pdf_add_layer(ctx, doc, name, &number, &errorMsg) == 0, number > 0 else {
            throw PDFError.operationFailed(errorMsg.map { String(cString: $0) } ?? "Failed to add layer")
        }
        return Int(number)
    }

    /// Renames the layer with this object number. This changes the file.
    public func renameLayer(objectNumber: Int, to name: String) throws {
        guard isPDF else { return }
        lock.lock()
        defer { lock.unlock() }
        var errorMsg: UnsafePointer<CChar>?
        defer { keepChosenLayerConfiguration() }
        guard mupdf_pdf_rename_layer(ctx, doc, Int32(objectNumber), name, &errorMsg) == 0 else {
            throw PDFError.operationFailed(errorMsg.map { String(cString: $0) } ?? "Failed to rename layer")
        }
    }

    /// Whether the drawing itself is on the layer, not just annotations: then deleting it would
    /// leave that content always shown. True if it can't be told.
    public func layerHoldsPageContent(objectNumber: Int) -> Bool {
        guard isPDF else { return true }
        lock.lock()
        defer { lock.unlock() }
        return mupdf_pdf_layer_holds_content(ctx, doc, Int32(objectNumber)) != 0
    }

    /// The annotations on a layer, by page and object number.
    public func annotationsOnLayer(objectNumber: Int) -> [(pageIndex: Int, objectNumber: Int)] {
        guard isPDF else { return [] }
        lock.lock()
        defer { lock.unlock() }
        let count = Int(mupdf_pdf_annots_on_layer(ctx, doc, Int32(objectNumber), nil, 0))
        guard count > 0 else { return [] }
        var pairs = [Int32](repeating: 0, count: 2 * count)
        let found = Int(mupdf_pdf_annots_on_layer(ctx, doc, Int32(objectNumber), &pairs, Int32(count)))
        return (0..<min(found, count)).map { (Int(pairs[2 * $0]), Int(pairs[2 * $0 + 1])) }
    }

    /// Takes a layer out of the document. Take the annotations off it first.
    public func removeLayer(objectNumber: Int) throws {
        guard isPDF else { return }
        lock.lock()
        defer { lock.unlock() }
        var errorMsg: UnsafePointer<CChar>?
        defer { keepChosenLayerConfiguration() }
        guard mupdf_pdf_remove_layer(ctx, doc, Int32(objectNumber), &errorMsg) == 0 else {
            throw PDFError.operationFailed(errorMsg.map { String(cString: $0) } ?? "Failed to delete layer")
        }
    }

    /// The document's list of layers as it is now, to put back for Undo.
    public final class LayerConfiguration: @unchecked Sendable {
        fileprivate let pointer: OpaquePointer
        fileprivate weak var owner: PDFDocumentCore?
        fileprivate init(pointer: OpaquePointer, owner: PDFDocumentCore) {
            self.pointer = pointer
            self.owner = owner
        }
        deinit {
            owner?.dropLayerConfiguration(pointer)
        }
    }

    public func copyLayerConfiguration() -> LayerConfiguration? {
        guard isPDF else { return nil }
        lock.lock()
        defer { lock.unlock() }
        return mupdf_pdf_copy_layer_config(ctx, doc).map { LayerConfiguration(pointer: $0, owner: self) }
    }

    public func restoreLayerConfiguration(_ configuration: LayerConfiguration) throws {
        guard configuration.owner === self else { return }
        lock.lock()
        defer { lock.unlock() }
        var errorMsg: UnsafePointer<CChar>?
        defer { keepChosenLayerConfiguration() }
        guard mupdf_pdf_restore_layer_config(ctx, doc, configuration.pointer, &errorMsg) == 0 else {
            throw PDFError.operationFailed(errorMsg.map { String(cString: $0) } ?? "Failed to put the layers back")
        }
    }

    fileprivate func dropLayerConfiguration(_ pointer: OpaquePointer) {
        lock.lock()
        defer { lock.unlock() }
        mupdf_pdf_drop_layer_config(ctx, pointer)
    }

    /// The object number of the layer an annotation is on, or nil.
    public func annotationLayer(pageIndex: Int, objectNumber: Int) -> Int? {
        guard isPDF else { return nil }
        lock.lock()
        defer { lock.unlock() }
        var layer: Int32 = 0
        guard mupdf_pdf_annot_layer(ctx, doc, Int32(pageIndex), Int32(objectNumber), &layer, nil) == 0, layer > 0 else { return nil }
        return Int(layer)
    }

    /// Puts an annotation on the layer with this object number, or on none.
    public func setAnnotationLayer(pageIndex: Int, objectNumber: Int, layer: Int?) throws {
        guard isPDF else { return }
        lock.lock()
        defer { lock.unlock() }
        var errorMsg: UnsafePointer<CChar>?
        guard mupdf_pdf_set_annot_layer(ctx, doc, Int32(pageIndex), Int32(objectNumber), Int32(layer ?? 0), &errorMsg) == 0 else {
            throw PDFError.operationFailed(errorMsg.map { String(cString: $0) } ?? "Failed to change the annotation's layer")
        }
    }

    /// Shows and hides layers as `states` says (from another copy's `layerStates`).
    public func setLayerStates(_ states: PDFLayerStates) {
        guard isPDF, !states.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        if states.apply(ctx: ctx, doc: doc) {
            chosenLayerConfiguration = states.configuration
        }
    }

    /// The drawing scale stored on pageIndex, if any.
    public func loadPageScale(pageIndex: Int) -> PDFScaleConfiguration? {
        guard isPDF, pageIndex >= 0, pageIndex < pageCount else { return nil }
        lock.lock()
        defer { lock.unlock() }

        var ratio = [CChar](repeating: 0, count: 128)
        var unit = [CChar](repeating: 0, count: 32)
        var ptsPerUnit: Float = 0
        var found: Int32 = 0
        var errorMsg: UnsafePointer<CChar>?
        let ret = mupdf_pdf_get_page_scale(ctx, doc, Int32(pageIndex), &ratio, ratio.count, &unit, unit.count, &ptsPerUnit, &found, &errorMsg)
        guard ret == 0, found != 0, ptsPerUnit > 0 else { return nil }
        return PDFScaleConfiguration.restored(
            ratioString: String(nullTerminated: ratio),
            unitSymbol: String(nullTerminated: unit),
            pointsPerUnit: Double(ptsPerUnit)
        )
    }

    public func setPageScale(
        pageIndex: Int,
        ratioString: String,
        unitString: String,
        pointsPerUnit: Double
    ) throws {
        guard !ratioString.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }

        var errorMsg: UnsafePointer<CChar>?
        let ret = ratioString.withCString { cRatio in
            unitString.withCString { cUnit in
                mupdf_pdf_set_page_scale(
                    ctx,
                    doc,
                    Int32(pageIndex),
                    cRatio,
                    cUnit,
                    Float(pointsPerUnit),
                    &errorMsg
                )
            }
        }
        if ret != 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to set page scale"
            throw PDFError.saveFailed(msg)
        }
    }

    /// Extracts plain text from the specified page.
    public func extractText(pageIndex: Int) -> String? {
        lock.lock()
        defer { lock.unlock() }

        var pagePtr: FZPage?
        guard mupdf_page_load(ctx, doc, Int32(pageIndex), &pagePtr, nil) == 0, let page = pagePtr else {
            return nil
        }
        defer { mupdf_page_drop(ctx, page) }

        var stextPtr: FZStextPage?
        guard mupdf_stext_page_load(ctx, page, &stextPtr, nil) == 0, let stext = stextPtr else {
            return nil
        }
        defer { mupdf_stext_page_drop(ctx, stext) }

        guard let cText = mupdf_stext_page_text(ctx, stext) else { return nil }
        let text = String(cString: cText)
        mupdf_free(ctx, cText)
        return text
    }

    /// Checks whether `pageIndex` is a scanned page (i.e. containing 0 extractable structured text characters).
    public func isScannedPage(pageIndex: Int) -> Bool {
        guard let text = extractText(pageIndex: pageIndex) else { return true }
        return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Whether the page may have text nothing has read: see `PageScan`.
    func pageScan(pageIndex: Int) -> PageScan {
        let scan = try? withPage(pageIndex: pageIndex) { page -> PageScan? in
            var stextPtr: FZStextPage?
            guard mupdf_stext_page_load(ctx, page, &stextPtr, nil) == 0, let stext = stextPtr else { return nil }
            defer { mupdf_stext_page_drop(ctx, stext) }
            var bounds = fz_rect()
            mupdf_page_bounds(ctx, page, &bounds, nil)
            return PageScan(stext: stext, bounds: bounds)
        }
        return (scan ?? nil) ?? .whole
    }

    /// Deletes any user annotation (highlight, underline, strikethrough, ink, free text, or callout)
    /// located near a point on a page. Returns true if an annotation was found and removed.
    @discardableResult
    public func deleteAnnotation(pageIndex: Int, at pagePoint: CGPoint) throws -> Bool {
        lock.lock()
        defer { lock.unlock() }

        var errorMsg: UnsafePointer<CChar>?
        let ret = mupdf_pdf_delete_annot_near_point(ctx, doc, Int32(pageIndex), Float(pagePoint.x), Float(pagePoint.y), &errorMsg)
        if ret < 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to delete annotation"
            throw PDFError.saveFailed(msg)
        }
        return ret == 1
    }

    /// Measurement annotations stored on pageIndex, recomputed from stored geometry. With
    /// `shownOnly`, not ones on hidden layers.
    public func measurementAnnotations(pageIndex: Int, shownOnly: Bool = false) -> [PDFAnnotation] {
        guard isPDF else { return [] }
        lock.lock()
        defer { lock.unlock() }
        var total: Int32 = 0
        guard mupdf_pdf_get_measurement_annots(ctx, doc, Int32(pageIndex), nil, 0, &total, nil) == 0, total > 0 else {
            return []
        }
        var buffer = [mupdf_measurement_annot](repeating: mupdf_measurement_annot(), count: Int(total))
        var filled: Int32 = 0
        let ret = buffer.withUnsafeMutableBufferPointer {
            mupdf_pdf_get_measurement_annots(ctx, doc, Int32(pageIndex), $0.baseAddress, total, &filled, nil)
        }
        guard ret == 0 else { return [] }
        return buffer.prefix(Int(min(filled, total))).compactMap { m -> PDFAnnotation? in
            var raw = m
            if shownOnly && raw.hidden != 0 { return nil }
            let n = Int(raw.n_points)
            let points: [CGPoint] = withUnsafeBytes(of: &raw.xy) { bytes in
                let xy = bytes.bindMemory(to: Float.self)
                return (0..<n).map { CGPoint(x: CGFloat(xy[2 * $0]), y: CGFloat(xy[2 * $0 + 1])) }
            }
            let text: String = withUnsafeBytes(of: &raw.text) { bytes in
                String(decoding: bytes.prefix(while: { $0 != 0 }), as: UTF8.self)
            }
            let type: PDFAnnotationType
            let value: Double
            switch raw.kind {
            case 1:
                guard points.count >= 2 else { return nil }
                type = .measureLength
                value = Double(hypot(points[1].x - points[0].x, points[1].y - points[0].y))
            case 2:
                guard points.count >= 2 else { return nil }
                type = .measurePerimeter
                value = zip(points, points.dropFirst()).reduce(0.0) { $0 + Double(hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y)) }
            case 3:
                guard points.count >= 3 else { return nil }
                type = .measureArea
                value = PDFMeasurementGeometry.shoelaceArea(points: points)
            case 4:
                guard points.count >= 3 else { return nil }
                type = .measureAngle
                value = PDFMeasurementGeometry.angleDegrees(r1: points[0], apex: points[1], r2: points[2])
            case 5:
                guard points.count == 1 else { return nil }
                type = .measureCount
                value = 1
            default:
                return nil
            }
            // Drawn as a shape here, and still that shape: valued as it.
            var shape: MeasuredShape?
            var measuredValue = value
            if raw.shape > 0, raw.shape <= 3 {
                let kind: MeasuredShape.Kind = raw.shape == 1 ? .rectangle : raw.shape == 2 ? .circle : .arc
                let n = Int(raw.n_shape_points)
                let defining: [CGPoint] = withUnsafeBytes(of: &raw.shape_xy) { bytes in
                    let xy = bytes.bindMemory(to: Float.self)
                    return (0..<n).map { CGPoint(x: CGFloat(xy[2 * $0]), y: CGFloat(xy[2 * $0 + 1])) }
                }
                if let candidate = MeasuredShape(kind: kind, points: defining), candidate.measurementType == type, candidate.matches(points) {
                    shape = candidate
                    measuredValue = candidate.value
                }
            }
            var annot = PDFAnnotation(
                pageIndex: pageIndex,
                type: type,
                strokeWidth: raw.stroke_width > 0 ? CGFloat(raw.stroke_width) : 1.5,
                color: AnnotationColor.nearest(red: raw.r, green: raw.g, blue: raw.b),
                text: text,
                measurementPoints: points,
                measurementValue: measuredValue,
                measurementText: text,
                leaderOffset: CGFloat(raw.leader)
            )
            annot.documentObjectNumber = Int(raw.objnum)
            annot.layerObjectNumber = raw.layer > 0 ? Int(raw.layer) : nil
            annot.measuredShape = shape
            return annot
        }
    }

    /// Records the shape a measurement (PDF object `objectNumber`) was drawn as, or with nil
    /// takes it off.
    public func setMeasurementShape(pageIndex: Int, objectNumber: Int, shape: MeasuredShape?) throws {
        guard isPDF else { return }
        lock.lock()
        defer { lock.unlock() }
        var error: UnsafePointer<CChar>?
        let points = (shape?.points ?? []).map { fz_point(x: Float($0.x), y: Float($0.y)) }
        let ret = points.withUnsafeBufferPointer {
            mupdf_pdf_set_measurement_shape(ctx, doc, Int32(pageIndex), Int32(objectNumber), shape?.kind.rawValue,
                                            $0.baseAddress, Int32($0.count), &error)
        }
        guard ret == 0 else { throw PDFError.saveFailed(error.map { String(cString: $0) } ?? "The measurement's shape couldn't be saved") }
    }

    /// Object number of the most recently added annotation on a page (see
    /// mupdf_pdf_last_annot_objnum), or nil if the page has none.
    public func lastAnnotationObjectNumber(pageIndex: Int) -> Int? {
        guard isPDF else { return nil }
        lock.lock()
        defer { lock.unlock() }
        var objnum: Int32 = 0
        guard mupdf_pdf_last_annot_objnum(ctx, doc, Int32(pageIndex), &objnum, nil) == 0, objnum > 0 else { return nil }
        return Int(objnum)
    }

    /// Deletes the annotation stored as PDF object `objectNumber` on a page. Returns false if no
    /// annotation on that page has that object number.
    @discardableResult
    public func deleteAnnotation(pageIndex: Int, objectNumber: Int) throws -> Bool {
        lock.lock()
        defer { lock.unlock() }
        var errorMsg: UnsafePointer<CChar>?
        let ret = mupdf_pdf_delete_annot_by_objnum(ctx, doc, Int32(pageIndex), Int32(objectNumber), &errorMsg)
        if ret < 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to delete annotation"
            throw PDFError.saveFailed(msg)
        }
        return ret == 1
    }

    // MARK: - Undo and editing annotations from the file

    /// What the canvas needs to select, move and restyle an annotation, in page space.
    public struct AnnotationDescription: Sendable, Equatable {
        public let subtype: String
        public let rect: CGRect
        /// Where it's drawn, which can be larger than `rect`.
        public let bounds: CGRect
        public let color: AnnotationColor?
        public let borderWidth: CGFloat
        public let isCloud: Bool
        public let isMeasurement: Bool
        public let lineEnding: PDFLineEnding?
        /// A line's ends, or a polygon's corners.
        public let points: [CGPoint]
        /// The object number of the layer it's on, or nil.
        public var layer: Int? = nil
    }

    private func holding() -> FZDocument? {
        if holdingDocument == nil {
            holdingDocument = mupdf_pdf_new_holding_document(ctx)
        }
        return holdingDocument
    }

    private func check(_ ret: Int32, _ errorMsg: UnsafePointer<CChar>?, _ what: String) throws {
        if ret < 0 {
            throw PDFError.saveFailed(errorMsg.map { String(cString: $0) } ?? "Failed to \(what)")
        }
    }

    /// The topmost annotation at a page point, as the Eraser would take it: along a line or
    /// outline, over highlighted text, or within a note, stamp or text box.
    public func annotationObjectNumber(pageIndex: Int, at pagePoint: CGPoint) -> Int? {
        lock.lock()
        defer { lock.unlock() }
        var objnum: Int32 = 0
        guard mupdf_pdf_annot_near_point(ctx, doc, Int32(pageIndex), Float(pagePoint.x), Float(pagePoint.y), &objnum, nil) == 0, objnum > 0 else { return nil }
        return Int(objnum)
    }

    /// Deletes an annotation with its replies, keeping a copy for `restoreDeletedAnnotation`.
    /// Returns the copy's index, or nil if no annotation on the page has that number.
    public func deleteAnnotationKeepingCopy(pageIndex: Int, objectNumber: Int) throws -> Int? {
        lock.lock()
        defer { lock.unlock() }
        guard let holding = holding() else { throw PDFError.saveFailed("No room to keep a copy") }
        var index: Int32 = 0
        var errorMsg: UnsafePointer<CChar>?
        let ret = mupdf_pdf_stash_and_delete_annot(ctx, doc, Int32(pageIndex), Int32(objectNumber), holding, &index, &errorMsg)
        try check(ret, errorMsg, "delete annotation")
        return ret == 1 ? Int(index) : nil
    }

    /// Puts back an annotation `deleteAnnotationKeepingCopy` deleted, with its replies, and
    /// returns its new object number.
    public func restoreDeletedAnnotation(pageIndex: Int, copy index: Int) throws -> Int {
        lock.lock()
        defer { lock.unlock() }
        guard let holding = holding() else { throw PDFError.saveFailed("No copy kept") }
        var objnum: Int32 = 0
        var errorMsg: UnsafePointer<CChar>?
        try check(mupdf_pdf_unstash_annot(ctx, doc, Int32(pageIndex), holding, Int32(index), &objnum, &errorMsg), errorMsg, "restore annotation")
        return Int(objnum)
    }

    /// Keeps a copy of an annotation as it is now, for `restoreAnnotation(_:from:)`.
    public func copyAnnotation(pageIndex: Int, objectNumber: Int) throws -> Int? {
        lock.lock()
        defer { lock.unlock() }
        guard let holding = holding() else { throw PDFError.saveFailed("No room to keep a copy") }
        var index: Int32 = 0
        var errorMsg: UnsafePointer<CChar>?
        let ret = mupdf_pdf_snapshot_annot(ctx, doc, Int32(pageIndex), Int32(objectNumber), holding, &index, &errorMsg)
        try check(ret, errorMsg, "copy annotation")
        return ret == 1 ? Int(index) : nil
    }

    /// Returns an annotation to how `copyAnnotation` found it, keeping its object number.
    public func restoreAnnotation(pageIndex: Int, objectNumber: Int, from index: Int) throws {
        lock.lock()
        defer { lock.unlock() }
        guard let holding = holding() else { throw PDFError.saveFailed("No copy kept") }
        var errorMsg: UnsafePointer<CChar>?
        try check(mupdf_pdf_restore_annot_snapshot(ctx, doc, Int32(pageIndex), Int32(objectNumber), holding, Int32(index), &errorMsg), errorMsg, "restore annotation")
    }

    /// Moves an annotation by `delta` in page space, keeping its appearance.
    public func moveAnnotation(pageIndex: Int, objectNumber: Int, by delta: CGSize) throws {
        lock.lock()
        defer { lock.unlock() }
        var errorMsg: UnsafePointer<CChar>?
        try check(mupdf_pdf_translate_annot(ctx, doc, Int32(pageIndex), Int32(objectNumber), Float(delta.width), Float(delta.height), &errorMsg), errorMsg, "move annotation")
    }

    /// Changes an annotation's color, line width, line ending, box or points, and has MuPDF draw
    /// it again; nil leaves each as it is.
    public func restyleAnnotation(pageIndex: Int, objectNumber: Int, color: AnnotationColor? = nil, borderWidth: CGFloat? = nil,
                                  lineEnding: PDFLineEnding? = nil, rect: CGRect? = nil, points: [CGPoint]? = nil) throws {
        lock.lock()
        defer { lock.unlock() }
        var errorMsg: UnsafePointer<CChar>?
        let rgb = color?.rgb ?? (red: 0, green: 0, blue: 0)
        let box = rect ?? .zero
        let fzPoints = (points ?? []).map { fz_point(x: Float($0.x), y: Float($0.y)) }
        let ret = fzPoints.withUnsafeBufferPointer { buf in
            mupdf_pdf_restyle_annot(
                ctx, doc, Int32(pageIndex), Int32(objectNumber),
                color == nil ? 0 : 1, rgb.red, rgb.green, rgb.blue,
                Float(borderWidth ?? -1), lineEnding.map { $0.rawValue } ?? -1,
                rect == nil ? 0 : 1, Float(box.minX), Float(box.minY), Float(box.maxX), Float(box.maxY),
                points == nil ? nil : buf.baseAddress, Int32(buf.count), &errorMsg
            )
        }
        try check(ret, errorMsg, "change annotation")
    }

    public func describeAnnotation(pageIndex: Int, objectNumber: Int) -> AnnotationDescription? {
        lock.lock()
        defer { lock.unlock() }
        var raw = mupdf_annot_description()
        var points = [fz_point](repeating: fz_point(), count: 512)
        let ret = points.withUnsafeMutableBufferPointer { buf in
            mupdf_pdf_describe_annot(ctx, doc, Int32(pageIndex), Int32(objectNumber), &raw, buf.baseAddress, Int32(buf.count), nil)
        }
        guard ret == 1 else { return nil }
        let subtype = withUnsafeBytes(of: &raw.subtype) { String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self) }
        return AnnotationDescription(
            subtype: subtype,
            rect: CGRect(x: CGFloat(raw.x0), y: CGFloat(raw.y0), width: CGFloat(raw.x1 - raw.x0), height: CGFloat(raw.y1 - raw.y0)),
            bounds: CGRect(x: CGFloat(raw.bx0), y: CGFloat(raw.by0), width: CGFloat(raw.bx1 - raw.bx0), height: CGFloat(raw.by1 - raw.by0)),
            color: raw.has_color != 0 ? AnnotationColor.nearest(red: raw.r, green: raw.g, blue: raw.b) : nil,
            borderWidth: CGFloat(raw.border_width),
            isCloud: raw.is_cloud != 0,
            isMeasurement: raw.is_measurement != 0,
            lineEnding: raw.line_ending >= 0 ? PDFLineEnding(rawValue: raw.line_ending) : nil,
            points: points.prefix(Int(raw.point_count)).map { CGPoint(x: CGFloat($0.x), y: CGFloat($0.y)) },
            layer: raw.layer > 0 ? Int(raw.layer) : nil
        )
    }

    /// An annotation drawn alone as it appears on the page, at `scale` pixels per point, and
    /// the page area the image covers.
    public func renderAnnotation(pageIndex: Int, objectNumber: Int, scale: CGFloat) -> (image: CGImage, bounds: CGRect)? {
        lock.lock()
        defer { lock.unlock() }
        var pixmapPtr: FZPixmap?
        var bounds = fz_rect()
        guard mupdf_pdf_render_annot(ctx, doc, Int32(pageIndex), Int32(objectNumber), Float(scale), &pixmapPtr, &bounds, nil) == 0,
              let pix = pixmapPtr else { return nil }
        defer { mupdf_pixmap_drop(ctx, pix) }
        let width = Int(mupdf_pixmap_width(pix))
        let height = Int(mupdf_pixmap_height(pix))
        let stride = Int(mupdf_pixmap_stride(pix))
        guard width > 0, height > 0, mupdf_pixmap_n(pix) == 4, let samples = mupdf_pixmap_samples(pix),
              let provider = CGDataProvider(data: Data(bytes: samples, count: stride * height) as CFData),
              let image = CGImage(
                  width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: stride,
                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
              ) else { return nil }
        return (image, CGRect(x: CGFloat(bounds.x0), y: CGFloat(bounds.y0), width: CGFloat(bounds.x1 - bounds.x0), height: CGFloat(bounds.y1 - bounds.y0)))
    }

    /// Deletes a highlight annotation located near a point on a page
    @discardableResult
    public func deleteHighlight(pageIndex: Int, at pagePoint: CGPoint) throws -> Bool {
        return try deleteAnnotation(pageIndex: pageIndex, at: pagePoint)
    }
    
    /// Stamps `imageData` (PNG or JPEG bytes) into `rect` (page space, y down) on a
    /// page as a visual signature stamp — not a filled-in AcroForm field value, not a cryptographic
    /// signature.
    public func stampImage(pageIndex: Int, rect: CGRect, imageData: Data) throws {
        lock.lock()
        defer { lock.unlock() }

        var errorMsg: UnsafePointer<CChar>?
        let ret = imageData.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> Int32 in
            let bytes = raw.bindMemory(to: UInt8.self).baseAddress
            return mupdf_pdf_stamp_image_annot(
                ctx, doc, Int32(pageIndex),
                Float(rect.minX), Float(rect.minY), Float(rect.maxX), Float(rect.maxY),
                bytes, raw.count, &errorMsg
            )
        }
        if ret != 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to stamp signature image"
            throw PDFError.saveFailed(msg)
        }
    }

    /// Whether a signature stamp annotation exists at widgetRect on pageIndex.
    public func hasSignatureStamp(pageIndex: Int, widgetRect: CGRect) -> Bool {
        guard isPDF, pageIndex >= 0, pageIndex < pageBounds.count else { return false }
        lock.lock()
        defer { lock.unlock() }

        var found: Int32 = 0
        var errorMsg: UnsafePointer<CChar>?
        let ret = mupdf_pdf_page_has_stamp_near_rect(
            ctx, doc, Int32(pageIndex),
            Float(widgetRect.minX), Float(widgetRect.minY), Float(widgetRect.maxX), Float(widgetRect.maxY),
            &found, &errorMsg
        )
        return ret == 0 && found != 0
    }

    /// Updates the internal file path if the document was moved or renamed externally.
    public func updateFilePath(_ newPath: String) {
        lock.lock()
        defer { lock.unlock() }
        self.filePath = newPath
    }

    private static func volume(of url: URL) -> NSObject? {
        (try? url.resourceValues(forKeys: [.volumeIdentifierKey]))?.volumeIdentifier as? NSObject
    }

    /// Puts the finished file at `source` in `destination`'s place in one step, which needs both
    /// on one volume: for a file on a USB stick or a server, it's copied there first.
    private static func replaceFile(at destination: URL, with source: URL) throws {
        let files = FileManager.default
        if let there = volume(of: destination.deletingLastPathComponent()), there == volume(of: source) {
            _ = try files.replaceItemAt(destination, withItemAt: source)
            return
        }
        let folder = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: destination, create: true)
        defer { try? files.removeItem(at: folder) }
        let copy = folder.appendingPathComponent(destination.lastPathComponent)
        try files.copyItem(at: source, to: copy)
        _ = try files.replaceItemAt(destination, withItemAt: copy)
    }

    /// Safely writes document data to a target URL, using a temporary file in `temporaryDirectory`
    /// and coordinating with `NSFileCoordinator` to prevent sync daemon race conditions in iCloud Drive
    /// or other cloud providers.
    private func performCoordinatedSave(to requestedURL: URL, isSameFile: Bool, writeAction: (String) throws -> Void) throws {
        // Through an alias the file it leads to is written, and the alias stays.
        let isLink = (try? FileManager.default.destinationOfSymbolicLink(atPath: requestedURL.path)) != nil
        let destinationURL = isLink ? requestedURL.resolvingSymlinksInPath() : requestedURL
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("VectorPDF-save-\(UUID().uuidString)-\(destinationURL.lastPathComponent)")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        // Execute save to local temporary directory outside iCloud/CloudStorage
        try writeAction(tempURL.path)

        let targetExists = FileManager.default.fileExists(atPath: destinationURL.path)
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var coordError: NSError?
        var replaceError: Error?

        let writingOptions: NSFileCoordinator.WritingOptions = targetExists ? .forReplacing : []
        coordinator.coordinate(writingItemAt: destinationURL, options: writingOptions, error: &coordError) { writingURL in
            do {
                if targetExists || isSameFile {
                    try Self.replaceFile(at: writingURL, with: tempURL)
                } else {
                    try FileManager.default.moveItem(at: tempURL, to: writingURL)
                }
            } catch {
                replaceError = error
            }
        }

        if let replaceError {
            throw replaceError
        }
        if let coordError {
            throw coordError
        }
        if isSameFile { cropShifts = [:] }
    }

    /// Whether saving adds the changes after the file's bytes rather than writing it afresh: a
    /// signed PDF, so its signatures stay valid. Every save then stays in the file as a revision.
    public var savesIncrementally: Bool {
        guard isPDF else { return false }
        return withLockedDocument { ctx, doc in mupdf_pdf_saves_incrementally(ctx, doc) != 0 }
    }

    /// Saves the modified PDF, using atomic file swapping and NSFileCoordinator to ensure safe cloud sync.
    public func save(to path: String) throws {
        lock.lock()
        defer { lock.unlock() }
        
        let destinationURL = URL(fileURLWithPath: path)
        let isSameFile = (path == self.filePath)
        
        try performCoordinatedSave(to: destinationURL, isSameFile: isSameFile) { targetTempPath in
            var errorMsg: UnsafePointer<CChar>?
            let ret = mupdf_pdf_save(ctx, doc, targetTempPath, &errorMsg)
            if ret != 0 {
                let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to save PDF"
                throw PDFError.saveFailed(msg)
            }
        }
    }

    /// Saves the modified PDF encrypted with a password using AES-256 encryption. This document stays
    /// as it was: encrypting it itself would put the password on the original at its next save.
    public func saveEncrypted(to path: String, password: String) throws {
        lock.lock()
        defer { lock.unlock() }
        
        let destinationURL = URL(fileURLWithPath: path)
        let isSameFile = (path == self.filePath)

        let copyURL = FileManager.default.temporaryDirectory.appendingPathComponent("VectorPDF-encrypt-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: copyURL) }
        var copyError: UnsafePointer<CChar>?
        guard mupdf_pdf_save(ctx, doc, copyURL.path, &copyError) == 0 else {
            throw PDFError.saveFailed(copyError.map { String(cString: $0) } ?? "Failed to save encrypted PDF")
        }
        let copy = try PDFDocumentCore(filePath: copyURL.path, password: openedPassword)

        try performCoordinatedSave(to: destinationURL, isSameFile: isSameFile) { targetTempPath in
            var errorMsg: UnsafePointer<CChar>?
            let ret = mupdf_pdf_save_encrypted(copy.ctx, copy.doc, targetTempPath, password, &errorMsg)
            if ret != 0 {
                let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to save encrypted PDF"
                throw PDFError.saveFailed(msg)
            }
        }
    }

    /// Saves the modified PDF with annotations and/or form fields permanently flattened (baked) into static page graphics.
    /// What's on hidden layers is left out, as are the hidden layers: the copy is as the document is shown.
    ///
    /// Preserves the interactive state of this in-memory document instance by executing the flattening
    /// operation on an isolated temporary document clone.
    public func saveFlattened(to path: String, bakeAnnotations: Bool = true, bakeWidgets: Bool = true) throws {
        let layerStates = layerStates()
        lock.lock()
        defer { lock.unlock() }

        let destinationURL = URL(fileURLWithPath: path)
        let isSameFile = (path == self.filePath)

        // 1. Flush current in-memory modifications to a temporary working file
        let tempSourceURL = FileManager.default.temporaryDirectory.appendingPathComponent("VectorPDF-flatten-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: tempSourceURL) }

        var errorMsg: UnsafePointer<CChar>?
        let saveRet = mupdf_pdf_save(ctx, doc, tempSourceURL.path, &errorMsg)
        if saveRet != 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to prepare temporary document for flattening"
            throw PDFError.saveFailed(msg)
        }

        // 2. Open the temporary file in an isolated document instance
        let tempDoc = try PDFDocumentCore(filePath: tempSourceURL.path, password: self.openedPassword)
        if !layerStates.isEmpty {
            tempDoc.setLayerStates(layerStates)
            var layerErrorMsg: UnsafePointer<CChar>?
            guard mupdf_pdf_remove_hidden_layers(tempDoc.ctx, tempDoc.doc, &layerErrorMsg) == 0 else {
                throw PDFError.saveFailed(layerErrorMsg.map { String(cString: $0) } ?? "Failed to leave out the hidden layers")
            }
        }

        // 3. Bake and save to target path using coordinated save
        try performCoordinatedSave(to: destinationURL, isSameFile: isSameFile) { targetTempPath in
            var bakeErrorMsg: UnsafePointer<CChar>?
            let bakeRet = mupdf_pdf_save_flattened(
                tempDoc.ctx, tempDoc.doc, targetTempPath,
                bakeAnnotations ? 1 : 0,
                bakeWidgets ? 1 : 0,
                &bakeErrorMsg
            )
            if bakeRet != 0 {
                let msg = bakeErrorMsg != nil ? String(cString: bakeErrorMsg!) : "Failed to save flattened PDF"
                throw PDFError.saveFailed(msg)
            }
        }
    }

    /// What File > Export Document As > Optimized PDF does beyond removing unused objects and
    /// compressing everything.
    public struct OptimizeOptions: Sendable, Equatable {
        /// Embedded fonts cut down to the glyphs the document uses.
        public var subsetFonts = true
        /// Colour and grey images finer than 1.5 × this are downsampled to it; nil leaves them alone.
        public var imageDPI: Int?
        /// Text drawn as shapes, for plotters and print shops; it can no longer be selected or searched.
        public var outlineText = false

        public init(subsetFonts: Bool = true, imageDPI: Int? = nil, outlineText: Bool = false) {
            self.subsetFonts = subsetFonts
            self.imageDPI = imageDPI
            self.outlineText = outlineText
        }
    }

    /// Saves a smaller copy of the document, unsaved edits included, leaving this one as it is.
    /// Slow on a large document, so call it off the main thread: the document is only locked
    /// while its edits are copied out.
    /// Saves the document, unsaved edits included, with `results` written into their pages as
    /// invisible text, so other apps can search, select and copy it. Pages that have text of their
    /// own are left alone. Works on a copy, so this document is unchanged; returns how many pages
    /// were given text.
    @discardableResult
    public func saveWithRecognizedText(to path: String, results: [PDFOCRPageResult]) throws -> Int {
        let tempSourceURL = FileManager.default.temporaryDirectory.appendingPathComponent("VectorPDF-ocr-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: tempSourceURL) }
        do {
            lock.lock()
            defer { lock.unlock() }
            var errorMsg: UnsafePointer<CChar>?
            guard mupdf_pdf_save(ctx, doc, tempSourceURL.path, &errorMsg) == 0 else {
                throw PDFError.saveFailed(errorMsg != nil ? String(cString: errorMsg!) : "Failed to prepare a copy to add text to")
            }
        }
        let copy = try PDFDocumentCore(filePath: tempSourceURL.path, password: openedPassword)
        let written = try copy.addRecognizedText(results)
        try copy.performCoordinatedSave(to: URL(fileURLWithPath: path), isSameFile: path == filePath) { targetTempPath in
            var errorMsg: UnsafePointer<CChar>?
            guard mupdf_pdf_save(copy.ctx, copy.doc, targetTempPath, &errorMsg) == 0 else {
                throw PDFError.saveFailed(errorMsg != nil ? String(cString: errorMsg!) : "Failed to save the PDF with its recognized text")
            }
        }
        if path == filePath { lock.withLock { cropShifts = [:] } }
        return written
    }

    /// Writes `results` into this document's pages as invisible text (see `saveWithRecognizedText`).
    func addRecognizedText(_ results: [PDFOCRPageResult]) throws -> Int {
        guard isPDF else { throw PDFError.operationFailed("Only PDFs can have recognized text saved in them") }
        let pages = results.compactMap { result -> PDFOCRPageResult? in
            guard result.pageIndex >= 0, result.pageIndex < pageCount, !result.lines.isEmpty else { return nil }
            switch pageScan(pageIndex: result.pageIndex) {
            case .whole: return result
            // Only what isn't on the page already.
            case .part: return loadStructuredPage(for: result.pageIndex).map(result.removingText(of:))
            case .none: return nil
            }
        }
        lock.lock()
        defer { lock.unlock() }
        var fontNumber: Int32 = 0
        var written = 0
        for page in pages.sorted(by: { $0.pageIndex < $1.pageIndex }) {
            let pieces = Self.recognizedWords(of: page)
            guard !pieces.isEmpty else { continue }
            let texts = pieces.map { strdup($0.text) }
            defer { texts.forEach { free($0) } }
            var words = zip(pieces, texts).map { piece, text in
                let q = piece.quad
                return mupdf_ocr_word(
                    text: UnsafePointer(text),
                    ulx: Float(q.ul.x), uly: Float(q.ul.y), urx: Float(q.ur.x), ury: Float(q.ur.y),
                    llx: Float(q.ll.x), lly: Float(q.ll.y), lrx: Float(q.lr.x), lry: Float(q.lr.y)
                )
            }
            var errorMsg: UnsafePointer<CChar>?
            let ret = words.withUnsafeMutableBufferPointer { buffer in
                mupdf_pdf_add_ocr_text(ctx, doc, Int32(page.pageIndex), buffer.baseAddress, Int32(buffer.count), &fontNumber, &errorMsg)
            }
            guard ret == 0 else {
                throw PDFError.operationFailed(errorMsg != nil ? String(cString: errorMsg!) : "Failed to add recognized text to page \(page.pageIndex + 1)")
            }
            written += 1
        }
        return written
    }

    /// Each recognized word with where it was seen, or a whole line where Vision didn't place its
    /// words. A word is followed by a space reaching to the next word's start: Vision's words are
    /// too close together for readers to tell there's a space between them.
    static func recognizedWords(of page: PDFOCRPageResult) -> [(text: String, quad: PDFQuad)] {
        page.lines.flatMap { line -> [(text: String, quad: PDFQuad)] in
            let words = line.text.split(whereSeparator: \.isWhitespace).map(String.init)
            let quads = line.wordQuads
            guard !words.isEmpty, words.count == quads.count else { return [(text: line.text, quad: line.quad)] }
            return words.indices.map { i in
                guard i + 1 < words.count else { return (text: words[i], quad: quads[i]) }
                let word = quads[i], next = quads[i + 1]
                let along = CGVector(dx: word.lr.x - word.ll.x, dy: word.lr.y - word.ll.y)
                let toNext = CGVector(dx: next.ll.x - word.ll.x, dy: next.ll.y - word.ll.y)
                let wordLength = hypot(along.dx, along.dy)
                // Only when the next word starts after this one ends, along the line.
                guard wordLength > 0, (along.dx * toNext.dx + along.dy * toNext.dy) / wordLength > wordLength else {
                    return (text: words[i], quad: word)
                }
                return (text: words[i] + " ", quad: PDFQuad(ul: word.ul, ur: next.ul, ll: word.ll, lr: next.ll))
            }
        }
    }

    public func saveOptimized(to path: String, options: OptimizeOptions) throws {
        let tempSourceURL = FileManager.default.temporaryDirectory.appendingPathComponent("VectorPDF-optimize-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: tempSourceURL) }
        do {
            lock.lock()
            defer { lock.unlock() }
            var errorMsg: UnsafePointer<CChar>?
            guard mupdf_pdf_save(ctx, doc, tempSourceURL.path, &errorMsg) == 0 else {
                throw PDFError.saveFailed(errorMsg != nil ? String(cString: errorMsg!) : "Failed to prepare a copy to optimize")
            }
        }
        // Optimizing changes the document it works on, so it works on a copy of its own.
        let copy = try PDFDocumentCore(filePath: tempSourceURL.path, password: openedPassword)
        try copy.performCoordinatedSave(to: URL(fileURLWithPath: path), isSameFile: path == filePath) { targetTempPath in
            var errorMsg: UnsafePointer<CChar>?
            let ret = mupdf_pdf_save_optimized(
                copy.ctx, copy.doc, targetTempPath,
                options.subsetFonts ? 1 : 0, Int32(options.imageDPI ?? 0), options.outlineText ? 1 : 0,
                &errorMsg
            )
            guard ret == 0 else {
                throw PDFError.saveFailed(errorMsg != nil ? String(cString: errorMsg!) : "Failed to save optimized PDF")
            }
        }
        if path == filePath { lock.withLock { cropShifts = [:] } }
    }

    // MARK: - Page Labels

    /// What to call a page in the interface: its label, or its position if it hasn't got one.
    public func displayLabel(forPage pageIndex: Int) -> String {
        if let pageLabels, pageLabels.indices.contains(pageIndex) { return pageLabels[pageIndex] }
        return String(pageIndex + 1)
    }

    /// The page to go to for what someone typed: a label, then a number as a position in the
    /// document, clamped to it. `#13` is always a position, for when a label `13` hides that page.
    /// Numbering can restart, so a label used more than once finds the next one after `currentPage`.
    public func pageIndex(forJumpTo input: String, from currentPage: Int) -> Int? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if let pageLabels {
            let order = Array(pageLabels.indices.dropFirst(currentPage + 1)) + Array(pageLabels.indices.prefix(currentPage + 1))
            if let exact = order.first(where: { pageLabels[$0] == text }) { return exact }
            if let similar = order.first(where: { pageLabels[$0].caseInsensitiveCompare(text) == .orderedSame }) { return similar }
        }
        guard let position = Int(text.hasPrefix("#") ? String(text.dropFirst()) : text) else { return nil }
        return min(max(position, 1), pageCount) - 1
    }

    // MARK: - Page Manipulation
    public func rotatePage(_ pageIndex: Int, by degrees: Int = 90) throws {
        lock.lock()
        defer { lock.unlock() }
        var errorMsg: UnsafePointer<CChar>?
        let ret = mupdf_pdf_rotate_page(ctx, doc, Int32(pageIndex), Int32(degrees), &errorMsg)
        if ret != 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to rotate page"
            throw PDFError.operationFailed(msg)
        }
        updateLayout(ofPages: [pageIndex])
    }

    /// Runs a page edit with the document's labels taken out, then puts them back according to
    /// `pageMap`, which lists each page's previous index in its new order, with -1 for a page the
    /// edit added. It's only called if the edit succeeds. Call with `lock` held.
    private func preservingPageLabels(_ edit: () -> Int32, pageMap: () -> [Int]) -> Int32 {
        let labels = mupdf_pdf_take_page_labels(ctx, doc)
        let ret = edit()
        if ret == 0 {
            let map = pageMap().map { Int32($0) }
            mupdf_pdf_restore_page_labels(ctx, doc, labels, map, Int32(map.count), nil)
        } else {
            mupdf_pdf_restore_page_labels(ctx, doc, labels, nil, 0, nil)
        }
        return ret
    }

    /// `pageMap` for pages added at `slot`.
    private func pageMap(inserting count: Int, atSlot slot: Int) -> [Int] {
        var map = Array(0..<pageCount)
        map.insert(contentsOf: repeatElement(-1, count: count), at: min(max(slot, 0), pageCount))
        return map
    }

    public func deletePage(_ pageIndex: Int) throws {
        lock.lock()
        defer { lock.unlock() }
        var errorMsg: UnsafePointer<CChar>?
        let ret = preservingPageLabels {
            mupdf_pdf_delete_page(ctx, doc, Int32(pageIndex), &errorMsg)
        } pageMap: {
            (0..<pageCount).filter { $0 != pageIndex }
        }
        if ret != 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to delete page"
            throw PDFError.operationFailed(msg)
        }
        rebuildPageLayoutAndOutline()
    }

    public func reorderPage(from fromIndex: Int, to toIndex: Int) throws {
        lock.lock()
        defer { lock.unlock() }
        var errorMsg: UnsafePointer<CChar>?
        let ret = preservingPageLabels {
            mupdf_pdf_reorder_page(ctx, doc, Int32(fromIndex), Int32(toIndex), &errorMsg)
        } pageMap: {
            var map = Array(0..<pageCount)
            map.insert(map.remove(at: fromIndex), at: toIndex)
            return map
        }
        if ret != 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to reorder page"
            throw PDFError.operationFailed(msg)
        }
        rebuildPageLayoutAndOutline()
    }

    public func reorderPages(from fromIndices: [Int], toSlot destSlot: Int) throws {
        guard !fromIndices.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        var errorMsg: UnsafePointer<CChar>?
        let int32Indices = fromIndices.map { Int32($0) }
        let ret = preservingPageLabels {
            int32Indices.withUnsafeBufferPointer { buf in
                mupdf_pdf_reorder_pages(ctx, doc, buf.baseAddress, Int32(buf.count), Int32(destSlot), &errorMsg)
            }
        } pageMap: {
            var map = Array(0..<pageCount).filter { !fromIndices.contains($0) }
            map.insert(contentsOf: fromIndices, at: destSlot - fromIndices.filter { $0 < destSlot }.count)
            return map
        }
        if ret != 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to reorder pages"
            throw PDFError.operationFailed(msg)
        }
        rebuildPageLayoutAndOutline()
    }

    public func deletePages(_ pageIndices: [Int]) throws {
        guard !pageIndices.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        var errorMsg: UnsafePointer<CChar>?
        let int32Indices = pageIndices.map { Int32($0) }
        let ret = preservingPageLabels {
            int32Indices.withUnsafeBufferPointer { buf in
                mupdf_pdf_delete_pages(ctx, doc, buf.baseAddress, Int32(buf.count), &errorMsg)
            }
        } pageMap: {
            (0..<pageCount).filter { !pageIndices.contains($0) }
        }
        if ret != 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to delete pages"
            throw PDFError.operationFailed(msg)
        }
        rebuildPageLayoutAndOutline()
    }

    public func rotatePages(_ pageIndices: [Int], by degrees: Int = 90) throws {
        guard !pageIndices.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        for pageIndex in pageIndices {
            var errorMsg: UnsafePointer<CChar>?
            let ret = mupdf_pdf_rotate_page(ctx, doc, Int32(pageIndex), Int32(degrees), &errorMsg)
            if ret != 0 {
                let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to rotate page \(pageIndex)"
                throw PDFError.operationFailed(msg)
            }
        }
        updateLayout(ofPages: pageIndices)
    }

    /// Crops pages to `margins` of the whole of each, or shows all of them again when it's empty.
    /// What's cut off is hidden, not removed. Returns how far what's on each page moved, in page
    /// space, whose origin is the crop's top left. Changes nothing if any page can't be cropped.
    @discardableResult
    public func cropPages(_ pageIndices: [Int], to margins: PageMargins) throws -> [Int: CGVector] {
        var wholes: [Int: CGRect] = [:]
        var before: [Int: PageMargins] = [:]
        for pageIndex in pageIndices {
            guard let whole = uncroppedBounds(pageIndex: pageIndex) else { throw PDFError.operationFailed("There's no page \(pageIndex + 1)") }
            guard margins.isEmpty || margins.fits(whole) else {
                throw PDFError.operationFailed("The margins leave nothing of page \(displayLabel(forPage: pageIndex)).")
            }
            wholes[pageIndex] = whole
            before[pageIndex] = cropMargins(pageIndex: pageIndex)
        }
        do {
            return try setCrops(wholes.mapValues { ($0, margins) })
        } catch {
            restoreCrops(before)
            throw error
        }
    }

    /// Puts pages' crops back to what `cropMargins` gave for them, after a change that failed.
    func restoreCrops(_ crops: [Int: PageMargins]) {
        _ = try? setCrops(Dictionary(uniqueKeysWithValues: crops.compactMap { page, margins in
            uncroppedBounds(pageIndex: page).map { (page, ($0, margins)) }
        }))
    }

    /// Crops each page to margins of its `uncroppedBounds`, stopping at one that can't be.
    private func setCrops(_ crops: [Int: (whole: CGRect, margins: PageMargins)]) throws -> [Int: CGVector] {
        lock.lock()
        defer { lock.unlock() }
        defer { updateLayout(ofPages: crops.keys) }
        var moved: [Int: CGVector] = [:]
        for (pageIndex, (whole, margins)) in crops.sorted(by: { $0.key < $1.key }) {
            let crop = margins.isEmpty ? whole : margins.rect(in: whole)
            var rect = fz_rect(x0: Float(crop.minX), y0: Float(crop.minY), x1: Float(crop.maxX), y1: Float(crop.maxY))
            var errorMsg: UnsafePointer<CChar>?
            let status = margins.isEmpty
                ? mupdf_pdf_crop_page(ctx, doc, Int32(pageIndex), nil, &errorMsg)
                : mupdf_pdf_crop_page(ctx, doc, Int32(pageIndex), &rect, &errorMsg)
            guard status == 0 else {
                throw PDFError.operationFailed(errorMsg.map { String(cString: $0) } ?? "Couldn't crop page \(pageIndex + 1)")
            }
            let shift = CGVector(dx: -crop.minX, dy: -crop.minY)
            moved[pageIndex] = shift
            let before = cropShifts[pageIndex] ?? .zero
            cropShifts[pageIndex] = CGVector(dx: before.dx + shift.dx, dy: before.dy + shift.dy)
        }
        return moved
    }

    public func extractPages(_ pageIndices: [Int], to destinationURL: URL) throws {
        lock.lock()
        defer { lock.unlock() }
        var errorMsg: UnsafePointer<CChar>?
        let int32Indices = pageIndices.map { Int32($0) }
        try performCoordinatedSave(to: destinationURL, isSameFile: false) { path in
            let ret = int32Indices.withUnsafeBufferPointer { buf in
                mupdf_pdf_extract_pages(ctx, doc, buf.baseAddress, Int32(buf.count), path, &errorMsg)
            }
            if ret != 0 {
                let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to extract pages"
                throw PDFError.operationFailed(msg)
            }
        }
    }

    /// Exports the specified page as an SVG XML string via MuPDF's native SVG device.
    /// - Parameters:
    ///   - pageIndex: 0-based index of the page to export.
    ///   - textAsPath: If true, text and math glyphs are converted to vector path outlines (guaranteeing exact visual appearance without font dependencies); if false, raw <text> elements are emitted.
    public func exportPageToSVG(pageIndex: Int, textAsPath: Bool = true) throws -> String {
        lock.lock()
        defer { lock.unlock() }
        guard pageIndex >= 0, pageIndex < pageCount else {
            throw PDFError.outOfBounds(pageIndex)
        }
        var svgCStr: UnsafeMutablePointer<CChar>?
        var errorMsg: UnsafePointer<CChar>?
        let ret = mupdf_page_to_svg(ctx, doc, Int32(pageIndex), textAsPath ? 1 : 0, &svgCStr, &errorMsg)
        guard ret == 0, let cStr = svgCStr else {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to export SVG"
            throw PDFError.operationFailed(msg)
        }
        defer { free(svgCStr) }
        return String(cString: cStr)
    }

    /// Exports the specified page directly to an SVG file at `destinationURL` via MuPDF's native SVG device.
    /// - Parameters:
    ///   - pageIndex: 0-based index of the page to export.
    ///   - destinationURL: File destination URL.
    ///   - textAsPath: If true, text and math glyphs are converted to vector path outlines (guaranteeing exact visual appearance without font dependencies); if false, raw <text> elements are emitted.
    public func exportPageToSVGFile(pageIndex: Int, destinationURL: URL, textAsPath: Bool = true) throws {
        lock.lock()
        defer { lock.unlock() }
        guard pageIndex >= 0, pageIndex < pageCount else {
            throw PDFError.outOfBounds(pageIndex)
        }
        var errorMsg: UnsafePointer<CChar>?
        let ret = mupdf_page_export_svg(ctx, doc, Int32(pageIndex), destinationURL.path, textAsPath ? 1 : 0, &errorMsg)
        guard ret == 0 else {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to export SVG file"
            throw PDFError.operationFailed(msg)
        }
    }

    public func duplicatePages(_ pageIndices: [Int]) throws -> (insertedSlot: Int, count: Int) {
        guard !pageIndices.isEmpty else { return (0, 0) }
        lock.lock()
        defer { lock.unlock() }
        var insertedSlot: Int32 = 0
        var errorMsg: UnsafePointer<CChar>?
        let int32Indices = pageIndices.map { Int32($0) }
        let ret = preservingPageLabels {
            int32Indices.withUnsafeBufferPointer { buf in
                mupdf_pdf_duplicate_pages(ctx, doc, buf.baseAddress, Int32(buf.count), &insertedSlot, &errorMsg)
            }
        } pageMap: {
            pageMap(inserting: pageIndices.count, atSlot: Int(insertedSlot))
        }
        if ret != 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to duplicate pages"
            throw PDFError.operationFailed(msg)
        }
        rebuildPageLayoutAndOutline()
        return (Int(insertedSlot), pageIndices.count)
    }

    public func importPages(from fileURL: URL, atSlot slot: Int) throws -> (insertedSlot: Int, count: Int) {
        lock.lock()
        defer { lock.unlock() }
        var importedCount: Int32 = 0
        var errorMsg: UnsafePointer<CChar>?
        let ret = preservingPageLabels {
            mupdf_pdf_import_pages(ctx, doc, fileURL.path, Int32(slot), &importedCount, &errorMsg)
        } pageMap: {
            pageMap(inserting: Int(importedCount), atSlot: slot)
        }
        if ret != 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to import pages from \(fileURL.lastPathComponent)"
            throw PDFError.operationFailed(msg)
        }
        rebuildPageLayoutAndOutline()
        return (slot, Int(importedCount))
    }

    public func insertBlankPage(atSlot slot: Int, width: CGFloat? = nil, height: CGFloat? = nil) throws -> Int {
        lock.lock()
        defer { lock.unlock() }
        var errorMsg: UnsafePointer<CChar>?
        let w = Float(width ?? 0)
        let h = Float(height ?? 0)
        let ret = preservingPageLabels {
            mupdf_pdf_insert_blank_page(ctx, doc, Int32(slot), w, h, &errorMsg)
        } pageMap: {
            pageMap(inserting: 1, atSlot: slot)
        }
        if ret != 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to insert blank page"
            throw PDFError.operationFailed(msg)
        }
        rebuildPageLayoutAndOutline()
        return slot
    }

    public func split(
        pageRanges: [[Int]],
        outputDirectory: URL,
        fileNames: [String],
        onProgress: (@Sendable (Double, String) -> Void)? = nil
    ) throws -> [URL] {
        var generatedURLs: [URL] = []
        let total = pageRanges.count
        for (i, pages) in pageRanges.enumerated() {
            guard !pages.isEmpty else { continue }
            let fileName = fileNames[i]
            let fileURL = outputDirectory.appendingPathComponent(fileName)
            onProgress?(Double(i) / Double(max(1, total)), "Writing \(fileName)...")
            try extractPages(pages, to: fileURL)
            generatedURLs.append(fileURL)
        }
        onProgress?(1.0, "Complete")
        return generatedURLs
    }
}

extension PDFDocumentCore {
    /// Loads interactive links for a page
    public func loadLinks(for pageIndex: Int) -> [SnapshotTarget] {
        let resolver = CrossReferenceResolver()
        return (try? withPage(pageIndex: pageIndex) { page in
            resolver.resolveLinks(on: page, pageIndex: pageIndex, doc: self.doc, ctx: self.ctx)
        }) ?? []
    }
    
    /// Resolves an internal link or outline URI (`#page=3`, `#name`, …) to its destination page
    /// and point, or nil if it doesn't point inside this document.
    public func resolveLinkDestination(uri: String) -> (page: Int, point: CGPoint)? {
        lock.lock()
        defer { lock.unlock() }
        var destPage: Int32 = -1
        var destX: Float = 0
        var destY: Float = 0
        guard mupdf_resolve_link_page(ctx, doc, uri, &destPage, &destX, &destY) == 0,
              destPage >= 0, Int(destPage) < pageCount else { return nil }
        return (Int(destPage), CGPoint(x: CGFloat(destX), y: CGFloat(destY)))
    }

    /// Loads structured text hierarchy for a page
    public func loadStructuredPage(for pageIndex: Int) -> StructuredPage? {
        return try? withPage(pageIndex: pageIndex) { page in
            try StructuredPage.load(from: page, pageIndex: pageIndex, ctx: self.ctx)
        }
    }
    
    /// Loads interactive form widgets (text fields, checkboxes, dropdowns) for a page
    public func loadFormWidgets(for pageIndex: Int) -> [PDFFormWidget] {
        guard isPDF else { return [] }
        lock.lock()
        defer { lock.unlock() }
        
        var count: Int32 = 0
        var errorMsg: UnsafePointer<CChar>?
        let ret = mupdf_page_count_widgets(ctx, doc, Int32(pageIndex), &count, &errorMsg)
        guard ret == 0, count > 0 else { return [] }
        
        var widgets: [PDFFormWidget] = []
        widgets.reserveCapacity(Int(count))
        
        for idx in 0..<count {
            var rawType: Int32 = 0
            var fzRect = fz_rect()
            var cName: UnsafeMutablePointer<CChar>? = nil
            var cValue: UnsafeMutablePointer<CChar>? = nil
            var flags: Int32 = 0
            var fontSize: Float = 0
            var maxLen: Int32 = 0
            var textAlign: Int32 = 0
            
            let infoRet = mupdf_page_get_widget_info(
                ctx, doc, Int32(pageIndex), idx,
                &rawType, &fzRect, &cName, &cValue, &flags, &fontSize,
                &maxLen, &textAlign, &errorMsg
            )
            
            guard infoRet == 0 else { continue }
            
            let name = cName != nil ? String(cString: cName!) : ""
            let value = cValue != nil ? String(cString: cValue!) : ""
            if let cName = cName { free(cName) }
            if let cValue = cValue { free(cValue) }
            
            let widgetType = PDFWidgetType(rawValue: Int(rawType)) ?? .unknown
            let rect = CGRect(
                x: CGFloat(fzRect.x0),
                y: CGFloat(fzRect.y0),
                width: CGFloat(fzRect.x1 - fzRect.x0),
                height: CGFloat(fzRect.y1 - fzRect.y0)
            )
            
            let isReadOnly = (flags & 1) != 0
            let isMultiline = (flags & (1 << 12)) != 0
            let isPassword = (flags & (1 << 13)) != 0
            let isPushButton = (flags & (1 << 16)) != 0
            let isEditableChoice = (flags & (1 << 18)) != 0
            let isComb = ((flags & (1 << 24)) != 0) && (maxLen > 0)
            var resetFlag: Int32 = 0
            if widgetType == .button && isPushButton {
                _ = mupdf_page_widget_is_reset_button(ctx, doc, Int32(pageIndex), idx, &resetFlag, nil)
            }
            let alignment: NSTextAlignment = textAlign == 1 ? .center : (textAlign == 2 ? .right : .left)
            
            var options: [String] = []
            if widgetType == .combobox || widgetType == .listbox {
                var cOptions: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>? = nil
                var optCount: Int32 = 0
                if mupdf_page_get_choice_options(ctx, doc, Int32(pageIndex), idx, &cOptions, &optCount, nil) == 0, optCount > 0, let opts = cOptions {
                    for i in 0..<Int(optCount) {
                        if let optStr = opts[i] {
                            options.append(String(cString: optStr))
                        }
                    }
                    mupdf_free_choice_options(ctx, opts, optCount)
                }
            }
            
            let widget = PDFFormWidget(
                pageIndex: pageIndex,
                widgetIndex: Int(idx),
                type: widgetType,
                rect: rect,
                name: name,
                value: value,
                isReadOnly: isReadOnly,
                isMultiline: isMultiline,
                isPassword: isPassword,
                fontSize: CGFloat(fontSize),
                maxLen: Int(maxLen),
                isComb: isComb,
                isPushButton: isPushButton,
                isEditableChoice: isEditableChoice,
                isResetButton: resetFlag != 0,
                textAlignment: alignment,
                options: options
            )
            widgets.append(widget)
        }
        
        return widgets
    }
    
    /// Resets all interactive AcroForm fields in the document to their default values
    public func resetForm() throws {
        lock.lock()
        defer { lock.unlock() }
        var errorMsg: UnsafePointer<CChar>? = nil
        let ret = mupdf_document_reset_form(ctx, doc, &errorMsg)
        if ret != 0 {
            let desc = errorMsg != nil ? String(cString: errorMsg!) : "Failed to reset form"
            throw PDFError.renderFailed(desc)
        }
    }
    
    /// Updates the value of an AcroForm widget on a page
    public func setFormWidgetValue(pageIndex: Int, widgetIndex: Int, value: String) throws {
        lock.lock()
        defer { lock.unlock() }
        
        var errorMsg: UnsafePointer<CChar>?
        let ret = mupdf_page_set_widget_value(ctx, doc, Int32(pageIndex), Int32(widgetIndex), value, &errorMsg)
        if ret != 0 {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to set form widget value"
            throw PDFError.saveFailed(msg)
        }
    }

    // MARK: - Document Metadata, Security & Font Inspection

    public func getMetadata() -> DocumentMetadata {
        lock.lock()
        defer { lock.unlock() }

        var rawMeta = mupdf_document_metadata()
        var errorMsg: UnsafePointer<CChar>?
        let ret = mupdf_document_get_metadata(ctx, doc, &rawMeta, &errorMsg)

        let format = ret == 0 ? withUnsafeBytes(of: rawMeta.format) { ptr in
            String(cString: ptr.baseAddress!.assumingMemoryBound(to: CChar.self))
        } : ""
        let encryption = ret == 0 ? withUnsafeBytes(of: rawMeta.encryption) { ptr in
            String(cString: ptr.baseAddress!.assumingMemoryBound(to: CChar.self))
        } : ""
        let title = ret == 0 ? withUnsafeBytes(of: rawMeta.title) { ptr in
            String(cString: ptr.baseAddress!.assumingMemoryBound(to: CChar.self))
        } : ""
        let author = ret == 0 ? withUnsafeBytes(of: rawMeta.author) { ptr in
            String(cString: ptr.baseAddress!.assumingMemoryBound(to: CChar.self))
        } : ""
        let subject = ret == 0 ? withUnsafeBytes(of: rawMeta.subject) { ptr in
            String(cString: ptr.baseAddress!.assumingMemoryBound(to: CChar.self))
        } : ""
        let keywords = ret == 0 ? withUnsafeBytes(of: rawMeta.keywords) { ptr in
            String(cString: ptr.baseAddress!.assumingMemoryBound(to: CChar.self))
        } : ""
        let creator = ret == 0 ? withUnsafeBytes(of: rawMeta.creator) { ptr in
            String(cString: ptr.baseAddress!.assumingMemoryBound(to: CChar.self))
        } : ""
        let producer = ret == 0 ? withUnsafeBytes(of: rawMeta.producer) { ptr in
            String(cString: ptr.baseAddress!.assumingMemoryBound(to: CChar.self))
        } : ""
        let creationDate = ret == 0 ? withUnsafeBytes(of: rawMeta.creation_date) { ptr in
            String(cString: ptr.baseAddress!.assumingMemoryBound(to: CChar.self))
        } : ""
        let modDate = ret == 0 ? withUnsafeBytes(of: rawMeta.mod_date) { ptr in
            String(cString: ptr.baseAddress!.assumingMemoryBound(to: CChar.self))
        } : ""

        let versionStr: String
        if rawMeta.pdf_version > 0 {
            versionStr = "PDF \(rawMeta.pdf_version / 10).\(rawMeta.pdf_version % 10)"
        } else {
            versionStr = format.isEmpty ? "PDF" : format
        }

        var fileSizeStr = "Unknown"
        if let attrs = try? FileManager.default.attributesOfItem(atPath: filePath),
           let size = attrs[.size] as? Int64 {
            fileSizeStr = ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
        }

        return DocumentMetadata(
            format: format.isEmpty ? "PDF" : format,
            pdfVersion: versionStr,
            title: title,
            author: author,
            subject: subject,
            keywords: keywords,
            creator: creator,
            producer: producer,
            creationDate: creationDate,
            modificationDate: modDate,
            fileSizeDescription: fileSizeStr,
            pageCount: pageCount,
            isEncrypted: rawMeta.is_encrypted != 0,
            encryptionMethod: encryption.isEmpty ? (rawMeta.is_encrypted != 0 ? "Standard" : "None") : encryption
        )
    }

    public func getPermissions() -> DocumentSecurityPermissions {
        lock.lock()
        defer { lock.unlock() }

        var rawPerms = mupdf_document_permissions()
        var errorMsg: UnsafePointer<CChar>?
        let ret = mupdf_document_get_permissions(ctx, doc, &rawPerms, &errorMsg)
        guard ret == 0 else {
            return DocumentSecurityPermissions(
                canPrint: true,
                canModify: true,
                canCopy: true,
                canAnnotate: true,
                canFillForms: true,
                canAccessibility: true,
                canAssemble: true,
                canPrintHighQuality: true
            )
        }

        return DocumentSecurityPermissions(
            canPrint: rawPerms.can_print != 0,
            canModify: rawPerms.can_modify != 0,
            canCopy: rawPerms.can_copy != 0,
            canAnnotate: rawPerms.can_annotate != 0,
            canFillForms: rawPerms.can_fill_forms != 0,
            canAccessibility: rawPerms.can_accessibility != 0,
            canAssemble: rawPerms.can_assemble != 0,
            canPrintHighQuality: rawPerms.can_print_high_quality != 0
        )
    }

    /// How SyncTeX positions map onto page `pageIndex`; nil if it isn't a PDF page.
    public func syncTeXMapping(for pageIndex: Int) -> SyncTeXPageMapping? {
        lock.lock()
        defer { lock.unlock() }
        guard pageIndex >= 0, pageIndex < pageCount else { return nil }
        var mediaBox = fz_rect()
        var ctm = fz_matrix()
        var errorMsg: UnsafePointer<CChar>?
        guard mupdf_page_get_user_space_transform(ctx, doc, Int32(pageIndex), &mediaBox, &ctm, &errorMsg) == 0 else { return nil }
        return SyncTeXPageMapping(
            mediaBox: CGRect(x: CGFloat(mediaBox.x0), y: CGFloat(mediaBox.y0),
                             width: CGFloat(mediaBox.x1 - mediaBox.x0), height: CGFloat(mediaBox.y1 - mediaBox.y0)),
            userToPage: CGAffineTransform(a: CGFloat(ctm.a), b: CGFloat(ctm.b), c: CGFloat(ctm.c),
                                          d: CGFloat(ctm.d), tx: CGFloat(ctm.e), ty: CGFloat(ctm.f))
        )
    }

    public func getPageBoxes(for pageIndex: Int) -> PageBoxGeometry {
        lock.lock()
        defer { lock.unlock() }

        let clamped = max(0, min(pageIndex, max(0, pageCount - 1)))
        var rawBoxes = mupdf_page_boxes()
        var errorMsg: UnsafePointer<CChar>?
        let ret = mupdf_page_get_boxes(ctx, doc, Int32(clamped), &rawBoxes, &errorMsg)

        func toCGRect(_ r: fz_rect) -> CGRect {
            CGRect(x: Double(r.x0), y: Double(r.y0), width: Double(r.x1 - r.x0), height: Double(r.y1 - r.y0))
        }

        guard ret == 0 else {
            let fallback = pageBounds.indices.contains(clamped) ? pageBounds[clamped] : CGRect(x: 0, y: 0, width: 612, height: 792)
            return PageBoxGeometry(
                pageIndex: clamped,
                mediaBox: fallback,
                cropBox: fallback,
                bleedBox: fallback,
                trimBox: fallback,
                artBox: fallback,
                hasCropBox: true,
                hasBleedBox: false,
                hasTrimBox: false,
                hasArtBox: false
            )
        }

        return PageBoxGeometry(
            pageIndex: clamped,
            mediaBox: toCGRect(rawBoxes.media_box),
            cropBox: toCGRect(rawBoxes.crop_box),
            bleedBox: toCGRect(rawBoxes.bleed_box),
            trimBox: toCGRect(rawBoxes.trim_box),
            artBox: toCGRect(rawBoxes.art_box),
            hasCropBox: rawBoxes.has_crop_box != 0,
            hasBleedBox: rawBoxes.has_bleed_box != 0,
            hasTrimBox: rawBoxes.has_trim_box != 0,
            hasArtBox: rawBoxes.has_art_box != 0
        )
    }

    public func getEmbeddedFonts() -> [PDFEmbeddedFont] {
        lock.lock()
        defer { lock.unlock() }

        var fontList = mupdf_font_list()
        var errorMsg: UnsafePointer<CChar>?
        let ret = mupdf_document_get_fonts(ctx, doc, &fontList, &errorMsg)
        guard ret == 0, fontList.count > 0, let fontPtr = fontList.fonts else {
            return []
        }
        defer { mupdf_free_font_list(ctx, &fontList) }

        var result: [PDFEmbeddedFont] = []
        result.reserveCapacity(Int(fontList.count))

        for i in 0..<Int(fontList.count) {
            let entry = fontPtr[i]
            let name = withUnsafeBytes(of: entry.name) { ptr in
                String(cString: ptr.baseAddress!.assumingMemoryBound(to: CChar.self))
            }
            let subtype = withUnsafeBytes(of: entry.subtype) { ptr in
                String(cString: ptr.baseAddress!.assumingMemoryBound(to: CChar.self))
            }
            let encoding = withUnsafeBytes(of: entry.encoding) { ptr in
                String(cString: ptr.baseAddress!.assumingMemoryBound(to: CChar.self))
            }
            result.append(PDFEmbeddedFont(
                rawName: name,
                subtype: subtype,
                encoding: encoding,
                isEmbedded: entry.is_embedded != 0,
                isSubset: entry.is_subset != 0
            ))
        }

        return result
    }

    public func generateInspectionReport(pageIndex: Int) -> PDFDocumentInspectionReport {
        let meta = getMetadata()
        let perms = getPermissions()
        let boxes = (0..<pageCount).map { getPageBoxes(for: $0) }
        let fonts = getEmbeddedFonts()
        return PDFDocumentInspectionReport(
            metadata: meta,
            permissions: perms,
            pageBoxes: boxes,
            fonts: fonts
        )
    }
}

private extension String {
    /// Decodes a C string buffer filled by the bridge, up to its first NUL.
    init(nullTerminated buffer: [CChar]) {
        self.init(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }
}
