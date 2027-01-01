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
import Testing
@testable import PDFEngine

/// Search keeps the text it reads, so the next search needn't read it again. What's found must
/// be the same either way, and nothing may be found in text that's since gone.
@Suite struct PageTextCacheTests {
    private func summary(_ results: [SearchResult]) -> [String] {
        results.map { "\($0.pageIndex)|\($0.matchedText)|\($0.snippet)|\($0.highlightQuads)" }
    }

    @Test func aSecondSearchFindsWhatTheFirstDid() async throws {
        let path = Fixture.url("hr1968-ih.pdf").path
        let warm = PDFSearchActor()
        try await warm.openDocument(filePath: path)
        // Reads every page's text, and the positions on the pages with matches.
        _ = try await warm.search(query: "the")
        for (query, options) in [("the", SearchOptions()), ("Health Administration", SearchOptions()), ("substituting", SearchOptions()),
                                 ("Secretary", SearchOptions(matchCase: true, wholeWord: true))] {
            let cold = PDFSearchActor()
            try await cold.openDocument(filePath: path)
            let expected = try await cold.search(query: query, options: options)
            let found = try await warm.search(query: query, options: options)
            #expect(!expected.isEmpty)
            #expect(summary(found) == summary(expected))
        }
    }

    /// Slanted and sideways text isn't in rectangles; its corners are kept as they are.
    @Test func quadsComeBackAsTheyWere() {
        let upright = PDFQuad(rect: CGRect(x: 10, y: 20, width: 8, height: 12))
        let slanted = PDFQuad(ul: CGPoint(x: 30, y: 20), ur: CGPoint(x: 38, y: 22), ll: CGPoint(x: 28, y: 32), lr: CGPoint(x: 36, y: 34))
        for quads in [[upright, upright], [upright, slanted]] {
            let characters = zip("ab", quads).map { TextCharacter(char: $0, quad: $1, origin: $1.ll, size: 12) }
            let line = TextLine(bbox: CGRect(x: 10, y: 20, width: 30, height: 14), characters: characters)
            let page = StructuredPage(pageIndex: 0, bounds: CGRect(x: 0, y: 0, width: 100, height: 100),
                                      blocks: [TextBlock(type: .text, bbox: line.bbox, lines: [line])])
            let index = PageSearchIndex(page)
            #expect(index.text == "ab")
            #expect([index.quad(at: 0), index.quad(at: 1)] == quads)
            #expect(index.quad(at: 2) == nil)
        }
    }

    @Test func textOverTheLimitIsntKeptAndIsCountedOnce() {
        let text = PageSearchText(plain: String(repeating: "x", count: 1000), scan: .part, bounds: .zero)
        let none = PageTextCache(pageCount: 2, limit: 0)
        none.keep(text, page: 0)
        #expect(none.text(0) == nil)
        #expect(none.scannedPages == nil)
        none.keep(PageSearchText(plain: "", scan: .whole, bounds: .zero), page: 1)
        // What the pages' pictures say is known all the same.
        #expect(none.scannedPages?.whole == [1] && none.scannedPages?.part == [0])

        let some = PageTextCache(pageCount: 1)
        some.keep(text, page: 0)
        #expect(some.text(0)?.plain == text.plain)
        some.removeAll()
        #expect(some.text(0) == nil)
    }

    @Test func joinedFormsAreKeptOnlyWhereTheyDiffer() {
        let plain = PageSearchText(plain: "one line\nand another", scan: .none, bounds: .zero)
        #expect(plain.joined == nil && plain.unhyphenated == nil && plain.hyphenated == nil)
        let hyphenated = PageSearchText(plain: "Representa-\ntives AFFILIAT-\nED", scan: .none, bounds: .zero)
        #expect(hyphenated.joined == "Representatives AFFILIAT-ED")
        #expect(hyphenated.unhyphenated == "Representatives AFFILIATED")
        #expect(hyphenated.hyphenated == "Representa-tives AFFILIAT-ED")
    }

    /// Redacting opens the working copy afresh, and the text read before goes with the old one.
    @MainActor
    @Test func redactedTextIsntFoundInTextReadBefore() async throws {
        let dir = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("secret.pdf")
        makeLabelledPDF(at: url, labels: ["Alpha", "Bravo"])
        let vm = PDFViewerViewModel()
        await vm.loadDocument(from: url.path)
        let found = await vm.searchWholeDocument("Bravo")
        #expect(found.count == 1)
        let hit = try #require(found.first)
        try vm.document?.applyRedactions(pageIndex: 1, rects: [hit.rect.insetBy(dx: -1, dy: -1)], mode: 1)
        vm.finalizeRedactionChanges(affectedPages: [1])
        let deadline = Date().addingTimeInterval(10)
        var left = found
        while !left.isEmpty, Date() < deadline {
            try await Task.sleep(for: .milliseconds(50))
            left = await vm.searchWholeDocument("Bravo")
        }
        #expect(left.isEmpty)
        #expect(await vm.searchWholeDocument("Alpha").count == 1)
    }

    /// A hidden layer's text, read while it showed, isn't found once it's hidden.
    @Test func changingLayersReadsTheTextAgain() throws {
        let dir = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("a.pdf")
        makeLabelledPDF(at: url, labels: ["Alpha"])
        let pool = SearchWorkerPool(first: try SearchResource(filePath: url.path, password: nil), filePath: url.path, password: nil, capacity: 1)
        let before = pool.textCache
        pool.setLayerStates(PDFLayerStates())
        #expect(pool.textCache === before)
        pool.setLayerStates(PDFLayerStates(states: [0]))
        #expect(pool.textCache !== before)
    }
}
