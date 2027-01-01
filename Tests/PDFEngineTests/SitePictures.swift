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
import Foundation
import PDFKit
import SwiftUI
import Testing
@testable import PDFEngine

/// The website's pictures, one test for each. `Scripts/make_site_pictures.sh` runs them and puts
/// what they draw in `site/images`; a normal test run skips them.
@Suite(.serialized, .drawsSitePictures, .timeLimit(.minutes(2))) @MainActor
struct SitePictures {
    private let standard = NSSize(width: 1120, height: 700)

    private func withStudio(_ body: @MainActor (SitePictureStudio) async throws -> Void) async throws {
        let studio = try SitePictureStudio()
        defer { studio.close() }
        try await body(studio)
    }

    /// The first place `text` is found in the document.
    private func find(_ text: String, in model: PDFViewerViewModel) async throws -> SearchResult {
        try #require(await model.searchWholeDocument(text).first, "“\(text)” isn't in the document")
    }

    private func outlineEntry(_ prefix: String, in model: PDFViewerViewModel) throws -> PDFOutlineNode {
        func find(_ nodes: [PDFOutlineNode]) -> PDFOutlineNode? {
            for node in nodes {
                if node.title.hasPrefix(prefix) { return node }
                if let found = find(node.children) { return found }
            }
            return nil
        }
        return try #require(find(model.document?.outline ?? []), "No outline entry starts with “\(prefix)”")
    }

    /// Holding Command over an equation, then an algorithm, in FIPS 197: a picture, and the animation.
    @Test func linkPeek() async throws {
        try await withStudio { studio in
            let window = try await studio.open([try studio.demo("FIPS 197 AES.pdf")], size: standard)
            studio.viewModel(window).setZoom(0.86)
            try await studio.scroll(window, toPage: 24, y: 268)
            try await studio.inEachAppearance { suffix in
                try await peekAnimation(in: window, page: 24, links: ["4.5", "2"], picturing: "4.5", as: "link-peek-\(suffix)", studio: studio)
            }
        }
    }

    /// Writes an animation of Command held over each of `links` in turn, then over `plain`, a reference
    /// without a link, and a picture of `pictured`'s preview.
    private func peekAnimation(in window: NSWindow, page: Int, links: [String], plain: String? = nil, picturing pictured: String, as name: String,
                               studio: SitePictureStudio) async throws {
        let resting = try await studio.picture(of: window)
        var stops: [PeekAnimation.Stop] = []
        for link in links + [plain].compactMap({ $0 }) {
            let (panel, place) = link == plain ? try await studio.peekPlainReference(window, page: page, text: link)
                : try await studio.peek(window, page: page, link: link)
            let picture = try await studio.picture(of: window, with: [panel])
            #expect(picture.width == resting.width && picture.height == resting.height, "The preview of \(link) goes past the window")
            stops.append(.init(picture: picture, pointer: CGPoint(x: place.midX - window.frame.minX, y: place.midY - window.frame.minY)))
            if link == pictured { try studio.save(picture, as: name) }
            try studio.canvas(window).linkPeek.dismiss()
        }
        let start = CGPoint(x: window.frame.width * 0.62, y: window.frame.height * 0.3)
        try await PeekAnimation(resting: resting, start: start, stops: stops, isDark: name.hasSuffix("dark"))
            .write(to: studio.output.appendingPathComponent("\(name).mp4"))
    }

    /// References in RFC 9111 to its own appendix, then to a section of RFC 9110, open in the next tab: a
    /// picture of the second, and an animation of both and then one that isn't a link.
    @Test func crossDocument() async throws {
        try await withStudio { studio in
            let window = try await studio.open([try studio.demo("RFC 9111 HTTP Caching.pdf"), try studio.demo("RFC 9110 HTTP Semantics.pdf")], size: standard)
            studio.viewModel(window).setZoom(0.92)
            let place = try await find("Section 5.6.1 of [HTTP]", in: studio.viewModel(window))
            try await studio.scroll(window, toPage: place.pageIndex, y: place.boundingRect.minY - 150)
            try await studio.inEachAppearance { suffix in
                try await peekAnimation(in: window, page: place.pageIndex, links: ["Appendix A", "Section 5.6.1"], plain: "Section 5.6.7", picturing: "Section 5.6.1",
                                        as: "cross-document-\(suffix)", studio: studio)
            }
        }
    }

    /// Find in All Tabs, in order of relevance, beside the outline.
    @Test func search() async throws {
        let side = WindowSearch.lastSearchOnRight
        defer { WindowSearch.lastSearchOnRight = side }
        try await withStudio { studio in
            let window = try await studio.open([try studio.demo("RFC 9111 HTTP Caching.pdf"), try studio.demo("RFC 9110 HTTP Semantics.pdf")],
                                               size: NSSize(width: 1360, height: 850))
            let model = studio.viewModel(window)
            model.moveSearch(toRight: true)
            model.showAllTabsSearch()
            let search = try #require(model.windowSearch)
            search.query = "strong validator"
            search.search(debounce: .zero)
            try await studio.wait("search") { !search.isSearching && search.isRanked }
            let first = try #require(search.orderedResults.first)
            search.go(to: first.result)
            try await studio.settle()
            let front = try #require(window.tabGroup?.selectedWindow ?? window)
            ActiveLook.makeFront(front)
            studio.viewModel(front).zoomToFitWidth()
            try await studio.scroll(front, toPage: first.result.pageIndex, y: max(0, first.result.boundingRect.minY - 170))
            try await studio.inEachAppearance { suffix in
                try studio.save(try await studio.picture(of: front), as: "search-\(suffix)")
            }
        }
    }

    /// Anchors from both tabs, and one of them in a window of its own.
    @Test func anchors() async throws {
        try await withStudio { studio in
            let window = try await studio.open([try studio.demo("RFC 9111 HTTP Caching.pdf"), try studio.demo("RFC 9110 HTTP Semantics.pdf")], size: standard)
            let model = studio.viewModel(window)
            let other = try #require(window.tabbedWindows?.map(studio.viewModel).first { $0 !== model })
            for title in ["4.2.1.", "5.2.2.1."] { model.addSnapshot(from: try outlineEntry(title, in: model)) }
            for title in ["8.8.3.", "9.2.2."] { other.addSnapshot(from: try outlineEntry(title, in: other)) }
            model.setZoom(0.92)
            try await studio.showSidebar(.anchors, in: window)
            let section = try outlineEntry("4.2.1.", in: model)
            try await studio.scroll(window, toPage: try #require(section.targetPage), y: (section.targetY ?? 60) - 12)
            // The saved definition beside the text that relies on it.
            other.openSnapshotInNewWindow(from: try outlineEntry("8.8.3.", in: other))
            try await studio.settle(.seconds(1))
            let child = try #require(SnapshotWindowManager.shared.windows(openedFrom: window.tabbedWindows ?? [window]).first)
            child.setFrame(NSRect(x: window.frame.maxX - 600, y: window.frame.minY + 30, width: 570, height: 330), display: true)
            studio.viewModel(child).setZoom(0.6)
            child.orderFrontRegardless()
            child.parent?.removeChildWindow(child)
            try await studio.settle(.seconds(1))
            try await studio.inEachAppearance { suffix in
                try studio.save(try await studio.picture(of: window, with: [child]), as: "anchors-\(suffix)")
            }
        }
    }

    /// Two versions of a contract, side by side.
    @Test func compare() async throws {
        try await withStudio { studio in
            let original = studio.documents.appendingPathComponent("Supply Agreement v1.pdf")
            let revised = studio.documents.appendingPathComponent("Supply Agreement v2.pdf")
            SiteSamples.writeContract(to: original, revised: false)
            SiteSamples.writeContract(to: revised, revised: true)
            let window = DocumentWindowing.openComparison(original: original, revised: revised, besides: nil)
            try await studio.adopt(window, size: NSSize(width: 1280, height: 800))
            let session = try #require(studio.viewModel(window).compareSession)
            try await studio.wait("comparison") { session.status == .done && session.original.hostScrollView != nil }
            try await studio.settle(.seconds(1))
            studio.viewModel(window).setZoom(0.6)
            try await studio.settle()
            session.go(to: 2)
            try await studio.inEachAppearance { suffix in
                try studio.save(try await studio.picture(of: window), as: "compare-\(suffix)")
            }
        }
    }

    /// Two revisions of a floor plan, drawn over each other.
    @Test func overlay() async throws {
        try await withStudio { studio in
            let original = studio.documents.appendingPathComponent("Fit-out Rev C.pdf")
            let revised = studio.documents.appendingPathComponent("Fit-out Rev D.pdf")
            // A set of sheets, of which one changed, one has a new revision letter and one is new.
            func writeSet(to url: URL, _ sheets: [(revised: Bool, letter: String)]) throws {
                let set = PDFDocument()
                for (index, sheet) in sheets.enumerated() {
                    let part = studio.documents.appendingPathComponent("sheet.pdf")
                    try SiteSamples.writePlan(to: part, revised: sheet.revised, shift: sheet.revised ? CGVector(dx: 5, dy: -3) : .zero, letter: sheet.letter, level: index + 2)
                    set.insert(try #require(PDFDocument(data: Data(contentsOf: part))?.page(at: 0)), at: index)
                }
                #expect(set.write(to: url))
            }
            try writeSet(to: original, [(false, "C"), (false, "C"), (false, "C"), (false, "C")])
            try writeSet(to: revised, [(true, "D"), (false, "C"), (false, "D"), (false, "C"), (true, "D")])
            let window = DocumentWindowing.openComparison(original: original, revised: revised, besides: nil)
            try await studio.adopt(window, size: NSSize(width: 1280, height: 800))
            let session = try #require(studio.viewModel(window).compareSession)
            try await studio.wait("comparison") { session.status == .done && session.original.hostScrollView != nil }
            session.layout = .overlay
            try await studio.wait("checked pages") { session.isChecked }
            try await studio.settle(.seconds(1))
            try await studio.scroll(window, toPage: 0, y: 0)
            try await studio.inEachAppearance { suffix in
                try studio.save(try await studio.picture(of: window), as: "overlay-\(suffix)")
            }
        }
    }

    /// A contract being reviewed: markup on the page, and the comments with their replies.
    @Test func review() async throws {
        try await withStudio { studio in
            let url = studio.documents.appendingPathComponent("Supply Agreement v2.pdf")
            SiteSamples.writeContract(to: url, revised: true)
            let window = try await studio.open([url], size: standard)
            let model = studio.viewModel(window)
            @MainActor func mark(_ text: String, _ type: PDFAnnotationType, _ color: AnnotationColor) async throws {
                let match = try await find(text, in: model)
                model.activeSelection = (match.pageIndex, SelectionResult(text: match.matchedText, highlightQuads: match.highlightQuads, boundingRect: match.boundingRect))
                _ = model.addTextMarkupSelection(type: type, color: color)
            }
            @MainActor func comment(on type: PDFAnnotationType, _ text: String, reply: String? = nil, by author: String = "", status: PDFReviewStatus = .none) throws {
                let id = try #require(model.pageAnnotations[0]?.last { $0.type == type }?.documentObjectNumber)
                model.setComment(text, of: try #require(model.annotationThread(pageIndex: 0, objectNumber: id)))
                guard let reply else { return }
                studio.setAuthor(author)
                let thread = try #require(model.annotationThread(pageIndex: 0, objectNumber: id))
                model.addReply(to: thread, text: reply)
                if status != .none { model.setStatus(status, of: thread) }
                studio.setAuthor("Priya Shah")
            }
            try await mark("within five business days of receiving it", .highlight, .yellow)
            try comment(on: .highlight, "Can we commit to five days?", reply: "Yes, orders are checked daily now.", by: "Daniel Reyes", status: .accepted)
            try await mark("forty-five days", .highlight, .green)
            try comment(on: .highlight, "Matches the production plan.")
            let notice = try await find("Specification by giving notice within thirty days", in: model)
            let end = CGPoint(x: notice.boundingRect.maxX + 4, y: notice.boundingRect.midY)
            model.addCalloutAnnotation(pageIndex: notice.pageIndex, targetPoint: end, kneePoint: CGPoint(x: end.x + 40, y: end.y + 14),
                                       textBoxRect: CGRect(x: end.x + 40, y: end.y + 4, width: 140, height: 22), text: "Agreed on Tuesday", color: .red)
            let title = try await find("Late Delivery", in: model), rest = try await find("up to ten percent", in: model)
            let clause = title.boundingRect.union(rest.boundingRect).insetBy(dx: 0, dy: -5)
            model.addCloudAnnotation(pageIndex: title.pageIndex, rect: CGRect(x: 62, y: clause.minY, width: 488, height: clause.height), color: .red)
            try comment(on: .cloud, "New clause: legal to confirm.")
            model.isMarkupBarVisible = true
            model.setZoom(0.86)
            try await studio.wait("comments") { model.annotationThreadsByPage?.isEmpty == false }
            try await studio.settle()
            try await studio.showSidebar(.comments, in: window)
            try await studio.scroll(window, toPage: 0, y: 336)
            try await studio.inEachAppearance { suffix in
                try studio.save(try await studio.picture(of: window), as: "review-\(suffix)")
            }
        }
    }

    /// A floor plan with its layers, measured, and its outlets counted.
    @Test func measure() async throws {
        try await withStudio { studio in
            let url = studio.documents.appendingPathComponent("A-201 Level 2 Fit-out.pdf")
            try SiteSamples.writePlan(to: url)
            let window = try await studio.open([url], size: NSSize(width: 1280, height: 800))
            let model = studio.viewModel(window)
            let scale = try #require(ScalePreset.standardPresets.first { $0.id == "met_1_50" })
            model.setScaleConfig(PDFScaleConfiguration(preset: scale), applyToAll: true)
            @MainActor func measure(_ type: PDFAnnotationType, _ points: [CGPoint], offset: CGFloat = 0, color: AnnotationColor) {
                let points = points.map { SiteSamples.plan($0.x, $0.y) }
                let measured = model.measured(type, points: points, pageIndex: 0)
                model.addMeasurementAnnotation(pageIndex: 0, type: type, points: points, value: measured.value, formattedText: measured.text,
                                               leaderOffset: offset, color: color, strokeWidth: 1.5)
            }
            measure(.measureArea, [CGPoint(x: 0.25, y: 0.25), CGPoint(x: 10, y: 0.25), CGPoint(x: 10, y: 7), CGPoint(x: 0.25, y: 7)], color: .blue)
            measure(.measureLength, [CGPoint(x: 10.12, y: 3.9), CGPoint(x: 14, y: 3.9)], color: .red)
            measure(.measureLength, [CGPoint(x: 14.12, y: 3.9), CGPoint(x: 17.75, y: 3.9)], color: .red)
            measure(.measureArea, [CGPoint(x: 11.12, y: 7), CGPoint(x: 17.75, y: 7), CGPoint(x: 17.75, y: 11.25), CGPoint(x: 11.12, y: 11.25)], color: .purple)
            let group = model.countGroup
            defer { model.countGroup = group }
            model.countGroup = "Outlets"
            model.measurementColor = .orange
            for outlet in SiteSamples.outlets { model.addCountMarker(pageIndex: 0, at: SiteSamples.plan(outlet.x, outlet.y)) }
            model.toggleMeasurementBar()
            model.canvasMode = .measureCount
            try await studio.settle()
            try await studio.showSidebar(.document, in: window)
            model.zoomToFitWidth()
            try await studio.scroll(window, toPage: 0, y: 0)
            try await studio.inEachAppearance { suffix in
                try studio.save(try await studio.picture(of: window), as: "measure-\(suffix)")
            }
        }
    }

    /// Find & Redact listing the email addresses in a letter.
    @Test func redact() async throws {
        try await withStudio { studio in
            let url = studio.documents.appendingPathComponent("Claims for Review.pdf")
            SiteSamples.writeLetter(to: url)
            let window = try await studio.open([url], size: standard)
            let model = studio.viewModel(window)
            model.toggleRedactionBar()
            model.editRedactTab = .findAndRedact
            model.redactionPreset = .email
            model.performRedactionSearch()
            try await studio.wait("matches") { !model.isRedactionSearching && !model.redactionMatches.isEmpty }
            model.setZoom(1.08)
            try await studio.scroll(window, toPage: 0, y: 60)
            try await studio.inEachAppearance { suffix in
                try studio.save(try await studio.picture(of: window), as: "redact-\(suffix)")
            }
        }
    }
}
