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

public enum SplitMode: String, CaseIterable, Identifiable {
    case everyNPages = "Every N Pages"
    case singlePages = "Single Pages"
    case customRanges = "Page Ranges"
    case sections = "Sections"

    public var id: String { rawValue }
}

public enum NamingPattern: String, CaseIterable, Identifiable {
    case partNumber = "Part Number (e.g. _Part_1)"
    case pageRange = "Page Range (e.g. _Pages_1-5)"
    /// Only for `SplitMode.sections`.
    case sectionTitle = "Section Title (e.g. _Introduction)"

    public var id: String { rawValue }
}

public struct PDFSplitPDFView: View {
    @ObservedObject var viewModel: PDFViewerViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var splitMode: SplitMode = .everyNPages
    @State private var pagesPerFile: Int = 5
    @State private var customRangesText: String = ""
    /// The document's top-level sections; nil until they've been worked out.
    @State private var sections: [SplitSection]?
    @State private var namingPattern: NamingPattern = .partNumber
    @State private var filePrefix: String = ""
    @State private var outputDirectoryURL: URL?

    @State private var isProcessing: Bool = false
    @State private var progressFraction: Double = 0.0
    @State private var progressStatus: String = ""
    @State private var generatedFiles: [URL] = []
    @State private var errorMessage: String?
    @State private var isComplete: Bool = false

    public init(viewModel: PDFViewerViewModel) {
        self.viewModel = viewModel
    }

    private var totalPages: Int {
        viewModel.document?.pageCount ?? 1
    }

    private var defaultBaseName: String {
        guard let doc = viewModel.document else { return "Document" }
        return ((doc.filePath as NSString).lastPathComponent as NSString).deletingPathExtension
    }

    private var computedRanges: [[Int]] {
        switch splitMode {
        case .everyNPages:
            let step = max(1, pagesPerFile)
            var ranges: [[Int]] = []
            var start = 0
            while start < totalPages {
                let end = min(start + step, totalPages)
                ranges.append(Array(start..<end))
                start = end
            }
            return ranges

        case .singlePages:
            return (0..<totalPages).map { [$0] }

        case .customRanges:
            return parseCustomRanges(customRangesText, maxPage: totalPages)

        case .sections:
            return (sections ?? []).map(\.pages)
        }
    }

    private func parseCustomRanges(_ text: String, maxPage: Int) -> [[Int]] {
        let segments = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        var result: [[Int]] = []
        for segment in segments {
            if segment.contains("-") {
                let parts = segment.split(separator: "-").map { $0.trimmingCharacters(in: .whitespaces) }
                if parts.count == 2, let s = Int(parts[0]), let e = Int(parts[1]), s > 0, e >= s {
                    let clampedStart = max(1, min(s, maxPage))
                    let clampedEnd = max(1, min(e, maxPage))
                    if clampedStart <= clampedEnd {
                        result.append(Array((clampedStart - 1)...(clampedEnd - 1)))
                    }
                }
            } else if let p = Int(segment), p > 0, p <= maxPage {
                result.append([p - 1])
            }
        }
        return result
    }

    private func fileNames(for ranges: [[Int]]) -> [String] {
        let trimmed = filePrefix.trimmingCharacters(in: .whitespaces)
        let prefix = trimmed.isEmpty ? defaultBaseName : trimmed
        let names = ranges.enumerated().map { index, range in
            switch namingPattern {
            case .partNumber:
                return "\(prefix)_Part_\(index + 1)"
            case .pageRange:
                return range.count == 1
                    ? "\(prefix)_Page_\(range[0] + 1)"
                    : "\(prefix)_Pages_\(range.first! + 1)-\(range.last! + 1)"
            case .sectionTitle:
                guard let sections, sections.indices.contains(index) else { return "\(prefix)_Part_\(index + 1)" }
                return "\(prefix)_\(SplitSection.fileNamePart(for: sections[index].title))"
            }
        }
        return SplitSection.uniqueNames(names).map { "\($0).pdf" }
    }

    private var emptyPreviewMessage: String {
        guard splitMode == .sections else { return "No valid pages specified." }
        return viewModel.document?.outline.isEmpty == false
            ? "None of the outline’s entries lead to a page."
            : "This document has no outline to split by. To make one, choose Edit > Build Outline from Headings."
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 12) {
                Image(systemName: "square.split.2x1")
                    .font(.system(size: 24))
                    .foregroundColor(.accentColor)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Split PDF")
                        .font(.headline)
                    Text("\(defaultBaseName).pdf • \(totalPages) pages total")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                        .font(.title3)
                }
                .buttonStyle(.plain)
            }
            .padding()

            Divider()

            if isComplete {
                // Success View
                VStack(spacing: 18) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 48))
                        .foregroundColor(.green)

                    Text("PDF Split Successfully!")
                        .font(.title2.bold())

                    Text("Created \(generatedFiles.count) PDF files in:")
                        .font(.callout)
                        .foregroundColor(.secondary)

                    if let dir = outputDirectoryURL {
                        Text(dir.path)
                            .font(.system(size: 11, design: .monospaced))
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                            .foregroundColor(.secondary)
                    }

                    HStack(spacing: 12) {
                        Button("Reveal in Finder") {
                            if !generatedFiles.isEmpty {
                                NSWorkspace.shared.activateFileViewerSelecting(generatedFiles)
                            } else if let dir = outputDirectoryURL {
                                NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: dir.path)
                            }
                        }
                        .buttonStyle(.borderedProminent)

                        Button("Done") {
                            dismiss()
                        }
                        .keyboardShortcut(.defaultAction)
                    }
                    .padding(.top, 8)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(32)
            } else if isProcessing {
                // Processing View
                VStack(spacing: 16) {
                    ProgressView(value: progressFraction, total: 1.0)
                        .progressViewStyle(.linear)
                        .frame(width: 320)

                    Text(progressStatus)
                        .font(.callout)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(32)
            } else {
                // Configuration View
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        // Split Mode
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Split Method")
                                .font(.subheadline.bold())

                            Picker("Method", selection: $splitMode) {
                                ForEach(SplitMode.allCases) { mode in
                                    Text(mode.rawValue).tag(mode)
                                }
                            }
                            .pickerStyle(.segmented)

                            if splitMode == .everyNPages {
                                HStack(spacing: 8) {
                                    Text("Pages per file:")
                                        .font(.callout)

                                    TextField("", text: Binding(
                                        get: { "\(pagesPerFile)" },
                                        set: { newStr in
                                            let digits = newStr.filter { $0.isNumber }
                                            if let val = Int(digits) {
                                                pagesPerFile = max(1, val)
                                            } else if digits.isEmpty {
                                                pagesPerFile = 1
                                            }
                                        }
                                    ))
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 70)
                                    .multilineTextAlignment(.center)

                                    Stepper("", value: $pagesPerFile, in: 1...max(pagesPerFile, totalPages))
                                        .labelsHidden()

                                    Text("pages")
                                        .font(.callout)
                                        .foregroundColor(.secondary)
                                }
                                .padding(.top, 4)
                            } else if splitMode == .customRanges {
                                VStack(alignment: .leading, spacing: 4) {
                                    TextField("e.g. 1-5, 6-12, 13-20", text: $customRangesText)
                                        .textFieldStyle(.roundedBorder)
                                    Text("Enter comma-separated page numbers or ranges (1 to \(totalPages)).")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                .padding(.top, 4)
                            } else if splitMode == .sections {
                                Text("One file for each top-level entry in the outline. A page where one section ends and the next begins goes in both files.")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.top, 4)
                            }
                        }

                        Divider()

                        // Output Directory
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Save Location")
                                .font(.subheadline.bold())

                            HStack {
                                Image(systemName: "folder")
                                    .foregroundColor(.secondary)
                                Text(outputDirectoryURL?.path ?? "Choose Destination...")
                                    .font(.callout)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer()
                                Button("Choose…") {
                                    chooseOutputDirectory()
                                }
                            }
                            .padding(8)
                            .background(Color(NSColor.controlBackgroundColor))
                            .cornerRadius(6)
                        }

                        Divider()

                        // File Naming
                        VStack(alignment: .leading, spacing: 8) {
                            Text("File Naming")
                                .font(.subheadline.bold())

                            HStack {
                                Text("Prefix:")
                                    .font(.callout)
                                TextField("File Prefix", text: $filePrefix)
                                    .textFieldStyle(.roundedBorder)
                            }

                            Picker("Naming Style", selection: $namingPattern) {
                                ForEach(NamingPattern.allCases.filter { $0 != .sectionTitle || splitMode == .sections }) { pattern in
                                    Text(pattern.rawValue).tag(pattern)
                                }
                            }
                            .pickerStyle(.radioGroup)
                        }

                        Divider()

                        // Live Preview Summary
                        VStack(alignment: .leading, spacing: 8) {
                            let ranges = computedRanges
                            let names = fileNames(for: ranges)
                            let isFindingSections = splitMode == .sections && sections == nil
                            HStack {
                                Text("Output Preview")
                                    .font(.subheadline.bold())
                                Spacer()
                                if !isFindingSections {
                                    Text(ranges.count == 1 ? "1 file will be created" : "\(ranges.count) files will be created")
                                        .font(.caption.bold())
                                        .foregroundColor(.accentColor)
                                }
                            }

                            if isFindingSections {
                                HStack(spacing: 6) {
                                    ProgressView().controlSize(.small)
                                    Text("Finding sections…")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            } else if ranges.isEmpty {
                                Text(emptyPreviewMessage)
                                    .font(.caption)
                                    .foregroundColor(.red)
                            } else {
                                VStack(alignment: .leading, spacing: 4) {
                                    ForEach(Array(ranges.prefix(4).enumerated()), id: \.offset) { idx, r in
                                        HStack {
                                            Image(systemName: "doc")
                                                .font(.caption)
                                                .foregroundColor(.secondary)
                                            Text(names[idx])
                                                .font(.system(size: 11, design: .monospaced))
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                                .help(names[idx])
                                            Spacer()
                                            Text("Pages \(r.first! + 1)–\(r.last! + 1) (\(r.count) p.)")
                                                .font(.caption)
                                                .foregroundColor(.secondary)
                                                .fixedSize()
                                        }
                                    }
                                    if ranges.count > 4 {
                                        Text("... and \(ranges.count - 4) more files")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                            .padding(.top, 2)
                                    }
                                }
                                .padding(8)
                                .background(Color(NSColor.controlBackgroundColor))
                                .cornerRadius(6)
                            }
                        }

                        if let error = errorMessage {
                            Text(error)
                                .font(.caption)
                                .foregroundColor(.red)
                        }
                    }
                    .padding(20)
                }

                Divider()

                // Footer
                HStack {
                    Button("Cancel") {
                        dismiss()
                    }
                    .keyboardShortcut(.cancelAction)

                    Spacer()

                    Button("Split PDF") {
                        startSplitting()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(computedRanges.isEmpty || outputDirectoryURL == nil)
                    .keyboardShortcut(.defaultAction)
                }
                .padding()
            }
        }
        .frame(width: 520, height: 500)
        .onAppear {
            initializeDefaults()
        }
        .onChange(of: splitMode) { _, mode in
            if mode == .sections {
                namingPattern = .sectionTitle
            } else if namingPattern == .sectionTitle {
                namingPattern = .partNumber
            }
        }
        .task(id: splitMode) {
            guard splitMode == .sections, sections == nil, let doc = viewModel.document else { return }
            let outline = doc.outline
            sections = await Task.detached(priority: .userInitiated) { doc.splitSections(outline: outline) }.value
        }
    }

    private func initializeDefaults() {
        filePrefix = defaultBaseName
        if let docPath = viewModel.document?.filePath {
            outputDirectoryURL = URL(fileURLWithPath: docPath).deletingLastPathComponent()
        } else {
            outputDirectoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        }
        pagesPerFile = max(1, min(10, totalPages))
        customRangesText = "1-\(min(5, totalPages))"
    }

    private func chooseOutputDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = "Choose"
        if let initial = outputDirectoryURL {
            panel.directoryURL = initial
        }
        if panel.runModal() == .OK, let url = panel.url {
            outputDirectoryURL = url
        }
    }

    private func startSplitting() {
        guard let doc = viewModel.document, let outDir = outputDirectoryURL else { return }
        let ranges = computedRanges
        guard !ranges.isEmpty else { return }

        let fileNames = fileNames(for: ranges)

        let existing = Set(fileNames).filter { FileManager.default.fileExists(atPath: outDir.appendingPathComponent($0).path) }
        if !existing.isEmpty && !PDFViewerViewModel.isRunningTests {
            let alert = NSAlert()
            alert.messageText = existing.count == 1
                ? "“\(existing.first!)” already exists. Replace it?"
                : "\(existing.count) of these files already exist. Replace them?"
            alert.informativeText = "Files with the same names in “\(outDir.lastPathComponent)” will be overwritten."
            alert.alertStyle = .warning
            alert.addButton(withTitle: "Replace")
            alert.addButton(withTitle: "Cancel")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }

        isProcessing = true
        progressFraction = 0.0
        progressStatus = "Preparing to split..."
        errorMessage = nil

        Task.detached(priority: .userInitiated) {
            do {
                let files = try doc.split(
                    pageRanges: ranges,
                    outputDirectory: outDir,
                    fileNames: fileNames
                ) { fraction, status in
                    Task { @MainActor in
                        self.progressFraction = fraction
                        self.progressStatus = status
                    }
                }
                await MainActor.run {
                    self.generatedFiles = files
                    self.isProcessing = false
                    self.isComplete = true
                }
            } catch {
                await MainActor.run {
                    self.isProcessing = false
                    self.errorMessage = "Failed to split PDF: \(error.localizedDescription)"
                }
            }
        }
    }
}
