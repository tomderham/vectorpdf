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

/// One of the files made by splitting a document at its outline's top entries.
public struct SplitSection: Equatable, Sendable {
    public let title: String
    public let pages: [Int]

    /// What the pages before the first section are called, such as a cover and table of contents.
    static let frontMatterTitle = "Front Matter"

    /// The sections of a document of `pageCount` pages, in page order. A page that a section
    /// starts partway down goes to that section and the one before it, so neither loses text;
    /// `hasContentBefore` tells whether an entry's start page holds any of what comes before it.
    static func sections(outline: [PDFOutlineNode], pageCount: Int,
                         hasContentBefore: (_ page: Int, _ y: CGFloat?, _ title: String) -> Bool) -> [SplitSection] {
        var starts: [(order: Int, title: String, page: Int, y: CGFloat?)] = []
        for (order, node) in outline.enumerated() {
            guard let place = firstPlace(in: node), (0..<pageCount).contains(place.page) else { continue }
            starts.append((order, node.title, place.page, place.y))
        }
        starts.sort { a, b in
            if a.page != b.page { return a.page < b.page }
            let aY = a.y ?? -.infinity, bY = b.y ?? -.infinity
            return aY != bY ? aY < bY : a.order < b.order
        }
        guard let first = starts.first else { return [] }

        // The page after the last one belonging to whatever comes before `start`.
        func end(before start: (order: Int, title: String, page: Int, y: CGFloat?)) -> Int {
            hasContentBefore(start.page, start.y, start.title) ? start.page + 1 : start.page
        }

        var result: [SplitSection] = []
        if first.page > 0 {
            result.append(SplitSection(title: frontMatterTitle, pages: Array(0..<end(before: first))))
        }
        for (index, start) in starts.enumerated() {
            var pagesEnd = pageCount
            if index + 1 < starts.count {
                let next = starts[index + 1]
                pagesEnd = next.page == start.page ? start.page + 1 : end(before: next)
            }
            result.append(SplitSection(title: start.title, pages: Array(start.page..<pagesEnd)))
        }
        return result
    }

    /// Where an entry points, or for one that only groups others, the first place they point.
    private static func firstPlace(in node: PDFOutlineNode) -> (page: Int, y: CGFloat?)? {
        if let page = node.targetPage { return (page, node.targetY) }
        return node.children.compactMap(firstPlace).min { a, b in
            a.page != b.page ? a.page < b.page : (a.y ?? -.infinity) < (b.y ?? -.infinity)
        }
    }

    /// `title` made safe to be part of a file name, and short enough to leave room for the rest.
    static func fileNamePart(for title: String) -> String {
        let unsafe = CharacterSet(charactersIn: "/:\\").union(.controlCharacters)
        var name = title
            .components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
            .components(separatedBy: unsafe).joined(separator: "-")
        while name.utf8.count > 120 { name.removeLast() }
        name = name.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "Untitled" : name
    }

    /// `names` (without extensions) with a number added to any that repeats an earlier one, so
    /// one file doesn't overwrite another. Case is ignored, as it is by most Mac disks.
    static func uniqueNames(_ names: [String]) -> [String] {
        var used = Set<String>()
        return names.map { name in
            var candidate = name
            var number = 2
            while !used.insert(candidate.lowercased()).inserted {
                candidate = "\(name) \(number)"
                number += 1
            }
            return candidate
        }
    }
}

extension PDFDocumentCore {
    /// The files that splitting at the top entries of `outline` makes. Reads the text of the pages
    /// sections start on, so call it off the main thread.
    func splitSections(outline: [PDFOutlineNode]) -> [SplitSection] {
        var cache: [Int: StructuredPage] = [:]
        func structuredPage(_ index: Int) -> StructuredPage? {
            guard (0..<pageCount).contains(index) else { return nil }
            if let page = cache[index] { return page }
            // Only pages near the current section are asked for again.
            if cache.count > 16 { cache.removeAll() }
            let page = loadStructuredPage(for: index)
            cache[index] = page
            return page
        }
        return SplitSection.sections(outline: outline, pageCount: pageCount) { index, y, title in
            guard let page = structuredPage(index) else { return false }
            return SectionStart(page: page, y: y, title: title).hasContentBefore { offset in
                structuredPage(index + offset)
            }
        }
    }
}

/// The place on a page where a section starts.
private struct SectionStart {
    private let page: StructuredPage
    private let lines: [TextLine]
    private let heading: TextLine?
    /// Text whose middle is above this comes before the section; nil if the entry names only its
    /// page and its heading isn't found there.
    private let top: CGFloat?

    init(page: StructuredPage, y: CGFloat?, title: String) {
        self.page = page
        lines = Self.textLines(of: page)
        let wanted = Self.normalized(title)
        if let y {
            // An entry can point a little above its heading, or at the heading's baseline.
            heading = lines
                .filter { $0.bbox.maxY > y - OutlineSections.headingAllowance && $0.bbox.minY < y + 60 }
                .filter { line in
                    let text = Self.normalized(line.text)
                    return !wanted.isEmpty && text.count >= 3 && (text.contains(wanted) || wanted.contains(text))
                }
                .min { abs($0.bbox.midY - y) < abs($1.bbox.midY - y) }
            top = min(y - OutlineSections.headingAllowance, heading?.bbox.minY ?? .infinity)
        } else {
            // The largest, as a running header can repeat the title.
            heading = lines
                .filter { !wanted.isEmpty && Self.normalized($0.text).hasSuffix(wanted) }
                .max { $0.bbox.height < $1.bbox.height }
            top = heading?.bbox.minY
        }
    }

    /// Whether the page holds any of the section before. Running headers don't count.
    func hasContentBefore(neighbor: (Int) -> StructuredPage?) -> Bool {
        guard let top else { return false }
        let bounds = page.bounds
        let headerEnd = bounds.minY + min(54, bounds.height * 0.08)

        // A scan without text can't be read, so go by how far down the section starts.
        if !page.hasText { return top > bounds.minY + bounds.height * 0.15 }

        if page.blocks.contains(where: { $0.type == .image && $0.bbox.maxY <= top + 1 && $0.bbox.maxY > headerEnd }) {
            return true
        }
        let above = lines.filter { $0.bbox.midY < top && $0.bbox.maxY > headerEnd }
        if !above.isEmpty {
            // Headers set lower than that are known by coming back on nearby pages; two pages
            // away as well, for left and right pages with different ones.
            let headerZone = bounds.minY + bounds.height * 0.15
            var repeated: Set<String>?
            for line in above {
                guard line.bbox.maxY <= headerZone else { return true }
                if PDFDocumentExporter.isPageNumberText(line.text) { continue }
                if repeated == nil {
                    repeated = Set([-2, -1, 1, 2].compactMap(neighbor).flatMap { other in
                        Self.textLines(of: other)
                            .filter { $0.bbox.maxY <= other.bounds.minY + other.bounds.height * 0.15 }
                            .map { Self.maskingNumbers($0.text) }
                    })
                }
                if repeated?.contains(Self.maskingNumbers(line.text)) != true { return true }
            }
        }

        // A heading at the top of the right-hand column has the section before to its left.
        guard let heading else { return false }
        return lines.contains {
            $0.bbox.maxX <= heading.bbox.minX && $0.bbox.width >= bounds.width * 0.25 && $0.bbox.maxY > headerEnd
                && $0.bbox.maxY < bounds.maxY - bounds.height * 0.08
        }
    }

    private static func textLines(of page: StructuredPage) -> [TextLine] {
        page.blocks.filter { $0.type == .text }.flatMap(\.lines)
            .filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    private static func normalized(_ text: String) -> String {
        String(text.lowercased().filter { $0.isLetter || $0.isNumber })
    }

    private static func maskingNumbers(_ text: String) -> String {
        text.lowercased()
            .replacingOccurrences(of: #"\d+"#, with: "#", options: .regularExpression)
            .filter { !$0.isWhitespace }
    }
}
