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

// Compare Documents' overlay: each page of the revision drawn with the original's page over it,
// what's in both in grey, only in the original in red and only in the revision in green. For
// drawings, whose lines the text comparison can't compare.

/// How the original's page is laid over the revision's: a point p on it goes to p × scale + offset.
struct OverlayPlacement: Equatable, Sendable {
    var scale: CGFloat = 1
    var offset = CGVector.zero

    /// Where the original's page is laid with neither text nor lines to go by: at the same
    /// top-left corner, and the same size if it's the same sheet printed at another.
    init(original: CGRect, revised: CGRect) {
        if original.height > 0, revised.height > 0, original.width > 0,
           abs(original.width / original.height / (revised.width / revised.height) - 1) < 0.01,
           abs(revised.width / original.width - 1) > 0.005 {
            scale = revised.width / original.width
        }
        offset = CGVector(dx: revised.minX - original.minX * scale, dy: revised.minY - original.minY * scale)
    }

    init(scale: CGFloat = 1, offset: CGVector = .zero) {
        self.scale = scale
        self.offset = offset
    }

    func original(_ rect: CGRect) -> CGRect {
        CGRect(x: (rect.minX - offset.dx) / scale, y: (rect.minY - offset.dy) / scale, width: rect.width / scale, height: rect.height / scale)
    }

    func revised(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX * scale + offset.dx, y: rect.minY * scale + offset.dy, width: rect.width * scale, height: rect.height * scale)
    }

    func moved(by nudge: CGVector) -> OverlayPlacement {
        OverlayPlacement(scale: scale, offset: CGVector(dx: offset.dx + nudge.dx, dy: offset.dy + nudge.dy))
    }
}

/// How a page of the revision differs from the original's page over it.
public enum PageChange: Sendable, Equatable {
    /// It isn't in the original.
    case added
    /// What's drawn on it differs, and maybe its text too.
    case drawing
    /// Only words that are listed as changed.
    case text
}

/// Lines up the pages of two documents, and draws them over each other.
actor PageOverlay {
    /// A word on a page, to line pages up by.
    struct Word: Sendable {
        let text: String
        let at: CGPoint
    }

    private let original: PDFRenderActor
    private let revised: PDFRenderActor
    private let originalBounds: [CGRect]
    private let revisedBounds: [CGRect]
    private let originalWords: [Int: [Word]]
    private let revisedWords: [Int: [Word]]
    /// For each of the revision's pages, the original's drawn over it, if any.
    private var pairs: [Int?]
    private var nudges: [Int: CGVector] = [:]
    /// By the revision's page, and the original's it was worked out for.
    private var placements: [Int: (page: Int, placement: OverlayPlacement)] = [:]

    init(original: PDFRenderActor, revised: PDFRenderActor, originalBounds: [CGRect], revisedBounds: [CGRect],
         pairs: [Int?], comparison: DocumentComparison?) {
        self.original = original
        self.revised = revised
        self.originalBounds = originalBounds
        self.revisedBounds = revisedBounds
        self.pairs = pairs
        originalWords = Self.words(of: comparison?.original)
        revisedWords = Self.words(of: comparison?.revised)
    }

    private static func words(of text: ComparedText?) -> [Int: [Word]] {
        Dictionary(grouping: (text?.words ?? []).filter { $0.rects.count == 1 }, by: \.pageIndex)
            .mapValues { $0.map { Word(text: $0.text, at: $0.rects[0].origin) } }
    }

    func setOriginalPage(_ page: Int?, over revisedPage: Int) {
        guard pairs.indices.contains(revisedPage) else { return }
        pairs[revisedPage] = page
        nudges[revisedPage] = nil
    }

    func setNudge(_ nudge: CGVector, on page: Int) {
        nudges[page] = nudge
    }

    // MARK: Drawing

    /// `image` (the revision's page `page`, the part of it in `rect`, at `scale`) with the original's
    /// over it. As it was if that can't be drawn.
    func overlaid(_ image: CGImage, page: Int, rect: CGRect, scale: CGFloat) async -> CGImage {
        await overlaid(image, page: page, rect: rect, scale: scale, original: original)
    }

    /// As above, with the original's page drawn by `original`.
    private func overlaid(_ image: CGImage, page: Int, rect: CGRect, scale: CGFloat, original: PDFRenderActor) async -> CGImage {
        guard pairs.indices.contains(page) else { return image }
        guard let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return image }
        let size = CGSize(width: image.width, height: image.height)
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(origin: .zero, size: size))
        if let originalPage = pairs[page], originalBounds.indices.contains(originalPage) {
            let placement = await placement(on: page, original: originalPage).moved(by: nudges[page] ?? .zero)
            let part = placement.original(rect).intersection(originalBounds[originalPage])
            if !part.isNull, part.width > 0, part.height > 0 {
                guard let drawn = try? await original.renderPageDetail(pageIndex: originalPage, rect: part, scale: scale * placement.scale) else { return image }
                let place = placement.revised(drawn.rect)
                var box = CGRect(x: (place.minX - rect.minX) * scale, y: (place.minY - rect.minY) * scale,
                                 width: CGFloat(drawn.image.width), height: CGFloat(drawn.image.height))
                // Whole pixels when it's all but there, so that lines the same in both stay as sharp.
                if abs(box.minX - box.minX.rounded()) < 0.02, abs(box.minY - box.minY.rounded()) < 0.02 {
                    box.origin = CGPoint(x: box.minX.rounded(), y: box.minY.rounded())
                }
                context.draw(drawn.image, in: CGRect(x: box.minX, y: size.height - box.maxY, width: box.width, height: box.height))
            }
        }
        return Self.combined(original: context, revised: image) ?? image
    }

    private static func combined(original: CGContext, revised: CGImage) -> CGImage? {
        guard let under = original.data, let over = revised.dataProvider?.data, let pixels = CFDataGetBytePtr(over) else { return nil }
        let width = revised.width, height = revised.height
        let count = width * height * 4
        let out = UnsafeMutablePointer<UInt8>.allocate(capacity: count)
        guard CFDataGetLength(over) >= revised.bytesPerRow * height,
              vp_overlay_pages(under.assumingMemoryBound(to: UInt8.self), Int32(original.bytesPerRow), 4,
                               pixels, Int32(revised.bytesPerRow), Int32(revised.bitsPerPixel / 8),
                               Int32(width), Int32(height), out, Int32(width * 4)) == 0 else {
            out.deallocate()
            return nil
        }
        let data = Data(bytesNoCopy: out, count: count, deallocator: .custom { pointer, _ in pointer.deallocate() })
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    // MARK: Finding what changed

    /// How page `page` differs, nil if it doesn't; drawn by `renderers`, so that checking every page
    /// doesn't hold up those on show. `changedText` is where words changed, on each document's page.
    func change(on page: Int, renderers: (original: PDFRenderActor, revised: PDFRenderActor), changedText: (original: [Int: [CGRect]], revised: [Int: [CGRect]])) async -> PageChange? {
        guard pairs.indices.contains(page), revisedBounds.indices.contains(page) else { return nil }
        guard let originalPage = pairs[page] else { return .added }
        let words = changedText.revised[page] ?? []
        let longest = max(revisedBounds[page].width, revisedBounds[page].height)
        guard longest > 0 else { return nil }
        // Enough for a thin line to show, on a large sheet too.
        let scale = min(2, 2400 / longest)
        guard let drawn = try? await renderers.revised.renderPage(pageIndex: page, scale: scale) else { return words.isEmpty ? nil : .text }
        let image = await overlaid(drawn.image, page: page, rect: drawn.nativeBounds, scale: scale, original: renderers.original)
        let placement = await placement(on: page, original: originalPage).moved(by: nudges[page] ?? .zero)
        let boxes = (words + (changedText.original[originalPage] ?? []).map(placement.revised)).flatMap { rect -> [Int32] in
            let box = rect.insetBy(dx: -2, dy: -2).offsetBy(dx: -drawn.nativeBounds.minX, dy: -drawn.nativeBounds.minY)
            return [box.minX * scale, box.minY * scale, box.maxX * scale, box.maxY * scale].map { Int32(clamping: Int($0.rounded())) }
        }
        guard image !== drawn.image, let data = image.dataProvider?.data, let pixels = CFDataGetBytePtr(data) else { return words.isEmpty ? nil : .text }
        var inText: Int32 = 0, elsewhere: Int32 = 0
        guard vp_overlay_count_colored(pixels, Int32(image.bytesPerRow), Int32(image.width), Int32(image.height), boxes, Int32(boxes.count / 4), &inText, &elsewhere) == 0 else { return nil }
        if elsewhere >= Self.leastChange { return .drawing }
        // Words can be taken as changed that look the same, such as ones on every sheet matched with
        // another sheet's.
        return inText > 0 ? .text : nil
    }

    /// The fewest coloured pixels that count as a change to a page's drawing: about what one small
    /// letter changed for another makes. The same page plotted a little off makes none.
    static let leastChange: Int32 = 5

    // MARK: Lining up

    /// Where the original's page goes on the revision's, before any nudge.
    func placement(on page: Int, original originalPage: Int) async -> OverlayPlacement {
        if let known = placements[page], known.page == originalPage { return known.placement }
        let start = OverlayPlacement(original: originalBounds[originalPage], revised: revisedBounds[page])
        let found: OverlayPlacement
        if let byText = Self.placement(original: originalWords[originalPage] ?? [], revised: revisedWords[page] ?? [], start: start) {
            found = byText
        } else {
            found = await placementByLines(on: page, original: originalPage, start: start)
        }
        placements[page] = (originalPage, found)
        return found
    }

    /// Lines the pages up by the words found once on each: where most of them moved by the same
    /// amount. Nil if too few agree.
    static func placement(original: [Word], revised: [Word], start: OverlayPlacement) -> OverlayPlacement? {
        func once(_ words: [Word]) -> [String: CGPoint] {
            Dictionary(grouping: words, by: \.text).compactMapValues { $0.count == 1 ? $0[0].at : nil }
        }
        let there = once(revised)
        let moves = once(original).compactMap { text, at -> (at: CGPoint, by: CGVector)? in
            guard let to = there[text] else { return nil }
            return (at, CGVector(dx: to.x - at.x * start.scale, dy: to.y - at.y * start.scale))
        }
        // The move the most others are within a point of.
        var best: [CGVector] = []
        for candidate in moves.prefix(400) {
            let near = moves.filter { abs($0.by.dx - candidate.by.dx) < 1 && abs($0.by.dy - candidate.by.dy) < 1 }
            if near.count > best.count { best = near.map(\.by) }
        }
        guard best.count >= 3, Double(best.count) >= 0.2 * Double(moves.count) else { return nil }
        let found = CGVector(dx: median(best.map(\.dx)), dy: median(best.map(\.dy)))
        // Not moved, but for rounding.
        if hypot(found.dx - start.offset.dx, found.dy - start.offset.dy) < 0.3 { return start }
        return OverlayPlacement(scale: start.scale, offset: found)
    }

    private static func median(_ values: [CGFloat]) -> CGFloat {
        let sorted = values.sorted()
        return sorted[sorted.count / 2]
    }

    /// Lines the pages up by what's drawn, for drawings whose text is lines too: how much there is
    /// in each column and row of one, against the other moved across and down.
    private func placementByLines(on page: Int, original originalPage: Int, start: OverlayPlacement) async -> OverlayPlacement {
        let bounds = revisedBounds[page], longest = max(bounds.width, bounds.height)
        guard longest > 0 else { return start }
        let scale = min(4, 3000 / longest)
        guard let there = try? await revised.renderPage(pageIndex: page, scale: scale),
              let here = try? await original.renderPage(pageIndex: originalPage, scale: scale * start.scale),
              let a = Self.profiles(of: here.image), let b = Self.profiles(of: there.image) else { return start }
        let dx = Self.shift(from: a.columns, to: b.columns), dy = Self.shift(from: a.rows, to: b.rows)
        return start.moved(by: CGVector(dx: dx / scale, dy: dy / scale))
    }

    private static func profiles(of image: CGImage) -> (columns: [Float], rows: [Float])? {
        guard let data = image.dataProvider?.data, let pixels = CFDataGetBytePtr(data), CFDataGetLength(data) >= image.bytesPerRow * image.height else { return nil }
        var columns = [Float](repeating: 0, count: image.width), rows = [Float](repeating: 0, count: image.height)
        guard vp_ink_profiles(pixels, Int32(image.bytesPerRow), Int32(image.bitsPerPixel / 8), Int32(image.width), Int32(image.height), &columns, &rows) == 0 else { return nil }
        return (columns, rows)
    }

    /// How far `a` has to move to match `b` best, up to a tenth of its length: 0 unless that's
    /// clearly better than leaving it.
    static func shift(from a: [Float], to b: [Float]) -> CGFloat {
        let limit = min(a.count, b.count) / 10
        guard limit > 1 else { return 0 }
        // How it changes along the page, so that lines count for more than shaded areas.
        func edges(_ v: [Float]) -> [Float] { zip(v.dropFirst(), v).map { $0 - $1 } }
        let a = edges(a), b = edges(b)
        let size = (a.reduce(0) { $0 + $1 * $1 } * b.reduce(0) { $0 + $1 * $1 }).squareRoot()
        guard size > 0 else { return 0 }
        func match(_ shift: Int) -> Float {
            var sum: Float = 0
            for i in max(0, -shift)..<min(a.count, b.count - shift) { sum += a[i] * b[i + shift] }
            return sum / size
        }
        let matches = (-limit...limit).map(match)
        guard let best = matches.indices.max(by: { matches[$0] < matches[$1] }),
              matches[best] > 0.4, matches[best] > matches[limit] + 0.05 else { return 0 }
        return CGFloat(best - limit)
    }

    // MARK: Pairing pages

    /// Which of the original's pages goes with each of the revision's: the one whose text it has the
    /// most of, in order; between those, one for one as far as they go. By number when no text matches.
    static func pairs(anchors: [CompareAnchor], originalCount: Int, revisedCount: Int) -> [Int?] {
        var votes: [Int: [Int: Int]] = [:]
        for anchor in anchors { votes[anchor.revised.pageIndex, default: [:]][anchor.original.pageIndex, default: 0] += 1 }
        let candidates = votes.flatMap { revised, pages in pages.map { (revised: revised, original: $0.key, votes: $0.value) } }
            .sorted { ($1.votes, $0.revised, $0.original) < ($0.votes, $1.revised, $1.original) }
        var result = [Int?](repeating: nil, count: revisedCount)
        for candidate in candidates where result.indices.contains(candidate.revised) && candidate.original < originalCount && result[candidate.revised] == nil {
            // Pages stay in order, so one paired before leaves the rest their own side of it.
            let inOrder = result.indices.allSatisfy { other in
                result[other].map { other < candidate.revised ? $0 < candidate.original : $0 > candidate.original } ?? true
            }
            if inOrder { result[candidate.revised] = candidate.original }
        }
        var nextOriginal = 0, start = 0
        for end in 0...revisedCount where end == revisedCount || result[end] != nil {
            let limit = end < revisedCount ? result[end]! : originalCount
            for page in start..<end where nextOriginal + page - start < limit { result[page] = nextOriginal + page - start }
            nextOriginal = limit + 1
            start = end + 1
        }
        return result
    }
}
