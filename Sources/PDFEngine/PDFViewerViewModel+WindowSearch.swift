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

/// The document and outline a section graph was built for.
struct SectionGraphKey: Equatable {
    let document: ObjectIdentifier
    let outlineRevision: Int
    /// Page edits move outline entries and text.
    let pagesVersion: UUID
}

/// A tab's part in its window's search (see `WindowSearch`): the side Search is on, and Find in All
/// Tabs.
extension PDFViewerViewModel {
    /// Connects this tab to its window's search, made the first time a tab asks. Called when the
    /// tab's window is set and whenever it comes to the front, since tabs can be moved between
    /// windows: a tab moved to another window takes that window's side and scope.
    public func attachWindowSearch() {
        let search = WindowSearchRegistry.search(for: self)
        let previous = windowSearch
        // Coming to the front, the tab's copy of the list shows where the last tab left it.
        if currentWindow?.isKeyWindow == true { search?.alignList() }
        attach(to: search)
        // Moved from another window, that one has a tab fewer.
        if previous !== search { previous?.tabsChanged() }
        updateHasOtherDocumentTabs()
        if currentWindow?.isKeyWindow == true {
            searchIfLeftUnsearched()
            search?.tabsChanged()
        }
    }

    /// Runs the search that all tabs were searched for, when that stopped before reaching this tab.
    func searchIfLeftUnsearched() {
        guard !isSearchingAllTabs, document != nil, let left = searchWhenShown else { return }
        searchQuery = left.query
        searchOptions = left.options
        performSearch()
    }

    /// The document is open, with its search workers.
    var isReadyToSearch: Bool { document != nil && isRenderActorReady }

    /// Follows `search`'s side and scope from now on.
    func attach(to search: WindowSearch?) {
        guard search !== windowSearch else { return }
        windowSearch = search
        guard let search else {
            windowSearchObservations = []
            isSearchingAllTabs = false
            return
        }
        windowSearchObservations = [
            search.$isAllTabs.sink { [weak self] allTabs in self?.isSearchingAllTabs = allTabs },
            search.$isSearchOnRight.sink { [weak self] onRight in self?.followWindowSearchSide(onRight) },
        ]
    }

    /// Puts Search on the window's side, showing it on the right when it moves there.
    private func followWindowSearchSide(_ onRight: Bool) {
        guard onRight != isSearchOnRight else { return }
        isSearchOnRight = onRight
        if isTwoPageMode {
            rightSearchShownBeforeTwoPage = onRight
        } else {
            isRightSearchShown = onRight
        }
        if onRight { rightColumnPane = .search }
    }

    /// Find in All Tabs (⇧⌘F): every tab's Search searches all the window's tabs, for what this tab
    /// last searched for, matched the same way, if that's something else.
    public func showAllTabsSearch() {
        if windowSearch == nil { attachWindowSearch() }
        guard let search = windowSearch else { return }
        // Already searching all tabs, what's in its field stands.
        guard !search.isAllTabs else { search.tabsChanged(); return }
        let own = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if own.isEmpty {
            // Stopped before it finished, it starts again.
            if !search.isUpToDate { search.search(debounce: .zero) }
        } else if !search.isUpToDate || own != search.query.trimmingCharacters(in: .whitespacesAndNewlines) || searchOptions != search.options {
            search.query = searchQuery
            search.options = searchOptions
            search.search(debounce: .zero)
        }
        search.searchAllTabs()
    }

    /// Back to searching this document, for what all tabs were searched for.
    public func showThisDocumentSearch() {
        guard let search = windowSearch, search.isAllTabs else { return }
        let query = search.query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !query.isEmpty, query != searchQuery.trimmingCharacters(in: .whitespacesAndNewlines) || search.options != searchOptions {
            searchQuery = search.query
            searchOptions = search.options
            performSearch()
        }
        search.searchThisDocument()
    }

    /// Brings `hasOtherDocumentTabs` up to date, when tabs may have opened, closed or moved.
    func updateHasOtherDocumentTabs() {
        let hasOthers = !isTransientWindow
            && PDFViewerAppCoordinator.shared.tabGroupViewModels(of: self).contains { $0 !== self && $0.document != nil }
        if hasOthers != hasOtherDocumentTabs { hasOtherDocumentTabs = hasOthers }
    }

    /// Shows `results` as this tab's search for `query`, as found by a search of all tabs: the
    /// page highlights them and the Search tab lists them, without going to one. `recognizedPages`
    /// are those whose recognized text was searched.
    func showSearchResults(_ results: [SearchResult], for query: String, options: SearchOptions, recognizedPages: Set<Int>) {
        searchTask?.cancel()
        searchWhenShown = nil
        searchQuery = query
        var own = options
        own.ignoredPatterns = []
        searchOptions = own
        searchResults = results.sorted { a, b in
            if a.pageIndex != b.pageIndex { return a.pageIndex < b.pageIndex }
            return (a.highlightQuads.first?.boundingRect.minY ?? 0) < (b.highlightQuads.first?.boundingRect.minY ?? 0)
        }
        searchResultsByPage = Dictionary(grouping: searchResults, by: \.pageIndex)
        isSearching = false
        isShowingAllTabsResults = true
        recognizedPagesSearched = recognizedPages
        activeSearchMatchIndex = 0
        activeSearchMatchId = nil
        hasNavigatedToActiveSearchMatch = false
        autoNavigateOnSearchResults = false
        addMatches(inRecognizedPages: Array(ocrResults.keys))
    }

    /// The search of all tabs was cleared: so are the results it gave this tab, unless the tab has
    /// searched for something of its own since.
    func clearAllTabsResults() {
        searchWhenShown = nil
        guard isShowingAllTabsResults else { return }
        searchQuery = ""
        performSearch()
    }

    /// The document's section graph, for ranking search results by relevance: built the first time
    /// (reading every page's text, about as long as a search takes) and kept until the outline or
    /// pages change. Nil for a document with no outline. A search passes the sections it grouped its
    /// results by, and the revision they're from: the outline can have been edited since.
    func sectionGraph(of searched: OutlineSections? = nil, outlineRevision revision: Int? = nil) async -> DocumentSectionGraph? {
        guard isRenderActorReady, let doc = document else { return nil }
        let sections = searched ?? doc.outlineSections
        guard !sections.isEmpty else { return nil }
        let key = SectionGraphKey(document: ObjectIdentifier(doc), outlineRevision: revision ?? outlineRevision, pagesVersion: thumbnailVersion)
        if let cached = sectionGraphCache, cached.key == key { return cached.graph }
        guard let pages = await searchActor.sectionTextLines(), !Task.isCancelled else { return nil }
        let graph = await Task.detached(priority: .userInitiated) {
            DocumentSectionGraph.build(outlineSections: sections, pages: pages)
        }.value
        // The document may have changed while its text was read.
        guard document === doc, outlineRevision == key.outlineRevision, thumbnailVersion == key.pagesVersion else { return graph }
        sectionGraphCache = (key, graph)
        return graph
    }
}
