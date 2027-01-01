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
import Synchronization

/// What a page's pictures say about whether it has text nothing has read.
enum PageScan: UInt8, Sendable {
    /// The page's text is its own, or it has no pictures to speak of.
    case none
    /// No text at all: a scan (or a blank page).
    case whole
    /// Text, and a picture with hardly any over it, which may be a scan too: a stamped or typed-on
    /// scan, or one pasted into a page. Or a photo, which only looking at it tells.
    case part

    init(_ summary: mupdf_scan_summary) {
        if summary.text_chars == 0 {
            self = .whole
        } else if summary.unread_fraction >= 0.08, summary.hidden_image_chars < 5,
                  Float(summary.image_chars) < 1200 * summary.image_fraction {
            // Invisible text over a picture is text recognized before. Some scanners put it
            // behind the picture instead, visible as far as the PDF says, but then there's a
            // page's worth of it.
            self = .part
        } else {
            self = .none
        }
    }

    init(stext: FZStextPage, bounds: fz_rect) {
        var summary = mupdf_scan_summary()
        mupdf_stext_scan_summary(stext, bounds, &summary)
        self.init(summary)
    }
}

/// A page's plain text in the forms that tell whether it can hold a match.
struct PageSearchText: Sendable {
    let plain: String
    /// `plain` with its lines joined (`PDFSearchActor.joiningWrappedLines`); nil where that
    /// changes nothing, so as not to keep or search the same text again.
    let joined: String?
    let unhyphenated: String?
    let hyphenated: String?
    let scan: PageScan
    let bounds: CGRect

    init(plain: String, scan: PageScan, bounds: CGRect) {
        self.plain = plain
        self.scan = scan
        self.bounds = bounds
        let joined = PDFSearchActor.joiningWrappedLines(plain)
        // The other two differ only at a hyphen ending a line, which most pages haven't got.
        let endsLineInHyphen = plain.range(of: "[-\u{2010}][ \\t]*\\n", options: .regularExpression) != nil
        let unhyphenated = endsLineInHyphen ? PDFSearchActor.joiningWrappedLines(plain, droppingHyphens: true) : joined
        let hyphenated = endsLineInHyphen ? PDFSearchActor.joiningWrappedLines(plain, keepingHyphens: true) : joined
        self.joined = joined == plain ? nil : joined
        self.unhyphenated = unhyphenated == joined ? nil : unhyphenated
        self.hyphenated = hyphenated == joined ? nil : hyphenated
    }

    var byteCount: Int {
        128 + plain.utf8.count + (joined?.utf8.count ?? 0) + (unhyphenated?.utf8.count ?? 0) + (hyphenated?.utf8.count ?? 0)
    }
}

/// A page's text as matches are found in it (`StructuredPage.searchableIndex`), with where each
/// UTF-16 unit is on the page.
struct PageSearchIndex: Sendable {
    let text: String
    let lineBreakHyphens: [Int]
    let droppedHyphens: [Int]
    /// Maps the quads to the page: not the identity for recognized text on a slanted scan.
    let transform: CGAffineTransform
    private let quads: Quads

    /// In MuPDF's own precision, and as rectangles where they all are, as on most pages: a
    /// quarter or an eighth of the size of the quads themselves. A NaN is a unit without one.
    private enum Quads: Sendable {
        case upright([SIMD4<Float>])
        case any([SIMD8<Float>])
    }

    init(_ page: StructuredPage) {
        let (text, quads, hyphens, dropped) = page.searchableIndex
        self.text = text
        lineBreakHyphens = hyphens
        droppedHyphens = dropped
        transform = page.pageTransform
        let isUpright = quads.allSatisfy { quad in
            guard let q = quad else { return true }
            return q.ul.y == q.ur.y && q.ll.y == q.lr.y && q.ul.x == q.ll.x && q.ur.x == q.lr.x
        }
        if isUpright {
            self.quads = .upright(quads.map { quad in
                guard let q = quad else { return SIMD4(repeating: .nan) }
                return SIMD4(Float(q.ul.x), Float(q.ul.y), Float(q.lr.x), Float(q.lr.y))
            })
        } else {
            self.quads = .any(quads.map { quad in
                guard let q = quad else { return SIMD8(repeating: .nan) }
                return SIMD8(Float(q.ul.x), Float(q.ul.y), Float(q.ur.x), Float(q.ur.y),
                             Float(q.ll.x), Float(q.ll.y), Float(q.lr.x), Float(q.lr.y))
            })
        }
    }

    /// Where unit `index` is, before `transform`.
    func quad(at index: Int) -> PDFQuad? {
        func point(_ x: Float, _ y: Float) -> CGPoint { CGPoint(x: CGFloat(x), y: CGFloat(y)) }
        switch quads {
        case .upright(let list):
            guard index < list.count, !list[index].x.isNaN else { return nil }
            let q = list[index]
            return PDFQuad(ul: point(q[0], q[1]), ur: point(q[2], q[1]), ll: point(q[0], q[3]), lr: point(q[2], q[3]))
        case .any(let list):
            guard index < list.count, !list[index][0].isNaN else { return nil }
            let q = list[index]
            return PDFQuad(ul: point(q[0], q[1]), ur: point(q[2], q[3]), ll: point(q[4], q[5]), lr: point(q[6], q[7]))
        }
    }

    var byteCount: Int {
        let quadBytes = switch quads {
        case .upright(let list): list.count * 16
        case .any(let list): list.count * 32
        }
        return 128 + text.utf8.count + (lineBreakHyphens.count + droppedHyphens.count) * 8 + quadBytes
    }
}

/// The text searches have read from an open document, so the next search needn't read it again:
/// reading it is nearly all of the time a search takes. Belongs to one copy of the file as opened
/// (`SearchWorkerPool`), so a page edited, redacted or rotated, which opens it again, starts anew.
///
/// All documents share one limit. What's over it isn't kept, rather than taking the place of
/// something older: every search goes through every page, so whatever was put out would be
/// needed again by the next one.
final class PageTextCache: Sendable {
    /// Bytes all caches may hold together: about 5,000 pages of dense text with their positions,
    /// and several times that of plain text.
    static let sharedLimit = min(256 << 20, Int(ProcessInfo.processInfo.physicalMemory / 64))
    private static let sharedBytes = Atomic<Int>(0)

    /// Bytes held by every document's cache.
    static var totalBytes: Int { sharedBytes.load(ordering: .relaxed) }

    private struct State {
        var texts: [PageSearchText?]
        var indexes: [PageSearchIndex?]
        /// What recognition read, with the result it's from.
        var recognized: [Int: (result: PDFOCRPageResult, index: PageSearchIndex)] = [:]
        /// Kept even when the text isn't; nil for a page not read yet.
        var scans: [PageScan?]
        var bytes = 0
    }
    private let state: Mutex<State>
    private let limit: Int
    private let memoryPressure: any DispatchSourceMemoryPressure

    init(pageCount: Int, limit: Int = PageTextCache.sharedLimit) {
        self.limit = limit
        state = Mutex(State(texts: Array(repeating: nil, count: pageCount), indexes: Array(repeating: nil, count: pageCount),
                            scans: Array(repeating: nil, count: pageCount)))
        memoryPressure = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .global(qos: .utility))
        memoryPressure.setEventHandler { [weak self] in self?.removeAll() }
        memoryPressure.activate()
    }

    deinit {
        memoryPressure.cancel()
        let bytes = state.withLock { $0.bytes }
        Self.sharedBytes.subtract(bytes, ordering: .relaxed)
    }

    /// Whether `bytes` more fit, counting them if so.
    private func reserve(_ bytes: Int) -> Bool {
        let total = Self.sharedBytes.add(bytes, ordering: .relaxed).newValue
        if total <= limit { return true }
        Self.sharedBytes.subtract(bytes, ordering: .relaxed)
        return false
    }

    func text(_ page: Int) -> PageSearchText? { state.withLock { $0.texts[page] } }

    func keep(_ text: PageSearchText, page: Int) {
        let bytes = text.byteCount
        let fits = reserve(bytes)
        let kept = state.withLock { state in
            state.scans[page] = text.scan
            guard fits, state.texts[page] == nil else { return false }
            state.texts[page] = text
            state.bytes += bytes
            return true
        }
        if fits, !kept { Self.sharedBytes.subtract(bytes, ordering: .relaxed) }
    }

    func index(_ page: Int) -> PageSearchIndex? { state.withLock { $0.indexes[page] } }

    func keep(_ index: PageSearchIndex, page: Int) {
        let bytes = index.byteCount
        guard reserve(bytes) else { return }
        let kept = state.withLock { state in
            guard state.indexes[page] == nil else { return false }
            state.indexes[page] = index
            state.bytes += bytes
            return true
        }
        if !kept { Self.sharedBytes.subtract(bytes, ordering: .relaxed) }
    }

    /// The text recognized on a page, as matches are found in it.
    func recognizedIndex(_ result: PDFOCRPageResult, page: Int, bounds: CGRect) -> PageSearchIndex {
        if let known = state.withLock({ $0.recognized[page] }), known.result == result { return known.index }
        let index = PageSearchIndex(result.structuredPage(bounds: bounds))
        let bytes = index.byteCount
        guard reserve(bytes) else { return index }
        let replaced = state.withLock { state in
            let old = state.recognized.updateValue((result, index), forKey: page)?.index.byteCount ?? 0
            state.bytes += bytes - old
            return old
        }
        Self.sharedBytes.subtract(replaced, ordering: .relaxed)
        return index
    }

    /// Which pages may have text nothing has read, once every page's text has been; nil before.
    var scannedPages: (whole: [Int], part: [Int])? {
        let scans = state.withLock { $0.scans }
        guard !scans.contains(where: { $0 == nil }) else { return nil }
        return (scans.indices.filter { scans[$0] == .whole }, scans.indices.filter { scans[$0] == .part })
    }

    /// Forgets the text, which the next search reads again.
    func removeAll() {
        // The text itself is released here, outside the lock.
        let old = state.withLock { state in
            defer {
                state.texts = Array(repeating: nil, count: state.texts.count)
                state.indexes = Array(repeating: nil, count: state.indexes.count)
                state.recognized = [:]
                state.bytes = 0
            }
            return state
        }
        Self.sharedBytes.subtract(old.bytes, ordering: .relaxed)
    }
}
