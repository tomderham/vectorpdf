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
        let search = window([rfc])
        search.query = "zyzzyva"
        search.search(debounce: .zero)
        await waitUntil { !search.isSearching }
        #expect(search.orderedResults.count == 1 && rfc.searchResults.count == 1)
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

    /// The last search's sections stay on screen until the next one finds something; clicking one
    /// then does nothing (it crashed).
    @MainActor
    @Test func clickingASectionWhileSearchingAgainIsHarmless() async throws {
        let rfc = await open("rfc9457.pdf")
        let search = window([rfc])
        search.query = "the"
        search.search(debounce: .zero)
        await waitUntil { !search.isSearching }
        let group = try #require(search.groups.last)
        search.query = "them"
        search.search()
        search.goToFirstResult(of: group)
        #expect(search.activeResultId == nil)
        await waitUntil { !search.isSearching }
        #expect(!search.orderedResults.isEmpty)
    }

    /// A tab added to the window is searched without being asked, and a closed one's results go.
    @MainActor
    @Test func resultsFollowTheWindowsTabs() async {
        let rfc = await open("rfc9457.pdf"), lcms = await open("lcms2-tutorial.pdf")
        var tabs = [rfc]
        let search = WindowSearch(members: { tabs })
        rfc.attach(to: search)
        search.searchAllTabs()
        search.query = "the"
        search.search(debounce: .zero)
        await waitUntil { !search.isSearching }
        #expect(search.isUpToDate)

        tabs.append(lcms)
        lcms.attach(to: search)
        #expect(!search.isUpToDate)
        lcms.showAllTabsSearch()
        #expect(search.isSearching)
        await waitUntil { !search.isSearching }
        #expect(search.isUpToDate && !lcms.searchResults.isEmpty)
        #expect(Set(search.orderedResults.map { $0.document.title }).count == 2)

        // Nothing changed: the results stand.
        let active = search.activeResultId
        search.tabsChanged()
        #expect(!search.isSearching && search.activeResultId == active)

        tabs = [lcms]
        search.tabsChanged()
        await waitUntil { search.orderedResults.allSatisfy { $0.document.viewModel === lcms } }
        #expect(!search.orderedResults.isEmpty && search.orderedResults.allSatisfy { $0.document.viewModel === lcms })
    }

    /// Deleting pages searches again, so no result is for a page that's gone.
    @MainActor
    @Test func editingADocumentSearchesAllTabsAgain() async throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("pages.pdf")
        makeLabelledPDF(at: url, labels: ["Beacon one", "Beacon two", "Beacon three"])
        let vm = PDFViewerViewModel()
        await vm.loadDocument(from: url.path)
        let search = window([vm])
        search.searchAllTabs()
        search.query = "beacon"
        search.search(debounce: .zero)
        await waitUntil { !search.isSearching }
        #expect(search.orderedResults.map(\.result.pageIndex).sorted() == [0, 1, 2])

        let version = vm.searchContentVersion
        vm.deletePage(0)
        await waitUntil { vm.searchContentVersion != version && !search.isSearching }
        #expect(search.isUpToDate)
        #expect(search.orderedResults.map(\.result.pageIndex).sorted() == [0, 1])
        #expect(!search.orderedResults.contains { $0.result.snippet.contains("one") })

        // While tabs search their own documents, it waits until all are searched again.
        search.searchThisDocument()
        vm.searchContentVersion = UUID()
        #expect(!search.isSearching && !search.isUpToDate)
        let stale = try #require(search.orderedResults.first)
        search.go(to: stale.result)
        #expect(search.isSearching && search.activeResultId == nil)
        await waitUntil { !search.isSearching }
        #expect(search.isUpToDate && search.orderedResults.count == 2)
    }

    /// Return pressed before anything is found goes to the first result once they're ranked.
    @MainActor
    @Test func returnBeforeThereAreResultsGoesToTheFirst() async throws {
        let rfc = await open("rfc9457.pdf")
        let search = window([rfc])
        search.searchAllTabs()
        search.query = "Acknowledgements"
        search.search()
        search.next()
        await waitUntil { !search.isSearching }
        let first = try #require(search.orderedResults.first?.result)
        #expect(search.isActive(first) && rfc.hasNavigatedToActiveSearchMatch)
        #expect(rfc.currentPageIndex == first.pageIndex && first.pageIndex > 0)

        // A new query on its own doesn't go anywhere.
        search.query = "problem"
        search.search(debounce: .zero)
        await waitUntil { !search.isSearching }
        #expect(!rfc.hasNavigatedToActiveSearchMatch)
    }

    /// Stepping to a result scrolls the list to it, not back to where it was.
    @MainActor
    @Test func steppingToAResultDoesNotRealignTheList() async {
        let rfc = await open("rfc9457.pdf")
        let search = window([rfc])
        search.query = "the"
        search.search(debounce: .zero)
        await waitUntil { !search.isSearching }
        search.topVisibleResultId = search.orderedResults[0].result.id
        search.nextSection()
        let align = search.alignRevision
        search.alignList()
        #expect(search.alignRevision == align)
    }

    @MainActor
    @Test func clearingTheSearchOfAllTabsClearsEachTabs() async {
        let rfc = await open("rfc9457.pdf"), lcms = await open("lcms2-tutorial.pdf")
        let search = window([rfc, lcms])
        search.searchAllTabs()
        search.query = "the"
        search.search(debounce: .zero)
        await waitUntil { !search.isSearching }
        #expect(!rfc.searchResults.isEmpty && !lcms.searchResults.isEmpty)
        // One has searched for something of its own since.
        lcms.searchQuery = "profile"
        lcms.performSearch()
        await waitUntil { !lcms.isSearching }

        search.query = ""
        search.search()
        #expect(rfc.searchResults.isEmpty && rfc.searchQuery.isEmpty)
        #expect(!lcms.searchResults.isEmpty && lcms.searchQuery == "profile")
    }

    /// Scans nothing has read yet are recognized after the search, and what's in them joins the
    /// results without anything being asked, or the sections shown changing places.
    @MainActor
    @Test func scansAreRecognizedAfterTheSearch() async throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("scan.pdf")
        let size = CGSize(width: 612, height: 792)
        makeScannedPDF(at: url, images: [makeTextImage(lines: ["A problem with the turbine"], pageSize: size)], pageSize: size)
        let rfc = await open("rfc9457.pdf"), scan = PDFViewerViewModel()
        let search = window([scan, rfc])
        await scan.loadDocument(from: url.path)
        // Only the search is to recognize it.
        scan.ocrGeneration += 1
        scan.ocrResults = [:]
        search.query = "problem"
        search.search(debounce: .zero)
        await waitUntil { !search.isSearching }
        let sections = search.groups.map(\.title), count = search.orderedResults.count
        #expect(!sections.isEmpty && !search.orderedResults.contains { $0.document.viewModel === scan })
        let scrolls = search.scrollRevision, active = search.activeResultId

        await waitUntil { !search.isLookingInPictures }
        #expect(search.orderedResults.count == count + 1)
        #expect(search.orderedResults.last?.document.viewModel === scan)
        #expect(Array(search.groups.map(\.title).dropLast()) == sections)
        #expect(search.scrollRevision == scrolls && search.activeResultId == active)
        #expect(scan.searchResults.count == 1)

        // Text only a scan has, when nothing was found before.
        scan.ocrGeneration += 1
        scan.ocrResults = [:]
        search.query = "turbine"
        search.search(debounce: .zero)
        await waitUntil { !search.isSearching }
        #expect(search.orderedResults.isEmpty && search.isLookingInPictures)
        await waitUntil { !search.isLookingInPictures }
        #expect(search.orderedResults.count == 1 && search.activeResultId != nil)
    }

    /// A combined group is named after a section with results in it.
    @MainActor
    @Test func combinedGroupsAreNamedAfterASectionWithResults() async throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        var tabs: [PDFViewerViewModel] = []
        for (name, label, title) in [("a", "Nothing here", "4 Security"), ("b", "Beacon here", "4 Installation")] {
            let url = directory.appendingPathComponent("\(name).pdf")
            makeLabelledPDF(at: url, labels: [label])
            let vm = PDFViewerViewModel()
            await vm.loadDocument(from: url.path)
            vm.document?.outline = [PDFOutlineNode(title: title, targetPage: 0, targetY: 0)]
            tabs.append(vm)
        }
        // Results in each, so both have a graph; only the second has "beacon".
        let search = WindowSearch(combinesSectionNumbers: true, members: { tabs })
        search.query = "beacon"
        search.search(debounce: .zero)
        await waitUntil { !search.isSearching }
        #expect(search.groups.map(\.title) == ["4 Installation"])
    }

    /// Whichever ranking finishes last, the list is the one for the setting as it is.
    @MainActor
    @Test func combiningTurnedOnAndOffQuicklyEndsAsSet() async throws {
        let directory = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        var tabs: [PDFViewerViewModel] = []
        for name in ["a", "b"] {
            let url = directory.appendingPathComponent("\(name).pdf")
            makeLabelledPDF(at: url, labels: ["Beacon here"])
            let vm = PDFViewerViewModel()
            await vm.loadDocument(from: url.path)
            vm.document?.outline = [PDFOutlineNode(title: "4 Beacons", targetPage: 0, targetY: 0)]
            tabs.append(vm)
        }
        let search = WindowSearch(members: { tabs })
        search.query = "beacon"
        search.search(debounce: .zero)
        await waitUntil { !search.isSearching }
        #expect(search.groups.count == 2)
        for round in 1...40 {
            for _ in 0..<(round % 2 + 2) {
                search.combinesSectionNumbers.toggle()
                await Task.yield()
            }
            try await Task.sleep(for: .milliseconds(30))
            await waitUntil { search.groups.count == (search.combinesSectionNumbers ? 1 : 2) }
            #expect(search.groups.count == (search.combinesSectionNumbers ? 1 : 2), "round \(round)")
        }
    }

    /// Results grouped by one outline are ranked by it too, if it's edited before they're ranked.
    @MainActor
    @Test func rankingUsesTheOutlineTheResultsAreGroupedBy() async throws {
        let rfc = await open("rfc9457.pdf")
        let doc = try #require(rfc.document)
        let sections = doc.outlineSections, revision = rfc.outlineRevision
        doc.outline = [PDFOutlineNode(title: "9 Other", targetPage: 0, targetY: 0)]
        rfc.outlineRevision += 1
        let searched = try #require(await rfc.sectionGraph(of: sections, outlineRevision: revision))
        #expect(searched.sections.count == sections.sections.count)
        // And it isn't kept as the edited outline's.
        #expect(await rfc.sectionGraph()?.sections.count == 1)
    }

    /// Ignored patterns changed in Settings apply to a search of all tabs already showing results.
    @MainActor
    @Test func changingIgnoredPatternsSearchesAllTabsAgain() async {
        let rfc = await open("rfc9457.pdf")
        let search = window([rfc])
        search.searchAllTabs()
        search.query = "problem"
        search.search(debounce: .zero)
        await waitUntil { !search.isSearching }
        // Not by changing the setting, which other tests running now would search again for.
        PDFViewerAppCoordinator.searchAgain(in: [rfc])
        #expect(search.isSearching)
        await waitUntil { !search.isSearching }
        #expect(search.isUpToDate && !search.orderedResults.isEmpty)
    }

    /// A window saved as a Tab Group keeps its Search settings, and a group's side isn't taken as
    /// the one chosen last.
    @MainActor
    @Test func tabGroupsKeepTheWindowsSearchSettings() {
        let chosenBefore = WindowSearch.lastSearchOnRight
        defer { WindowSearch.lastSearchOnRight = chosenBefore }
        WindowSearch.lastSearchOnRight = false
        let search = WindowSearch(isSearchOnRight: true, combinesSectionNumbers: true, members: { [] })
        #expect(search.isSearchOnRight && search.combinesSectionNumbers && !WindowSearch.lastSearchOnRight)

        let vm = PDFViewerViewModel()
        vm.attach(to: search)
        let group = vm.saveWindowAsGroup(name: "Search Settings Test", documentPaths: ["/Users/example/a.pdf"])
        defer { _ = TabGroupManager.shared.removeGroup(group.id) }
        let saved = TabGroupManager.shared.group(withId: group.id)
        #expect(saved?.combinesSectionNumbers == true && saved?.searchOnRight == true)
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
