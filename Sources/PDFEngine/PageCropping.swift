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
import MuPDFBridge

/// How much is cut from each side of a page, in points, measured from the whole page (its
/// MediaBox) as it's shown, whatever it's cropped to now.
public struct PageMargins: Equatable, Sendable {
    public var top: CGFloat
    public var left: CGFloat
    public var bottom: CGFloat
    public var right: CGFloat

    public init(top: CGFloat = 0, left: CGFloat = 0, bottom: CGFloat = 0, right: CGFloat = 0) {
        self.top = top
        self.left = left
        self.bottom = bottom
        self.right = right
    }

    /// The margins that leave `rect` of `page`, both in the same space (y down).
    public init(leaving rect: CGRect, of page: CGRect) {
        self.init(top: max(0, rect.minY - page.minY), left: max(0, rect.minX - page.minX),
                  bottom: max(0, page.maxY - rect.maxY), right: max(0, page.maxX - rect.maxX))
    }

    /// Under a tenth of a point all round, which can't be seen: nothing is cut.
    public var isEmpty: Bool { max(top, left, bottom, right) < 0.1 }

    /// What's left of `page`, which may be smaller than a page can be (see `fits`).
    public func rect(in page: CGRect) -> CGRect {
        CGRect(x: page.minX + left, y: page.minY + top,
               width: max(0, page.width - left - right), height: max(0, page.height - top - bottom))
    }

    /// Whether they leave enough of `page` to be a page.
    public func fits(_ page: CGRect) -> Bool {
        let left = rect(in: page)
        return left.width >= PDFDocumentCore.smallestPageSide && left.height >= PDFDocumentCore.smallestPageSide
    }

    /// The smaller of each side of the two: what cuts nothing either would keep.
    public func keepingAll(_ other: PageMargins) -> PageMargins {
        PageMargins(top: min(top, other.top), left: min(left, other.left),
                    bottom: min(bottom, other.bottom), right: min(right, other.right))
    }
}

/// Dragging on the preview of a crop: an edge or corner, the whole rectangle, or a new one.
struct CropDrag {
    enum Part: Equatable {
        /// -1 for the left or top edge, 1 for the right or bottom, 0 for neither.
        case edges(x: Int, y: Int)
        case all
        case new
    }

    let part: Part
    let start: CGPoint
    let original: CGRect
    let page: CGRect

    /// A drag from `start` over a page cropped to `crop`; edges are taken within `reach`.
    init(from start: CGPoint, crop: CGRect, page: CGRect, reach: CGFloat) {
        self.start = start
        original = crop
        self.page = page
        guard crop.insetBy(dx: -reach, dy: -reach).contains(start) else {
            part = .new
            return
        }
        func edge(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> Int {
            // The nearer of the two, on a crop too small to tell them apart.
            let toLow = abs(value - low), toHigh = abs(value - high)
            guard min(toLow, toHigh) <= reach else { return 0 }
            return toLow < toHigh ? -1 : 1
        }
        let x = edge(start.x, crop.minX, crop.maxX), y = edge(start.y, crop.minY, crop.maxY)
        if x != 0 || y != 0 {
            part = .edges(x: x, y: y)
        } else {
            // There's nowhere to move the whole page to: a new crop is drawn on it.
            part = crop.width >= page.width - 1 && crop.height >= page.height - 1 ? .new : .all
        }
    }

    /// The crop once dragged to `point`, inside the page and no smaller than a page can be.
    func crop(at point: CGPoint) -> CGRect {
        let least = PDFDocumentCore.smallestPageSide
        let dx = point.x - start.x, dy = point.y - start.y
        switch part {
        case .all:
            let x = min(max(original.minX + dx, page.minX), page.maxX - original.width)
            let y = min(max(original.minY + dy, page.minY), page.maxY - original.height)
            return CGRect(origin: CGPoint(x: x, y: y), size: original.size)
        case let .edges(x, y):
            var minX = original.minX, maxX = original.maxX, minY = original.minY, maxY = original.maxY
            if x < 0 { minX = max(page.minX, min(minX + dx, maxX - least)) }
            if x > 0 { maxX = min(page.maxX, max(maxX + dx, minX + least)) }
            if y < 0 { minY = max(page.minY, min(minY + dy, maxY - least)) }
            if y > 0 { maxY = min(page.maxY, max(maxY + dy, minY + least)) }
            return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        case .new:
            guard abs(dx) >= 3, abs(dy) >= 3 else { return original }
            let drawn = CGRect(x: min(start.x, point.x), y: min(start.y, point.y), width: abs(dx), height: abs(dy)).intersection(page)
            guard !drawn.isNull, drawn.width >= least, drawn.height >= least else { return original }
            return drawn
        }
    }
}

/// Where the content is in a picture of a page.
enum PageContentFinder {
    /// The smallest rectangle, in pixels from the top left, around what isn't the picture's
    /// background: its commonest color, so a scan's paper counts as background. Lone specks, as
    /// of dust on a scan, are left out. Nil when there's nothing.
    static func contentBounds(pixels: UnsafePointer<UInt8>, width: Int, height: Int, stride: Int, components: Int) -> CGRect? {
        guard width > 0, height > 0, components >= 3 else { return nil }
        var counts = [Int32](repeating: 0, count: 4096)
        func bin(_ p: UnsafePointer<UInt8>) -> Int { Int(p[0] >> 4) << 8 | Int(p[1] >> 4) << 4 | Int(p[2] >> 4) }
        for y in 0..<height {
            var p = pixels + y * stride
            for _ in 0..<width {
                counts[bin(p)] += 1
                p += components
            }
        }
        let commonest = counts.indices.max { counts[$0] < counts[$1] } ?? 0
        let background = [commonest >> 8, commonest >> 4 & 15, commonest & 15].map { $0 * 16 + 8 }

        // Content in cells, each with the extent of what's in it.
        let side = 6
        let across = (width + side - 1) / side, down = (height + side - 1) / side
        struct Cell { var count = 0, minX = Int.max, minY = Int.max, maxX = -1, maxY = -1 }
        var cells = [Cell](repeating: Cell(), count: across * down)
        for y in 0..<height {
            var p = pixels + y * stride
            for x in 0..<width {
                let difference = max(abs(Int(p[0]) - background[0]), abs(Int(p[1]) - background[1]), abs(Int(p[2]) - background[2]))
                p += components
                guard difference > 40 else { continue }
                let index = y / side * across + x / side
                cells[index].count += 1
                cells[index].minX = min(cells[index].minX, x)
                cells[index].maxX = max(cells[index].maxX, x)
                cells[index].minY = min(cells[index].minY, y)
                cells[index].maxY = max(cells[index].maxY, y)
            }
        }
        var found: (minX: Int, minY: Int, maxX: Int, maxY: Int)?
        for row in 0..<down {
            for column in 0..<across {
                let cell = cells[row * across + column]
                guard cell.count > 0 else { continue }
                if cell.count < 4 {
                    var hasNeighbor = false
                    for r in max(0, row - 1)...min(down - 1, row + 1) {
                        for c in max(0, column - 1)...min(across - 1, column + 1) where (r, c) != (row, column) {
                            if cells[r * across + c].count > 0 { hasNeighbor = true }
                        }
                    }
                    guard hasNeighbor else { continue }
                }
                let old = found ?? (Int.max, Int.max, -1, -1)
                found = (min(old.minX, cell.minX), min(old.minY, cell.minY), max(old.maxX, cell.maxX), max(old.maxY, cell.maxY))
            }
        }
        return found.map { CGRect(x: $0.minX, y: $0.minY, width: $0.maxX - $0.minX + 1, height: $0.maxY - $0.minY + 1) }
    }
}

extension PDFDocumentCore {
    /// The least a page can measure on either side, in points.
    static let smallestPageSide: CGFloat = 18

    /// The whole of a page, in the page space of the page as it's cropped now: what's cut off
    /// above it and to its left has negative coordinates.
    public func uncroppedBounds(pageIndex: Int) -> CGRect? {
        withLockedDocument { ctx, doc in
            var rect = fz_rect()
            guard mupdf_page_uncropped_bounds(ctx, doc, Int32(pageIndex), &rect, nil) == 0 else { return nil }
            return CGRect(x: CGFloat(rect.x0), y: CGFloat(rect.y0), width: CGFloat(rect.x1 - rect.x0), height: CGFloat(rect.y1 - rect.y0))
        }
    }

    /// The page as it's shown, measured now rather than guessed from the first page's size, as
    /// `pageBounds` may be until a page is drawn.
    private func croppedBounds(pageIndex: Int) -> CGRect? {
        withLockedDocument { ctx, doc in
            var page: FZPage?
            guard mupdf_page_load(ctx, doc, Int32(pageIndex), &page, nil) == 0, let page else { return nil }
            defer { mupdf_page_drop(ctx, page) }
            var rect = fz_rect()
            mupdf_page_bounds(ctx, page, &rect, nil)
            return CGRect(x: CGFloat(rect.x0), y: CGFloat(rect.y0), width: CGFloat(rect.x1 - rect.x0), height: CGFloat(rect.y1 - rect.y0))
        }
    }

    /// The page's crop, as margins of the whole page; empty when it isn't cropped.
    public func cropMargins(pageIndex: Int) -> PageMargins? {
        guard let whole = uncroppedBounds(pageIndex: pageIndex) else { return nil }
        return PageMargins(leaving: croppedBounds(pageIndex: pageIndex) ?? whole, of: whole)
    }

    /// The text of the whole of a page, with what's cropped off it, in the page space of the page
    /// as it's cropped now.
    func loadUncroppedStructuredPage(for pageIndex: Int) -> StructuredPage? {
        guard isPDF, let whole = uncroppedBounds(pageIndex: pageIndex) else { return nil }
        return withLockedDocument { ctx, doc in
            var stext: FZStextPage?
            guard mupdf_stext_page_load_uncropped(ctx, doc, Int32(pageIndex), &stext, nil) == 0, let stext else { return nil }
            defer { mupdf_stext_page_drop(ctx, stext) }
            return StructuredPage.load(fromStext: stext, pageIndex: pageIndex, pageBounds: whole)
        }
    }

    private func withUncroppedPicture<T>(pageIndex: Int, scale: CGFloat, _ body: (_ pixels: UnsafePointer<UInt8>, _ width: Int, _ height: Int, _ stride: Int, _ components: Int) -> T) -> T? {
        withLockedDocument { ctx, doc in
            var pixmap: FZPixmap?
            guard mupdf_render_uncropped_page(ctx, doc, Int32(pageIndex), Float(scale), &pixmap, nil) == 0, let pixmap else { return nil }
            defer { mupdf_pixmap_drop(ctx, pixmap) }
            guard let samples = mupdf_pixmap_samples(pixmap) else { return nil }
            return body(samples, Int(mupdf_pixmap_width(pixmap)), Int(mupdf_pixmap_height(pixmap)), Int(mupdf_pixmap_stride(pixmap)), Int(mupdf_pixmap_n(pixmap)))
        }
    }

    /// A picture of the whole page, whatever it's cropped to.
    func uncroppedPicture(pageIndex: Int, scale: CGFloat) -> CGImage? {
        withUncroppedPicture(pageIndex: pageIndex, scale: scale) { pixels, width, height, stride, components -> CGImage? in
            guard components == 3, let provider = CGDataProvider(data: Data(bytes: pixels, count: stride * height) as CFData) else { return nil }
            return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 24, bytesPerRow: stride,
                           space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                           provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        } ?? nil
    }

    /// The margins that leave only what's on a page, whatever it's cropped to now, with `padding`
    /// around it; nil for a blank page. Draws the page, so not for the main thread.
    public func contentMargins(pageIndex: Int, padding: CGFloat = 6) -> PageMargins? {
        guard let whole = uncroppedBounds(pageIndex: pageIndex), whole.width > 0, whole.height > 0 else { return nil }
        // A pixel a point, less for sheets.
        let scale = min(1, 1200 / max(whole.width, whole.height))
        let found: CGRect? = withUncroppedPicture(pageIndex: pageIndex, scale: scale) { pixels, width, height, stride, components in
            PageContentFinder.contentBounds(pixels: pixels, width: width, height: height, stride: stride, components: components)
        } ?? nil
        guard let found else { return nil }
        let content = CGRect(x: found.minX / scale, y: found.minY / scale, width: found.width / scale, height: found.height / scale)
            .insetBy(dx: -padding, dy: -padding)
        return PageMargins(leaving: content, of: CGRect(origin: .zero, size: whole.size))
    }
}
