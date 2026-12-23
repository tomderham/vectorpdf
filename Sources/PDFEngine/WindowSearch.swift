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
import Combine
import Foundation

/// A window's search, shared by its tabs: which side of the window Search is on, whether it searches
/// this document or every tab (Find in All Tabs), and the search of every tab.
///
/// Searching all tabs, each tab's Search shows the same list, whichever tab is in front.
/// Documents are searched one at a time, each with all of its search workers, so a window of many
/// tabs never opens more workers than one search does. Each tab is given its own results as it's
/// searched, so it highlights them and its Search tab lists them. Results show as they're found,
/// in tab order; when every tab is done they're ranked by relevance (`RelevanceRanker`), using each
/// document's section graph, built the first time and kept.
@MainActor
public final class WindowSearch: ObservableObject {
    /// One section's results, or with Combine Sections with the Same Number, every tab's section
    /// with that number.
    public struct Group: Identifiable {
        public let id: String
        /// The section's title (its number first, when it has one), or "Page n".
        public let title: String
        /// Titles from the top of the outline down.
        public let path: [String]
        public let parts: [Part]
        public var resultCount: Int { parts.reduce(0) { $0 + $1.resultCount } }
        /// Where it is, for the help tag: its path, or with sections combined, its path in each tab.
        public var pathDescription: String {
            guard parts.count > 1 else { return path.joined(separator: " › ") }
            return parts.map { part in
                part.document.title + ": " + (part.section?.path.joined(separator: " › ") ?? "")
            }.joined(separator: "\n")
        }
    }

    /// A group's results in one tab.
    public struct Part: Identifiable {
        public var id: String { "\(UInt(bitPattern: ObjectIdentifier(document)))-\(pages.first?.id.uuidString ?? "")" }
        public let document: Document
        /// Nil for results on a page outside any section.
        public let section: OutlineSections.Section?
        public let pages: [PDFViewerViewModel.SearchPageGroup]
        public var resultCount: Int { pages.reduce(0) { $0 + $1.matches.count } }
    }

    /// A searched tab. Held weakly: a tab closed after the search leaves its results unusable.
    @MainActor
    public final class Document {
        public private(set) weak var viewModel: PDFViewerViewModel?
        public let title: String
        /// Its results in reading order, with those in text recognized since the search.
        private(set) var results: [SearchResult] = []
        /// The places holding results, in the order they're first found, and each one's results.
        private(set) var places: [RelevanceRanker.Place] = []
        private(set) var resultsByPlace: [RelevanceRanker.Place: [SearchResult]] = [:]
        /// The pages whose recognized text has been searched.
        private(set) var recognizedPages: Set<Int>
        let sections: OutlineSections
        /// The tab's `outlineRevision` those sections are from.
        let outlineRevision: Int
        /// Where the tab comes among those searched.
        let tabIndex: Int
        /// The tab's `searchContentVersion` when it was searched: its results are for that content.
        let contentVersion: UUID
        /// Its results by section, before they're ranked.
        fileprivate var unrankedGroups: [Group] = []
        let pageLabel: (Int) -> String
        var graph: DocumentSectionGraph?

        init(viewModel: PDFViewerViewModel, results: [SearchResult], recognizedPages: Set<Int> = [], tabIndex: Int = 0) {
            self.contentVersion = viewModel.searchContentVersion
            self.viewModel = viewModel
            self.title = viewModel.documentTitle
            self.recognizedPages = recognizedPages
            self.tabIndex = tabIndex
            let doc = viewModel.document
            let sections = doc?.outlineSections ?? OutlineSections(outline: [])
            self.sections = sections
            self.outlineRevision = viewModel.outlineRevision
            self.pageLabel = { [weak doc] page in doc?.displayLabel(forPage: page) ?? String(page + 1) }
            setResults(results)
        }

        private func setResults(_ results: [SearchResult]) {
            self.results = results
            // Worked out once: a long standard has thousands of results in hundreds of sections.
            var places: [RelevanceRanker.Place] = []
            var byPlace: [RelevanceRanker.Place: [SearchResult]] = [:]
            for result in results {
                let place = Self.place(of: result, in: sections)
                if byPlace[place] == nil { places.append(place) }
                byPlace[place, default: []].append(result)
            }
            self.places = places
            self.resultsByPlace = byPlace
        }

        /// Adds what's found in text recognized since it was searched. Returns whether anything was.
        fileprivate func addRecognizedResults(for query: String, options: SearchOptions) -> Bool {
            guard let viewModel, let doc = viewModel.document, viewModel.searchContentVersion == contentVersion else { return false }
            let options = viewModel.withIgnoredPatterns(options)
            var found: [SearchResult] = []
            for (page, text) in viewModel.ocrResults where page < doc.pageCount && recognizedPages.insert(page).inserted {
                found += PDFSearchActor.matches(inRecognized: text, bounds: doc.pageBounds[page], query: query, options: options)
            }
            guard !found.isEmpty else { return false }
            setResults((results + found).sorted { ($0.pageIndex, $0.rect.minY) < ($1.pageIndex, $1.rect.minY) })
            return true
        }

        private static func place(of result: SearchResult, in sections: OutlineSections) -> RelevanceRanker.Place {
            if !sections.isEmpty, let section = PDFViewerViewModel.section(of: result, in: sections) {
                return .section(section.index)
            }
            return .page(result.pageIndex)
        }
    }

    @Published public var query = ""
    @Published public var options = SearchOptions()
    /// Treat sections with the same number in different tabs as one: a standard and its
    /// amendments, which number their changes by the clauses they change. Off by default, since
    /// "Section 4" in two unrelated documents isn't the same thing. Kept for the window, and with
    /// the Tab Group it was opened from.
    @Published public var combinesSectionNumbers: Bool {
        didSet {
            guard combinesSectionNumbers != oldValue else { return }
            onCombineChanged?(combinesSectionNumbers)
            Task { await rerank() }
        }
    }
    /// Search searches every tab (Find in All Tabs) rather than the tab's own document.
    @Published public private(set) var isAllTabs = false
    /// Search is in the column on the window's right rather than in the sidebar, in every tab.
    /// New windows take the side chosen last; a Tab Group keeps its window's.
    @Published public var isSearchOnRight: Bool {
        didSet {
            guard isSearchOnRight != oldValue else { return }
            WindowSearch.lastSearchOnRight = isSearchOnRight
            onSideChanged?(isSearchOnRight)
        }
    }
    @Published public private(set) var groups: [Group] = []
    @Published public private(set) var isSearching = false
    /// What the search is doing, while it runs ("Searching 2 of 5 tabs…").
    @Published public private(set) var status: String?
    /// Tabs left out of the last search because their documents were still opening.
    @Published public private(set) var skippedTabCount = 0
    /// Text in scans and pictures is still being recognized; what's found in it joins the results.
    @Published public private(set) var isLookingInPictures = false
    /// Whether `groups` are ranked by relevance yet, or still in tab order.
    @Published public private(set) var isRanked = false
    @Published public private(set) var activeResultId: UUID?
    /// Changes when the list should scroll to the active result.
    @Published public private(set) var scrollRevision = 0
    /// Every result, in list order, with its tab.
    public private(set) var orderedResults: [(document: Document, result: SearchResult)] = []
    public var activeIndex: Int? { orderedResults.firstIndex { $0.result.id == activeResultId } }
    private var hasGoneToActiveResult = false
    /// Return was pressed before there were results: go to the first once they're ranked.
    private var goesToFirstResult = false
    /// Where each group's results start in `orderedResults`.
    private var groupStarts: [Int] = []

    /// Show Sections Only: every section's results are hidden, leaving the ranked sections.
    @Published public var showsSectionsOnly = false {
        didSet { if showsSectionsOnly != oldValue { toggledGroups = [] } }
    }
    /// Groups opened or closed against `showsSectionsOnly`, by id.
    @Published private(set) var toggledGroups: Set<String> = []

    /// The result at the top of the list, so a tab brought to the front shows the list where the
    /// last one left it: each tab draws its own copy of the list.
    var topVisibleResultId: UUID?
    /// Changes when the tab in front should scroll its list to `topVisibleResultId`.
    @Published public private(set) var alignRevision = 0

    /// The tabs to search, in tab order.
    let members: () -> [PDFViewerViewModel]
    /// Told when Combine Sections with the Same Number changes, to save it with the Tab Group.
    var onCombineChanged: ((Bool) -> Void)?
    /// Told when Search moves to the other side, to save it with the Tab Group.
    var onSideChanged: ((Bool) -> Void)?
    private var documents: [Document] = []
    private var task: Task<Void, Never>?
    /// Recognizes the text in scans and pictures, once a search has finished.
    private var pictureTask: Task<Void, Never>?
    /// Every tab has been searched and its section graph built, so the results can be ranked (again).
    private var canRank = false
    /// The search ran to its end.
    private var isFinished = false
    /// The tabs the last search set out to search.
    private var tabsToSearch: Set<ObjectIdentifier> = []
    /// Changes when results are added to a search that has finished.
    private var resultsRevision = 0
    /// The results are for `query` and `options` in the window's tabs as they are now, or will be:
    /// a search stopped before its end has to be run again.
    var isUpToDate: Bool {
        if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        return (isSearching || isFinished) && !isMissingChanges
    }
    /// A tab was added to the window, or a tab's document changed, after the search got to it.
    private var isMissingChanges: Bool {
        let searched = isSearching ? tabsToSearch : Set(documents.compactMap { $0.viewModel.map(ObjectIdentifier.init) })
        return members().contains { $0.isReadyToSearch && !$0.isComparePane && !searched.contains(ObjectIdentifier($0)) }
            || documents.contains { document in document.viewModel.map { $0.searchContentVersion != document.contentVersion } ?? false }
    }
    /// How long a search waits for tabs whose documents are still opening, once it has searched the rest.
    var openingTimeout: Duration = .seconds(10)

    /// `isSearchOnRight` is the side a Tab Group keeps; nil for the side chosen last. Starting on
    /// a side isn't choosing it, so it doesn't become where new windows put Search.
    init(isSearchOnRight: Bool? = nil, combinesSectionNumbers: Bool = false, members: @escaping () -> [PDFViewerViewModel]) {
        self.members = members
        _isSearchOnRight = Published(initialValue: isSearchOnRight ?? WindowSearch.lastSearchOnRight)
        _combinesSectionNumbers = Published(initialValue: combinesSectionNumbers)
    }

    // MARK: Scope and side

    private static let lastSideKey = "SearchOnRight"

    /// The side Search was last moved to, in any window: where a new window puts it.
    static var lastSearchOnRight: Bool {
        get { UserDefaults.standard.bool(forKey: lastSideKey) }
        set { UserDefaults.standard.set(newValue, forKey: lastSideKey) }
    }

    /// Searches every tab from now on, in every tab's Search.
    public func searchAllTabs() {
        isAllTabs = true
    }

    /// Back to each tab searching its own document. A search of all tabs still running stops, or it
    /// would replace what a tab searches for next; the tabs it hadn't reached search for the same
    /// when they next come to the front.
    public func searchThisDocument() {
        isAllTabs = false
        guard isSearching else { return }
        task?.cancel()
        task = nil
        isSearching = false
        status = nil
        canRank = false
        let query = self.query.trimmingCharacters(in: .whitespacesAndNewlines)
        for viewModel in members() where viewModel.document != nil && !viewModel.isComparePane {
            if viewModel.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines) != query || viewModel.searchOptions != options {
                viewModel.searchWhenShown = (query, options)
            }
        }
    }

    // MARK: Searching

    /// Called when a tab may have been added or closed, or its document changed: searches again if
    /// the results don't cover the tabs as they are, and drops those of tabs no longer in the window.
    /// While each tab searches its own document that waits until all tabs are searched again.
    func tabsChanged() {
        for viewModel in members() { viewModel.updateHasOtherDocumentTabs() }
        guard isAllTabs || isSearching else { return }
        guard isUpToDate else {
            let goesToFirstResult = self.goesToFirstResult
            search(debounce: .zero)
            self.goesToFirstResult = goesToFirstResult && isSearching
            return
        }
        dropClosedTabs()
    }

    /// Takes the results of tabs no longer in the window off the list.
    private func dropClosedTabs() {
        guard isFinished, canRank else { return }
        let open = Set(members().map(ObjectIdentifier.init))
        let kept = documents.filter { $0.viewModel.map { open.contains(ObjectIdentifier($0)) } ?? false }
        guard !kept.isEmpty, kept.count < documents.count else { return }
        documents = kept
        Task { await rerank() }
    }

    /// Changes the matching options and searches again.
    public func setOptions(_ options: SearchOptions) {
        guard options != self.options else { return }
        self.options = options
        search(debounce: .zero)
    }

    /// Searches every tab for `query` after a short pause, so typing doesn't start a search per key.
    public func search(debounce: Duration = .milliseconds(250)) {
        task?.cancel()
        pictureTask?.cancel()
        let query = self.query.trimmingCharacters(in: .whitespacesAndNewlines)
        documents = []
        canRank = false
        isFinished = false
        tabsToSearch = []
        skippedTabCount = 0
        isLookingInPictures = false
        orderedResults = []
        groupStarts = []
        toggledGroups = []
        topVisibleResultId = nil
        activeResultId = nil
        hasGoneToActiveResult = false
        goesToFirstResult = false
        isRanked = false
        guard !query.isEmpty else {
            groups = []
            isSearching = false
            status = nil
            for viewModel in members() { viewModel.clearAllTabsResults() }
            return
        }
        isSearching = true
        status = "Searching…"
        let options = self.options
        // A tab whose document is still opening is searched when it's ready.
        let tabs = members().filter { ($0.document != nil || $0.isLoadingDocument) && !$0.isComparePane }
        tabsToSearch = Set(tabs.map(ObjectIdentifier.init))
        task = Task { [weak self] in
            if debounce > .zero { try? await Task.sleep(for: debounce) }
            guard !Task.isCancelled, let self else { return }
            var searched = 0
            @MainActor func search(_ index: Int) async {
                searched += 1
                if tabs.count > 1 { self.status = "Searching \(searched) of \(tabs.count) tabs…" }
                await self.searchTab(tabs[index], at: index, for: query, options: options)
            }
            var opening: [Int] = []
            for index in tabs.indices {
                guard tabs[index].isReadyToSearch else { opening.append(index); continue }
                await search(index)
                guard !Task.isCancelled else { return }
            }
            let deadline = ContinuousClock.now + self.openingTimeout
            while !opening.isEmpty, ContinuousClock.now < deadline {
                if let next = opening.firstIndex(where: { tabs[$0].isReadyToSearch }) {
                    await search(opening.remove(at: next))
                } else {
                    self.status = opening.count == 1 ? "Waiting for a tab to open…" : "Waiting for \(opening.count) tabs to open…"
                    try? await Task.sleep(for: .milliseconds(100))
                }
                guard !Task.isCancelled else { return }
                // One that couldn't be opened, or whose password wasn't given, has nothing to search.
                opening.removeAll { tabs[$0].document == nil && !tabs[$0].isLoadingDocument }
            }
            self.skippedTabCount = opening.count
            await self.rank()
        }
    }

    private func searchTab(_ viewModel: PDFViewerViewModel, at index: Int, for query: String, options: SearchOptions) async {
        var results: [SearchResult], version: UUID, recognizedPages: Set<Int>
        // A document that changed while it was searched is searched again.
        repeat {
            version = viewModel.searchContentVersion
            recognizedPages = Set(viewModel.ocrResults.keys)
            results = await viewModel.searchWholeDocument(query, options: options)
            guard !Task.isCancelled else { return }
        } while version != viewModel.searchContentVersion
        viewModel.showSearchResults(results, for: query, options: options, recognizedPages: recognizedPages)
        let document = Document(viewModel: viewModel, results: results, recognizedPages: recognizedPages, tabIndex: index)
        document.unrankedGroups = document.places.map { makeGroup([(document, $0)]) }
        documents.insert(document, at: documents.firstIndex { $0.tabIndex > index } ?? documents.count)
        publish(documents.flatMap(\.unrankedGroups))
    }

    /// Ranks the results found, building any section graph not built yet.
    private func rank() async {
        guard documents.contains(where: { !$0.results.isEmpty }) else {
            // Nothing found replaces what the last search did.
            publish([])
            finish()
            return
        }
        status = "Ranking by relevance…"
        for document in documents where document.graph == nil && !document.results.isEmpty {
            document.graph = await document.viewModel?.sectionGraph(of: document.sections, outlineRevision: document.outlineRevision)
            guard !Task.isCancelled else { return }
        }
        canRank = true
        await rerank()
    }

    /// Ranks again with the current Combine setting, without searching again.
    private func rerank() async {
        let documents = self.documents
        guard !documents.isEmpty, canRank else { return }
        let input = documents.map { document in
            RelevanceRanker.Document(graph: document.graph, hits: document.resultsByPlace.mapValues(\.count))
        }
        let combine = combinesSectionNumbers, revision = resultsRevision
        let ranked = await Task.detached(priority: .userInitiated) {
            RelevanceRanker.rank(input, combiningNumbers: combine)
        }.value
        // Combine Sections changed meanwhile ranks again itself, and may already have.
        guard !Task.isCancelled, canRank, combine == combinesSectionNumbers, documents.map(ObjectIdentifier.init) == self.documents.map(ObjectIdentifier.init) else { return }
        // Results were added meanwhile, perhaps in sections not ranked here.
        guard revision == resultsRevision else { return await rerank() }
        isRanked = true
        publish(ranked.map { group in
            makeGroup(group.members.map { (documents[$0.document], $0.place) })
        })
        finish()
    }

    private func finish() {
        isSearching = false
        isFinished = true
        status = nil
        recognizePictures()
        if activeResultId == nil, let first = orderedResults.first {
            activeResultId = first.result.id
        }
        if goesToFirstResult {
            goesToFirstResult = false
            // Not if another window has come to the front meanwhile.
            let windows = members().compactMap(\.currentWindow)
            if !orderedResults.isEmpty, windows.isEmpty || windows.contains(where: \.isKeyWindow) {
                go(to: 0, scrollingList: true)
            }
        }
        // One may have closed since it was searched.
        dropClosedTabs()
    }

    /// Recognizes the text in each tab's scans and pictures, out of the way of everything else (see
    /// `runOCROnAllScannedPages`), adding what's found in it to the results now and then.
    private func recognizePictures() {
        pictureTask?.cancel()
        let documents = self.documents
        let query = self.query.trimmingCharacters(in: .whitespacesAndNewlines), options = self.options
        isLookingInPictures = true
        pictureTask = Task(priority: .utility) { [weak self] in
            for document in documents {
                guard let viewModel = document.viewModel else { continue }
                var isDone = false
                let recognition = Task(priority: .utility) {
                    await viewModel.runOCROnAllScannedPages()
                    isDone = true
                }
                while !isDone {
                    // Often there's nothing to recognize.
                    try? await Task.sleep(for: .milliseconds(100))
                    for _ in 0..<19 where !isDone && !Task.isCancelled { try? await Task.sleep(for: .milliseconds(100)) }
                    guard !Task.isCancelled, let self else { return }
                    await self.addRecognizedResults(in: document, for: query, options: options)
                    guard !Task.isCancelled else { return }
                }
                await recognition.value
                await self?.addRecognizedResults(in: document, for: query, options: options)
                guard !Task.isCancelled else { return }
            }
            self?.isLookingInPictures = false
        }
    }

    /// Adds what's found in text recognized in a tab since it was searched. The list may be in use,
    /// so its sections stay in the order they're in, with new ones after them.
    private func addRecognizedResults(in document: Document, for query: String, options: SearchOptions) async {
        guard documents.contains(where: { $0 === document }), document.addRecognizedResults(for: query, options: options) else { return }
        resultsRevision += 1
        if document.graph == nil {
            document.graph = await document.viewModel?.sectionGraph(of: document.sections, outlineRevision: document.outlineRevision)
        }
        while !Task.isCancelled {
            let documents = self.documents, combine = combinesSectionNumbers, revision = resultsRevision
            let input = documents.map { RelevanceRanker.Document(graph: $0.graph, hits: $0.resultsByPlace.mapValues(\.count)) }
            let ranked = await Task.detached(priority: .utility) {
                RelevanceRanker.rank(input, combiningNumbers: combine)
            }.value
            guard !Task.isCancelled else { return }
            // Something else changed meanwhile.
            guard combine == combinesSectionNumbers, revision == resultsRevision,
                  documents.map(ObjectIdentifier.init) == self.documents.map(ObjectIdentifier.init) else { continue }
            var place: [UUID: Int] = [:]
            for (index, group) in groups.enumerated() {
                for part in group.parts { for page in part.pages { for match in page.matches { place[match.id] = index } } }
            }
            let new = ranked.map { group in makeGroup(group.members.map { (documents[$0.document], $0.place) }) }
            let placed = new.enumerated().map { index, group in
                let shown = group.parts.lazy.flatMap(\.pages).flatMap(\.matches).compactMap { place[$0.id] }.min()
                return (place: shown ?? groups.count, rank: index, group: group)
            }
            canRank = true
            isRanked = true
            publish(placed.sorted { ($0.place, $0.rank) < ($1.place, $1.rank) }.map(\.group), keepingScroll: true)
            if activeResultId == nil { activeResultId = orderedResults.first?.result.id }
            return
        }
    }

    private func makeGroup(_ members: [(Document, RelevanceRanker.Place)]) -> Group {
        let parts = members.compactMap { document, place -> Part? in
            guard let results = document.resultsByPlace[place] else { return nil }
            var pages: [PDFViewerViewModel.SearchPageGroup] = []
            for result in results {
                if let last = pages.last, last.pageIndex == result.pageIndex {
                    pages[pages.count - 1].matches.append(result)
                } else {
                    pages.append(PDFViewerViewModel.SearchPageGroup(pageIndex: result.pageIndex, matches: [result]))
                }
            }
            var section: OutlineSections.Section?
            if case .section(let index) = place { section = document.sections.sections[index] }
            return Part(document: document, section: section, pages: pages)
        }
        // Named after a section with results: with sections combined, others can be in the group.
        let (first, firstPlace) = members.first { $0.0.resultsByPlace[$0.1] != nil } ?? members[0]
        let title: String, path: [String]
        switch firstPlace {
        case .section(let index):
            let section = first.sections.sections[index]
            path = section.path
            title = section.title
        case .page(let page):
            title = "Page \(first.pageLabel(page))"
            path = [first.title, title]
        }
        let id = members.map { "\(UInt(bitPattern: ObjectIdentifier($0.0))):\($0.1)" }.joined(separator: "|")
        return Group(id: id, title: title, path: path, parts: parts)
    }

    private func publish(_ groups: [Group], keepingScroll: Bool = false) {
        self.groups = groups
        orderedResults = []
        groupStarts = []
        for group in groups {
            groupStarts.append(orderedResults.count)
            for part in group.parts {
                for page in part.pages { orderedResults += page.matches.map { (part.document, $0) } }
            }
        }
        if let active = activeResultId, !orderedResults.contains(where: { $0.result.id == active }) {
            activeResultId = nil
        }
        // Re-sorted, the list keeps the result chosen in view.
        if activeResultId != nil, !keepingScroll { scrollRevision &+= 1 }
    }

    // MARK: Going to results

    /// Return in the search field, or ⌘G: the first result the first time, then the next.
    public func next() {
        step(by: 1)
    }

    public func previous() {
        step(by: -1)
    }

    private func step(by offset: Int) {
        guard !orderedResults.isEmpty else {
            goesToFirstResult = isSearching
            return
        }
        guard hasGoneToActiveResult, let index = activeIndex else {
            go(to: activeIndex ?? 0, scrollingList: true)
            return
        }
        go(to: (index + offset + orderedResults.count) % orderedResults.count, scrollingList: true)
    }

    /// ⌥⌘G, or ⌥Return in the search field: the first result of the next section, or of the
    /// section with the current result the first time.
    public func nextSection() {
        stepSection(by: 1)
    }

    public func previousSection() {
        stepSection(by: -1)
    }

    private func stepSection(by offset: Int) {
        guard !groupStarts.isEmpty else {
            goesToFirstResult = isSearching
            return
        }
        guard hasGoneToActiveResult, let current = activeGroupIndex else {
            go(to: groupStarts[activeGroupIndex ?? 0], scrollingList: true)
            return
        }
        go(to: groupStarts[(current + offset + groupStarts.count) % groupStarts.count], scrollingList: true)
    }

    /// The group holding the current result.
    private var activeGroupIndex: Int? {
        guard let index = activeIndex else { return nil }
        return groupStarts.lastIndex { $0 <= index }
    }

    /// The id of the group holding the current result.
    public var activeGroupId: String? {
        activeGroupIndex.map { groups[$0].id }
    }

    /// Clicking a section's bar: its first result.
    public func goToFirstResult(of group: Group) {
        // Until a new search's first results arrive, the last one's sections stay on screen, with
        // nothing to go to.
        guard let index = groups.firstIndex(where: { $0.id == group.id }), groupStarts.indices.contains(index) else { return }
        go(to: groupStarts[index], scrollingList: false)
    }

    public func isCollapsed(_ group: Group) -> Bool {
        showsSectionsOnly != toggledGroups.contains(group.id)
    }

    /// Opens or closes one section's results.
    public func toggle(_ group: Group) {
        toggledGroups.formSymmetricDifference([group.id])
    }

    /// The tab coming to the front shows the list where the tab before left it.
    func alignList() {
        if topVisibleResultId != nil { alignRevision &+= 1 }
    }

    public func go(to result: SearchResult) {
        if let index = orderedResults.firstIndex(where: { $0.result.id == result.id }) {
            go(to: index, scrollingList: false)
        }
    }

    /// Brings the result's tab to the front and goes to the result there.
    private func go(to index: Int, scrollingList: Bool) {
        let (document, result) = orderedResults[index]
        // The document has changed since: the result may be somewhere else now, or gone.
        if let viewModel = document.viewModel, viewModel.searchContentVersion != document.contentVersion {
            search(debounce: .zero)
            return
        }
        activeResultId = result.id
        hasGoneToActiveResult = true
        goesToFirstResult = false
        if scrollingList {
            // The list goes to this result, not to where the tab before left it.
            topVisibleResultId = nil
            scrollRevision &+= 1
        }
        guard let viewModel = document.viewModel, viewModel.document != nil else { return }
        // The tab may have searched for something else since.
        if !viewModel.searchResults.contains(where: { $0.id == result.id }) {
            viewModel.showSearchResults(document.results, for: query.trimmingCharacters(in: .whitespacesAndNewlines), options: options, recognizedPages: document.recognizedPages)
        }
        bringToFront(viewModel)
        viewModel.navigateToMatch(result)
    }

    private func bringToFront(_ viewModel: PDFViewerViewModel) {
        guard let window = viewModel.currentWindow else { return }
        if let group = window.tabGroup, group.selectedWindow !== window {
            group.selectedWindow = window
            alignList()
        }
        if !window.isKeyWindow { window.makeKeyAndOrderFront(nil) }
    }

    /// Goes to the heading of a section's entry, or of one it's in, in its tab.
    public func goToOutlineLevel(_ level: Int, of section: OutlineSections.Section, in document: Document) {
        guard let viewModel = document.viewModel, viewModel.document != nil else { return }
        bringToFront(viewModel)
        viewModel.goToOutlineLevel(level, of: section)
    }

    /// Shows a section's entry in its tab's outline.
    public func showInOutline(_ section: OutlineSections.Section, in document: Document) {
        guard let viewModel = document.viewModel, viewModel.document != nil else { return }
        bringToFront(viewModel)
        viewModel.showInOutline(section)
    }

    /// Whether `result` is the one gone to last.
    public func isActive(_ result: SearchResult) -> Bool {
        result.id == activeResultId
    }
}

/// The All Tabs search of each window: one per tab group, so every tab in it shows the same.
@MainActor
enum WindowSearchRegistry {
    private static let byTabGroup = NSMapTable<NSWindowTabGroup, WindowSearch>.weakToStrongObjects()
    private static let byWindow = NSMapTable<NSWindow, WindowSearch>.weakToStrongObjects()

    /// The search for `viewModel`'s window, made the first time it's asked for; nil for a window
    /// that doesn't have tabs (a comparison, an anchor's window) or before it's on screen.
    static func search(for viewModel: PDFViewerViewModel) -> WindowSearch? {
        guard !viewModel.isTransientWindow, let window = viewModel.currentWindow else { return nil }
        if let tabGroup = window.tabGroup {
            if let existing = byTabGroup.object(forKey: tabGroup) { return existing }
            let search = make(for: window)
            byTabGroup.setObject(search, forKey: tabGroup)
            return search
        }
        if let existing = byWindow.object(forKey: window) { return existing }
        let search = make(for: window)
        byWindow.setObject(search, forKey: window)
        return search
    }

    private static func make(for window: NSWindow) -> WindowSearch {
        // Any of the group's tabs, since the one first asked may close while the others stay.
        weak let tabGroup = window.tabGroup
        weak let window = window
        func anyWindow() -> NSWindow? { tabGroup?.windows.first ?? window }
        let saved = anyWindow().flatMap(DocumentWindowing.savedGroupID(for:)).flatMap(TabGroupManager.shared.group(withId:))
        let search = WindowSearch(isSearchOnRight: saved?.searchOnRight, combinesSectionNumbers: saved?.combinesSectionNumbers ?? false, members: {
            let coordinator = PDFViewerAppCoordinator.shared
            if let windows = tabGroup?.windows, !windows.isEmpty {
                return windows.compactMap { coordinator.viewModel(for: $0) }
            }
            return window.flatMap { coordinator.viewModel(for: $0) }.map { [$0] } ?? []
        })
        search.onCombineChanged = { combines in
            guard let saved = anyWindow().flatMap(DocumentWindowing.savedGroupID(for:)) else { return }
            TabGroupManager.shared.setCombinesSectionNumbers(combines, for: saved)
        }
        search.onSideChanged = { onRight in
            guard let saved = anyWindow().flatMap(DocumentWindowing.savedGroupID(for:)) else { return }
            TabGroupManager.shared.setSearchOnRight(onRight, for: saved)
        }
        return search
    }
}
