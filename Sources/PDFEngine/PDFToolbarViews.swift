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
import UniformTypeIdentifiers

/// Hero drop zone allowing users to drag and drop or click to open PDF documents.
struct HeroDropZoneView: View {
    let onChooseFile: () -> Void
    let onDropURLs: ([URL]) -> Void

    @State private var isTargeted = false
    @State private var isHovered = false

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(Color.accentColor.opacity(isTargeted ? 0.25 : 0.12))
                    .frame(width: 56, height: 56)

                Image(systemName: isTargeted ? "arrow.down.doc.fill" : "doc.badge.plus")
                    .font(.system(size: 28))
                    .foregroundStyle(Color.accentColor)
                    .symbolEffect(.bounce, value: isTargeted)
            }

            VStack(spacing: 4) {
                Text(isTargeted ? "Drop PDF to Open" : "Drop PDF here to open")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.primary)

                Text("or click anywhere to choose a file")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 5) {
                Text("Shortcut:")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                Text("⌘O")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.primary.opacity(0.06))
                    )
            }
            .padding(.top, 4)
        }
        .padding(.vertical, 24)
        .padding(.horizontal, 24)
        .frame(maxWidth: 480)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(isTargeted ? AnyShapeStyle(Color.accentColor.opacity(0.08)) : (isHovered ? AnyShapeStyle(Color.primary.opacity(0.03)) : AnyShapeStyle(.ultraThinMaterial)))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(
                            isTargeted ? Color.accentColor : Color.primary.opacity(isHovered ? 0.20 : 0.10),
                            style: StrokeStyle(lineWidth: isTargeted ? 2 : 1, dash: isTargeted ? [] : [6, 4])
                        )
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onTapGesture {
            onChooseFile()
        }
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovered = hovering
            }
        }
        .onDrop(of: [UTType.fileURL], isTargeted: $isTargeted) { providers in
            for provider in providers {
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    let url: URL?
                    if let u = item as? URL {
                        url = u
                    } else if let d = item as? Data {
                        url = URL(dataRepresentation: d, relativeTo: nil)
                    } else {
                        url = nil
                    }
                    guard let fileURL = url, OpenableDocumentTypes.canOpen(fileURL) else { return }
                    Task { @MainActor in
                        onDropURLs([fileURL])
                    }
                }
            }
            return true
        }
    }
}

/// A single Favorite, Tab Group, or Recent entry on the empty-window "Start" screen.
/// Tap anywhere to open, right-click for native context actions, or hover to reveal the safe action menu on the right.
struct StartScreenRow: View {
    let title: String
    let subtitle: String?
    let systemImage: String
    var filePath: String? = nil
    let onOpen: () -> Void
    var onOpenInNewTab: (() -> Void)? = nil
    var onOpenInNewWindow: (() -> Void)? = nil
    var onRemove: (() -> Void)? = nil
    var removeLabel: String = "Remove"

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .foregroundStyle(Color.accentColor)
                .font(.system(size: 14))
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.accentColor.opacity(0.12))
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            // Trailing action menu: aligned on the far right of the tab, revealed on hover
            if onRemove != nil || onOpenInNewTab != nil || onOpenInNewWindow != nil || filePath != nil {
                Menu {
                    Button("Open") { onOpen() }
                    if let onOpenInNewTab {
                        Button("Open in New Tab") { onOpenInNewTab() }
                    }
                    if let onOpenInNewWindow {
                        Button("Open in New Window") { onOpenInNewWindow() }
                    }
                    if let path = filePath {
                        Button("Show in Finder") {
                            NSWorkspace.shared.selectFile(path, inFileViewerRootedAtPath: "")
                        }
                    }
                    if let onRemove {
                        Divider()
                        Button(role: .destructive, action: onRemove) {
                            Label(removeLabel, systemImage: "trash")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .frame(width: 24, height: 24)
                .opacity(isHovered ? 1.0 : 0.0)
                .allowsHitTesting(isHovered)
                .help("Options")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isHovered ? AnyShapeStyle(Color.primary.opacity(0.04)) : AnyShapeStyle(.ultraThinMaterial))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.primary.opacity(isHovered ? 0.12 : 0.06), lineWidth: 0.5)
                )
        )
        .contentShape(Rectangle())
        .onTapGesture {
            onOpen()
        }
        .contextMenu {
            Button("Open") { onOpen() }
            if let onOpenInNewTab {
                Button("Open in New Tab") { onOpenInNewTab() }
            }
            if let onOpenInNewWindow {
                Button("Open in New Window") { onOpenInNewWindow() }
            }
            if let path = filePath {
                Button("Show in Finder") {
                    NSWorkspace.shared.selectFile(path, inFileViewerRootedAtPath: "")
                }
            }
            if let onRemove {
                Divider()
                Button(role: .destructive, action: onRemove) {
                    Label(removeLabel, systemImage: "trash")
                }
            }
        }
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovered = hovering
            }
        }
    }
}

/// Floating Undo Toast notification banner shown when an item is removed.
struct UndoToastView: View {
    let message: String
    let onUndo: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(.primary)

            Button("Undo") {
                onUndo()
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Color.accentColor)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(
            Capsule()
                .fill(.regularMaterial)
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
        )
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

/// Native AppKit NSSearchField wrapper that guarantees focus and first responder handling
public struct NativeSearchField: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var onCommit: () -> Void
    var onNext: (() -> Void)?
    var onPrevious: (() -> Void)?
    /// Shown in the magnifier's menu, most recent first.
    var recents: [String]
    var onSelectRecent: ((String) -> Void)?
    var onClearRecents: (() -> Void)?
    /// Posted to focus this field: Find (⌘F) for a document's search, Find in All Tabs for the
    /// window's.
    var focusNotification: Notification.Name
    /// ⌥Return and ⇧⌥Return: the next or previous section's first result.
    var onNextSection: (() -> Void)?
    var onPreviousSection: (() -> Void)?
    
    public init(
        text: Binding<String>,
        placeholder: String = "Search document...",
        onCommit: @escaping () -> Void,
        onNext: (() -> Void)? = nil,
        onPrevious: (() -> Void)? = nil,
        recents: [String] = [],
        onSelectRecent: ((String) -> Void)? = nil,
        onClearRecents: (() -> Void)? = nil,
        focusNotification: Notification.Name = .focusSearchCommand,
        onNextSection: (() -> Void)? = nil,
        onPreviousSection: (() -> Void)? = nil
    ) {
        self._text = text
        self.placeholder = placeholder
        self.onCommit = onCommit
        self.onNext = onNext
        self.onPrevious = onPrevious
        self.recents = recents
        self.onSelectRecent = onSelectRecent
        self.onClearRecents = onClearRecents
        self.focusNotification = focusNotification
        self.onNextSection = onNextSection
        self.onPreviousSection = onPreviousSection
    }
    
    public func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField(frame: .zero)
        field.placeholderString = placeholder
        field.stringValue = text
        field.target = context.coordinator
        field.action = #selector(Coordinator.action(_:))
        field.delegate = context.coordinator
        field.focusRingType = .exterior
        field.bezelStyle = .roundedBezel
        field.sendsWholeSearchString = true
        (field.cell as? NSSearchFieldCell)?.sendsWholeSearchString = true
        field.sendsSearchStringImmediately = false
        (field.cell as? NSSearchFieldCell)?.sendsSearchStringImmediately = false
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.cell?.lineBreakMode = .byClipping
        field.usesSingleLineMode = true
        // The recents menu is ours (see Coordinator.updateRecentsMenu), not the field's built-in
        // one, which is app-wide and adds entries on its own.
        field.recentsAutosaveName = nil
        context.coordinator.searchField = field
        context.coordinator.updateRecentsMenu(on: field)
        context.coordinator.focusAndSelectText()
        return field
    }
    
    public func updateNSView(_ nsView: NSSearchField, context: Context) {
        context.coordinator.parent = self
        context.coordinator.searchField = nsView
        if nsView.stringValue != text {
            nsView.stringValue = text
        }
        if nsView.placeholderString != placeholder {
            nsView.placeholderString = placeholder
        }
        nsView.toolTip = text.isEmpty ? nil : text
        context.coordinator.updateRecentsMenu(on: nsView)
    }

    public static func dismantleNSView(_ nsView: NSSearchField, coordinator: Coordinator) {
        NotificationCenter.default.removeObserver(coordinator)
    }
    
    public func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    @MainActor
    public class Coordinator: NSObject, NSSearchFieldDelegate {
        var parent: NativeSearchField
        weak var searchField: NSSearchField?
        private var menuRecents: [String]?
        
        init(_ parent: NativeSearchField) {
            self.parent = parent
            super.init()
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(handleFocusSearch(_:)),
                name: parent.focusNotification,
                object: nil
            )
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(handleSelectionDidChange(_:)),
                name: NSTextView.didChangeSelectionNotification,
                object: nil
            )
        }
        
        deinit {
            NotificationCenter.default.removeObserver(self)
        }
        
        @objc func handleFocusSearch(_ notification: Notification) {
            focusAndSelectText()
        }

        /// Gives the magnifier a menu of recent searches, or none when there aren't any.
        func updateRecentsMenu(on field: NSSearchField) {
            guard menuRecents != parent.recents else { return }
            menuRecents = parent.recents
            field.searchMenuTemplate = parent.recents.isEmpty ? nil : makeRecentsMenu()
        }

        func makeRecentsMenu() -> NSMenu {
            let menu = NSMenu(title: "Recent Searches")
            let title = NSMenuItem(title: "Recent Searches", action: nil, keyEquivalent: "")
            title.isEnabled = false
            menu.addItem(title)
            for query in parent.recents {
                let item = NSMenuItem(title: query, action: #selector(selectRecent(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = query
                item.indentationLevel = 1
                menu.addItem(item)
            }
            menu.addItem(.separator())
            let clear = NSMenuItem(title: "Clear Recent Searches", action: #selector(clearRecents(_:)), keyEquivalent: "")
            clear.target = self
            menu.addItem(clear)
            return menu
        }

        @objc func selectRecent(_ sender: NSMenuItem) {
            guard let query = sender.representedObject as? String else { return }
            parent.onSelectRecent?(query)
        }

        @objc func clearRecents(_ sender: NSMenuItem) {
            parent.onClearRecents?()
        }

        @objc func handleSelectionDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView,
                  let field = self.searchField,
                  textView == field.currentEditor() else { return }
            scrollToSelection(in: textView)
        }

        func scrollToSelection(in textView: NSTextView) {
            guard let textContainer = textView.textContainer,
                  let layoutManager = textView.layoutManager else { return }
            let charRange = textView.selectedRange()
            let glyphRange = layoutManager.glyphRange(forCharacterRange: charRange, actualCharacterRange: nil)
            var rect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: textContainer)
            if rect.width == 0 {
                rect.size.width = 1
            }
            textView.scrollToVisible(rect)
        }
        
        func focusAndSelectText() {
            DispatchQueue.main.async { [weak self] in
                guard let self = self, let field = self.searchField else { return }
                
                @MainActor func performFocus(on targetField: NSSearchField) {
                    guard let window = targetField.window else { return }
                    guard window.isKeyWindow || NSApplication.shared.keyWindow == window else { return }
                    window.makeFirstResponder(targetField)
                    targetField.selectText(nil)
                    (targetField.currentEditor() as? NSTextView)?.selectAll(nil)
                }
                
                if let window = field.window, (window.isKeyWindow || NSApplication.shared.keyWindow == window) {
                    performFocus(on: field)
                } else {
                    DispatchQueue.main.async {
                        guard let field = self.searchField else { return }
                        performFocus(on: field)
                    }
                }
            }
        }
        
        @objc func action(_ sender: NSSearchField) {
            // controlTextDidChange has already searched for typed text; only run it here when the
            // text changed some other way (e.g. the field's clear button).
            if sender.stringValue != parent.text || sender.stringValue.isEmpty {
                parent.text = sender.stringValue
                parent.onCommit()
            }
            
            // In NSSearchField, pressing Return is intercepted by control(_:textView:doCommandBy:).
            // This action selector is only invoked when clicking the search icon / search button
            // or if an explicit Return/Enter key was pressed outside the standard editor.
            // Ensure we NEVER navigate on an automatic typing pause timer or when clearing.
            guard !sender.stringValue.isEmpty else { return }
            guard let event = NSApplication.shared.currentEvent else { return }
            let isMouseClick = (event.type == .leftMouseUp || event.type == .leftMouseDown)
            let isReturnKey = (event.type == .keyDown && (event.keyCode == 36 || event.keyCode == 76))
            if isMouseClick || isReturnKey {
                parent.onNext?()
            }
        }
        
        public func controlTextDidChange(_ obj: Notification) {
            if let field = obj.object as? NSSearchField {
                parent.text = field.stringValue
                parent.onCommit()
                if let textView = field.currentEditor() as? NSTextView {
                    scrollToSelection(in: textView)
                }
            }
        }
        
        public func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            // ⌥Return arrives as insertNewlineIgnoringFieldEditor.
            let flags = NSApplication.shared.currentEvent?.modifierFlags ?? []
            if commandSelector == #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:))
                || (commandSelector == #selector(NSResponder.insertNewline(_:)) && flags.contains(.option)) {
                if let section = flags.contains(.shift) ? parent.onPreviousSection : parent.onNextSection {
                    section()
                    return true
                }
            }
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                if let event = NSApplication.shared.currentEvent, event.modifierFlags.contains(.shift) {
                    if let onPrev = parent.onPrevious {
                        onPrev()
                        return true
                    }
                } else {
                    if let onNext = parent.onNext {
                        onNext()
                        return true
                    }
                }
            }
            return false
        }
    }
}

/// Native AppKit text field for inline toolbar pills (Page and Zoom), guaranteeing
/// immediate first-responder focus, select-all on click, Return to commit, Escape to cancel,
/// and click-outside commit.
public struct NativePillTextField: NSViewRepresentable {
    @Binding var text: String
    var onCommit: (String) -> Void
    var onCancel: () -> Void
    
    public init(text: Binding<String>, onCommit: @escaping (String) -> Void, onCancel: @escaping () -> Void) {
        self._text = text
        self.onCommit = onCommit
        self.onCancel = onCancel
    }
    
    public func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    public func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.stringValue = text
        field.isEditable = true
        field.isSelectable = true
        field.isBordered = false
        field.drawsBackground = false
        field.alignment = .center
        field.font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize(for: .small), weight: .bold)
        field.textColor = NSColor.labelColor
        field.focusRingType = .none
        field.usesSingleLineMode = true
        field.maximumNumberOfLines = 1
        field.delegate = context.coordinator
        context.coordinator.textField = field
        
        context.coordinator.focusAndSelectAll()
        context.coordinator.startClickOutsideMonitor()
        
        return field
    }
    
    public func updateNSView(_ nsView: NSTextField, context: Context) {
        context.coordinator.parent = self
        if nsView.stringValue != text {
            nsView.stringValue = text
        }
    }
    
    public static func dismantleNSView(_ nsView: NSTextField, coordinator: Coordinator) {
        coordinator.stopClickOutsideMonitor()
    }
    
    @MainActor
    public class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: NativePillTextField
        weak var textField: NSTextField?
        private var monitor: Any?
        private var hasCommittedOrCancelled = false
        private var isReadyToCommit = false
        
        init(_ parent: NativePillTextField) {
            self.parent = parent
            super.init()
        }
        
        func focusAndSelectAll() {
            DispatchQueue.main.async { [weak self] in
                guard let self = self, let field = self.textField else { return }
                if let window = field.window {
                    window.makeFirstResponder(field)
                    field.selectText(nil)
                    (field.currentEditor() as? NSTextView)?.selectAll(nil)
                    DispatchQueue.main.async { [weak self] in
                        self?.isReadyToCommit = true
                    }
                } else {
                    DispatchQueue.main.async { [weak self] in
                        guard let self = self, let field = self.textField, let window = field.window else { return }
                        window.makeFirstResponder(field)
                        field.selectText(nil)
                        (field.currentEditor() as? NSTextView)?.selectAll(nil)
                        DispatchQueue.main.async { [weak self] in
                            self?.isReadyToCommit = true
                        }
                    }
                }
            }
        }
        
        func startClickOutsideMonitor() {
            guard monitor == nil else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.monitor == nil, !self.hasCommittedOrCancelled else { return }
                self.monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
                    guard let self = self, let field = self.textField, self.isReadyToCommit, !self.hasCommittedOrCancelled else {
                        return event
                    }
                    guard field.bounds.width > 0, field.bounds.height > 0, let window = field.window else {
                        return event
                    }
                    
                    let isOutside: Bool
                    if event.window === window {
                        let locationInView = field.convert(event.locationInWindow, from: nil)
                        let hitBounds = field.bounds.insetBy(dx: -4, dy: -4)
                        isOutside = !hitBounds.contains(locationInView)
                    } else {
                        isOutside = true
                    }
                    
                    if isOutside {
                        self.commitAction()
                    }
                    return event
                }
            }
        }
        
        func stopClickOutsideMonitor() {
            if let m = monitor {
                NSEvent.removeMonitor(m)
                monitor = nil
            }
        }
        
        func commitAction() {
            guard isReadyToCommit, !hasCommittedOrCancelled else { return }
            hasCommittedOrCancelled = true
            stopClickOutsideMonitor()
            let val = textField?.stringValue ?? parent.text
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.parent.text = val
                self.parent.onCommit(val)
            }
        }
        
        func cancelAction() {
            guard !hasCommittedOrCancelled else { return }
            hasCommittedOrCancelled = true
            stopClickOutsideMonitor()
            DispatchQueue.main.async { [weak self] in
                self?.parent.onCancel()
            }
        }
        
        public func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                commitAction()
                return true
            } else if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                cancelAction()
                return true
            }
            return false
        }
        
        public func controlTextDidChange(_ obj: Notification) {
            if let field = textField {
                parent.text = field.stringValue
            }
        }
        
        public func controlTextDidEndEditing(_ obj: Notification) {
            commitAction()
        }
        
        isolated deinit {
            if let m = monitor {
                NSEvent.removeMonitor(m)
            }
        }
    }
}

/// Groups toolbar items into a capsule pill matching Preview's segmented style.
public struct ToolbarPillContainer<Content: View>: View {
    @ViewBuilder let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        if #available(macOS 26.0, *) {
            content
                .padding(.horizontal, 3)
                .padding(.vertical, 3)
                .glassEffect(in: Capsule(style: .continuous))
        } else {
            content
                .padding(.horizontal, 3)
                .padding(.vertical, 3)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor).opacity(0.6))
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5)
                        )
                )
        }
    }
}

/// An icon button inside a toolbar pill with hover highlighting that respects inactive window focus
struct PillIconButton: View {
    @State private var isWindowKey = true
    let icon: String
    let action: () -> Void
    var isEnabled: Bool = true
    var helpText: String? = nil
    @State private var isHovered = false


    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(
                    !isEnabled
                        ? Color.secondary.opacity(0.3)
                        : (isHovered ? Color.primary : (isWindowKey ? Color.primary : Color.secondary))
                )
                .frame(width: 20, height: 28)
                .background(
                    Circle()
                        .fill((isHovered && isEnabled && isWindowKey) ? Color.primary.opacity(0.08) : Color.clear)
                        .frame(width: 20, height: 20)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .onHover { isHovered = $0 }
        .trackWindowActive($isWindowKey)
        .help(helpText ?? "")
    }
}

/// Interactive zoom percentage field allowing click-to-edit with custom zoom levels in a continuous glass pill
public struct EditableZoomField: View {
    @State private var isWindowKey = true
    @ObservedObject var viewModel: PDFViewerViewModel
    @State private var isEditing: Bool = false
    @State private var editValue: String = ""
    
    public init(viewModel: PDFViewerViewModel) {
        self.viewModel = viewModel
    }
    
    public var body: some View {
        ToolbarPillContainer {
            HStack(spacing: 2) {
                PillIconButton(icon: "minus", action: {
                    if isEditing { commit(with: editValue) }
                    viewModel.zoomOut()
                }, helpText: "Zoom Out (Cmd -)")
                
                Rectangle()
                    .fill(Color.primary.opacity(0.08))
                    .frame(width: 0.5, height: 14)
                
                if isEditing {
                    NativePillTextField(
                        text: $editValue,
                        onCommit: { val in commit(with: val) },
                        onCancel: { isEditing = false }
                    )
                    .frame(width: 48, height: 20)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color(nsColor: .textBackgroundColor))
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .stroke(Color.accentColor, lineWidth: 1)
                    )
                } else {
                    Button {
                        editValue = "\(Int((viewModel.zoomScale * 100).rounded()))"
                        isEditing = true
                    } label: {
                        Text("\(Int((viewModel.zoomScale * 100).rounded()))%")
                            .font(.caption.monospacedDigit().bold())
                            .foregroundStyle(isWindowKey ? Color.primary : Color.secondary)
                            .frame(minWidth: 42)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 2)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(Color.primary.opacity(isWindowKey ? 0.06 : 0.03))
                            )
                    }
                    .buttonStyle(.plain)
                    .help("Click to enter custom zoom percentage")
                }
                
                Rectangle()
                    .fill(Color.primary.opacity(0.08))
                    .frame(width: 0.5, height: 14)
                
                PillIconButton(icon: "plus", action: {
                    if isEditing { commit(with: editValue) }
                    viewModel.zoomIn()
                }, helpText: "Zoom In (Cmd +)")
            }
            .frame(height: 28)
            .padding(.horizontal, 2)
        }
        .fixedSize()
        .trackWindowActive($isWindowKey)
    }
    
    private func commit(with value: String) {
        let cleaned = value.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        if let val = Double(cleaned), val >= 10 && val <= 1000 {
            viewModel.setZoom(CGFloat(val) / 100.0)
        }
        isEditing = false
    }
}

/// Interactive Page X of Y pill allowing click-to-edit to jump directly to any page, with stepping chevrons
public struct EditablePagePill: View {
    @State private var isWindowKey = true
    @ObservedObject var viewModel: PDFViewerViewModel
    let pageCount: Int
    @State private var isEditing: Bool = false
    @State private var editValue: String = ""

    
    public init(viewModel: PDFViewerViewModel, pageCount: Int) {
        self.viewModel = viewModel
        self.pageCount = pageCount
    }
    
    public var body: some View {
        let formattedPageCount = pageCount.formatted()
        let numberWidth = CGFloat(max(formattedPageCount.count, 2)) * 8 + 4

        ToolbarPillContainer {
            HStack(spacing: 3) {
                PillIconButton(icon: "chevron.left", action: {
                    if isEditing { commit(with: editValue) }
                    viewModel.previousPage()
                }, isEnabled: viewModel.canGoPreviousPage, helpText: "Previous Page")

                Text("Page")
                    .font(.caption)
                    .foregroundStyle(isWindowKey ? Color.primary : Color.secondary)
                    .padding(.leading, 2)

                if isEditing {
                    NativePillTextField(
                        text: $editValue,
                        onCommit: { val in commit(with: val) },
                        onCancel: { isEditing = false }
                    )
                    .frame(width: isLabelled ? 100 : numberWidth + 8, height: 20)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color(nsColor: .textBackgroundColor))
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .stroke(Color.accentColor, lineWidth: 1)
                    )
                } else {
                    Button {
                        editValue = currentLabel
                        isEditing = true
                    } label: {
                        Text(currentLabel)
                            .font(.caption.monospacedDigit().bold())
                            .foregroundStyle(isWindowKey ? Color.primary : Color.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(minWidth: numberWidth, maxWidth: 140)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 2)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(Color.primary.opacity(isWindowKey ? 0.06 : 0.03))
                            )
                    }
                    .buttonStyle(.plain)
                    .help(isLabelled ? "Click to jump to a page by its label or number" : "Click to jump to page number")
                }

                Text(isLabelled ? "(\(viewModel.currentPageIndex + 1) of \(pageCount))" : "of \(pageCount)")
                    .font(.caption)
                    .foregroundStyle(isWindowKey ? Color.primary : Color.secondary)
                    .padding(.trailing, 2)

                PillIconButton(icon: "chevron.right", action: {
                    if isEditing { commit(with: editValue) }
                    viewModel.nextPage()
                }, isEnabled: viewModel.canGoNextPage, helpText: "Next Page")
            }
            .frame(height: 28)
            .padding(.horizontal, 2)
        }
        .fixedSize()
        .trackWindowActive($isWindowKey)
    }
    
    private var isLabelled: Bool {
        viewModel.document?.pageLabels != nil
    }

    private var currentLabel: String {
        viewModel.document?.displayLabel(forPage: viewModel.currentPageIndex) ?? "\(viewModel.currentPageIndex + 1)"
    }

    private func commit(with value: String) {
        let current = viewModel.currentPageIndex
        // The chevrons commit first, so an untouched field mustn't go to another page with this label.
        let isUntouched = value.trimmingCharacters(in: .whitespacesAndNewlines) == currentLabel
        if let target = isUntouched ? current : viewModel.document?.pageIndex(forJumpTo: value, from: current) {
            viewModel.jumpToPage(target)
        }
        isEditing = false
    }
}

/// Rich, actionable sidebar card for cross-reference and user snapshot targets
struct SnapshotCardView: View {
    let snap: SnapshotTarget
    @ObservedObject var viewModel: PDFViewerViewModel
    /// Set when `viewModel` is another tab's: clicking switches to that tab (showing its All Tabs
    /// anchors) before jumping.
    var activatesTab = false
    @ObservedObject private var windowManager = SnapshotWindowManager.shared
    @State private var showPreviewPopover: Bool = false
    @State private var hoverPreviewTask: Task<Void, Never>?
    @State private var isHovered: Bool = false

    private var isSelected: Bool {
        viewModel.selectedSnapshotId == snap.id
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header: Page badge + close button
            // Header: Page label + close button (matching SearchResultRowView styling)
            HStack {
                Text("Page \(snap.targetPage + 1)")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(isSelected ? Color.accentColor : Color.accentColor.opacity(0.12))
                    .foregroundStyle(isSelected ? Color.white : Color.accentColor)
                    .clipShape(Capsule())
                
                Spacer()
                
                Button(role: .destructive) {
                    withAnimation {
                        viewModel.removeSnapshotTarget(snap)
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Delete Anchor")
            }
            
            // Visual Thumbnail Preview (clicking navigates; hover displays enlarged preview).
            if let thumb = snap.thumbnailImage {
                Image(nsImage: thumb)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxHeight: 110)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                    )
                    .contentShape(Rectangle())
                    .onHover { hovering in
                        hoverPreviewTask?.cancel()
                        if hovering {
                            hoverPreviewTask = Task {
                                try? await Task.sleep(nanoseconds: 350_000_000)
                                if !Task.isCancelled {
                                    showPreviewPopover = true
                                }
                            }
                        } else {
                            showPreviewPopover = false
                        }
                    }
                    .popover(isPresented: $showPreviewPopover, arrowEdge: .trailing) {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text(snap.label)
                                    .font(.headline)
                                Spacer()
                                Text("Page \(snap.targetPage + 1)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            // Enlarged thumbnail preview
                            Image(nsImage: thumb)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(minWidth: 440, maxWidth: 640, minHeight: 260, maxHeight: 480)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .padding(16)
                        .frame(minWidth: 480, maxWidth: 680)
                    }
            }
            
            // Snippet / Label Text — displayed when no thumbnail is present
            if snap.thumbnailImage == nil, !snap.snippet.isEmpty {
                Text(snap.snippet)
                    .font(.caption)
                    .lineLimit(3)
                    .foregroundStyle(isSelected ? Color.primary : Color.secondary)
            }

        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.12) : (isHovered ? Color.primary.opacity(0.06) : Color.primary.opacity(0.03)))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(isSelected ? Color.accentColor.opacity(0.3) : (isHovered ? Color.primary.opacity(0.08) : Color.primary.opacity(0.04)), lineWidth: 0.5)
                )
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovered = hovering
        }
        .onTapGesture {
            if activatesTab {
                PDFViewerAppCoordinator.shared.activate(viewModel, jumpingTo: snap, revealingAllTabAnchors: true)
            } else {
                viewModel.jumpToSnapshot(snap)
            }
        }
        .contextMenu {
            let isWindowOpen = windowManager.isOpen(snap.id)
            Button {
                if isWindowOpen {
                    viewModel.closeSnapshotWindow(snap)
                } else {
                    viewModel.openSnapshotInNewWindow(snap)
                }
            } label: {
                Label(
                    isWindowOpen ? "Close Window" : "Open in New Window",
                    systemImage: isWindowOpen ? "xmark.circle" : "macwindow.badge.plus"
                )
            }

            if !snap.snippet.isEmpty {
                Button {
                    copyText()
                } label: {
                    Label("Copy Text", systemImage: "doc.on.doc")
                }
            }

            if snap.thumbnailImage != nil {
                Button {
                    copyImage()
                } label: {
                    Label("Copy Screenshot", systemImage: "camera")
                }
            }

            Divider()

            Button(role: .destructive) {
                withAnimation {
                    viewModel.removeSnapshotTarget(snap)
                }
            } label: {
                Label("Delete Anchor", systemImage: "trash")
            }
        }
        .animation(.easeInOut(duration: 0.15), value: isSelected)
        .animation(.easeInOut(duration: 0.15), value: isHovered)
    }

    private func copyText() {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(snap.snippet, forType: .string)
    }

    private func copyImage() {
        guard let image = snap.thumbnailImage else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects([image])
    }
}

/// Popover menu of search matching toggles (case sensitivity, whole word, smart/fuzzy
/// matching). Any change re-runs the active search immediately, same as editing the query.
/// It also moves Search between the sidebar and the right of the window.
public struct SearchOptionsMenu: View {
    @ObservedObject var viewModel: PDFViewerViewModel
    /// Moves Search to the other side of the window.
    let moveToOtherSide: () -> Void

    public init(viewModel: PDFViewerViewModel, moveToOtherSide: @escaping () -> Void) {
        self.viewModel = viewModel
        self.moveToOtherSide = moveToOtherSide
    }

    private var isNonDefault: Bool {
        viewModel.searchOptions != SearchOptions()
    }

    private func binding(for keyPath: WritableKeyPath<SearchOptions, Bool>) -> Binding<Bool> {
        Binding(
            get: { viewModel.searchOptions[keyPath: keyPath] },
            set: { newValue in
                viewModel.searchOptions[keyPath: keyPath] = newValue
                viewModel.performSearch()
            }
        )
    }

    public var body: some View {
        Menu {
            Toggle("Match Case", isOn: binding(for: \.matchCase))
            Toggle("Whole Word", isOn: binding(for: \.wholeWord))
            Divider()
            // Spaces, hyphens, dashes and line breaks match each other, as do straight and curly
            // quotes, and ignored patterns (Settings) are looked past.
            Toggle("Smart Search", isOn: binding(for: \.smartSearch))
            Divider()
            // Each section's results hidden, to move between sections (⌥⌘G).
            Toggle("Show Sections Only", isOn: $viewModel.showsSearchSectionsOnly)
            Toggle("Show Search on Right", isOn: Binding(
                get: { viewModel.isSearchOnRight },
                set: { if $0 != viewModel.isSearchOnRight { moveToOtherSide() } }
            ))
        } label: {
            Image(systemName: "slider.horizontal.3")
                .symbolVariant(isNonDefault ? .fill : .none)
                .foregroundStyle(isNonDefault ? Color.accentColor : Color.primary)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Search Options")
    }
}

/// Floating glass HUD overlay providing quick page navigation over the document canvas
public struct FloatingReaderHUD: View {
    @ObservedObject var viewModel: PDFViewerViewModel
    let pageCount: Int
    @State private var isHovered: Bool = false
    @State private var isTemporarilyVisible: Bool = false
    @State private var hideTask: Task<Void, Never>? = nil

    private var isVisible: Bool {
        isHovered || isTemporarilyVisible
    }

    private var indicatorText: String {
        let page = viewModel.currentPageIndex
        guard let doc = viewModel.document, doc.pageLabels != nil else { return "Page \(page + 1) of \(pageCount)" }
        return "Page \(doc.displayLabel(forPage: page)) (\(page + 1) of \(pageCount))"
    }

    public init(viewModel: PDFViewerViewModel, pageCount: Int) {
        self.viewModel = viewModel
        self.pageCount = pageCount
    }

    public var body: some View {
        HStack(spacing: 6) {
            Button {
                viewModel.previousPage()
                showTemporarily()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(viewModel.canGoPreviousPage ? Color.primary : Color.secondary.opacity(0.4))
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!viewModel.canGoPreviousPage)
            .help("Previous Page")

            Text(indicatorText)
                .font(.caption.monospacedDigit().weight(.medium))
                .foregroundStyle(.primary)

            if viewModel.isMeasurementBarVisible {
                Divider()
                    .frame(height: 12)
                HStack(spacing: 3) {
                    Image(systemName: "ruler")
                        .font(.system(size: 9))
                        .foregroundStyle(Color.accentColor)
                    Text(viewModel.scaleConfig(for: viewModel.currentPageIndex).label)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }

            Button {
                viewModel.nextPage()
                showTemporarily()
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(viewModel.canGoNextPage ? Color.primary : Color.secondary.opacity(0.4))
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!viewModel.canGoNextPage)
            .help("Next Page")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule(style: .continuous)
                .fill(.ultraThinMaterial)
                .shadow(color: Color.black.opacity(0.12), radius: 8, x: 0, y: 3)
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                )
        )
        .opacity(isVisible ? 1.0 : 0.0)
        .animation(.easeInOut(duration: 0.25), value: isVisible)
        .allowsHitTesting(isVisible)
        .onHover { hovering in
            isHovered = hovering
            if hovering {
                hideTask?.cancel()
            } else {
                scheduleAutoHide(delay: 1.5)
            }
        }
        .onChange(of: viewModel.currentPageIndex) { _, _ in
            showTemporarily()
        }
        .onAppear {
            showTemporarily()
        }
        .fixedSize()
    }

    private func showTemporarily() {
        guard !isHovered else { return }
        isTemporarilyVisible = true
        scheduleAutoHide(delay: 2.0)
    }

    private func scheduleAutoHide(delay: Double) {
        hideTask?.cancel()
        hideTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            if !Task.isCancelled && !isHovered {
                isTemporarilyVisible = false
            }
        }
    }
}

/// Toolbar button supporting hover and active selection styling.
/// A toolbar's color control: a swatch of the current color that opens a palette of the others,
/// as in Preview.
struct AnnotationColorPicker: View {
    @Binding var selection: AnnotationColor
    var helpText = "Color"
    @State private var isShowingPalette = false
    @State private var isHovered = false

    var body: some View {
        Button {
            isShowingPalette.toggle()
        } label: {
            HStack(spacing: 4) {
                AnnotationColorSwatch(color: selection, size: 16)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 6)
            .frame(height: 24)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(isHovered || isShowingPalette ? Color.primary.opacity(0.08) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help("\(helpText): \(selection.displayName)")
        .accessibilityLabel(helpText)
        .accessibilityValue(selection.displayName)
        .popover(isPresented: $isShowingPalette, arrowEdge: .bottom) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(24), spacing: 10), count: 5), spacing: 10) {
                ForEach(AnnotationColor.allCases, id: \.self) { color in
                    Button {
                        selection = color
                        isShowingPalette = false
                    } label: {
                        AnnotationColorSwatch(color: color, size: 24, isSelected: color == selection)
                    }
                    .buttonStyle(.plain)
                    .help(color.displayName)
                    .accessibilityLabel(color.displayName)
                    .accessibilityAddTraits(color == selection ? .isSelected : [])
                }
            }
            .padding(12)
        }
    }
}

/// A round swatch with a hairline edge, so yellow and white show against a light bar and
/// black against a dark one, and a check mark when it's the current color.
struct AnnotationColorSwatch: View {
    let color: AnnotationColor
    var size: CGFloat
    var isSelected = false

    private var isLight: Bool {
        let (r, g, b) = color.rgb
        return 0.299 * r + 0.587 * g + 0.114 * b > 0.6
    }

    var body: some View {
        Circle()
            .fill(Color(nsColor: color.nsColor).gradient)
            .overlay(Circle().strokeBorder(Color.primary.opacity(0.2), lineWidth: 0.5))
            .overlay {
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: size * 0.42, weight: .bold))
                        .foregroundStyle(isLight ? Color.black.opacity(0.7) : Color.white)
                }
            }
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.12), radius: 0.5, y: 0.5)
    }
}

public struct PreviewToolbarButton<Label: View>: View {
    @State private var isWindowKey = true
    public let isSelected: Bool
    public var helpText: String?
    public var width: CGFloat
    public var height: CGFloat
    public let action: () -> Void
    @ViewBuilder public let label: Label
    @State private var isHovered = false


    public init(
        isSelected: Bool = false,
        helpText: String? = nil,
        width: CGFloat = 28,
        height: CGFloat = 24,
        action: @escaping () -> Void,
        @ViewBuilder label: () -> Label
    ) {
        self.isSelected = isSelected
        self.helpText = helpText
        self.width = width
        self.height = height
        self.action = action
        self.label = label()
    }

    public var body: some View {
        let btn = Button(action: action) {
            label
                .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                .foregroundColor(
                    isSelected
                        ? (isWindowKey ? Color.accentColor : (isHovered ? Color.primary : Color.secondary))
                        : (isHovered ? Color.primary : (isWindowKey ? Color.primary : Color.secondary))
                )
                .frame(width: width, height: height)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill((isHovered && isWindowKey) ? Color.primary.opacity(0.08) : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .trackWindowActive($isWindowKey)

        if let help = helpText {
            btn.help(help)
        } else {
            btn
        }
    }
}

