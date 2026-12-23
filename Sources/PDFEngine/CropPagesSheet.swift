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

/// Edit > Crop Pages: how much to cut from each side, set by dragging on a preview, typing, or
/// fitting to what's on the pages; and which pages.
struct CropPagesSheet: View {
    @ObservedObject var viewModel: PDFViewerViewModel
    let request: PageCropRequest
    @Environment(\.dismiss) private var dismiss

    private enum Scope: Hashable { case page, selected, all, range }

    @State private var margins = PageMargins()
    @State private var scope = Scope.page
    @State private var range = PageMarkSettings.PageChoice()
    @State private var previewPage = 0
    /// The whole of the page previewed, from its top left.
    @State private var pageRect = CGRect(x: 0, y: 0, width: 612, height: 792)
    @State private var preview: CGImage?
    @State private var drag: CropDrag?
    @State private var fitting: Task<Void, Never>?
    @State private var message: String?

    private var unit: ReadoutUnit { PDFViewerAppCoordinator.shared.readoutUnit }
    private var pageCount: Int { viewModel.document?.pageCount ?? 1 }

    private var pages: [Int] {
        switch scope {
        case .page: return [previewPage]
        case .selected: return request.selectedPages
        case .all: return Array(0..<pageCount)
        case .range: return range.indices(pageCount: pageCount)
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            form
            Divider()
            previewPane
        }
        .frame(width: 860, height: 560)
        .onAppear(perform: start)
        .onDisappear { fitting?.cancel() }
    }

    private func start() {
        previewPage = request.page
        scope = request.selectedPages.isEmpty ? .page : .selected
        guard let doc = viewModel.document, let whole = doc.uncroppedBounds(pageIndex: request.page) else { return }
        pageRect = CGRect(origin: .zero, size: whole.size)
        margins = request.area.map { PageMargins(leaving: $0, of: whole) } ?? doc.cropMargins(pageIndex: request.page) ?? PageMargins()
    }

    // MARK: - Form

    private var form: some View {
        VStack(spacing: 0) {
            Form {
                Section("Cut from Each Side (\(unit.displayName.lowercased()))") {
                    marginField("Top", \.top, limit: pageRect.height - margins.bottom)
                    marginField("Bottom", \.bottom, limit: pageRect.height - margins.top)
                    marginField("Left", \.left, limit: pageRect.width - margins.right)
                    marginField("Right", \.right, limit: pageRect.width - margins.left)
                    HStack {
                        Button("Fit to Content", action: fitToContent)
                            .disabled(pages.isEmpty || fitting != nil)
                            .help("Cut the blank margins, keeping everything on every page chosen")
                        Button("Whole Page") { margins = PageMargins() }
                            .disabled(margins.isEmpty)
                            .help("Cut nothing, which brings back what was cropped before")
                        if fitting != nil { ProgressView().controlSize(.small) }
                        Spacer()
                        Text(unit.formatSize(margins.rect(in: pageRect).size))
                            .font(.callout.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                Section("Pages") {
                    Picker("Crop", selection: $scope) {
                        Text("This page").tag(Scope.page)
                        if !request.selectedPages.isEmpty {
                            Text("The \(request.selectedPages.count) selected pages").tag(Scope.selected)
                        }
                        Text(pageCount == 1 ? "All pages" : "All \(pageCount) pages").tag(Scope.all)
                        Text("Some pages").tag(Scope.range)
                    }
                    if scope == .range {
                        Picker("Pages", selection: $range.which) {
                            Text("All").tag(PageMarkSettings.PageChoice.Which.all)
                            Text("Odd").tag(PageMarkSettings.PageChoice.Which.odd)
                            Text("Even").tag(PageMarkSettings.PageChoice.Which.even)
                        }
                        .pickerStyle(.segmented)
                        HStack {
                            pageNumberField("From", $range.from, placeholder: "1")
                            pageNumberField("To", $range.to, placeholder: "\(pageCount)")
                        }
                        Text("\(pages.count) of \(pageCount) page\(pageCount == 1 ? "" : "s")")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Section {
                    Text("What’s cut off is hidden, not removed: it stays in the file, and Whole Page brings it back. To remove something for good, redact it.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .formStyle(.grouped)

            if let message {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            }
            Divider()
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(margins.isEmpty ? "Show Whole Page\(pages.count == 1 ? "" : "s")" : "Crop") {
                    message = viewModel.cropPages(pages, to: margins)
                    if message == nil { dismiss() }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(pages.isEmpty || fitting != nil)
            }
            .padding(16)
        }
        .frame(width: 430)
    }

    private func marginField(_ title: String, _ side: WritableKeyPath<PageMargins, CGFloat>, limit: CGFloat) -> some View {
        let most = max(0, limit - PDFDocumentCore.smallestPageSide)
        let value = Binding<Double>(
            get: { unit.value(fromPoints: Double(margins[keyPath: side])) },
            set: { margins[keyPath: side] = min(max(0, CGFloat(unit.points(fromValue: $0))), most) }
        )
        return LabeledContent(title) {
            HStack(spacing: 4) {
                TextField("", value: value, format: .number.precision(.fractionLength(0...(unit == .inches ? 2 : 1))))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 70)
                    .accessibilityLabel(title)
                Stepper("", value: value, in: 0...unit.value(fromPoints: Double(most)), step: unit == .inches ? 0.1 : 1)
                    .labelsHidden()
                Text(unit.rawValue).foregroundStyle(.secondary)
            }
        }
    }

    private func pageNumberField(_ title: String, _ value: Binding<Int?>, placeholder: String) -> some View {
        LabeledContent(title) {
            TextField("", value: value, format: .number, prompt: Text(placeholder))
                .textFieldStyle(.roundedBorder)
                .frame(width: 70)
        }
    }

    private func fitToContent() {
        guard let doc = viewModel.document else { return }
        let pages = pages
        message = nil
        fitting = Task {
            let found = await PDFViewerViewModel.contentMargins(of: pages, in: doc)
            guard !Task.isCancelled else { return }
            fitting = nil
            if let found {
                margins = found
            } else {
                message = pages.count == 1 ? "There’s nothing on the page to fit to." : "There’s nothing on the pages to fit to."
            }
        }
    }

    // MARK: - Preview

    private var previewPane: some View {
        VStack(spacing: 8) {
            GeometryReader { area in
                let scale = min((area.size.width - 24) / pageRect.width, (area.size.height - 24) / pageRect.height)
                let size = CGSize(width: pageRect.width * scale, height: pageRect.height * scale)
                cropPreview(scale: scale)
                    .frame(width: size.width, height: size.height)
                    .position(x: area.size.width / 2, y: area.size.height / 2)
            }
            .background(Color(nsColor: .underPageBackgroundColor))
            HStack {
                Button { previewPage = max(0, previewPage - 1) } label: { Image(systemName: "chevron.left") }
                    .disabled(previewPage == 0)
                    .accessibilityLabel("Previous Page")
                Text("Page \(viewModel.document?.displayLabel(forPage: previewPage) ?? "\(previewPage + 1)")")
                    .font(.callout.monospacedDigit())
                    .frame(minWidth: 70)
                Button { previewPage = min(pageCount - 1, previewPage + 1) } label: { Image(systemName: "chevron.right") }
                    .disabled(previewPage >= pageCount - 1)
                    .accessibilityLabel("Next Page")
            }
            .buttonStyle(.borderless)
            Text("Drag an edge or corner, or drag across the page.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .task(id: previewPage) { await loadPreview() }
    }

    private func cropPreview(scale: CGFloat) -> some View {
        let crop = margins.rect(in: pageRect)
        let shown = CGRect(x: crop.minX * scale, y: crop.minY * scale, width: crop.width * scale, height: crop.height * scale)
        return ZStack(alignment: .topLeading) {
            Color.white
            if let preview {
                Image(decorative: preview, scale: 1).resizable()
            }
            // What's cut, dimmed.
            Path { path in
                path.addRect(CGRect(x: 0, y: 0, width: pageRect.width * scale, height: pageRect.height * scale))
                path.addRect(shown)
            }
            .fill(Color.black.opacity(0.45), style: FillStyle(eoFill: true))
            Rectangle()
                .strokeBorder(Color.accentColor, lineWidth: 1.5)
                .frame(width: shown.width, height: shown.height)
                .offset(x: shown.minX, y: shown.minY)
            ForEach(0..<8) { index in
                let at = Self.handles[index]
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color.white)
                    .overlay(RoundedRectangle(cornerRadius: 1.5).strokeBorder(Color.accentColor, lineWidth: 1))
                    .frame(width: 8, height: 8)
                    .offset(x: shown.minX + shown.width * at.x - 4, y: shown.minY + shown.height * at.y - 4)
            }
        }
        .contentShape(Rectangle().inset(by: -10))
        .gesture(
            DragGesture(minimumDistance: 1)
                .onChanged { value in
                    guard scale > 0, fitting == nil else { return }
                    func point(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x / scale, y: p.y / scale) }
                    let current = drag ?? CropDrag(from: point(value.startLocation), crop: crop, page: pageRect, reach: 9 / scale)
                    drag = current
                    margins = PageMargins(leaving: current.crop(at: point(value.location)), of: pageRect)
                }
                .onEnded { _ in drag = nil }
        )
        .accessibilityLabel("Preview of the crop")
    }

    private static let handles: [CGPoint] = [0, 0.5, 1].flatMap { y in [0, 0.5, 1].map { CGPoint(x: $0, y: y) } }
        .filter { $0 != CGPoint(x: 0.5, y: 0.5) }

    private func loadPreview() async {
        guard let doc = viewModel.document else { return }
        let page = previewPage
        let result = await Task.detached(priority: .userInitiated) { () -> (CGRect, CGImage?)? in
            guard let whole = doc.uncroppedBounds(pageIndex: page), whole.width > 0, whole.height > 0 else { return nil }
            return (whole, doc.uncroppedPicture(pageIndex: page, scale: 1000 / max(whole.width, whole.height)))
        }.value
        guard !Task.isCancelled, let result else { return }
        pageRect = CGRect(origin: .zero, size: result.0.size)
        preview = result.1
    }
}
