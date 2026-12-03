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
import Foundation

/// What shows in the column on the window's right when Search and the Inspector are both there.
public enum RightColumnPane: Sendable, CaseIterable {
    case search
    case inspector

    public var title: String {
        switch self {
        case .search: return "Search"
        case .inspector: return "Inspector"
        }
    }
}

/// Search can move from the sidebar to the column on the window's right, which it shares with the
/// Inspector, so the outline and the results can be seen together. All of a window's tabs keep it
/// on the same side.
extension PDFViewerViewModel {
    /// Search is in the right column, whether or not something else is in front of it.
    var showsSearchOnRight: Bool { isSearchOnRight && isRightSearchShown }

    /// What's in the right column, in the order the switch at its top lists them.
    public var rightColumnPanes: [RightColumnPane] {
        var panes: [RightColumnPane] = []
        if showsSearchOnRight { panes.append(.search) }
        if isInspectorVisible { panes.append(.inspector) }
        return panes
    }

    /// What the right column shows: the pane last chosen, if it's there.
    public var rightColumnPaneOnScreen: RightColumnPane? {
        let panes = rightColumnPanes
        return panes.contains(rightColumnPane) ? rightColumnPane : panes.first
    }

    /// Whether the right column shows: for the Inspector, Search, or both.
    public var isRightColumnShown: Bool { !rightColumnPanes.isEmpty }

    /// Whether the right column holds both Search and the Inspector, with a control to switch.
    public var isRightColumnShared: Bool { rightColumnPanes.count > 1 }

    /// The Inspector shows, not behind something else.
    public var isInspectorOnScreen: Bool { rightColumnPaneOnScreen == .inspector }

    /// Search shows on the right, not behind something else.
    public var isRightSearchOnScreen: Bool { rightColumnPaneOnScreen == .search }

    /// Closes the right column, with what's in it.
    public func closeRightColumn() {
        isInspectorVisible = false
        isRightSearchShown = false
    }

    /// Hides Search on the right, leaving the rest of the column.
    public func closeRightSearch() {
        isRightSearchShown = false
    }

    /// Shows Search on the right, in front of the rest of the column, for Find.
    public func showRightSearch() {
        isRightSearchShown = true
        rightColumnPane = .search
    }

    /// Moves Search to the right column or back to the sidebar, in every tab of the window. The
    /// window moves the sidebar off the Search tab, or onto it.
    public func moveSearch(toRight: Bool) {
        isSearchOnRight = toRight
        isRightSearchShown = toRight
        if toRight { rightColumnPane = .search }
        // The window's other tabs follow.
        windowSearch?.isSearchOnRight = toRight
    }
}
