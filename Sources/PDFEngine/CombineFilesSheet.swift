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
import UniformTypeIdentifiers

/// The files Combine Files into PDF has been given, and the work of combining them.
@MainActor
final class CombineFilesModel: ObservableObject {
    struct Entry: Identifiable, Equatable {
        let id = UUID()
        var item: PDFCombiner.Item
        /// Nil until it's been looked at.
        var contents: PDFCombiner.Contents?
    }

    @Published var entries: [Entry] = []
    @Published var options = PDFCombiner.Options()
    /// Files done, while combining.
    @Published private(set) var filesDone: Int?
    @Published var message: String?
    private var combining: Task<Void, Never>?

    var isReady: Bool {
        !entries.isEmpty && filesDone == nil && entries.allSatisfy {
            switch $0.contents {
            case .document, .picture: return true
            case .locked, .unreadable, nil: return false
            }
        }
    }

    var hasPictures: Bool { entries.contains { if case .picture = $0.contents { true } else { false } } }

    var pageCount: Int {
        entries.reduce(0) { total, entry in
            switch entry.contents {
            case let .document(pages), let .picture(pages): return total + pages
            default: return total
            }
        }
    }

    /// Adds files, in the order of their names, at `index` or the end; ones it can't combine are
    /// named in `message`.
    func add(_ urls: [URL], at index: Int? = nil) {
        let sorted = urls.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        let usable = sorted.filter(PDFCombiner.canAdd), others = sorted.filter { !PDFCombiner.canAdd($0) }
        message = others.isEmpty ? nil : "Only PDFs and pictures can be combined, not \(others.map { "“\($0.lastPathComponent)”" }.formatted(.list(type: .or)))."
        let new = usable.map { Entry(item: .init(url: $0)) }
        entries.insert(contentsOf: new, at: min(index ?? entries.count, entries.count))
        for entry in new { look(at: entry) }
    }

    func setPassword(_ password: String, for id: UUID) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[index].item.password = password
        entries[index].contents = nil
        look(at: entries[index], wasGivenPassword: true)
    }

    private func look(at entry: Entry, wasGivenPassword: Bool = false) {
        Task {
            let contents = await Task.detached(priority: .userInitiated) { PDFCombiner.inspect(entry.item) }.value
            guard let index = entries.firstIndex(where: { $0.id == entry.id }), entries[index].item == entry.item else { return }
            entries[index].contents = contents
            if wasGivenPassword { message = contents == .locked ? "That isn’t the password for “\(entry.item.url.lastPathComponent)”." : nil }
        }
    }

    /// Combines the files into `destination`, then calls `done`, unless cancelled or it fails.
    func combine(to destination: URL, done: @escaping @MainActor (URL) -> Void) {
        guard isReady else { return }
        let items = entries.map(\.item), options = options
        filesDone = 0
        message = nil
        combining = Task {
            let work = Task.detached(priority: .userInitiated) { [weak self] in
                try PDFCombiner.combine(items, options: options, to: destination, progress: { count in
                    Task { @MainActor in if self?.filesDone != nil { self?.filesDone = count } }
                }, isCancelled: { Task.isCancelled })
            }
            let result = await withTaskCancellationHandler { await work.result } onCancel: { work.cancel() }
            filesDone = nil
            combining = nil
            switch result {
            case .success: done(destination)
            case .failure(is CancellationError): break
            case .failure(let error): message = error.localizedDescription
            }
        }
    }

    func cancel() { combining?.cancel() }
}

/// File > Combine Files into PDF: the files, in the order their pages will be, and how to
/// combine them.
struct CombineFilesSheet: View {
    @ObservedObject var model: CombineFilesModel
    let onCombined: @MainActor (URL) -> Void
    let onClose: () -> Void

    @State private var selection: Set<UUID> = []
    @State private var unlocking: UUID?
    @State private var password = ""
    @State private var isDropTarget = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Combine Files into PDF").font(.headline)
            list
            HStack {
                Button("Add Files…", action: chooseFiles)
                Button("Remove") {
                    model.entries.removeAll { selection.contains($0.id) }
                    selection = []
                }
                .disabled(selection.isEmpty)
                Spacer()
                if model.pageCount > 0 {
                    Text(model.pageCount == 1 ? "1 page" : "\(model.pageCount) pages")
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .disabled(model.filesDone != nil)

            VStack(alignment: .leading, spacing: 8) {
                Picker("Page size for pictures:", selection: $model.options.pictureSize) {
                    ForEach(PicturePageSize.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                .fixedSize()
                .disabled(!model.hasPictures)
                Toggle("Add each file’s name to the outline", isOn: $model.options.addsOutlineEntries)
                    .help("With the file’s own outline, if it has one, under its name")
            }
            .disabled(model.filesDone != nil)

            if let message = model.message {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                if let done = model.filesDone {
                    ProgressView(value: Double(done), total: Double(max(1, model.entries.count)))
                        .frame(width: 200)
                    Text("File \(min(done + 1, model.entries.count)) of \(model.entries.count)")
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Cancel") {
                    if model.filesDone != nil { model.cancel() } else { onClose() }
                }
                .keyboardShortcut(.cancelAction)
                Button("Combine…", action: chooseDestination)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!model.isReady)
            }
        }
        .padding(20)
        .frame(width: 560, height: 520)
        .onDisappear { model.cancel() }
        .alert("Password Required", isPresented: Binding(get: { unlocking != nil }, set: { if !$0 { unlocking = nil } })) {
            SecureField("Password", text: $password)
            Button("OK") {
                if let unlocking { model.setPassword(password, for: unlocking) }
                password = ""
            }
            Button("Cancel", role: .cancel) { password = "" }
        } message: {
            Text("Enter the password for “\(model.entries.first { $0.id == unlocking }?.item.url.lastPathComponent ?? "")”. The combined PDF won’t have a password.")
        }
    }

    private var list: some View {
        List(selection: $selection) {
            ForEach(model.entries) { entry in
                row(entry).tag(entry.id)
            }
            .onMove { model.entries.move(fromOffsets: $0, toOffset: $1) }
            .onInsert(of: [.fileURL]) { index, providers in drop(providers, at: index) }
        }
        .listStyle(.bordered)
        .alternatingRowBackgrounds()
        .onDeleteCommand {
            model.entries.removeAll { selection.contains($0.id) }
            selection = []
        }
        .contextMenu(forSelectionType: UUID.self) { ids in
            if !ids.isEmpty {
                Button("Move to Top") { move(ids, toTop: true) }
                Button("Move to Bottom") { move(ids, toTop: false) }
                Divider()
                Button("Remove") { model.entries.removeAll { ids.contains($0.id) } }
            }
        }
        .overlay {
            if model.entries.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "doc.on.doc").font(.largeTitle)
                    Text("Drag PDFs and pictures here, or click Add Files.")
                }
                .foregroundStyle(.secondary)
                .allowsHitTesting(false)
            }
        }
        .overlay { if isDropTarget { RoundedRectangle(cornerRadius: 4).strokeBorder(Color.accentColor, lineWidth: 2) } }
        .onDrop(of: [.fileURL], isTargeted: $isDropTarget) { providers in
            drop(providers, at: nil)
            return true
        }
        .disabled(model.filesDone != nil)
    }

    private func row(_ entry: CombineFilesModel.Entry) -> some View {
        HStack(spacing: 8) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: entry.item.url.path))
                .resizable()
                .frame(width: 20, height: 20)
            Text(entry.item.url.lastPathComponent)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(entry.item.url.path)
            Spacer()
            switch entry.contents {
            case let .document(pages): Text(pages == 1 ? "1 page" : "\(pages) pages").foregroundStyle(.secondary)
            case let .picture(pages): Text(pages == 1 ? "Picture" : "\(pages) pictures").foregroundStyle(.secondary)
            case .locked:
                Button("Enter Password…") { unlocking = entry.id }
                    .controlSize(.small)
            case .unreadable: Text("Can’t be read").foregroundStyle(.red)
            case nil: ProgressView().controlSize(.small)
            }
        }
    }

    private func move(_ ids: Set<UUID>, toTop: Bool) {
        let moved = model.entries.filter { ids.contains($0.id) }, others = model.entries.filter { !ids.contains($0.id) }
        model.entries = toTop ? moved + others : others + moved
    }

    private func drop(_ providers: [NSItemProvider], at index: Int?) {
        Task {
            var urls: [URL] = []
            for provider in providers {
                let url: URL? = await withCheckedContinuation { continuation in
                    _ = provider.loadObject(ofClass: URL.self) { url, _ in continuation.resume(returning: url) }
                }
                if let url { urls.append(url) }
            }
            model.add(urls, at: index)
        }
    }

    private func chooseFiles() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = PDFCombiner.contentTypes
        panel.allowsMultipleSelection = true
        panel.prompt = "Add"
        panel.message = "Choose PDFs and pictures to combine."
        guard panel.runModal() == .OK else { return }
        model.add(panel.urls)
    }

    private func chooseDestination() {
        guard let first = model.entries.first else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.canCreateDirectories = true
        panel.directoryURL = first.item.url.deletingLastPathComponent()
        panel.nameFieldStringValue = model.entries.count == 1 ? first.item.url.deletingPathExtension().lastPathComponent + ".pdf" : "Combined.pdf"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        model.combine(to: url, done: onCombined)
    }
}

extension DocumentWindowing {
    /// Asks which files to combine, as a sheet on `window` (or a window of its own), and opens
    /// the PDF made of them.
    @MainActor
    public static func promptCombineFiles(from window: NSWindow?) {
        let host = window?.attachedSheet == nil && window?.isVisible == true ? window : nil
        let model = CombineFilesModel()
        var sheetWindow: NSWindow?
        let close = {
            guard let closing = sheetWindow else { return }
            // The window holds this through its view, so letting go of it lets both be freed,
            // with any passwords typed.
            sheetWindow = nil
            if let parent = closing.sheetParent { parent.endSheet(closing) } else { closing.close() }
        }
        let view = CombineFilesSheet(model: model, onCombined: { url in
            close()
            showOrOpenDocument(url: url)
        }, onClose: close)
        let panel = NSWindow(contentViewController: NSHostingController(rootView: view))
        panel.styleMask = host == nil ? [.titled, .closable] : [.titled]
        panel.title = "Combine Files into PDF"
        panel.isReleasedWhenClosed = false
        sheetWindow = panel
        if let host {
            host.beginSheet(panel)
        } else {
            // Closed with its own button, it stops what it's doing.
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: panel, queue: .main) { [weak model] _ in
                MainActor.assumeIsolated {
                    model?.cancel()
                    sheetWindow = nil
                }
            }
            panel.center()
            panel.makeKeyAndOrderFront(nil)
        }
    }
}
