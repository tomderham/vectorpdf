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

import CoreGraphics
import Foundation

/// A reference written as plain text, with no link, right under the pointer, and the document its
/// own words say it's in.
struct HoveredReference: Equatable, Sendable {
    enum Document: Equatable, Sendable {
        /// "Section 4.2": nothing said, so most likely this one.
        case unsaid
        /// "Section 4.2 of this Agreement".
        case this
        /// "Section 4.2 of the Master Agreement", which may be this one's own name.
        case named(String)
        /// "Section 8.8.3 of [HTTP]": another document, by its tag in the list of references.
        case cited(String)
    }

    /// Its `sourceRect` is the part of it on the line the pointer is on.
    let reference: ParsedReference
    let document: Document
}

extension ReferenceExtractor {
    /// The reference whose own characters are at `point`, for previewing it without being asked:
    /// unlike `reference(at:on:)`, which a right-click uses, nearby ones don't count, nor do kinds
    /// that outlines seldom list.
    static func hoveredReference(at point: CGPoint, on page: StructuredPage) -> HoveredReference? {
        for block in page.blocks where block.type == .text && block.bbox.insetBy(dx: -2, dy: -2).contains(point) {
            // The line first: most of the page isn't a reference, and this runs as the pointer moves.
            guard block.lines.contains(where: { $0.bbox.insetBy(dx: -1, dy: -1).contains(point) }) else { continue }
            let (text, rects) = blockText(block)
            for var reference in references(in: text) {
                switch reference.kind {
                case .quotedTitle, .table, .figure: continue
                default: break
                }
                // "Section 4.e", read as far as "Section 4", is somewhere else.
                guard cutOffPattern.firstMatch(in: text, range: NSRange(location: NSMaxRange(reference.range), length: (text as NSString).length - NSMaxRange(reference.range))) == nil else { continue }
                var lines: [CGRect] = []
                for case let rect? in rects[reference.range.location..<min(NSMaxRange(reference.range), rects.count)] {
                    if let last = lines.last, rect.midY > last.minY, rect.midY < last.maxY {
                        lines[lines.count - 1] = last.union(rect)
                    } else {
                        lines.append(rect)
                    }
                }
                guard let line = lines.first(where: { $0.insetBy(dx: -1, dy: -1).contains(point) }) else { continue }
                reference.sourceRect = line
                return HoveredReference(reference: reference, document: document(of: reference.range, in: text))
            }
        }
        return nil
    }

    private static let cutOffPattern = try! NSRegularExpression(pattern: #"^[.\-–]\w"#)
    /// The rest of a list the reference starts: "Sections 4.1, 4.2 and 4.3 of …".
    private static let listRest = #"(?:\s*(?:,\s*(?:and|or)?|and|or|through|to|[-–])\s*(?:\d|[A-Z]\.\d)[\w.]*(?:\s?\(\w{1,4}\))*)*"#
    private static let listPattern = try! NSRegularExpression(pattern: "^" + listRest)
    private static let citedAfterPattern = try! NSRegularExpression(pattern: #"^\s*,?\s*(?:(?:of|in|from|to)\s+)?\[([^\[\]]{1,60})\]"#)
    private static let citedBeforePattern = try! NSRegularExpression(pattern: #"\[([^\[\]]{1,60})\]\s*,?\s*$"#)
    private static let thisPattern = try! NSRegularExpression(pattern: #"^\s*,?\s*(?:of|in|to|under)\s+this\s"#, options: .caseInsensitive)
    /// A standard by its number, before the section: "RFC 9110, Section 5.6.7".
    private static let standardBeforePattern = try! NSRegularExpression(
        pattern: #"\b((?:RFC|ISO|IEC|IEEE|NIST|ETSI|ANSI|ASTM|FIPS|EN|BS|TS|TR|SP)\b[ /A-Za-z]{0,20}\d[\w.:\-]*)\s*,?\s*$"#)

    /// Which document `text` says the reference at `range` is in.
    static func document(of range: NSRange, in text: String) -> HoveredReference.Document {
        let ns = text as NSString
        func capture(_ pattern: NSRegularExpression, in part: NSRange) -> String? {
            guard let match = pattern.firstMatch(in: text, range: part) else { return nil }
            return ns.substring(with: match.range(at: match.numberOfRanges - 1))
        }
        var end = NSMaxRange(range)
        func after() -> NSRange { NSRange(location: end, length: min(160, ns.length - end)) }
        end += listPattern.firstMatch(in: text, range: after())?.range.length ?? 0

        if let tag = capture(citedAfterPattern, in: after()) { return .cited(tag) }
        if thisPattern.firstMatch(in: text, range: after()) != nil { return .this }
        if let name = docHint(in: ns, after: NSRange(location: range.location, length: end - range.location)) { return .named(name) }
        let start = max(0, range.location - 80)
        let before = NSRange(location: start, length: range.location - start)
        if let tag = capture(citedBeforePattern, in: before) { return .cited(tag) }
        if let name = capture(standardBeforePattern, in: before) { return .named(name) }
        return .unsaid
    }
}

extension CrossDocReferenceFinder {
    /// What `headingHitScore` gives "4.2 Payment Terms" in bold, or larger than the text.
    private static let headingScore = 75

    /// Where `hovered`, on `page` of `own`, leads: a heading in `own` or one of `others`. Nil
    /// unless there's no real doubt about it, since nobody asked: a wrong preview is worse than
    /// none, and a right-click still offers the less certain ones.
    static func target(of hovered: HoveredReference, onPage page: Int, of own: PDFViewerViewModel, others: [PDFViewerViewModel]) async -> ReferenceCandidate? {
        // The document is chosen here, by more than its file name, so its name isn't scored again.
        let reference = hovered.reference.withoutDocHint
        func heading(in viewModels: [PDFViewerViewModel]) async -> ReferenceCandidate? {
            guard !viewModels.isEmpty, !Task.isCancelled else { return nil }
            let ranked = await candidates(for: reference, in: viewModels)
            guard let best = ranked.first else { return nil }
            // "Part 2" is as likely part of a title ("ISO 19757, Part 2"), so it isn't "2. Scope".
            if reference.kind == .part, CrossDocReferenceMatcher.leadingLabel(of: CrossDocReferenceMatcher.normalize(best.heading)) == nil { return nil }
            if isConfident(ranked) { return best }
            // Found in the text of a document without outline entries for it: a line that starts
            // with the number, has a title and is set as a heading is sure enough, if it's the
            // only one there. These have a rect; outline entries don't.
            let scores = ranked.filter { $0.viewModel === best.viewModel }.map(\.score)
            let isOnlyHeading = best.target.targetRect != nil && best.score >= headingScore
                && (scores.count < 2 || scores[0] - scores[1] >= CrossDocReferenceMatcher.confidentMargin)
            return isOnlyHeading ? best : nil
        }

        let found: ReferenceCandidate?
        switch hovered.document {
        case .this:
            found = await heading(in: [own])
        case .cited(let tag):
            found = await heading(in: others.filter { isNamed(tag, $0) })
        case .named(let name):
            // Two drafts of it may be open: its own name in it means itself.
            found = await heading(in: isNamed(name, own) ? [own] : others.filter { isNamed(name, $0) })
        case .unsaid:
            if let inOwn = await heading(in: [own]) { found = inOwn } else { found = await heading(in: others) }
        }
        guard let found, !Task.isCancelled else { return nil }
        // The heading itself, or its entry on the page it's on.
        if found.viewModel === own, found.target.targetPage == page {
            guard let point = found.target.targetPoint, let rect = reference.sourceRect, abs(point.y - rect.minY) >= 30 else { return nil }
        }
        return found
    }

    /// Whether `name` ("HTTP", "RFC 9110", "Master Agreement") is the document in `viewModel`, by
    /// its file name, its title or the RFC it is.
    static func isNamed(_ name: String, _ viewModel: PDFViewerViewModel) -> Bool {
        guard let document = viewModel.document else { return false }
        if let number = CrossDocLinkResolver.rfcNumber(fileName: name) {
            return CrossDocLinkResolver.rfcNumber(of: viewModel) == number
        }
        return [viewModel.documentTitle, document.getMetadata().title].contains {
            // Every word of it: "Master Agreement" isn't the "Lease Agreement".
            CrossDocReferenceMatcher.docHintAdjustment(documentTitle: $0, hint: name) >= 20
        }
    }
}

private extension ParsedReference {
    var withoutDocHint: ParsedReference {
        var copy = ParsedReference(kind: kind, label: label, identifier: identifier, quotedTitle: quotedTitle, title: title,
                                   docHint: nil, range: range)
        copy.sourceRect = sourceRect
        return copy
    }
}
