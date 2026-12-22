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
import Testing
@testable import PDFEngine

/// Moving between searching all tabs and one document, tabs and pages a search can't read, the
/// matching options that hide results, and a section's place in the outline.
@Suite(.serialized)
struct AllTabsSearchFixTests {

    @MainActor
    private func open(_ name: String) async -> PDFViewerViewModel {
        let vm = PDFViewerViewModel()
        await vm.loadDocument(from: Fixture.url(name).path)
        return vm
    }

    @MainActor
    private func waitUntil(_ done: () -> Bool) async {
        for _ in 0..<400 where !done() { try? await Task.sleep(for: .milliseconds(25)) }
    }

    @MainActor
    private func window(_ tabs: [PDFViewerViewModel]) -> WindowSearch {
        let search = WindowSearch(members: { tabs })
        for tab in tabs { tab.attach(to: search) }
        return search
    }

    /// A search of all tabs still running can't replace what's searched for next.
    @MainActor
    @Test func goingBackToThisDocumentStopsTheSearchOfAllTabs() async {
        let rfc = await open("rfc9457.pdf"), lcms = await open("lcms2-tutorial.pdf")
        let search = window([rfc, lcms])
        search.searchAllTabs()
        search.query = "the"
        search.search()
        rfc.showThisDocumentSearch()
        #expect(!search.isSearching && search.status == nil)
        rfc.searchQuery = "problem"
        rfc.performSearch()
        await waitUntil { !rfc.isSearching }
        // Longer than the pause before all tabs would have been searched.
        try? await Task.sleep(for: .milliseconds(600))
        #expect(rfc.searchQuery == "problem" && !rfc.searchResults.isEmpty)

        // The tab it hadn't reached searches for the same when it's next in front.
        #expect(lcms.searchResults.isEmpty)
        lcms.searchIfLeftUnsearched()
        await waitUntil { !lcms.isSearching }
        #expect(lcms.searchQuery == "the" && !lcms.searchResults.isEmpty)

        // Going back to all tabs starts the search that was stopped again.
        lcms.showAllTabsSearch()
        await waitUntil { !search.isSearching }
        #expect(search.query == "the")
        #expect(Set(search.orderedResults.map { $0.document.title }).count == 2)
    }

    @MainActor
    @Test func matchingOptionsGoWithTheSearch() async {
        let rfc = await open("rfc9457.pdf")
        let search = window([rfc])
        search.query = "Problem"
        search.search(debounce: .zero)
        await waitUntil { !search.isSearching }
        let anyCase = search.orderedResults.count
        rfc.setSearchOptions(SearchOptions(matchCase: true))
        await waitUntil { !rfc.isSearching }
        let sameCase = rfc.searchResults.count
        #expect(sameCase > 0 && sameCase < anyCase)

        rfc.showAllTabsSearch()
        await waitUntil { !search.isSearching }
        #expect(search.options.matchCase && search.orderedResults.count == sameCase)

        search.setOptions(SearchOptions())
        await waitUntil { !search.isSearching }
        rfc.showThisDocumentSearch()
        #expect(!rfc.searchOptions.matchCase && rfc.searchResults.count == anyCase)
    }

    @MainActor
    @Test func recognizedTextIsFoundInAllTabs() async {
        let rfc = await open("rfc9457.pdf")
        let line = PDFOCRLine(text: "zyzzyva scanned", confidence: 1, boundingBox: CGRect(x: 50, y: 50, width: 200, height: 12))
        rfc.ocrResults = [0: PDFOCRPageResult(pageIndex: 0, lines: [line], fullText: line.text)]
        rfc.detectedScannedPages = [3, 4]
        let search = window([rfc])
        search.query = "zyzzyva"
        search.search(debounce: .zero)
        await waitUntil { !search.isSearching }
        #expect(search.orderedResults.count == 1 && rfc.searchResults.count == 1)
        // Pages not recognized yet are owned up to.
        #expect(search.unreadScannedPageCount == 2)
    }

    @MainActor
    @Test func aTabStillOpeningIsWaitedForOrReported() async {
        let rfc = await open("rfc9457.pdf"), lcms = await open("lcms2-tutorial.pdf")
        rfc.isRenderActorReady = false
        let search = window([rfc, lcms])
        search.openingTimeout = .milliseconds(200)
        search.query = "the"
        search.search(debounce: .zero)
        await waitUntil { !search.isSearching }
        #expect(search.skippedTabCount == 1)
        #expect(!lcms.searchResults.isEmpty && rfc.searchResults.isEmpty)

        search.openingTimeout = .seconds(10)
        search.search(debounce: .zero)
        await waitUntil { search.status?.hasPrefix("Waiting") == true }
        #expect(search.isSearching)
        rfc.isRenderActorReady = true
        await waitUntil { !search.isSearching }
        #expect(search.skippedTabCount == 0 && !rfc.searchResults.isEmpty)
    }

    /// Results at the size of a long standard are grouped in one pass (this took seconds).
    @MainActor
    @Test func thousandsOfResultsAreGroupedQuickly() async throws {
        let rfc = await open("rfc9457.pdf")
        let doc = try #require(rfc.document)
        let pages = doc.pageCount, perPage = 7500 / pages + 1
        doc.outline = (0..<7500).map { PDFOutlineNode(title: "\($0) Section", targetPage: $0 / perPage, targetY: CGFloat($0 % perPage) * 20) }
        let results = (0..<5000).map { i in
            let entry = i * 1500 / 5000 * 5
            return SearchResult(pageIndex: entry / perPage, matchedText: "x", snippet: "x",
                                highlightQuads: [PDFQuad(rect: CGRect(x: 0, y: CGFloat(entry % perPage) * 20, width: 10, height: 10))])
        }
        var document: WindowSearch.Document?
        let time = ContinuousClock().measure { document = WindowSearch.Document(viewModel: rfc, results: results) }
        #expect(document?.places.count == 1500)
        #expect(document?.resultsByPlace.values.reduce(0) { $0 + $1.count } == 5000)
        #expect(time < .seconds(1), "\(time)")
    }

    /// A section's right-click menu lists the entries it's in; they're found again after the
    /// outline is read again, when its entries are new.
    @MainActor
    @Test func aSectionsLevelsLeadToItsEntries() async throws {
        let rfc = await open("rfc9457.pdf")
        let doc = try #require(rfc.document)
        func outline() -> [PDFOutlineNode] {
            [PDFOutlineNode(title: "Group", children: [
                PDFOutlineNode(title: "1 Design", targetPage: 1, targetY: 100, children: [PDFOutlineNode(title: "1.1 Loads", targetPage: 2, targetY: 100)]),
            ])]
        }
        doc.outline = outline()
        let section = try #require(doc.outlineSections.section(page: 2, y: 300))
        #expect(section.path == ["Group", "1 Design", "1.1 Loads"])
        #expect(section.levels.map(\.hasDestination) == [false, true, true])

        rfc.goToOutlineLevel(1, of: section)
        #expect(rfc.currentPageIndex == 1)
        doc.outline = outline()
        rfc.showInOutline(section)
        #expect(rfc.outlineReveal?.nodeId == doc.outline[0].children[0].children[0].id)
        #expect(rfc.currentPageIndex == 1)
        #expect(SearchSectionMenu.menuTitle("Loads", depth: 2) == "\u{2003}\u{2003}Loads")
        #expect(SearchSectionMenu.menuTitle(String(repeating: "x", count: 200), depth: 0).count == 80)
    }

    /// Show in Outline opens the entries around it and selects it, without going to its heading.
    @MainActor
    @Test func showingAnEntryInTheOutlineDoesNotGoToIt() async throws {
        let leaf = PDFOutlineNode(title: "1.1.1", targetPage: 5)
        let outline = [PDFOutlineNode(title: "1", targetPage: 0, children: [PDFOutlineNode(title: "1.1", targetPage: 1, children: [leaf])])]
        var chosen: [UUID] = []
        let coordinator = PDFOutlineNSView.Coordinator(viewModel: nil, onSelect: { chosen.append($0.id) })
        let view = NSOutlineView(frame: NSRect(x: 0, y: 0, width: 200, height: 200))
        let column = NSTableColumn(identifier: .init("c"))
        view.addTableColumn(column)
        view.outlineTableColumn = column
        view.dataSource = coordinator
        view.delegate = coordinator
        coordinator.outlineView = view
        coordinator.updateState(outline: outline, documentIdentity: "a", searchQuery: "", currentPage: 0)
        coordinator.reveal(.init(token: 1, nodeId: leaf.id))
        try await Task.sleep(for: .milliseconds(100))
        #expect(view.numberOfRows == 3 && view.selectedRow == 2)
        #expect(chosen.isEmpty)
    }
}
