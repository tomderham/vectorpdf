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
        /// Titles from the top of the outline down, for the help tag.
        public let path: [String]
        public let parts: [Part]
        public var resultCount: Int { parts.reduce(0) { $0 + $1.resultCount } }
    }

    /// A group's results in one tab.
    public struct Part: Identifiable {
        public var id: String { "\(ObjectIdentifier(document).hashValue)-\(pages.first?.id.uuidString ?? "")" }
        public let document: Document
        public let pages: [PDFViewerViewModel.SearchPageGroup]
        public var resultCount: Int { pages.reduce(0) { $0 + $1.matches.count } }
    }

    /// A searched tab. Held weakly: a tab closed after the search leaves its results unusable.
    @MainActor
    public final class Document {
        public private(set) weak var viewModel: PDFViewerViewModel?
        public let title: String
        let results: [SearchResult]
        let sections: OutlineSections
        let pageLabel: (Int) -> String
        var graph: DocumentSectionGraph?

        init(viewModel: PDFViewerViewModel, results: [SearchResult]) {
            self.viewModel = viewModel
            self.title = viewModel.documentTitle
            self.results = results
            let doc = viewModel.document
            self.sections = doc?.outlineSections ?? OutlineSections(outline: [])
            self.pageLabel = { [weak doc] page in doc?.displayLabel(forPage: page) ?? String(page + 1) }
        }

        func place(of result: SearchResult) -> RelevanceRanker.Place {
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
    @Published public var combinesSectionNumbers = false {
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
    @Published public var isSearchOnRight = WindowSearch.lastSearchOnRight {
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
    /// Whether `groups` are ranked by relevance yet, or still in tab order.
    @Published public private(set) var isRanked = false
    @Published public private(set) var activeResultId: UUID?
    /// Changes when the list should scroll to the active result.
    @Published public private(set) var scrollRevision = 0
    /// Every result, in list order, with its tab.
    public private(set) var orderedResults: [(document: Document, result: SearchResult)] = []
    public var activeIndex: Int? { orderedResults.firstIndex { $0.result.id == activeResultId } }
    private var hasGoneToActiveResult = false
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
    /// Every tab has been searched, so the results can be ranked (again).
    private var canRank = false

    init(members: @escaping () -> [PDFViewerViewModel]) {
        self.members = members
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

    /// Back to each tab searching its own document.
    public func searchThisDocument() {
        isAllTabs = false
    }

    // MARK: Searching

    /// Searches every tab for `query` after a short pause, so typing doesn't start a search per key.
    public func search(debounce: Duration = .milliseconds(250)) {
        task?.cancel()
        let query = self.query.trimmingCharacters(in: .whitespacesAndNewlines)
        documents = []
        canRank = false
        orderedResults = []
        groupStarts = []
        toggledGroups = []
        topVisibleResultId = nil
        activeResultId = nil
        hasGoneToActiveResult = false
        isRanked = false
        guard !query.isEmpty else {
            groups = []
            isSearching = false
            status = nil
            return
        }
        isSearching = true
        status = "Searching…"
        let options = self.options
        let tabs = members().filter { $0.document != nil && !$0.isComparePane }
        task = Task { [weak self] in
            if debounce > .zero { try? await Task.sleep(for: debounce) }
            guard !Task.isCancelled, let self else { return }
            for (i, viewModel) in tabs.enumerated() {
                if tabs.count > 1 { self.status = "Searching \(i + 1) of \(tabs.count) tabs…" }
                let results = await viewModel.searchWholeDocument(query, options: options)
                guard !Task.isCancelled else { return }
                viewModel.showSearchResults(results, for: query, options: options)
                self.documents.append(Document(viewModel: viewModel, results: results))
                self.publish(self.unrankedGroups())
            }
            await self.rank()
        }
    }

    /// Ranks the results found, building any section graph not built yet.
    private func rank() async {
        guard !documents.isEmpty, documents.contains(where: { !$0.results.isEmpty }) else { finish(); return }
        canRank = true
        status = "Ranking by relevance…"
        for document in documents where document.graph == nil && !document.results.isEmpty {
            document.graph = await document.viewModel?.sectionGraph()
            guard !Task.isCancelled else { return }
        }
        await rerank()
    }

    /// Ranks again with the current Combine setting, without searching again.
    private func rerank() async {
        let documents = self.documents
        guard !documents.isEmpty, canRank else { return }
        let input = documents.map { document in
            var hits: [RelevanceRanker.Place: Int] = [:]
            for result in document.results { hits[document.place(of: result), default: 0] += 1 }
            return RelevanceRanker.Document(graph: document.graph, hits: hits)
        }
        let combine = combinesSectionNumbers
        let ranked = await Task.detached(priority: .userInitiated) {
            RelevanceRanker.rank(input, combiningNumbers: combine)
        }.value
        guard !Task.isCancelled, documents.map(ObjectIdentifier.init) == self.documents.map(ObjectIdentifier.init) else { return }
        isRanked = true
        publish(ranked.map { group in
            makeGroup(group.members.map { (documents[$0.document], $0.place) })
        })
        finish()
    }

    private func finish() {
        isSearching = false
        status = nil
        if activeResultId == nil, let first = orderedResults.first {
            activeResultId = first.result.id
        }
    }

    /// The results found so far, by tab and then by section.
    private func unrankedGroups() -> [Group] {
        documents.flatMap { document -> [Group] in
            var order: [RelevanceRanker.Place] = []
            var seen: Set<RelevanceRanker.Place> = []
            for result in document.results {
                let place = document.place(of: result)
                if seen.insert(place).inserted { order.append(place) }
            }
            return order.map { makeGroup([(document, $0)]) }
        }
    }

    private func makeGroup(_ members: [(Document, RelevanceRanker.Place)]) -> Group {
        let parts = members.compactMap { document, place -> Part? in
            let results = document.results.filter { document.place(of: $0) == place }
            guard !results.isEmpty else { return nil }
            var pages: [PDFViewerViewModel.SearchPageGroup] = []
            for result in results {
                if let last = pages.last, last.pageIndex == result.pageIndex {
                    pages[pages.count - 1].matches.append(result)
                } else {
                    pages.append(PDFViewerViewModel.SearchPageGroup(pageIndex: result.pageIndex, matches: [result]))
                }
            }
            return Part(document: document, pages: pages)
        }
        let (first, firstPlace) = members[0]
        let title: String, path: [String]
        switch firstPlace {
        case .section(let index):
            path = first.sections.sections[index].path
            title = path.last ?? ""
        case .page(let page):
            title = "Page \(first.pageLabel(page))"
            path = [first.title, title]
        }
        let id = members.map { "\(ObjectIdentifier($0.0).hashValue):\($0.1)" }.joined(separator: "|")
        return Group(id: id, title: title, path: path, parts: parts)
    }

    private func publish(_ groups: [Group]) {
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
        if activeResultId != nil { scrollRevision &+= 1 }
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
        guard !orderedResults.isEmpty else { return }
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
        guard !groupStarts.isEmpty else { return }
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
        guard let index = groups.firstIndex(where: { $0.id == group.id }) else { return }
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
        activeResultId = result.id
        hasGoneToActiveResult = true
        if scrollingList { scrollRevision &+= 1 }
        guard let viewModel = document.viewModel, viewModel.document != nil else { return }
        // The tab may have searched for something else since.
        if !viewModel.searchResults.contains(where: { $0.id == result.id }) {
            viewModel.showSearchResults(document.results, for: query.trimmingCharacters(in: .whitespacesAndNewlines), options: options)
        }
        if let window = viewModel.currentWindow {
            if let group = window.tabGroup, group.selectedWindow !== window {
                group.selectedWindow = window
                alignList()
            }
            if !window.isKeyWindow { window.makeKeyAndOrderFront(nil) }
        }
        viewModel.navigateToMatch(result)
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
        let search = WindowSearch(members: {
            let coordinator = PDFViewerAppCoordinator.shared
            if let windows = tabGroup?.windows, !windows.isEmpty {
                return windows.compactMap { coordinator.viewModel(for: $0) }
            }
            return window.flatMap { coordinator.viewModel(for: $0) }.map { [$0] } ?? []
        })
        if let saved = anyWindow().flatMap(DocumentWindowing.savedGroupID(for:)),
           let group = TabGroupManager.shared.group(withId: saved) {
            search.combinesSectionNumbers = group.combinesSectionNumbers ?? false
            if let onRight = group.searchOnRight { search.isSearchOnRight = onRight }
        }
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
