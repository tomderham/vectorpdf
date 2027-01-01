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
import Synchronization
import MuPDFBridge

/// One search worker: its own copy of the document on an independent context (one search uses it
/// at a time). Cloned contexts share MuPDF's allocation lock, taken for every allocation and
/// reference count, so workers on clones extract text no faster than one; with their own store and
/// locks they don't wait on each other.
final class SearchResource: @unchecked Sendable {
    let ctx: FZContext
    let doc: FZDocument
    /// The layer states last given to `doc`; empty for the document's own.
    private var layerStates = PDFLayerStates()

    /// Shows and hides layers to match the document on screen, so text in hidden layers isn't
    /// found. Only while no search is using this worker.
    func applyLayerStates(_ states: PDFLayerStates) {
        guard states != layerStates, !states.isEmpty else { return }
        if states.apply(ctx: ctx, doc: doc) {
            layerStates = states
        }
    }

    init(filePath: String, password: String?) throws {
        guard let ctx = mupdf_context_create_independent(16 * 1024 * 1024) else {
            throw PDFError.openFailed("Failed to create a context for search")
        }
        var docPtr: FZDocument?
        var errorMsg: UnsafePointer<CChar>?
        let ret = mupdf_document_open(ctx, filePath, &docPtr, &errorMsg)
        guard ret == 0, let d = docPtr else {
            let msg = errorMsg != nil ? String(cString: errorMsg!) : "Failed to open document for search"
            mupdf_context_drop_independent(ctx)
            throw PDFError.openFailed(msg)
        }

        // Authenticate this worker's independent document instance.
        var needsPassword: Int32 = 0
        mupdf_document_needs_password(ctx, d, &needsPassword, &errorMsg)
        if needsPassword != 0 {
            var authenticated: Int32 = 0
            if let password {
                mupdf_document_authenticate_password(ctx, d, password, &authenticated, &errorMsg)
            }
            guard authenticated != 0 else {
                mupdf_document_drop(ctx, d)
                mupdf_context_drop_independent(ctx)
                throw password == nil ? PDFError.passwordRequired : PDFError.incorrectPassword
            }
        }
        self.ctx = ctx
        self.doc = d
    }

    var pageCount: Int {
        var count: Int32 = 0
        mupdf_document_count_pages(ctx, doc, &count, nil)
        return Int(count)
    }

    deinit {
        mupdf_document_drop(ctx, doc)
        mupdf_context_drop_independent(ctx)
    }
}

/// The open document's search workers. A search checks workers out, opening more as it needs
/// them, and returns them when it finishes; up to `capacity` stay open for the next search.
/// Searches still running hold on to theirs, so `close` (another document opened) never frees a
/// document in use; it only stops them and drops the idle ones.
final class SearchWorkerPool: Sendable {
    let filePath: String
    let password: String?
    let capacity: Int
    /// How long the pool waits, with no worker in use, before closing all but one idle worker.
    /// Each holds its own copy of the document (for a large one, its whole object table), so
    /// they aren't kept for the rest of the session; the next search opens them again.
    let idleTrimDelay: TimeInterval

    private struct State {
        var idle: [SearchResource]
        var closed = false
        /// Workers checked out and not yet checked in.
        var inUse = 0
        /// Counts check-outs, so a trim scheduled before the latest search knows to skip.
        var checkOuts = 0
    }
    private let state: Mutex<State>
    let pageCount: Int
    /// The layer states workers are given as they're checked out (empty for the document's own),
    /// and the text read with them.
    private let layers: Mutex<(states: PDFLayerStates, cache: PageTextCache)>
    /// The pages with something cropped off, once a search has needed to know; and those of them
    /// where what's cropped off couldn't all be searched, as it's (partly) a picture.
    private let cropping = Mutex<(cropped: Set<Int>?, unsearched: Set<Int>)>((nil, []))

    func croppedPages(using worker: SearchResource) -> Set<Int> {
        if let known = cropping.withLock({ $0.cropped }) { return known }
        let cropped = Set((0..<pageCount).filter { mupdf_pdf_page_is_cropped(worker.ctx, worker.doc, Int32($0)) != 0 })
        cropping.withLock { $0.cropped = cropped }
        return cropped
    }

    func noteUnsearchedCroppedParts(onPage page: Int) { cropping.withLock { _ = $0.unsearched.insert(page) } }

    var pagesWithUnsearchedCroppedParts: Set<Int> { cropping.withLock { $0.unsearched } }

    init(first: SearchResource, filePath: String, password: String?, capacity: Int, idleTrimDelay: TimeInterval = 60) {
        self.filePath = filePath
        self.password = password
        self.capacity = capacity
        self.idleTrimDelay = idleTrimDelay
        self.pageCount = first.pageCount
        self.state = Mutex(State(idle: [first]))
        self.layers = Mutex((PDFLayerStates(), PageTextCache(pageCount: first.pageCount)))
    }

    /// The text read so far. Ask for it before checking out a worker to fill it: a worker checked
    /// out after shows the same layers, or if they've changed since, a newer cache is in use.
    var textCache: PageTextCache { layers.withLock { $0.cache } }

    var isClosed: Bool { state.withLock { $0.closed } }

    /// Workers waiting for the next search, each with the document open.
    var idleCount: Int { state.withLock { $0.idle.count } }

    /// Shows and hides layers in every worker from the next search on.
    func setLayerStates(_ states: PDFLayerStates) {
        layers.withLock { layers in
            guard states != layers.states else { return }
            // The text read so far may be missing a layer now shown, or have one now hidden.
            layers = (states, PageTextCache(pageCount: pageCount))
        }
    }

    /// An idle worker, or a new one; nil once closed or if the document can't be opened again.
    func checkOut() -> SearchResource? {
        let (idle, closed) = state.withLock { state -> (SearchResource?, Bool) in
            guard !state.closed else { return (nil, true) }
            state.inUse += 1
            state.checkOuts += 1
            return (state.idle.popLast(), false)
        }
        guard !closed else { return nil }
        guard let worker = idle ?? (try? SearchResource(filePath: filePath, password: password)) else {
            state.withLock { $0.inUse -= 1 }
            return nil
        }
        worker.applyLayerStates(layers.withLock { $0.states })
        return worker
    }

    func checkIn(_ worker: SearchResource) {
        // A worker that isn't kept is released here, outside the lock.
        let (_, idleSince) = state.withLock { state -> (SearchResource?, Int?) in
            state.inUse -= 1
            let released: SearchResource?
            if !state.closed, state.idle.count < capacity {
                state.idle.append(worker)
                released = nil
            } else {
                released = worker
            }
            return (released, state.inUse == 0 && !state.closed ? state.checkOuts : nil)
        }
        if let idleSince { scheduleTrim(ifStillIdleSince: idleSince) }
    }

    /// Closes all but one idle worker once the pool has had nothing checked out for
    /// `idleTrimDelay`, unless a search started meanwhile.
    private func scheduleTrim(ifStillIdleSince checkOuts: Int) {
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + idleTrimDelay) { [weak self] in
            guard let self else { return }
            // The workers closed are released here, outside the lock.
            _ = self.state.withLock { state -> [SearchResource] in
                guard !state.closed, state.inUse == 0, state.checkOuts == checkOuts, state.idle.count > 1 else { return [] }
                defer { state.idle.removeLast(state.idle.count - 1) }
                return Array(state.idle.dropFirst())
            }
        }
    }

    func close() {
        // The idle workers are released here, outside the lock.
        _ = state.withLock { state -> [SearchResource] in
            state.closed = true
            defer { state.idle = [] }
            return state.idle
        }
    }
}

/// The pages a search has left, in the order to search them, shared by its workers.
private final class PageQueue: Sendable {
    private let state: Mutex<(pages: [Int], next: Int)>

    init(_ pages: [Int]) {
        state = Mutex((pages, 0))
    }

    func take() -> Int? {
        state.withLock { state in
            guard state.next < state.pages.count else { return nil }
            defer { state.next += 1 }
            return state.pages[state.next]
        }
    }

    /// Puts back a page taken but not searched.
    func putBack(_ page: Int) {
        state.withLock { $0.pages.append(page) }
    }
}

/// A search's worker, checked out of the pool only once there's a page whose text isn't known, so
/// a search of text already read opens no more copies of the document. Used by one task.
private final class WorkerOnDemand {
    private let pool: SearchWorkerPool
    private var worker: SearchResource?

    init(_ pool: SearchWorkerPool) {
        self.pool = pool
    }

    /// Nil if the document can't be opened again, or another has been opened.
    func get() -> SearchResource? {
        if worker == nil { worker = pool.checkOut() }
        return worker
    }

    deinit {
        if let worker { pool.checkIn(worker) }
    }
}

/// A page read by a search worker, its text loaded when first needed. Let go of it before the worker.
private final class LoadedPage {
    private let pageIndex: Int
    private let worker: WorkerOnDemand
    private var loaded: (ctx: FZContext, page: FZPage, stext: FZStextPage, bounds: fz_rect)?

    init(_ pageIndex: Int, of worker: WorkerOnDemand) {
        self.pageIndex = pageIndex
        self.worker = worker
    }

    private func load() -> (ctx: FZContext, page: FZPage, stext: FZStextPage, bounds: fz_rect)? {
        if let loaded { return loaded }
        guard let resource = worker.get() else { return nil }
        let ctx = resource.ctx
        var pagePtr: FZPage?
        guard mupdf_page_load(ctx, resource.doc, Int32(pageIndex), &pagePtr, nil) == 0, let page = pagePtr else { return nil }
        var stextPtr: FZStextPage?
        guard mupdf_stext_page_load(ctx, page, &stextPtr, nil) == 0, let stext = stextPtr else {
            mupdf_page_drop(ctx, page)
            return nil
        }
        var bounds = fz_rect()
        mupdf_page_bounds(ctx, page, &bounds, nil)
        loaded = (ctx, page, stext, bounds)
        return loaded
    }

    private static func cgRect(_ r: fz_rect) -> CGRect {
        CGRect(x: CGFloat(r.x0), y: CGFloat(r.y0), width: CGFloat(r.x1 - r.x0), height: CGFloat(r.y1 - r.y0))
    }

    /// Fast plain text, extracted in C, to pass over pages without a match.
    func searchText() -> PageSearchText? {
        guard let (ctx, _, stext, bounds) = load() else { return nil }
        var plain = ""
        if let cText = mupdf_stext_page_text(ctx, stext) {
            plain = String(cString: cText)
            mupdf_free(ctx, cText)
        }
        return PageSearchText(plain: plain, scan: PageScan(stext: stext, bounds: bounds), bounds: Self.cgRect(bounds))
    }

    func structured() -> StructuredPage? {
        guard let (_, _, stext, bounds) = load() else { return nil }
        return StructuredPage.load(fromStext: stext, pageIndex: pageIndex, pageBounds: Self.cgRect(bounds))
    }

    deinit {
        guard let loaded else { return }
        mupdf_stext_page_drop(loaded.ctx, loaded.stext)
        mupdf_page_drop(loaded.ctx, loaded.page)
    }
}

public actor PDFSearchActor {
    /// Workers for each search: one per performance core, leaving cores for rendering and the UI.
    /// Past six, a worker saves little time (about 7% on a 1,000-page document) for its memory.
    public static let defaultWorkerCount: Int = {
        let active = ProcessInfo.processInfo.activeProcessorCount
        var performanceCores: Int32 = 0
        var size = MemoryLayout<Int32>.size
        let cores = sysctlbyname("hw.perflevel0.logicalcpu", &performanceCores, &size, nil, 0) == 0 && performanceCores > 0
            ? Int(performanceCores) : active
        return max(1, min(cores, active - 2, 6))
    }()

    private let workerCount: Int
    private var pool: SearchWorkerPool?
    private var currentPath: String?
    
    /// Waited for before each page is searched, so a test can hold a search partway.
    private let beforePage: (@Sendable (Int) async -> Void)?

    public init(workerCount: Int = PDFSearchActor.defaultWorkerCount) {
        self.init(workerCount: workerCount, beforePage: nil)
    }

    init(workerCount: Int, beforePage: (@Sendable (Int) async -> Void)?) {
        self.workerCount = max(1, workerCount)
        self.beforePage = beforePage
    }
    
    /// Shows and hides layers as `states` says (from `PDFDocumentCore.layerStates`), so searches
    /// from now on don't find text in hidden layers. A newly opened document starts with its own.
    public func setLayerStates(_ states: PDFLayerStates) {
        pool?.setLayerStates(states)
    }

    public func openDocument(filePath: String, password: String? = nil) throws {
        // Keep existing document open until replacement is opened and authenticated. The other
        // workers open their copies when a search first needs them.
        let first = try SearchResource(filePath: filePath, password: password)
        pool?.close()
        self.pool = SearchWorkerPool(first: first, filePath: filePath, password: password, capacity: workerCount)
        self.currentPath = filePath
    }
    
    /// Streams search results page-by-page as they are discovered in real time, prioritizing a
    /// local ±50 page window around `nearPage` first for instant (<30ms) nearby hits. Several
    /// workers search at once, so pages arrive out of order (each page's results together, in
    /// reading order); sort them rather than assume the stream is sorted.
    /// With `includingCropped`, text cropped off pages is found too, for redacting it: it's still
    /// in the file. See `SearchResult.isOffPage` and `pagesWithUnsearchedCroppedParts`.
    public func searchStream(query: String, nearPage: Int = 0, options: SearchOptions = SearchOptions(), ocrPages: [Int: PDFOCRPageResult] = [:], includingCropped: Bool = false) -> AsyncStream<SearchResult> {
        let pool = self.pool
        let workerCount = self.workerCount
        let beforePage = self.beforePage
        return AsyncStream<SearchResult> { continuation in
            let task = Task {
                let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
                guard let pool, !pool.isClosed, !trimmed.isEmpty, pool.pageCount > 0 else {
                    continuation.finish()
                    return
                }
                let totalPages = pool.pageCount
                let cache = pool.textCache

                guard let (regex, ignored) = Self.expression(for: query, options: options) else {
                    continuation.finish()
                    return
                }
                
                // Without a worker to tell, no page's text can be read either.
                let cropped: Set<Int> = includingCropped ? WorkerOnDemand(pool).get().map(pool.croppedPages) ?? [] : []

                // Build 3-slice prioritized search sequence:
                // 1. Local ±50 page window around nearPage (immediate ~30ms hits)
                // 2. Forward from localEnd+1 to totalPages
                // 3. Backward from 0 to localStart-1
                let clampedNear = min(max(nearPage, 0), totalPages - 1)
                let localStart = max(0, clampedNear - 50)
                let localEnd = min(totalPages - 1, clampedNear + 50)
                let localSlice = Array(localStart...localEnd)
                let forwardSlice = (localEnd + 1 < totalPages) ? Array((localEnd + 1)..<totalPages) : []
                let backwardSlice = (localStart > 0) ? Array(0..<localStart) : []
                let queue = PageQueue(localSlice + forwardSlice + backwardSlice)
                
                // Workers take the next page from the shared queue, so the pages around nearPage
                // still report first. Cancelling this task cancels them all.
                @Sendable func searchPages() async {
                    let worker = WorkerOnDemand(pool)
                    var pagesDone = 0
                    // Stop too when another document is opened.
                    while !Task.isCancelled, !pool.isClosed, let pageIdx = queue.take() {
                        await beforePage?(pageIdx)
                        let results = autoreleasepool { () -> [SearchResult]? in
                            let shown = Self.matches(onPage: pageIdx, of: worker, cache: cache, regex: regex, ignored: ignored, ocr: ocrPages[pageIdx])
                            guard cropped.contains(pageIdx), let shown else { return shown }
                            return Self.addingCroppedMatches(to: shown, onPage: pageIdx, of: worker, pool: pool, regex: regex, ignored: ignored)
                        }
                        guard let results else {
                            queue.putBack(pageIdx)
                            return
                        }
                        for result in results {
                            continuation.yield(result)
                        }
                        pagesDone += 1
                        if pagesDone % 5 == 0 {
                            await Task.yield()
                        }
                    }
                }
                await withTaskGroup(of: Void.self) { group in
                    for _ in 0..<min(workerCount, totalPages) {
                        group.addTask { await searchPages() }
                    }
                }
                // Any page put back when the others had already finished.
                await searchPages()
                // MuPDF's store is shared by every context and bounded by its own limit, which
                // evicts only what nothing is using; emptying it would free items other
                // threads are using (see Vendor/README.md, Backported patches).
                continuation.finish()
            }
            
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    /// What `query` looks for, and what it looks past; nil for a pattern that isn't one.
    private static func expression(for query: String, options: SearchOptions) -> (regex: NSRegularExpression, ignored: NSRegularExpression?)? {
        var pattern: String
        if options.isRegex {
            pattern = query
        } else if options.smartSearch {
            pattern = SmartRegexBuilder.buildPattern(from: query)
        } else {
            pattern = SmartRegexBuilder.buildLiteralPattern(from: query)
        }
        if options.wholeWord { pattern = SmartRegexBuilder.applyWholeWord(pattern) }
        guard !pattern.isEmpty,
              let regex = try? NSRegularExpression(pattern: pattern, options: options.matchCase ? [] : [.caseInsensitive]) else { return nil }
        let ignored = options.smartSearch && !options.isRegex ? IgnoredSearchPattern.combinedRegex(options.ignoredPatterns) : nil
        return (regex, ignored)
    }

    /// Pages that may have text nothing has read (see `PageScan`), known once a search has gone
    /// through the document; nil before.
    func scannedPages() -> (whole: [Int], part: [Int])? {
        pool?.textCache.scannedPages
    }

    /// The matches on one page, in reading order: in its text, and in what recognition read in
    /// its pictures. Uses only `worker` (and `cache`, which any may), so workers can run it at the
    /// same time. Nil if the page's text isn't known and there's no worker to read it.
    private static func matches(onPage pageIdx: Int, of worker: WorkerOnDemand, cache: PageTextCache, regex: NSRegularExpression, ignored: NSRegularExpression?, ocr: PDFOCRPageResult?) -> [SearchResult]? {
        let knownText = cache.text(pageIdx)
        let page = LoadedPage(pageIdx, of: worker)
        let text: PageSearchText
        if let knownText {
            text = knownText
        } else {
            guard worker.get() != nil else { return nil }
            // A page that can't be read has nothing to find.
            guard let read = page.searchText() else { return [] }
            text = read
            cache.keep(text, page: pageIdx)
        }

        func matches(_ text: String) -> Bool {
            regex.firstMatch(in: text, options: [], range: NSRange(location: 0, length: (text as NSString).length)) != nil
        }
        // A phrase wrapping onto the next line can have a margin line number
        // between its halves in the plain text, or a hyphen splitting a word; the
        // index below moves the numbers aside and joins the word.
        // Ignored patterns can split a phrase too ("Header(#6820) field").
        func withoutIgnored(_ text: String) -> String {
            ignored.map { $0.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length), withTemplate: "") } ?? text
        }
        let joined = text.joined ?? text.plain
        let others = [text.unhyphenated, text.hyphenated].compactMap { $0 }
        let hasStextMatch = matches(text.plain) || text.joined.map(matches) == true || others.contains(where: matches)
            || (ignored != nil && (matches(withoutIgnored(joined)) || others.contains { matches(withoutIgnored($0)) }))

        var results: [SearchResult] = []
        if hasStextMatch {
            let index: PageSearchIndex
            if let known = cache.index(pageIdx) {
                index = known
            } else {
                guard worker.get() != nil else { return nil }
                guard let structured = page.structured() else { return [] }
                index = PageSearchIndex(structured)
                cache.keep(index, page: pageIdx)
            }
            results = Self.matches(in: index, onPage: pageIdx, regex: regex, ignored: ignored)
        }
        guard let ocr, !ocr.lines.isEmpty else { return results }
        let recognized = Self.matches(in: cache.recognizedIndex(ocr, page: pageIdx, bounds: text.bounds), onPage: pageIdx, regex: regex, ignored: ignored)
        // Each among the page's own by how far down it is.
        for result in recognized {
            let top = result.rect.minY
            results.insert(result, at: results.firstIndex { $0.rect.minY > top } ?? results.count)
        }
        return results
    }

    /// `shown`, a cropped page's matches, with those in what's cropped off it, in reading order.
    /// Nil if there's no worker to read it.
    private static func addingCroppedMatches(to shown: [SearchResult], onPage pageIdx: Int, of worker: WorkerOnDemand, pool: SearchWorkerPool, regex: NSRegularExpression, ignored: NSRegularExpression?) -> [SearchResult]? {
        guard let resource = worker.get() else { return nil }
        let ctx = resource.ctx
        var stextPtr: FZStextPage?
        var whole = fz_rect(), crop = fz_rect()
        var page: FZPage?
        guard mupdf_page_uncropped_bounds(ctx, resource.doc, Int32(pageIdx), &whole, nil) == 0,
              mupdf_page_load(ctx, resource.doc, Int32(pageIdx), &page, nil) == 0, let page else {
            pool.noteUnsearchedCroppedParts(onPage: pageIdx)
            return shown
        }
        mupdf_page_bounds(ctx, page, &crop, nil)
        mupdf_page_drop(ctx, page)
        guard mupdf_stext_page_load_uncropped(ctx, resource.doc, Int32(pageIdx), &stextPtr, nil) == 0, let stext = stextPtr else {
            pool.noteUnsearchedCroppedParts(onPage: pageIdx)
            return shown
        }
        defer { mupdf_stext_page_drop(ctx, stext) }
        func cgRect(_ r: fz_rect) -> CGRect { CGRect(x: CGFloat(r.x0), y: CGFloat(r.y0), width: CGFloat(r.x1 - r.x0), height: CGFloat(r.y1 - r.y0)) }
        let visible = cgRect(crop), wholeRect = cgRect(whole)

        // A picture reaching more than a sliver past the crop can have text in it nothing has read.
        var block = mupdf_stext_first_block(stext)
        while let b = block {
            if mupdf_stext_block_type(b) == 1 {
                let picture = cgRect(mupdf_stext_block_bbox(b)).intersection(wholeRect)
                if !picture.isEmpty, !visible.insetBy(dx: -1, dy: -1).contains(picture) {
                    pool.noteUnsearchedCroppedParts(onPage: pageIdx)
                    break
                }
            }
            block = mupdf_stext_next_block(b)
        }

        var results = shown
        let shownRects = shown.flatMap { $0.highlightQuads.map { $0.boundingRect.insetBy(dx: -1, dy: -1) } }
        let index = PageSearchIndex(StructuredPage.load(fromStext: stext, pageIndex: pageIdx, pageBounds: wholeRect))
        for var result in matches(in: index, onPage: pageIdx, regex: regex, ignored: ignored) {
            let rects = result.highlightQuads.map(\.boundingRect)
            // Found already in what's shown.
            if !rects.isEmpty, rects.allSatisfy({ rect in shownRects.contains { $0.contains(rect) } }) { continue }
            result.isOffPage = !rects.contains { rect in
                let part = rect.intersection(visible)
                return part.width > 0.5 && part.height > 0.5
            }
            let top = result.rect.minY
            results.insert(result, at: results.firstIndex { $0.rect.minY > top } ?? results.count)
        }
        return results
    }

    /// Cropped pages where a search `includingCropped` couldn't look at everything cropped off:
    /// it's a picture, or part of one. Known once that search has finished.
    func pagesWithUnsearchedCroppedParts() -> Set<Int> {
        pool?.pagesWithUnsearchedCroppedParts ?? []
    }

    /// The matches in text recognized on a page, to add to a search already done.
    static func matches(inRecognized ocr: PDFOCRPageResult, bounds: CGRect, query: String, options: SearchOptions) -> [SearchResult] {
        guard let (regex, ignored) = expression(for: query, options: options) else { return [] }
        return matches(in: PageSearchIndex(ocr.structuredPage(bounds: bounds)), onPage: ocr.pageIndex, regex: regex, ignored: ignored)
    }

    private static func matches(in index: PageSearchIndex, onPage pageIdx: Int, regex: NSRegularExpression, ignored: NSRegularExpression?) -> [SearchResult] {
        let indexedText = index.text
        let nsIndexed = indexedText as NSString
        var results: [SearchResult] = []
        // Each match: its range in the index, its text, and the index units it
        // covers — all of them, or all but an ignored pattern's in the middle.
        var found = regex.matches(in: indexedText, options: [], range: NSRange(location: 0, length: nsIndexed.length)).map {
            (range: $0.range, text: nsIndexed.substring(with: $0.range), units: Array($0.range.location..<NSMaxRange($0.range)))
        }
        // A hyphen kept at a line break may still split a word: a table cell
        // wraps "DENIED_STA_AFFILIAT-" / "ED_WITH…", so also search without them.
        var removed = index.lineBreakHyphens.map { NSRange(location: $0, length: 1) }
        if let ignored {
            removed += ignored.matches(in: indexedText, range: NSRange(location: 0, length: nsIndexed.length)).map(\.range)
        }
        if let stripped = TextWithoutIgnored(indexedText, removing: removed) {
            let strippedNS = stripped.text as NSString
            let starts = Set(found.map(\.range.location))
            for match in regex.matches(in: stripped.text, range: NSRange(location: 0, length: strippedNS.length)) where match.range.length > 0 {
                let range = stripped.originalRange(of: match.range)
                guard !starts.contains(range.location) else { continue }
                found.append((range, strippedNS.substring(with: match.range), stripped.originalOffsets(of: match.range)))
            }
        }
        // And a hyphen left out at a line break may be part of the text: "page-" / "fault" is
        // indexed as "pagefault". Only matches across one count, as the others are found above.
        if !index.droppedHyphens.isEmpty {
            let hyphenated = TextWithHyphens(indexedText, at: index.droppedHyphens)
            let whole = NSRange(location: 0, length: (hyphenated.text as NSString).length)
            let stripped = ignored.flatMap { TextWithoutIgnored(hyphenated.text, ignoring: $0) }
            var starts = Set(found.map(\.range.location))
            func add(_ range: NSRange, units: [Int], text: String) {
                let offsets = units.compactMap { hyphenated.offsets[$0] }
                guard offsets.count < units.count, let first = offsets.first, let last = offsets.last, starts.insert(first).inserted else { return }
                found.append((NSRange(location: first, length: last + 1 - first), text, offsets))
            }
            for match in regex.matches(in: hyphenated.text, range: whole) {
                add(match.range, units: Array(match.range.location..<NSMaxRange(match.range)),
                    text: (hyphenated.text as NSString).substring(with: match.range))
            }
            if let stripped {
                let ns = stripped.text as NSString
                for match in regex.matches(in: stripped.text, range: NSRange(location: 0, length: ns.length)) where match.range.length > 0 {
                    add(match.range, units: stripped.originalOffsets(of: match.range), text: ns.substring(with: match.range))
                }
            }
        }
        found.sort { $0.range.location < $1.range.location }

        for match in found {
            if Task.isCancelled { break }
            let matchedStr = match.text

            let start = max(0, match.range.location - 35)
            let end = min(nsIndexed.length, match.range.location + match.range.length + 35)
            let snippet = "..." + nsIndexed.substring(with: NSRange(location: start, length: end - start)).replacingOccurrences(of: "\n", with: " ") + "..."

            // One highlight per unbroken run of characters, so one doesn't
            // stretch over an ignored tag in the middle of the match.
            var runs: [[Int]] = []
            for unit in match.units {
                if let last = runs.last?.last, unit == last + 1 { runs[runs.count - 1].append(unit) } else { runs.append([unit]) }
            }
            let finalQuads = runs.flatMap { run -> [PDFQuad] in
                let rawQuads = run.compactMap { index.quad(at: $0) }
                let merged = rawQuads.mergedLineQuads()
                return (merged.isEmpty ? rawQuads : merged).map { index.transform.isIdentity ? $0 : $0.applying(index.transform) }
            }

            results.append(SearchResult(
                pageIndex: pageIdx,
                matchedText: matchedStr,
                snippet: snippet,
                highlightQuads: finalQuads
            ))
        }
        return results
    }

    /// `text` without the lines that hold only a number, such as margin line numbers, and with
    /// lines ending in a hyphen joined up, as `LineJoin` joins them in the index: a word
    /// hyphenated across lines loses its hyphen, another hyphen stays. With `droppingHyphens`,
    /// every hyphen ending a line goes, so a word broken before a capital ("AFFILIAT-" / "ED")
    /// is whole too. With `keepingHyphens` they all stay, for one that's part of the text and
    /// not breaking a word ("page-" / "fault").
    static func joiningWrappedLines(_ text: String, droppingHyphens: Bool = false, keepingHyphens: Bool = false) -> String {
        text.replacingOccurrences(of: "(?m)^[ \\t]*\\d{1,4}[ \\t]*\\n", with: "", options: .regularExpression)
            .replacingOccurrences(of: "(\\p{L})([-\u{2010}])[ \\t]*\\n[ \\t]*(\\p{Ll})", with: keepingHyphens ? "$1$2$3" : "$1$3", options: .regularExpression)
            .replacingOccurrences(of: "([-\u{2010}])[ \\t]*\\n[ \\t]*", with: droppingHyphens ? "" : "$1", options: .regularExpression)
            .replacingOccurrences(of: "\u{00AD}[ \\t]*\\n[ \\t]*", with: "", options: .regularExpression)
    }

    /// Every page's lines of text with where they are, in page order, for the document's section
    /// graph (`DocumentSectionGraph`). Read with the search workers, so it takes about as long as
    /// a search; nil if cancelled or no document is open.
    public func sectionTextLines() async -> [[SectionTextLine]]? {
        guard let pool, let first = pool.checkOut() else { return nil }
        let pageCount = first.pageCount
        let queue = PageQueue(Array(0..<pageCount))
        let pages = Mutex([[SectionTextLine]](repeating: [], count: pageCount))
        let workerCount = self.workerCount
        await withTaskGroup(of: Void.self) { group in
            for i in 0..<max(1, min(workerCount, pageCount)) {
                group.addTask {
                    guard let worker = i == 0 ? first : pool.checkOut() else { return }
                    defer { pool.checkIn(worker) }
                    var done = 0
                    while !Task.isCancelled, !pool.isClosed, let pageIdx = queue.take() {
                        let lines = autoreleasepool { Self.textLines(onPage: pageIdx, of: worker) }
                        pages.withLock { $0[pageIdx] = lines }
                        done += 1
                        if done % 5 == 0 { await Task.yield() }
                    }
                }
            }
        }
        guard !Task.isCancelled, !pool.isClosed else { return nil }
        return pages.withLock { $0 }
    }

    private static func textLines(onPage pageIdx: Int, of worker: SearchResource) -> [SectionTextLine] {
        let ctx = worker.ctx
        var pagePtr: FZPage?
        guard mupdf_page_load(ctx, worker.doc, Int32(pageIdx), &pagePtr, nil) == 0, let page = pagePtr else { return [] }
        defer { mupdf_page_drop(ctx, page) }
        var stextPtr: FZStextPage?
        guard mupdf_stext_page_load(ctx, page, &stextPtr, nil) == 0, let stext = stextPtr else { return [] }
        defer { mupdf_stext_page_drop(ctx, stext) }

        var lines: [SectionTextLine] = []
        var blockPtr = mupdf_stext_first_block(stext)
        while let block = blockPtr {
            if mupdf_stext_block_type(block) == 0 {
                var linePtr = mupdf_stext_block_first_line(block)
                while let line = linePtr {
                    var scalars = String.UnicodeScalarView()
                    var charPtr = mupdf_stext_line_first_char(line)
                    while let ch = charPtr {
                        if let scalar = UnicodeScalar(UInt32(bitPattern: mupdf_stext_char_c(ch))) { scalars.append(scalar) }
                        charPtr = mupdf_stext_next_char(ch)
                    }
                    let bbox = mupdf_stext_line_bbox(line)
                    lines.append(SectionTextLine(text: String(scalars), midY: CGFloat(bbox.y0 + bbox.y1) / 2))
                    linePtr = mupdf_stext_next_line(line)
                }
            }
            blockPtr = mupdf_stext_next_block(block)
        }
        return lines
    }

    /// Searches the entire document and returns aggregated results, in page order. `ocrPages` is
    /// the text recognized on scanned pages.
    public func search(query: String, options: SearchOptions = SearchOptions(), ocrPages: [Int: PDFOCRPageResult] = [:]) async throws -> [SearchResult] {
        var results: [SearchResult] = []
        let stream = searchStream(query: query, options: options, ocrPages: ocrPages)
        for await res in stream {
            results.append(res)
        }
        // Stable, so each page keeps its results in reading order.
        return results.enumerated()
            .sorted { ($0.element.pageIndex, $0.offset) < ($1.element.pageIndex, $1.offset) }
            .map(\.element)
    }
}
