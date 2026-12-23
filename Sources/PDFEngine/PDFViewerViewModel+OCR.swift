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

import SwiftUI
import AppKit
import Combine
import UniformTypeIdentifiers
import ObjectiveC

extension PDFViewerViewModel {
    // MARK: - On-Device Apple Vision OCR

    public func isScannedPage(_ pageIndex: Int) -> Bool {
        guard let doc = document, pageIndex >= 0, pageIndex < doc.pageCount else { return false }
        if ocrResults[pageIndex] != nil { return false }
        return doc.isScannedPage(pageIndex: pageIndex)
    }

    /// Forgets the text recognized on pages whose content or geometry changed, so nothing can
    /// select or find text that a redaction removed, and returns those pages. Discards any
    /// recognition under way, which may have rendered the old pages; follow with
    /// `recognizeAgain(_:)` once the document is reopened.
    func discardOCR(onPages pages: Set<Int>) -> Set<Int> {
        ocrGeneration += 1
        let recognized = pages.filter { ocrResults[$0] != nil }
        for page in recognized { ocrResults.removeValue(forKey: page) }
        return recognized
    }

    func recognizeAgain(_ pages: Set<Int>) async {
        guard let doc = document else { return }
        let generation = ocrGeneration
        for page in pages.sorted() {
            guard document === doc, ocrGeneration == generation else { return }
            await runOCR(onPageIndex: page)
        }
        guard document === doc, ocrGeneration == generation else { return }
        startScannedPageDetection()
    }

    public func runOCR(onPageIndex pageIndex: Int) async {
        guard let doc = document, pageIndex >= 0, pageIndex < doc.pageCount else { return }
        guard ocrResults[pageIndex] == nil else { return }
        if let underWay = recognitionTasks[pageIndex] {
            await underWay.value
            return
        }
        let generation = ocrGeneration
        let task = Task { await recognize(pageIndex, of: doc) }
        recognitionTasks[pageIndex] = task
        await task.value
        if ocrGeneration == generation { recognitionTasks[pageIndex] = nil }
    }

    private func recognize(_ pageIndex: Int, of doc: PDFDocumentCore) async {
        let generation = ocrGeneration

        await MainActor.run { self.activeOCRCount += 1 }
        defer {
            Task { @MainActor in
                self.activeOCRCount = max(0, self.activeOCRCount - 1)
            }
        }

        do {
            let pageBounds = doc.pageBounds[pageIndex]
            let maxDim = max(pageBounds.width, pageBounds.height)
            let result: PDFOCRPageResult

            if maxDim > 1200 {
                // Tiled high-resolution OCR for large schematics, posters, and technical drawings
                var tileResults: [PDFOCRPageResult] = []
                let targetTileSize: CGFloat = 1100.0
                let overlap: CGFloat = 60.0
                let step = targetTileSize - overlap

                var y = pageBounds.minY
                while y < pageBounds.maxY {
                    let tileH = min(targetTileSize, pageBounds.maxY - y)
                    var x = pageBounds.minX
                    while x < pageBounds.maxX {
                        let tileW = min(targetTileSize, pageBounds.maxX - x)
                        let tileRect = CGRect(x: x, y: y, width: tileW, height: tileH)

                        let tileImage = try await recognitionRenderer.renderPageRect(
                            pageIndex: pageIndex,
                            rect: tileRect,
                            scale: 300.0 / 72.0
                        )
                        let res = try await PDFOCREngine.shared.recognizeText(
                            in: tileImage,
                            pageIndex: pageIndex,
                            pageBounds: tileRect
                        )
                        tileResults.append(res)

                        if x + tileW >= pageBounds.maxX { break }
                        x += step
                    }
                    if y + tileH >= pageBounds.maxY { break }
                    y += step
                }
                result = await PDFOCREngine.shared.mergeOCRResults(pageIndex: pageIndex, results: tileResults)
            } else {
                let rendered = try await recognitionRenderer.renderPage(pageIndex: pageIndex, scale: 300.0 / 72.0)
                result = try await PDFOCREngine.shared.recognizeText(
                    in: rendered.image,
                    pageIndex: pageIndex,
                    pageBounds: pageBounds
                )
            }
            // The page's own text is read along with its pictures', and isn't wanted twice.
            let unread = await Task.detached(priority: .utility) {
                doc.loadStructuredPage(for: pageIndex).map(result.removingText(of:)) ?? result
            }.value
            guard self.document === doc, self.ocrGeneration == generation else { return }
            self.ocrResults[pageIndex] = unread
            self.detectedScannedPages.remove(pageIndex)
            self.addMatches(inRecognizedPages: [pageIndex])
        } catch {
            print("OCR failed on page \(pageIndex): \(error)")
        }
    }

    /// Recognizes every scanned page not recognized yet, out of the way of everything else: at low
    /// priority, and stopping between pages while a search runs. Asked again while it's under way,
    /// it waits for that to finish.
    public func runOCROnAllScannedPages() async {
        if let underWay = backgroundRecognition {
            await underWay.value
            return
        }
        guard let doc = document else { return }
        let generation = ocrGeneration
        let task = Task(priority: .utility) { [weak self] in
            guard let self else { return }
            activeOCRCount += 1
            defer { activeOCRCount = max(0, activeOCRCount - 1) }
            await waitForSearches()
            // A search that went through the document knows which they are.
            let scans: (whole: [Int], part: Set<Int>)
            if let known = await searchActor.scannedPages() {
                scans = (known.whole, Set(known.part))
            } else {
                scans = await Self.scans(in: doc, pages: 0..<doc.pageCount)
            }
            for pageIndex in scans.whole + scans.part.sorted() where pageIndex < doc.pageCount {
                await waitForSearches()
                guard document === doc, ocrGeneration == generation else { return }
                await recognizeIfScanned(pageIndex, isPart: scans.part.contains(pageIndex))
            }
        }
        backgroundRecognition = task
        await task.value
        if ocrGeneration == generation { backgroundRecognition = nil }
    }

    /// Returns once no search of this document is running, so recognition doesn't slow one down.
    func waitForSearches() async {
        while isSearching || wholeDocumentSearchCount > 0, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    // MARK: - Finding pages with text nothing has read

    /// The scanned pages among `pages`, and those with text of their own whose pictures may be
    /// scans. Going through a large document is slow, so it's done off the main thread.
    static func scans(in doc: PDFDocumentCore, pages: Range<Int>) async -> (whole: [Int], part: Set<Int>) {
        await Task.detached(priority: .utility) {
            var whole: [Int] = [], part: Set<Int> = []
            for page in pages {
                switch doc.pageScan(pageIndex: page) {
                case .whole: whole.append(page)
                case .part: part.insert(page)
                case .none: break
                }
            }
            return (whole, part)
        }.value
    }

    /// Recognizes a page's text, unless it has been. A page with text of its own (`isPart`) is
    /// looked at first: its pictures may be photos.
    func recognizeIfScanned(_ pageIndex: Int, isPart: Bool) async {
        guard ocrResults[pageIndex] == nil else { return }
        if isPart, !detectedScannedPages.contains(pageIndex) {
            guard await isPartlyScanned(pageIndex) else { return }
        }
        await runOCR(onPageIndex: pageIndex)
    }

    /// Whether a page's pictures have text in them that the page doesn't: found by recognizing it
    /// at screen resolution, several times faster than reading it properly and enough to tell.
    /// Looks at each page once.
    private func isPartlyScanned(_ pageIndex: Int) async -> Bool {
        guard let doc = document, !checkedPartlyScannedPages.contains(pageIndex) else { return false }
        let generation = ocrGeneration
        let bounds = doc.pageBounds[pageIndex]
        // A large sheet's text would be too small to make out at 72 dpi, but it's no use
        // rendering it much bigger either: read it properly.
        guard max(bounds.width, bounds.height) <= 1200 else {
            detectedScannedPages.insert(pageIndex)
            return true
        }
        guard let image = try? await recognitionRenderer.renderPage(pageIndex: pageIndex, scale: 1).image,
              let found = try? await PDFOCREngine.shared.recognizeText(in: image, pageIndex: pageIndex, pageBounds: bounds),
              document === doc, ocrGeneration == generation else { return false }
        checkedPartlyScannedPages.insert(pageIndex)
        guard let native = await Task.detached(priority: .utility, operation: { doc.loadStructuredPage(for: pageIndex) }).value,
              document === doc, ocrGeneration == generation,
              // A word or two is a logo.
              found.removingText(of: native).wordCount >= 3 else { return false }
        detectedScannedPages.insert(pageIndex)
        return true
    }

    /// Notes the scanned pages a search has gone past, so what it couldn't look in is owned up
    /// to. With `lookingAtPictures`, those that are scans only in part too, which takes longer.
    func noteScannedPagesSearched(lookingAtPictures: Bool) async {
        guard let doc = document, let scans = await searchActor.scannedPages(), document === doc else { return }
        let generation = ocrGeneration
        let unread = scans.whole.filter { $0 < doc.pageCount && ocrResults[$0] == nil }
        if !detectedScannedPages.isSuperset(of: unread) { detectedScannedPages.formUnion(unread) }
        guard lookingAtPictures else { return }
        for page in scans.part where page < doc.pageCount && ocrResults[page] == nil {
            await waitForSearches()
            guard !Task.isCancelled, document === doc, ocrGeneration == generation else { return }
            _ = await isPartlyScanned(page)
        }
    }

    /// How many pages have had text recognized on them.
    var recognizedPageCount: Int { ocrResults.values.count { !$0.lines.isEmpty } }
}
