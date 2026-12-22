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
import SwiftUI

/// Under the search field: what's searched, when the window has other tabs, and how text is
/// matched. The matching options are buttons in view rather than in a menu, since one left on is a
/// common reason for missing results.
struct SearchMatchingBar: View {
    @ObservedObject var viewModel: PDFViewerViewModel
    let showsScope: Bool
    @Binding var options: SearchOptions

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if showsScope {
                SearchScopeMenu(viewModel: viewModel)
            }
            toggles
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
    }

    private var toggles: some View {
        HStack(spacing: 4) {
            Toggle("Match Case", isOn: $options.matchCase)
                .help("Match Case: find only text with the same capitalization")
            Toggle("Whole Word", isOn: $options.wholeWord)
                .help("Whole Word: don't find text inside longer words")
            // Spaces, hyphens, dashes and line breaks match each other, as do straight and curly
            // quotes, and ignored patterns (Settings) are looked past.
            Toggle("Smart", isOn: $options.smartSearch)
                .help("Smart Search: spaces, hyphens, dashes and line breaks match each other, and so do straight and curly quotes")
                .accessibilityLabel("Smart Search")
        }
        .toggleStyle(SearchOptionToggleStyle())
    }
}

/// A small button in the accent color while it's on, sharing the width equally with the others.
/// The standard button style only turns a slightly darker gray in a window that isn't active, too
/// little to notice.
private struct SearchOptionToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        let isOn = configuration.isOn
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        Button {
            configuration.isOn.toggle()
        } label: {
            configuration.label
                .font(.caption.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(isOn ? Color.accentColor : Color.secondary)
                .padding(.horizontal, 2)
                .frame(maxWidth: .infinity)
                // The same for all, even where a longer label is scaled down to fit.
                .frame(height: 19)
                .background(shape.fill(isOn ? Color.accentColor.opacity(0.16) : Color.clear))
                .overlay(shape.strokeBorder(isOn ? Color.accentColor.opacity(0.5) : Color.primary.opacity(0.15), lineWidth: 0.75))
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? [.isToggle, .isSelected] : .isToggle)
        .accessibilityValue(isOn ? "On" : "Off")
    }
}

/// Something the results may be missing, with a button to put it right.
struct SearchNoticeView: View {
    let text: String
    let buttonTitle: String
    let action: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Text(text)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(buttonTitle, action: action)
                .buttonStyle(.borderless)
                .fontWeight(.medium)
                .fixedSize()
        }
        .font(.caption)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.6))
        .cornerRadius(6)
        .padding(.horizontal, 8)
    }
}

/// The right-click menu of a section's bar in the results: where the section is in the outline,
/// from the top down, each level going to its heading.
struct SearchSectionMenu: View {
    /// The section in one tab. Sections combined by number have one for each tab.
    struct Place: Identifiable {
        let id: String
        let tabTitle: String
        let section: OutlineSections.Section
        /// Goes to the heading so many levels down.
        let goTo: (Int) -> Void
        let showInOutline: () -> Void
    }

    let places: [Place]
    let isCollapsed: Bool
    let toggle: () -> Void

    var body: some View {
        if places.count == 1 {
            commands(for: places[0])
            Divider()
        } else if !places.isEmpty {
            ForEach(places) { place in
                Menu(place.tabTitle) { commands(for: place) }
            }
            Divider()
        }
        Button(isCollapsed ? "Show Results" : "Hide Results", action: toggle)
    }

    @ViewBuilder
    private func commands(for place: Place) -> some View {
        ForEach(Array(place.section.levels.enumerated()), id: \.offset) { depth, level in
            Button(Self.menuTitle(level.title, depth: depth)) { place.goTo(depth) }
                .disabled(!level.hasDestination)
        }
        Divider()
        Button("Show in Outline", action: place.showInOutline)
        Button("Copy Section Path") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(place.section.path.joined(separator: " › "), forType: .string)
        }
    }

    /// A level's title, further in the deeper it is, and cut at the end when it's long.
    static func menuTitle(_ title: String, depth: Int) -> String {
        let limit = 80
        let shown = title.count > limit ? title.prefix(limit - 1).trimmingCharacters(in: .whitespaces) + "…" : title
        return String(repeating: "\u{2003}", count: depth) + shown
    }
}
