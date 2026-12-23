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
import Foundation
import UniformTypeIdentifiers
import PDFEngine
import SyncTeXLink

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// SyncTeX requests that arrived before launch finished, acted on once it has.
    private var pendingSyncTeXRequests: [SyncTeXForwardRequest] = []
    private var hasFinishedLaunching = false

    /// The file path passed as a CLI argument (`open -a VectorPDF file.pdf`, or running the
    /// built binary directly), if any.
    private static func commandLineFilePath() -> String? {
        let args = CommandLine.arguments
        if args.count > 1 && !args[1].starts(with: "-") {
            return args[1]
        }
        return nil
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = TabBarAppearanceHelper.shared
        DocumentWindowing.installTabBarPlusButtonHandler()
        DockMenu.installInWindowMenu()
        NSApp.setActivationPolicy(.regular)

        // The initial document window is created here via DocumentWindowing.
        // consumePendingOpenFilePath prioritizes Finder/CLI open events over launch arguments.
        let launchPath = PDFViewerAppCoordinator.shared.consumePendingOpenFilePath() ?? Self.commandLineFilePath()
        if let launchPath {
            DocumentWindowing.openNewWindow(url: URL(fileURLWithPath: launchPath))
        } else {
            DocumentWindowing.openNewEmptyWindow()
        }

        let additionalPaths = PDFViewerAppCoordinator.shared.pendingAdditionalOpenFilePaths
        PDFViewerAppCoordinator.shared.pendingAdditionalOpenFilePaths = []
        for path in additionalPaths {
            DocumentWindowing.openNewWindow(url: URL(fileURLWithPath: path))
        }

        NSApp.activate(ignoringOtherApps: true)
        for window in NSApp.windows {
            window.makeKeyAndOrderFront(nil)
            if window.tabbingMode != .disallowed {
                window.tabbingMode = .preferred
                if window.tabGroup?.isTabBarVisible != true {
                    window.toggleTabBar(nil)
                }
                TabBarAppearanceHelper.refreshTabs(for: window)
            }
        }
        DispatchQueue.main.async {
            if NSApp.windows.contains(where: { !DocumentWindowing.isStandaloneEmptyStartWindow($0) }) {
                DocumentWindowing.closeStandaloneEmptyStartWindows()
            }
        }
        hasFinishedLaunching = true
        let syncTeXRequests = pendingSyncTeXRequests
        pendingSyncTeXRequests = []
        for request in syncTeXRequests {
            handleSyncTeXRequest(request)
        }
        StoredData.cleanUpAtLaunch()
        // Once the first window is up: what a crash left unsaved.
        DispatchQueue.main.async { AutosaveRecovery.offerRecoveryAtLaunch() }
        GitHubUpdater.shared.start(
            gitHubUser: "tomderham",
            gitHubRepo: "vectorpdf",
            applicationName: "VectorPDF"
        )
    }
    
    @MainActor
    private func handleSystemOpenFile(url: URL) {
        if NSApp.windows.isEmpty {
            // Buffer path during cold start before applicationDidFinishLaunching runs.
            let coordinator = PDFViewerAppCoordinator.shared
            let isFirst = coordinator.pendingOpenFilePath == nil
            coordinator.enqueuePendingOpenFilePath(url.path)
            if isFirst {
                NotificationCenter.default.post(name: .openFilePathCommand, object: url.path)
            }
        } else {
            // Warm start: show the file if it's open; else if the current window has a single
            // empty tab, open into that, else open in a new window.
            DocumentWindowing.showOrOpenDocument(url: url)
        }
    }

    func application(_ sender: NSApplication, openFile filename: String) -> Bool {
        let url = URL(fileURLWithPath: filename)
        handleSystemOpenFile(url: url)
        return true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            if url.isFileURL {
                if OpenableDocumentTypes.canOpen(url) { handleSystemOpenFile(url: url) }
            } else if url.scheme?.lowercased() == SyncTeXForwardRequest.scheme {
                // From displayline (or a link): anything malformed is dropped without a word.
                guard let request = SyncTeXForwardRequest(url: url) else { continue }
                if hasFinishedLaunching {
                    handleSyncTeXRequest(request)
                } else {
                    pendingSyncTeXRequests.append(request)
                }
            }
        }
    }

    @MainActor
    private func handleSyncTeXRequest(_ request: SyncTeXForwardRequest) {
        Task { @MainActor in
            await PDFViewerAppCoordinator.shared.handleSyncTeXForwardRequest(request)
        }
    }

    func application(_ application: NSApplication, continue userActivity: NSUserActivity, restorationHandler: @escaping ([NSUserActivityRestoring]) -> Void) -> Bool {
        guard userActivity.activityType == "com.thomasderham.vectorpdf.document-reading",
              let userInfo = userActivity.userInfo else {
            return false
        }

        var targetPath = userInfo["filePath"] as? String
        let canonicalKey = userInfo["canonicalKey"] as? String
        let pageIndex = userInfo["pageIndex"] as? Int ?? 0

        // If the path from the remote machine does not exist locally, resolve its canonical cloud key
        if let canonicalKey, targetPath == nil || !FileManager.default.fileExists(atPath: targetPath!) {
            targetPath = CloudStorageHelper.resolveLocalPath(for: canonicalKey)
        }

        guard let path = targetPath, FileManager.default.fileExists(atPath: path) else {
            return false
        }

        let url = URL(fileURLWithPath: path)
        DispatchQueue.main.async { [weak self] in
            self?.handleSystemOpenFile(url: url)
            if pageIndex > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    if let active = PDFViewerAppCoordinator.shared.activeViewModel {
                        active.jumpToPage(pageIndex)
                    }
                }
            }
        }
        return true
    }
    
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }

    @MainActor
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        DockMenu.make()
    }

    @MainActor
    @objc func newWindowForTab(_ sender: Any?) {
        if let keyWindow = NSApp.keyWindow ?? NSApp.mainWindow ?? NSApp.windows.first {
            DocumentWindowing.addEmptyTab(to: keyWindow)
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let dirtyWindows = sender.windows.filter { $0.isDocumentEdited && !($0 is NSPanel) }
        for window in dirtyWindows {
            window.makeKeyAndOrderFront(nil)
            if let delegate = window.delegate {
                if delegate.windowShouldClose?(window) == false {
                    return .terminateCancel
                }
            }
        }
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Persist reading state on application termination.
        PDFViewerAppCoordinator.shared.flushAllReadingStates()
        AutosaveRecovery.discardAllAtQuit()
        GitHubUpdater.shared.stop()
    }
}

@MainActor
func promptOpenFileGlobal(inNewTab: Bool) {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = OpenableDocumentTypes.contentTypes
    panel.allowsMultipleSelection = false
    panel.canChooseDirectories = false
    panel.canChooseFiles = true
    panel.prompt = inNewTab ? "Open in New Tab" : "Open"

    let completion: (NSApplication.ModalResponse) -> Void = { response in
        guard response == .OK, let url = panel.url else { return }
        if inNewTab, let keyWindow = NSApp.keyWindow {
            DocumentWindowing.addTab(url: url, to: keyWindow)
        } else {
            DocumentWindowing.openNewWindow(url: url)
        }
    }
    panel.begin(completionHandler: completion)
}

/// Opens the user guide in Tips, by identifier because NSApplication's showHelp: reports
/// "Help isn't available" for this app. Tips only reads a book from an app in /Applications.
@MainActor
func showHelpBook() {
    guard let book = Bundle.main.object(forInfoDictionaryKey: "CFBundleHelpBookName") as? String,
          let url = URL(string: "help:openbook=\(book)") else { return }
    NSHelpManager.shared.registerBooks(in: .main)
    NSWorkspace.shared.open(url)
}

// Snapshot windows are managed by SnapshotWindowManager.

@main
struct VectorPDF: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var coordinator = PDFViewerAppCoordinator.shared

    // Uses coordinator.activeViewModel to avoid command-tree rebuilds while menus are open.
    private var resolvedViewModel: PDFViewerViewModel? {
        if let vm = coordinator.activeViewModel, vm.document != nil {
            return vm
        }
        if let vm = PDFViewerViewModel.active, vm.document != nil {
            return vm
        }
        return coordinator.activeViewModel ?? PDFViewerViewModel.active
    }
    
    private var hasDocument: Bool {
        coordinator.hasActiveDocument || (resolvedViewModel?.document != nil)
    }

    /// A document is open and it's a PDF: EPUB, XPS, CBZ and FB2 open for reading only.
    private var canEditDocument: Bool {
        hasDocument && !(resolvedViewModel?.isReadOnlyDocument ?? false)
    }
    
    /// Rich-text credits displayed in the About panel.
    private static var aboutCredits: NSAttributedString {
        let text = """
        VectorPDF is a native macOS PDF reader, released under the GNU Affero \
        General Public License v3 (AGPL-3.0).

        PDF rendering is powered by MuPDF, © Artifex Software, Inc., also \
        licensed under the AGPL-3.0.
        """
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center
        let attributed = NSMutableAttributedString(
            string: text,
            attributes: [
                .font: NSFont.systemFont(ofSize: 11),
                .paragraphStyle: paragraphStyle,
                .foregroundColor: NSColor.labelColor,
            ]
        )
        if let range = text.range(of: "MuPDF") {
            attributed.addAttribute(.link, value: "https://mupdf.com", range: NSRange(range, in: text))
        }
        return attributed
    }

    /// Apart from `appCommands`, which has as many groups as a builder takes.
    @CommandsBuilder
    private var undoCommands: some Commands {
        // SwiftUI's Undo and Redo stay disabled in these AppKit windows, so send the standard
        // actions down the responder chain, as AppKit's own items do.
        CommandGroup(replacing: .undoRedo) {
            Button(coordinator.undoState.undoTitle) {
                NSApp.sendAction(NSSelectorFromString("undo:"), to: nil, from: nil)
            }
            .keyboardShortcut("z", modifiers: .command)
            .disabled(!coordinator.undoState.canUndo)

            Button(coordinator.undoState.redoTitle) {
                NSApp.sendAction(NSSelectorFromString("redo:"), to: nil, from: nil)
            }
            .keyboardShortcut("z", modifiers: [.command, .shift])
            .disabled(!coordinator.undoState.canRedo)
        }
    }

    @CommandsBuilder
    private var appCommands: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About VectorPDF") {
                NSApplication.shared.orderFrontStandardAboutPanel(options: [.credits: VectorPDF.aboutCredits])
            }
            Button("Check for Updates...") {
                GitHubUpdater.shared.checkForUpdates(isManualCheck: true)
            }
        }
        CommandGroup(replacing: .newItem) {
            Button("New Window") {
                DocumentWindowing.openNewEmptyWindow()
            }
            .keyboardShortcut("n", modifiers: .command)

            Button("New Tab") {
                if let keyWindow = NSApp.keyWindow {
                    DocumentWindowing.addEmptyTab(to: keyWindow)
                } else {
                    DocumentWindowing.openNewEmptyWindow()
                }
            }
            .keyboardShortcut("t", modifiers: .command)

            Divider()

            Button("Open PDF...") {
                if let vm = resolvedViewModel {
                    vm.promptOpenFile(inNewTab: false)
                } else {
                    promptOpenFileGlobal(inNewTab: false)
                }
            }
            .keyboardShortcut("o", modifiers: .command)

            Button("Open PDF in New Tab...") {
                if let vm = resolvedViewModel {
                    vm.promptOpenFile(inNewTab: true)
                } else {
                    promptOpenFileGlobal(inNewTab: true)
                }
            }
            .keyboardShortcut("o", modifiers: [.command, .option])

            Button("Compare Documents...") {
                DocumentWindowing.promptCompareDocuments(from: NSApp.keyWindow)
            }

            Button("Combine Files into PDF...") {
                DocumentWindowing.promptCombineFiles(from: NSApp.keyWindow)
            }

            Button("Insert Pages from PDF...") {
                resolvedViewModel?.promptImportPDF(atSlot: nil)
            }
            .keyboardShortcut("i", modifiers: [.command, .option])
            .disabled(!canEditDocument)

            Button("Duplicate Pages") {
                resolvedViewModel?.duplicateCurrentPages()
            }
            .keyboardShortcut("d", modifiers: [.command, .shift])
            .disabled(!canEditDocument)

            Menu("Open Recent") {
                let _ = coordinator.recentDocumentsRevision
                let recents = RecentDocuments.shared.urls
                if recents.isEmpty {
                    Text("No Recent Documents")
                } else {
                    ForEach(recents, id: \.self) { url in
                        Button(url.lastPathComponent) {
                            if let window = DockMenu.window(showing: url) {
                                DockMenu.activate(window)
                            } else if let vm = resolvedViewModel {
                                vm.openDocumentPreferringNewWindow(atPath: url.path)
                            } else {
                                DocumentWindowing.openNewWindow(url: url)
                            }
                        }
                    }
                    Divider()
                    Button("Clear Menu") {
                        coordinator.clearRecentDocuments()
                    }
                }
            }
        }
        
        CommandGroup(replacing: .saveItem) {
            Button("Save") {
                resolvedViewModel?.saveDocument()
            }
            .keyboardShortcut("s", modifiers: .command)
            .disabled(!canEditDocument)
            
            Button("Save As...") {
                resolvedViewModel?.saveDocumentAs()
            }
            .keyboardShortcut("s", modifiers: [.command, .shift])
            .disabled(!canEditDocument)

            Button("Save Encrypted with Password...") {
                resolvedViewModel?.saveDocumentEncryptedAs()
            }
            .keyboardShortcut("s", modifiers: [.command, .option])
            .disabled(!canEditDocument)

            Button("Save with Recognized Text...") {
                Task { await resolvedViewModel?.confirmSaveWithRecognizedText() }
            }
            .disabled(!canEditDocument || !coordinator.canSaveActiveRecognizedText)

            Button("Revert to Saved") {
                Task { await resolvedViewModel?.revertToSaved() }
            }
            .disabled(!(hasDocument && coordinator.isActiveDocumentEdited))

            Divider()

            Button("Split PDF...") {
                if let vm = resolvedViewModel {
                    vm.showSplitPDF()
                } else {
                    NotificationCenter.default.post(name: .showSplitPDFCommand, object: nil)
                }
            }
            .disabled(!canEditDocument)

            Menu("Export Document As") {
                Button("Plain Text (.txt)...") {
                    resolvedViewModel?.exportDocument(as: .plainText)
                }
                Button("Word Document (.docx)...") {
                    resolvedViewModel?.exportDocument(as: .wordDocument)
                }
                Button("Scalable Vector Graphics (.svg)...") {
                    resolvedViewModel?.exportDocument(as: .svgDocument)
                }
                Button("Images (PNG, JPEG, TIFF)...") {
                    resolvedViewModel?.exportPagesAsImages()
                }
                Button("Flattened PDF (.pdf)...") {
                    resolvedViewModel?.exportDocument(as: .flattenedPDF)
                }
                .disabled(!canEditDocument)
                Button("Optimized PDF (.pdf)...") {
                    resolvedViewModel?.saveDocumentOptimizedAs()
                }
                .disabled(!canEditDocument)
                Button("Searchable PDF (.pdf)...") {
                    resolvedViewModel?.exportSearchablePDF()
                }
                .disabled(!canEditDocument || !coordinator.canSaveActiveRecognizedText)
            }
            .disabled(!hasDocument)

            Button("Export Annotations Summary...") {
                resolvedViewModel?.exportAnnotationsSummary()
            }
            .keyboardShortcut("e", modifiers: [.command, .shift])
            .disabled(!canEditDocument)

            Divider()

            Button("Share...") {
                resolvedViewModel?.shareDocument()
            }
            .disabled(!hasDocument)

            Button("Show in Finder") {
                resolvedViewModel?.showInFinder()
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])
            .disabled(!hasDocument)
        }
        
        CommandGroup(replacing: .printItem) {
            Button("Print...") {
                resolvedViewModel?.printDocument()
            }
            .keyboardShortcut("p", modifiers: .command)
            .disabled(!hasDocument)

            Divider()

            Button("Document Properties...") {
                if let vm = resolvedViewModel {
                    vm.showDocumentProperties()
                } else {
                    NotificationCenter.default.post(name: .showDocumentPropertiesCommand, object: nil)
                }
            }
            .keyboardShortcut("i", modifiers: .command)
            .disabled(!hasDocument)
        }
        
        CommandMenu("Favorites") {
            // Mirrors the toolbar star menu.
            if let vm = resolvedViewModel, let groupOrigin = vm.groupOrigin, let group = TabGroupManager.shared.group(withId: groupOrigin) {
                Button("Update Group “\(group.name)” with Open Tabs") {
                    vm.updateGroupFromCurrentTabs()
                }
            }

            if let vm = resolvedViewModel, vm.currentWindowTabCount > 1 {
                Button("Save All Open Tabs as a Group...") {
                    vm.promptSaveCurrentWindowAsGroup()
                }
            }

            Button(hasDocument && FavoritesManager.shared.isFavorite(path: resolvedViewModel?.document?.filePath ?? "") ? "Remove This PDF from Favorites" : "Add This PDF to Favorites") {
                if let vm = resolvedViewModel, let doc = vm.document {
                    FavoritesManager.shared.toggleFavorite(path: doc.filePath, title: vm.documentTitle)
                }
            }
            .keyboardShortcut("d", modifiers: .command)
            .disabled(!hasDocument)

            Divider()

            if !TabGroupManager.shared.groups.isEmpty {
                Section("Tab Groups") {
                    ForEach(TabGroupManager.shared.groups) { group in
                        Menu("\(group.name) (\(group.documentPaths.count))") {
                            Button("Open") {
                                TabGroupManager.shared.open(group)
                            }
                            Button("Delete Tab Group", role: .destructive) {
                                TabGroupManager.shared.removeGroup(group.id)
                            }
                        }
                    }
                }
                Divider()
            }

            if FavoritesManager.shared.favorites.isEmpty {
                Text("No Favorites Added")
            } else {
                Section("Favorites") {
                    ForEach(FavoritesManager.shared.favorites) { fav in
                        Menu(fav.title) {
                            Button("Open") {
                                if let vm = resolvedViewModel {
                                    vm.openDocumentPreferringNewWindow(atPath: fav.path)
                                } else {
                                    DocumentWindowing.openNewWindow(url: URL(fileURLWithPath: fav.path))
                                }
                            }
                            Button("Remove from Favorites", role: .destructive) {
                                FavoritesManager.shared.removeFavorite(path: fav.path)
                            }
                        }
                    }
                }
            }
        }
        
        CommandMenu("Anchors") {
            Button("Add Anchor") {
                resolvedViewModel?.addAnchorForCurrentPage()
            }
            .keyboardShortcut("b", modifiers: .command)
            .disabled(!hasDocument)

            Divider()

            let anchors = !coordinator.activeAnchors.isEmpty ? coordinator.activeAnchors : (resolvedViewModel?.activeSnapshots ?? [])
            if !anchors.isEmpty {
                ForEach(anchors) { snap in
                    Button(snap.menuDisplayTitle) {
                        resolvedViewModel?.jumpToSnapshot(snap)
                    }
                }
                Divider()
                Button("Clear All Anchors", role: .destructive) {
                    resolvedViewModel?.clearAllSnapshots()
                }
            } else {
                Text("No Anchors Added")
            }
        }

        CommandGroup(after: .textEditing) {
            Button("Select All Annotations on Page") {
                NotificationCenter.default.post(name: .selectAllAnnotationsCommand, object: resolvedViewModel)
            }
            .keyboardShortcut("a", modifiers: [.command, .option])
            .disabled(!canEditDocument)

            Menu("Find") {
                Button("Find...") {
                    NotificationCenter.default.post(name: .focusSearchCommand, object: nil)
                }
                .keyboardShortcut("f", modifiers: .command)

                Button("Find in All Tabs...") {
                    NotificationCenter.default.post(name: .focusAllTabsSearchCommand, object: nil)
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])
                .disabled(!hasDocument)
                
                Button("Find Next") {
                    if let vm = resolvedViewModel, vm.isSearchingAllTabs, let search = vm.windowSearch {
                        search.next()
                    } else {
                        resolvedViewModel?.nextSearchMatch()
                    }
                }
                .keyboardShortcut("g", modifiers: .command)
                .disabled(!hasDocument)
                
                Button("Find Previous") {
                    if let vm = resolvedViewModel, vm.isSearchingAllTabs, let search = vm.windowSearch {
                        search.previous()
                    } else {
                        resolvedViewModel?.previousSearchMatch()
                    }
                }
                .keyboardShortcut("g", modifiers: [.command, .shift])
                .disabled(!hasDocument)

                Button("Find Next Section") {
                    if let vm = resolvedViewModel, vm.isSearchingAllTabs, let search = vm.windowSearch {
                        search.nextSection()
                    } else {
                        resolvedViewModel?.nextSearchSection()
                    }
                }
                .keyboardShortcut("g", modifiers: [.command, .option])
                .disabled(!hasDocument)

                Button("Find Previous Section") {
                    if let vm = resolvedViewModel, vm.isSearchingAllTabs, let search = vm.windowSearch {
                        search.previousSection()
                    } else {
                        resolvedViewModel?.previousSearchSection()
                    }
                }
                .keyboardShortcut("g", modifiers: [.command, .option, .shift])
                .disabled(!hasDocument)
            }

            Divider()

            Menu("Highlight Selection") {
                Button("Highlight") {
                    resolvedViewModel?.highlightSelection(color: resolvedViewModel?.toolColor(.highlight) ?? .yellow)
                }
                .keyboardShortcut("h", modifiers: [.command, .shift])

                Divider()

                ForEach(AnnotationColor.allCases, id: \.rawValue) { color in
                    Button {
                        resolvedViewModel?.rememberToolColor(color, for: .highlight)
                        resolvedViewModel?.highlightSelection(color: color)
                    } label: {
                        Label {
                            Text(color.displayName)
                        } icon: {
                            Image(nsImage: color.menuIcon)
                        }
                    }
                }
            }
            .disabled(!coordinator.hasActiveSelection || !canEditDocument)

            Menu("Underline Selection") {
                Button("Underline") {
                    resolvedViewModel?.underlineSelection(color: resolvedViewModel?.toolColor(.underline) ?? .red)
                }
                .keyboardShortcut("u", modifiers: [.command, .shift])

                Divider()

                ForEach(AnnotationColor.allCases, id: \.rawValue) { color in
                    Button {
                        resolvedViewModel?.rememberToolColor(color, for: .underline)
                        resolvedViewModel?.underlineSelection(color: color)
                    } label: {
                        Label {
                            Text(color.displayName)
                        } icon: {
                            Image(nsImage: color.menuIcon)
                        }
                    }
                }
            }
            .disabled(!coordinator.hasActiveSelection || !canEditDocument)

            Menu("Strikethrough Selection") {
                Button("Strikethrough") {
                    resolvedViewModel?.strikethroughSelection(color: resolvedViewModel?.toolColor(.strikethrough) ?? .red)
                }
                .keyboardShortcut("x", modifiers: [.command, .shift])

                Divider()

                ForEach(AnnotationColor.allCases, id: \.rawValue) { color in
                    Button {
                        resolvedViewModel?.rememberToolColor(color, for: .strikethrough)
                        resolvedViewModel?.strikethroughSelection(color: color)
                    } label: {
                        Label {
                            Text(color.displayName)
                        } icon: {
                            Image(nsImage: color.menuIcon)
                        }
                    }
                }
            }
            .disabled(!coordinator.hasActiveSelection || !canEditDocument)

            Divider()

            // Here rather than in a toolbar, so documents without layers show nothing new.
            Button("New Layer…") {
                resolvedViewModel?.promptForNewLayer()
            }
            .disabled(!canEditDocument)

            Button("Rename Layer…") {
                resolvedViewModel?.promptToRenameLayer()
            }
            .disabled(!canEditDocument || !coordinator.hasActiveLayers)

            Button("Delete Layer…") {
                resolvedViewModel?.promptToDeleteLayer()
            }
            .disabled(!canEditDocument || !coordinator.hasActiveLayers)

            Divider()

            Button("Add Outline Entry…") {
                resolvedViewModel?.promptToAddOutlineEntry()
            }
            .keyboardShortcut("b", modifiers: [.command, .option])
            .disabled(!canEditDocument)

            Button("Build Outline from Headings…") {
                if let viewModel = resolvedViewModel {
                    Task { await viewModel.buildOutlineFromHeadings() }
                }
            }
            .disabled(!canEditDocument)

            Button("Crop Pages…") {
                resolvedViewModel?.showCropPages()
            }
            .disabled(!canEditDocument)

            Button("Headers, Footers and Watermark…") {
                resolvedViewModel?.showPageMarks()
            }
            .disabled(!canEditDocument)

            Button("Sign with Certificate…") {
                resolvedViewModel?.beginCertificateSignature()
            }
            .disabled(!canEditDocument || resolvedViewModel?.canSignWithCertificate != true)

            Divider()

            Menu("Speech") {
                // No shortcut: ⌥⌘S is Save Encrypted with Password.
                Button("Start Speaking") {
                    resolvedViewModel?.startSpeakingSelection()
                }
                .disabled(!coordinator.hasActiveSelection)

                Button("Stop Speaking") {
                    resolvedViewModel?.stopSpeaking()
                }
                .keyboardShortcut(".", modifiers: [.option, .command])
                .disabled(!coordinator.isSpeaking)
            }
        }
        
        CommandGroup(replacing: .toolbar) {
            Button(coordinator.activeViewState.isMarkupBarVisible ? "Hide Markup Toolbar" : "Show Markup Toolbar") {
                resolvedViewModel?.isMarkupBarVisible.toggle()
            }
            .keyboardShortcut("a", modifiers: [.command, .shift])
            .disabled(!canEditDocument)

            Button(coordinator.activeViewState.isMeasurementBarVisible ? "Hide Measurement Toolbar" : "Show Measurement Toolbar") {
                resolvedViewModel?.toggleMeasurementBar()
            }
            .keyboardShortcut("m", modifiers: [.command, .shift])
            .disabled(!canEditDocument)

            Button(coordinator.activeViewState.isRedactionBarVisible ? "Hide Redact Toolbar" : "Show Redact Toolbar") {
                resolvedViewModel?.toggleRedactionBar()
            }
            .keyboardShortcut("r", modifiers: [.command, .option])
            .disabled(!canEditDocument)

            Divider()

            Button(coordinator.showsStatusBar ? "Hide Status Bar" : "Show Status Bar") {
                coordinator.showsStatusBar.toggle()
            }
            .keyboardShortcut("/", modifiers: .command)

            Button(coordinator.showsNavigator ? "Hide Navigator" : "Show Navigator") {
                coordinator.showsNavigator.toggle()
            }
            .keyboardShortcut("n", modifiers: [.command, .control])

            Menu("Rulers and Grid") {
                Button(coordinator.showsRulers ? "Hide Rulers" : "Show Rulers") {
                    coordinator.showsRulers.toggle()
                }
                .keyboardShortcut("r", modifiers: .command)

                Button(coordinator.showsGrid ? "Hide Grid" : "Show Grid") {
                    coordinator.showsGrid.toggle()
                }
                .keyboardShortcut("'", modifiers: .command)

                Toggle("Snap to Guides and Grid", isOn: $coordinator.snapsToGuidesAndGrid)

                Divider()

                Picker("Grid Spacing", selection: $coordinator.gridSpacing) {
                    ForEach(GridSpacingChoice.choices(for: coordinator.readoutUnit), id: \.points) { choice in
                        Text(choice.title).tag(choice.points)
                    }
                }

                Picker("Units", selection: $coordinator.readoutUnit) {
                    ForEach(ReadoutUnit.allCases, id: \.self) { unit in
                        Text(unit.displayName).tag(unit)
                    }
                }

                Divider()

                Button("Clear Guides") {
                    resolvedViewModel?.clearGuides()
                }
                .disabled(resolvedViewModel?.pageGuides.isEmpty ?? true)
            }

            Button(coordinator.activeViewState.isInspectorVisible ? "Hide Inspector" : "Show Inspector") {
                resolvedViewModel?.toggleInspector()
            }
            .keyboardShortcut("i", modifiers: [.command, .control])
            .disabled(!hasDocument)

            Divider()

            Button("Zoom In") {
                resolvedViewModel?.zoomIn()
            }
            .keyboardShortcut("+", modifiers: .command)
            .disabled(!hasDocument)
            
            Button("Zoom Out") {
                resolvedViewModel?.zoomOut()
            }
            .keyboardShortcut("-", modifiers: .command)
            .disabled(!hasDocument)
            
            Button("Actual Size (100%)") {
                resolvedViewModel?.resetZoom()
            }
            .keyboardShortcut("1", modifiers: .command)
            .disabled(!hasDocument)

            Button("Zoom to Fit Width") {
                resolvedViewModel?.zoomToFitWidth()
            }
            .keyboardShortcut("9", modifiers: .command)
            .disabled(!hasDocument)

            Button("Zoom to Fit Window") {
                resolvedViewModel?.zoomToFitPage()
            }
            .keyboardShortcut("0", modifiers: [.command, .option])
            .disabled(!hasDocument)

            Divider()

            Button(coordinator.activeViewState.isTwoPageMode ? "Single Page" : "Two Pages") {
                resolvedViewModel?.toggleTwoPageMode()
            }
            .keyboardShortcut("2", modifiers: [.command, .option])
            .disabled(!hasDocument)

            Button(coordinator.activeViewState.isHorizontalScrolling ? "Vertical Scrolling" : "Horizontal Scrolling") {
                resolvedViewModel?.toggleHorizontalScrolling()
            }
            .disabled(!hasDocument || (resolvedViewModel?.isComparePane ?? false))

            Divider()

            Picker("PDF Color", selection: $coordinator.pdfColorAppearance) {
                ForEach(PDFColorAppearance.allCases, id: \.self) { appearance in
                    Text(appearance.displayName).tag(appearance)
                }
            }

            Picker("Define 100% Scale As", selection: $coordinator.scaleMode) {
                ForEach(PDFScaleMode.allCases, id: \.self) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
        }
        
        CommandGroup(replacing: .help) {
            Button("VectorPDF Help") {
                showHelpBook()
            }
            .keyboardShortcut("?", modifiers: .command)

            Button("Take the Tour") {
                TourDocument.open()
            }
            .disabled(TourDocument.bundledURL == nil)
        }

        CommandMenu("Go") {
            Button("Back") {
                resolvedViewModel?.goBack()
            }
            .keyboardShortcut("[", modifiers: .command)
            .disabled(!(resolvedViewModel?.canGoBack ?? false))

            Button("Forward") {
                resolvedViewModel?.goForward()
            }
            .keyboardShortcut("]", modifiers: .command)
            .disabled(!(resolvedViewModel?.canGoForward ?? false))

            Divider()

            Button("Previous Page") {
                resolvedViewModel?.previousPage()
            }
            .keyboardShortcut(.upArrow, modifiers: .option)
            .disabled(!hasDocument || !(resolvedViewModel?.canGoPreviousPage ?? false))

            Button("Next Page") {
                resolvedViewModel?.nextPage()
            }
            .keyboardShortcut(.downArrow, modifiers: .option)
            .disabled(!hasDocument || !(resolvedViewModel?.canGoNextPage ?? false))

            Divider()

            Button("First Page") {
                resolvedViewModel?.goToFirstPage()
            }
            .keyboardShortcut(.upArrow, modifiers: .command)
            .disabled(!hasDocument || !(resolvedViewModel?.canGoPreviousPage ?? false))

            Button("Last Page") {
                resolvedViewModel?.goToLastPage()
            }
            .keyboardShortcut(.downArrow, modifiers: .command)
            .disabled(!hasDocument || !(resolvedViewModel?.canGoNextPage ?? false))

            Divider()

            // In a Compare Documents tab, from either document.
            Button("Previous Change") {
                resolvedViewModel?.compareContext?.previousChange()
            }
            .keyboardShortcut(.upArrow, modifiers: [.command, .option])
            .disabled(resolvedViewModel?.compareContext == nil)

            Button("Next Change") {
                resolvedViewModel?.compareContext?.nextChange()
            }
            .keyboardShortcut(.downArrow, modifiers: [.command, .option])
            .disabled(resolvedViewModel?.compareContext == nil)

            Divider()

            // As in Safari and Finder. AppKit's Window > Show Next Tab keeps ⌃⇥.
            Button("Previous Tab") {
                NSApp.keyWindow?.selectPreviousTab(nil)
            }
            .keyboardShortcut("{", modifiers: .command)

            Button("Next Tab") {
                NSApp.keyWindow?.selectNextTab(nil)
            }
            .keyboardShortcut("}", modifiers: .command)
        }
    }
    
    // Document windows are managed by DocumentWindowing. Settings serves as the required SwiftUI Scene.
    var body: some Scene {
        Settings {
            AppSettingsView()
        }
        .defaultLaunchBehavior(.suppressed)
        .commands {
            appCommands
            undoCommands
        }
    }
}
