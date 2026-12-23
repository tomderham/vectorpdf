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
    // MARK: - Search Functionality
    public struct SearchPageGroup: Identifiable, Sendable {
        /// The first match's, since a page split between sections has a group in each.
        public var id: UUID { matches.first?.id ?? UUID() }
        public let pageIndex: Int
        public var matches: [SearchResult]
        
        public init(pageIndex: Int, matches: [SearchResult]) {
            self.pageIndex = pageIndex
            self.matches = matches
        }
    }
    
    public var searchPageGroups: [SearchPageGroup] {
        var groups: [SearchPageGroup] = []
        for match in searchResults {
            if let last = groups.last, last.pageIndex == match.pageIndex {
                groups[groups.count - 1].matches.append(match)
            } else {
                groups.append(SearchPageGroup(pageIndex: match.pageIndex, matches: [match]))
            }
        }
        return groups
    }

    /// A section of the results list to scroll to the top of the list.
    public struct SearchReveal: Equatable, Sendable {
        public let token: Int
        /// The section's `SearchSectionGroup.id`.
        public let groupId: UUID
    }

    /// The results on the pages of one outline section, in order.
    public struct SearchSectionGroup: Identifiable, Sendable {
        /// The first match's: results out of reading order can bring a section back.
        public var id: UUID { pages.first?.id ?? UUID() }
        /// Nil for results before the document's first outline entry, or with no outline.
        public let section: OutlineSections.Section?
        public var pages: [SearchPageGroup]
    }

    /// The search results by outline section, then by page.
    public var searchSectionGroups: [SearchSectionGroup] {
        let sections = document?.outlineSections ?? OutlineSections(outline: [])
        var groups: [SearchSectionGroup] = []
        for match in searchResults {
            let section = sections.isEmpty ? nil : Self.section(of: match, in: sections)
            if groups.isEmpty || groups[groups.count - 1].section != section {
                groups.append(SearchSectionGroup(section: section, pages: []))
            }
            let last = groups.count - 1
            if let page = groups[last].pages.last, page.pageIndex == match.pageIndex {
                groups[last].pages[groups[last].pages.count - 1].matches.append(match)
            } else {
                groups[last].pages.append(SearchPageGroup(pageIndex: match.pageIndex, matches: [match]))
            }
        }
        return groups
    }

    /// The outline section a result is in, by where on its page it is.
    static func section(of match: SearchResult, in sections: OutlineSections) -> OutlineSections.Section? {
        sections.section(page: match.pageIndex, y: match.highlightQuads.isEmpty ? nil : match.boundingRect.midY)
    }

    /// How many results each outline entry's own section holds, by entry, for the outline to
    /// mark beside Search on the right; the same sections the results list is grouped by. Kept
    /// until the results or the outline change, since results stream in and the view asks often.
    public var searchHitsBySection: [UUID: Int] {
        guard let doc = document, !searchResults.isEmpty, !doc.outlineSections.isEmpty else { return [:] }
        let key = SearchHitsKey(document: ObjectIdentifier(doc), outlineRevision: outlineRevision, pagesVersion: thumbnailVersion, count: searchResults.count,
                                first: searchResults.first?.id, last: searchResults.last?.id)
        if let cached = searchHitsCache, cached.key == key { return cached.hits }
        var hits: [UUID: Int] = [:]
        for match in searchResults {
            if let section = Self.section(of: match, in: doc.outlineSections) {
                hits[section.nodeId, default: 0] += 1
            }
        }
        searchHitsCache = (key, hits)
        return hits
    }

    /// Scrolls the results list to the first results in an outline entry's section, or in its
    /// subsections, when the entry is chosen beside Search on the right. It doesn't go to a
    /// result: the page shows the entry's heading, which is what was asked for.
    public func revealSearchResults(in node: PDFOutlineNode) {
        guard !searchResults.isEmpty else { return }
        var entries: Set<UUID> = []
        func collect(_ node: PDFOutlineNode) {
            entries.insert(node.id)
            node.children.forEach(collect)
        }
        collect(node)
        guard let group = searchSectionGroups.first(where: { $0.section.map { entries.contains($0.nodeId) } ?? false }) else { return }
        searchReveal = SearchReveal(token: (searchReveal?.token ?? 0) &+ 1, groupId: group.id)
    }

    /// The outline entry whose section holds the current result.
    public var activeSearchSectionId: UUID? {
        guard let doc = document, activeSearchMatchIndex < searchResults.count else { return nil }
        return Self.section(of: searchResults[activeSearchMatchIndex], in: doc.outlineSections)?.nodeId
    }

    // MARK: A section's place in the outline

    /// A request to show an outline entry in the sidebar.
    public struct OutlineReveal: Equatable, Sendable {
        public let token: Int
        public let nodeId: UUID
    }

    /// The outline entry `level` levels down the path to `section`. An outline read again since
    /// (the file changed, or the outline was edited) has new entries: then the one with the same titles.
    func outlineNode(for section: OutlineSections.Section, level: Int) -> PDFOutlineNode? {
        guard let outline = document?.outline, section.levels.indices.contains(level) else { return nil }
        var byId: PDFOutlineNode?, byTitle: PDFOutlineNode?
        var idNodes = outline, titleNodes = outline
        for step in section.levels[...level] {
            byId = idNodes.first { $0.id == step.nodeId }
            byTitle = titleNodes.first { $0.title == step.title }
            idNodes = byId?.children ?? []
            titleNodes = byTitle?.children ?? []
        }
        return byId ?? byTitle
    }

    /// Goes to the heading of the entry `level` levels down the path to `section`.
    public func goToOutlineLevel(_ level: Int, of section: OutlineSections.Section) {
        if let node = outlineNode(for: section, level: level) { jumpToOutlineEntry(node) }
    }

    /// Shows `section`'s entry in the sidebar's outline, opening the entries it's in. The page stays
    /// where it is.
    public func showInOutline(_ section: OutlineSections.Section) {
        guard let node = outlineNode(for: section, level: section.levels.count - 1) else { return }
        lastOutlineRevealToken &+= 1
        outlineReveal = OutlineReveal(token: lastOutlineRevealToken, nodeId: node.id)
    }

    // MARK: Sections

    /// Identifies a results section for opening and closing it, across results arriving.
    func searchSectionKey(_ group: SearchSectionGroup) -> String {
        group.section.map { "s\($0.index)" } ?? "before-\(group.pages.first?.pageIndex ?? 0)"
    }

    public func isSearchSectionCollapsed(_ group: SearchSectionGroup) -> Bool {
        showsSearchSectionsOnly != toggledSearchSections.contains(searchSectionKey(group))
    }

    /// Opens or closes one section's results in the Search tab.
    public func toggleSearchSection(_ group: SearchSectionGroup) {
        toggledSearchSections.formSymmetricDifference([searchSectionKey(group)])
    }

    /// The results section holding the current result.
    public var activeSearchSectionGroupId: UUID? { activeSearchSectionGroupId(in: searchSectionGroups) }

    /// The same, given `searchSectionGroups`, which are worked out each time they're asked for.
    func activeSearchSectionGroupId(in groups: [SearchSectionGroup]) -> UUID? {
        guard activeSearchMatchIndex < searchResults.count else { return nil }
        let active = searchResults[activeSearchMatchIndex].id
        return groups.first { $0.pages.contains { $0.matches.contains { $0.id == active } } }?.id
    }

    /// ⌥⌘G, or ⌥Return in the search field: the first result of the next section, or of the
    /// section with the current result the first time.
    public func nextSearchSection() {
        stepSearchSection(by: 1)
    }

    public func previousSearchSection() {
        stepSearchSection(by: -1)
    }

    private func stepSearchSection(by offset: Int) {
        let groups = searchSectionGroups
        guard !groups.isEmpty else { return }
        let current = activeSearchSectionGroupId(in: groups).flatMap { id in groups.firstIndex { $0.id == id } }
        let target: Int
        if hasNavigatedToActiveSearchMatch, let current {
            target = (current + offset + groups.count) % groups.count
        } else {
            target = current ?? 0
        }
        goToFirstResult(of: groups[target], scrollingList: true)
    }

    /// Clicking a section's bar: its first result.
    public func goToFirstResult(of group: SearchSectionGroup, scrollingList: Bool = false) {
        guard let first = group.pages.first?.matches.first else { return }
        navigateToMatch(first, shouldScrollList: scrollingList)
    }

    public func matches(on pageIndex: Int) -> [SearchResult] {
        return searchResultsByPage[pageIndex] ?? []
    }
    
    public func isActiveMatch(_ match: SearchResult) -> Bool {
        guard activeSearchMatchIndex < searchResults.count else { return false }
        return searchResults[activeSearchMatchIndex].id == match.id
    }
    
    public func submitSearch() {
        if searchResults.isEmpty && isSearching {
            // User pressed Return while search is streaming: navigate as soon as results arrive
            autoNavigateOnSearchResults = true
        } else if !searchResults.isEmpty {
            nextSearchMatch()
        } else {
            performSearch(autoNavigate: true)
        }
    }

    public func nextSearchMatch() {
        guard !searchResults.isEmpty else { return }
        if !hasNavigatedToActiveSearchMatch {
            navigateToMatch(at: activeSearchMatchIndex, shouldScrollList: false)
            return
        }
        let nextIndex = (activeSearchMatchIndex + 1) % searchResults.count
        navigateToMatch(at: nextIndex, shouldScrollList: true)
    }
    
    public func previousSearchMatch() {
        guard !searchResults.isEmpty else { return }
        if !hasNavigatedToActiveSearchMatch {
            navigateToMatch(at: activeSearchMatchIndex, shouldScrollList: false)
            return
        }
        let prevIndex = (activeSearchMatchIndex - 1 + searchResults.count) % searchResults.count
        navigateToMatch(at: prevIndex, shouldScrollList: true)
    }
    
    public func navigateToMatch(at index: Int, shouldScrollList: Bool = false) {
        guard index >= 0 && index < searchResults.count else { return }
        hasNavigatedToActiveSearchMatch = true
        activeSearchMatchIndex = index
        let match = searchResults[index]
        self.activeSearchMatchId = match.id
        if shouldScrollList {
            self.searchScrollRevision += 1
        }
        self.currentPageIndex = match.pageIndex
        self.activeScrollTargetId = match.id.uuidString
        self.searchJumpToken &+= 1
        recordRecentSearch()
        pruneCaches(around: match.pageIndex)
        Task {
            await renderPage(match.pageIndex)
        }
    }

    public func navigateToMatch(_ match: SearchResult, shouldScrollList: Bool = false) {
        if let idx = searchResults.firstIndex(where: { $0.id == match.id }) {
            navigateToMatch(at: idx, shouldScrollList: shouldScrollList)
        }
    }
    
    // MARK: - Recent Searches

    /// Puts the current query at the top of this document's recent searches. Called when the user
    /// goes to a match, so the partial words typed on the way to a query aren't kept.
    func recordRecentSearch() {
        setRecentSearches(ReadingStateManager.addingRecentSearch(searchQuery, to: recentSearches))
    }

    /// Searches for a recent query and goes to its nearest match.
    public func selectRecentSearch(_ query: String) {
        searchQuery = query
        performSearch(autoNavigate: true)
    }

    public func clearRecentSearches() {
        setRecentSearches([])
    }

    /// Stores the list with the document's reading state (and so in iCloud when that's on), and
    /// tells other tabs on the same document. A document with no saved state, or one shown in a
    /// transient window, keeps the list in memory only.
    private func setRecentSearches(_ list: [String]) {
        guard list != recentSearches else { return }
        recentSearches = list
        guard !isTransientWindow, let doc = document else { return }
        ReadingStateManager.shared.updateState(
            for: doc.filePath,
            lastPageIndex: currentPageIndex,
            zoomScale: zoomScale,
            snapshots: anchorsForSavedFile,
            recentSearches: list
        )
        NotificationCenter.default.post(
            name: ReadingStateManager.recentSearchesDidChangeNotification,
            object: self,
            userInfo: ["canonicalKey": CloudStorageHelper.canonicalKey(for: doc.filePath)]
        )
    }

    /// One-off whole-document search that leaves the Search sidebar's query and results alone.
    /// Text recognized on scanned pages counts too. Empty until the document has finished opening.
    public func searchWholeDocument(_ query: String, options: SearchOptions = SearchOptions()) async -> [SearchResult] {
        guard isRenderActorReady, document != nil else { return [] }
        let results = (try? await searchActor.search(query: query, options: withIgnoredPatterns(options), ocrPages: ocrResults)) ?? []
        await noteScannedPagesSearched(lookingAtPictures: false)
        return results
    }

    /// `options` with the ignored patterns from Settings.
    func withIgnoredPatterns(_ options: SearchOptions) -> SearchOptions {
        var options = options
        options.ignoredPatterns = PDFViewerAppCoordinator.shared.enabledIgnoredSearchPatterns
        return options
    }

    /// Changes the matching options and searches again.
    public func setSearchOptions(_ options: SearchOptions) {
        guard options != searchOptions else { return }
        searchOptions = options
        performSearch()
    }

    public func performSearch(autoNavigate: Bool = false) {
        searchTask?.cancel()
        searchWhenShown = nil
        isShowingAllTabsResults = false
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            self.searchResults = []
            self.searchResultsByPage = [:]
            self.isSearching = false
            self.activeSearchMatchIndex = 0
            self.activeSearchMatchId = nil
            self.searchScrollRevision = 0
            self.activeScrollTargetId = nil
            self.hasNavigatedToActiveSearchMatch = false
            self.autoNavigateOnSearchResults = false
            return
        }
        
        self.searchResults = []
        self.searchResultsByPage = [:]
        self.toggledSearchSections = []
        self.isSearching = true
        self.activeSearchMatchIndex = 0
        self.activeSearchMatchId = nil
        self.searchScrollRevision = 0
        self.activeScrollTargetId = nil
        self.hasNavigatedToActiveSearchMatch = false
        self.autoNavigateOnSearchResults = autoNavigate
        
        let currentNear = self.currentPageIndex
        let localStart = max(0, currentNear - 50)
        let options = withIgnoredPatterns(self.searchOptions)

        if !detectedScannedPages.isEmpty && !isRunningOCR {
            Task { [weak self] in
                await self?.runOCROnAllScannedPages()
            }
        }

        searchTask = Task {
            try? await Task.sleep(nanoseconds: 120_000_000)
            guard !Task.isCancelled else { return }

            recognizedPagesSearched = Set(ocrResults.keys)
            let stream = await searchActor.searchStream(query: query, nearPage: currentNear, options: options, ocrPages: ocrResults)
            var buffer: [SearchResult] = []
            var earlyResultsBuffer: [SearchResult] = []
            var lastFlushTime = Date()
            var hasSetInitialMatch = false
            
            for await result in stream {
                guard !Task.isCancelled else { break }
                
                if result.pageIndex < localStart {
                    // Suppress early-in-doc results until search completes to eliminate sidebar judder
                    earlyResultsBuffer.append(result)
                } else {
                    buffer.append(result)
                    if self.searchResults.count < 3 || Date().timeIntervalSince(lastFlushTime) > 0.08 {
                        self.flushSearchBuffer(&buffer, nearPage: currentNear, hasSetInitialMatch: &hasSetInitialMatch)
                        lastFlushTime = Date()
                    }
                }
            }
            
            if !buffer.isEmpty && !Task.isCancelled {
                self.flushSearchBuffer(&buffer, nearPage: currentNear, hasSetInitialMatch: &hasSetInitialMatch)
            }
            if !earlyResultsBuffer.isEmpty && !Task.isCancelled {
                self.flushEarlyResultsBuffer(&earlyResultsBuffer, nearPage: currentNear, hasSetInitialMatch: &hasSetInitialMatch)
            }
            if !Task.isCancelled {
                self.isSearching = false
                if !hasSetInitialMatch && !self.searchResults.isEmpty {
                    hasSetInitialMatch = true
                    let idx = self.selectInitialMatchIndex(nearPage: currentNear)
                    self.activeSearchMatchIndex = idx
                    self.activeSearchMatchId = self.searchResults[idx].id
                    self.searchScrollRevision += 1
                    if self.autoNavigateOnSearchResults {
                        self.navigateToMatch(at: idx, shouldScrollList: true)
                    }
                }
                self.addMatches(inRecognizedPages: self.ocrResults.keys.filter { !self.recognizedPagesSearched.contains($0) })
                await self.recognizeScannedPagesSearched()
            }
        }
    }

    /// Recognizes the scanned pages the search has gone past, beyond those recognized when the
    /// document opened; what's found on them is added to its results.
    private func recognizeScannedPagesSearched() async {
        await noteScannedPagesSearched(lookingAtPictures: true)
        guard !Task.isCancelled, !detectedScannedPages.isEmpty, !isRunningOCR else { return }
        // Not part of the search, so the next one doesn't stop it.
        Task { [weak self] in await self?.runOCROnAllScannedPages() }
    }

    /// Adds what the current search finds in text recognized since it began, leaving the result
    /// chosen as it is. A search still running does this when it ends.
    func addMatches(inRecognizedPages pages: some Sequence<Int>) {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty, !isSearching, let doc = document else { return }
        let options = withIgnoredPatterns(searchOptions)
        var found: [SearchResult] = []
        for page in pages where !recognizedPagesSearched.contains(page) {
            guard let recognized = ocrResults[page], page < doc.pageCount else { continue }
            recognizedPagesSearched.insert(page)
            found += PDFSearchActor.matches(inRecognized: recognized, bounds: doc.pageBounds[page], query: query, options: options)
        }
        guard !found.isEmpty else { return }
        var hasMatch = activeSearchMatchId != nil
        flushSearchBuffer(&found, nearPage: currentPageIndex, hasSetInitialMatch: &hasMatch)
    }

    private func selectInitialMatchIndex(nearPage: Int) -> Int {
        guard !self.searchResults.isEmpty else { return 0 }
        if let firstAtOrAfter = self.searchResults.firstIndex(where: { $0.pageIndex >= nearPage }) {
            return firstAtOrAfter
        } else if let lastBefore = self.searchResults.lastIndex(where: { $0.pageIndex <= nearPage }) {
            return lastBefore
        } else {
            return 0
        }
    }
    
    private func flushSearchBuffer(_ buffer: inout [SearchResult], nearPage: Int, hasSetInitialMatch: inout Bool) {
        guard !buffer.isEmpty else { return }
        
        let currentActiveId = self.activeSearchMatchId ?? (
            self.searchResults.indices.contains(self.activeSearchMatchIndex)
                ? self.searchResults[self.activeSearchMatchIndex].id
                : nil
        )
            
        for item in buffer {
            self.searchResultsByPage[item.pageIndex, default: []].append(item)
        }
        self.searchResults.append(contentsOf: buffer)
        buffer.removeAll()
        
        // Keep results sorted in logical reading order: pageIndex ascending, then Y position
        self.searchResults.sort { a, b in
            if a.pageIndex != b.pageIndex {
                return a.pageIndex < b.pageIndex
            }
            let ya = a.highlightQuads.first?.boundingRect.minY ?? 0
            let yb = b.highlightQuads.first?.boundingRect.minY ?? 0
            return ya < yb
        }
        
        if !hasSetInitialMatch {
            // Check if we have discovered a match at or after nearPage
            if let idx = self.searchResults.firstIndex(where: { $0.pageIndex >= nearPage }) {
                hasSetInitialMatch = true
                self.activeSearchMatchIndex = idx
                self.activeSearchMatchId = self.searchResults[idx].id
                self.searchScrollRevision += 1
                if self.autoNavigateOnSearchResults {
                    self.navigateToMatch(at: idx, shouldScrollList: true)
                }
            } else if currentActiveId == nil, !self.searchResults.isEmpty {
                // Temporarily point to the closest match discovered so far until nearPage is reached
                self.activeSearchMatchIndex = self.searchResults.count - 1
                self.activeSearchMatchId = self.searchResults[self.activeSearchMatchIndex].id
            }
        } else if let activeId = currentActiveId, let newIdx = self.searchResults.firstIndex(where: { $0.id == activeId }) {
            let indexChanged = (newIdx != self.activeSearchMatchIndex)
            self.activeSearchMatchIndex = newIdx
            self.activeSearchMatchId = activeId
            if indexChanged {
                self.searchScrollRevision += 1
            }
        }
    }
    
    private func flushEarlyResultsBuffer(_ earlyBuffer: inout [SearchResult], nearPage: Int, hasSetInitialMatch: inout Bool) {
        guard !earlyBuffer.isEmpty else { return }
        
        let currentActiveId = self.activeSearchMatchId ?? (
            self.searchResults.indices.contains(self.activeSearchMatchIndex)
                ? self.searchResults[self.activeSearchMatchIndex].id
                : nil
        )
        
        for item in earlyBuffer {
            self.searchResultsByPage[item.pageIndex, default: []].append(item)
        }
        self.searchResults.append(contentsOf: earlyBuffer)
        earlyBuffer.removeAll()
        
        // Sort all results in logical reading order
        self.searchResults.sort { a, b in
            if a.pageIndex != b.pageIndex {
                return a.pageIndex < b.pageIndex
            }
            let ya = a.highlightQuads.first?.boundingRect.minY ?? 0
            let yb = b.highlightQuads.first?.boundingRect.minY ?? 0
            return ya < yb
        }
        
        if hasSetInitialMatch {
            if let activeId = currentActiveId, let newIdx = self.searchResults.firstIndex(where: { $0.id == activeId }) {
                self.activeSearchMatchIndex = newIdx
                self.activeSearchMatchId = activeId
                // Re-center active match once at completion now that early results were prepended
                self.searchScrollRevision += 1
            }
        } else if !self.searchResults.isEmpty {
            hasSetInitialMatch = true
            let idx = self.selectInitialMatchIndex(nearPage: nearPage)
            self.activeSearchMatchIndex = idx
            self.activeSearchMatchId = self.searchResults[idx].id
            self.searchScrollRevision += 1
            if self.autoNavigateOnSearchResults {
                self.navigateToMatch(at: idx, shouldScrollList: true)
            }
        }
    }
}
