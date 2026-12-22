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

/// What Search searches, under its field: this document, or every tab in the window. A pop-up
/// rather than tabs, since the right column may already have a switch at its top.
struct SearchScopeMenu: View {
    @ObservedObject var viewModel: PDFViewerViewModel

    var body: some View {
        let allTabs = viewModel.isSearchingAllTabs
        HStack(spacing: 4) {
            Text("Search:")
                .foregroundStyle(.secondary)
            Menu {
                Picker("Search", selection: Binding(
                    get: { allTabs },
                    set: { $0 ? viewModel.showAllTabsSearch() : viewModel.showThisDocumentSearch() }
                )) {
                    Text("This Document").tag(false)
                    Text("All Tabs").tag(true)
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: {
                HStack(spacing: 3) {
                    Text(allTabs ? "All Tabs" : "This Document")
                    Image(systemName: "chevron.up.chevron.down")
                        .imageScale(.small)
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            // The borderless menu style draws its label at the standard size, whatever the font.
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .font(.caption)
        .fixedSize()
        .help("Search this document (⌘F), or every tab in the window (⇧⌘F)")
    }
}

/// Search when it searches every tab in the window (Find in All Tabs): the results grouped by
/// section and ranked by relevance once every tab has been searched (see WindowSearch), the same
/// in whichever tab is in front.
struct AllTabsSearchView: View {
    @ObservedObject var search: WindowSearch
    /// The tab showing it.
    @ObservedObject var viewModel: PDFViewerViewModel
    /// Moves Search to the other side of the window.
    let moveToOtherSide: () -> Void
    @FocusState private var isResultsFocused: Bool

    private var hasQuery: Bool { !search.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                NativeSearchField(
                    text: $search.query,
                    placeholder: "Search all tabs...",
                    onCommit: { search.search() },
                    onNext: { search.next() },
                    onPrevious: { search.previous() },
                    focusNotification: .focusAllTabsSearchCommand,
                    onNextSection: { search.nextSection() },
                    onPreviousSection: { search.previousSection() }
                )
                if search.isSearching {
                    ProgressView()
                        .controlSize(.small)
                }
                AllTabsSearchOptionsMenu(search: search, viewModel: viewModel, moveToOtherSide: moveToOtherSide)
                if viewModel.isSearchOnRight {
                    Button {
                        viewModel.closeRightSearch()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.borderless)
                    .help("Hide Search (⌘F shows it again)")
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 4)

            SearchMatchingBar(viewModel: viewModel, showsScope: true,
                              options: Binding(get: { search.options }, set: { search.setOptions($0) }))

            if let status = search.status {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
            } else if hasQuery {
                countBar
                if search.skippedTabCount > 0 {
                    SearchNoticeView(text: search.skippedTabCount == 1 ? "1 tab not searched: still opening" : "\(search.skippedTabCount) tabs not searched: still opening",
                                     buttonTitle: "Search Again") {
                        search.search(debounce: .zero)
                    }
                }
                if search.unreadScannedPageCount > 0 {
                    SearchNoticeView(text: search.unreadScannedPageCount == 1 ? "1 scanned page not searched" : "\(search.unreadScannedPageCount) scanned pages not searched",
                                     buttonTitle: "Run OCR") {
                        search.recognizeScannedPages()
                    }
                }
            }

            Divider()

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 3, pinnedViews: [.sectionHeaders]) {
                        let activeGroup = search.activeGroupId
                        ForEach(search.groups) { group in
                            let isCollapsed = search.isCollapsed(group)
                            Section {
                                ForEach(isCollapsed ? [] : group.parts) { part in
                                    if group.parts.count > 1 {
                                        Text(part.document.title)
                                            .font(.caption.weight(.semibold))
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .padding(.horizontal, 14)
                                            .padding(.top, 6)
                                    }
                                    ForEach(part.pages) { page in
                                        SearchPageSeparatorView(pageLabel: part.document.pageLabel(page.pageIndex), count: page.matches.count)
                                            .padding(.horizontal, 6)
                                        ForEach(page.matches) { match in
                                            SearchResultRowView(match: match, isActive: search.isActive(match))
                                                .padding(.horizontal, 6)
                                                .onTapGesture {
                                                    isResultsFocused = true
                                                    DispatchQueue.main.async { search.go(to: match) }
                                                }
                                                .contextMenu { resultMenu(match, in: part.document) }
                                                .id(match.id)
                                        }
                                    }
                                }
                            } header: {
                                SearchSectionHeaderView(
                                    title: group.title,
                                    path: group.path,
                                    help: group.pathDescription,
                                    subtitle: group.parts.map(\.document.title).joined(separator: " · "),
                                    resultCount: group.resultCount,
                                    isCollapsed: isCollapsed,
                                    isActive: isCollapsed && group.id == activeGroup,
                                    toggle: { search.toggle(group) },
                                    select: {
                                        isResultsFocused = true
                                        search.goToFirstResult(of: group)
                                    }
                                )
                                .contextMenu {
                                    SearchSectionMenu(places: places(of: group), isCollapsed: isCollapsed) { search.toggle(group) }
                                }
                                .id(Self.headerId(group.id))
                            }
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.vertical, 4)
                }
                .onScrollTargetVisibilityChange(idType: UUID.self) { visible in
                    // Only the tab in front: the others' lists aren't on screen.
                    guard viewModel.currentWindow?.isKeyWindow == true, let top = visible.first else { return }
                    search.topVisibleResultId = top
                }
                .focusable()
                .focused($isResultsFocused)
                .focusEffectDisabled()
                .onKeyPress(keys: [.upArrow, .leftArrow, .downArrow, .rightArrow]) { press in
                    let back = press.key == .upArrow || press.key == .leftArrow
                    // ⌥ steps by section.
                    if press.modifiers.contains(.option) {
                        back ? search.previousSection() : search.nextSection()
                    } else {
                        back ? search.previous() : search.next()
                    }
                    return .handled
                }
                .onChange(of: search.scrollRevision) { _, _ in
                    guard let id = search.activeResultId else { return }
                    withAnimation(.easeInOut(duration: 0.15)) {
                        // A result in a closed section: its bar.
                        if let group = search.groups.first(where: { $0.id == search.activeGroupId }), search.isCollapsed(group) {
                            proxy.scrollTo(Self.headerId(group.id), anchor: .top)
                        } else {
                            proxy.scrollTo(id, anchor: .center)
                        }
                    }
                }
                .onChange(of: search.alignRevision) { _, _ in
                    // Each tab draws its own list: the one coming to the front starts where the last was.
                    guard viewModel.currentWindow?.isKeyWindow == true, let top = search.topVisibleResultId else { return }
                    proxy.scrollTo(top, anchor: .top)
                }
                .onAppear {
                    if let top = search.topVisibleResultId { proxy.scrollTo(top, anchor: .top) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The result count with previous and next, as in a document's Search.
    private var countBar: some View {
        HStack {
            let total = search.orderedResults.count
            Text(total == 0 ? "0 results" : search.activeIndex.map { "\($0 + 1) of \(total)" } ?? "\(total) results")
                .font(.caption2.monospacedDigit().weight(.medium))
                .foregroundStyle(.secondary)
                .help(search.isRanked ? "Sections are in order of relevance: how densely they hold the text, and how often the other sections holding it refer to them" : "")
            Spacer()
            if total > 0 {
                Button { search.previous() } label: {
                    Image(systemName: "chevron.up").font(.caption2.weight(.semibold)).frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
                .help("Previous Match (Shift+Cmd+G)")
                Button { search.next() } label: {
                    Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
                .help("Next Match (Cmd+G)")
            }
        }
        .padding(.horizontal, 12)
    }

    /// A section bar's scroll id, apart from its results'.
    static func headerId(_ groupId: String) -> String { "group-\(groupId)" }

    /// The outline sections a group's bar stands for, one per tab, in tabs still open.
    private func places(of group: WindowSearch.Group) -> [SearchSectionMenu.Place] {
        group.parts.compactMap { part in
            guard let section = part.section, part.document.viewModel != nil else { return nil }
            return SearchSectionMenu.Place(
                id: part.id, tabTitle: part.document.title, section: section,
                goTo: { search.goToOutlineLevel($0, of: section, in: part.document) },
                showInOutline: { search.showInOutline(section, in: part.document) }
            )
        }
    }

    @ViewBuilder
    private func resultMenu(_ match: SearchResult, in document: WindowSearch.Document) -> some View {
        if let tab = document.viewModel {
            Button {
                tab.addSnapshot(from: match)
            } label: {
                Label { Text("Create Anchor") } icon: { Image.anchorIcon }
            }
            Button {
                tab.addSnapshotAndOpenInNewWindow(from: match)
            } label: {
                Label { Text("Create Anchor and Open in New Window") } icon: { Image.anchorIcon }
            }
            Divider()
            Button {
                tab.openSnapshotInNewWindow(from: match)
            } label: {
                Label("Open in New Window", systemImage: "macwindow.badge.plus")
            }
        }
    }
}

/// How the results are listed, as in a document's Search, and Combine Sections with the Same Number.
private struct AllTabsSearchOptionsMenu: View {
    @ObservedObject var search: WindowSearch
    @ObservedObject var viewModel: PDFViewerViewModel
    let moveToOtherSide: () -> Void

    var body: some View {
        Menu {
            // Each section's results hidden, to move between sections (⌥⌘G).
            Toggle("Show Sections Only", isOn: $search.showsSectionsOnly)
            Toggle("Combine Sections with the Same Number", isOn: $search.combinesSectionNumbers)
                .help("Treat 9.4.2.1 in every tab as one section, as for a standard and its amendments")
            Toggle("Show Search on Right", isOn: Binding(
                get: { viewModel.isSearchOnRight },
                set: { if $0 != viewModel.isSearchOnRight { moveToOtherSide() } }
            ))
        } label: {
            Image(systemName: "slider.horizontal.3")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Search Options")
    }
}
