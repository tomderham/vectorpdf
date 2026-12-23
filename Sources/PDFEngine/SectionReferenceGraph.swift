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

/// One line of a page's text, with where it is on the page (page space, y down), for building a
/// document's section graph.
public struct SectionTextLine: Sendable {
    public let text: String
    public let midY: CGFloat

    public init(text: String, midY: CGFloat) {
        self.text = text
        self.midY = midY
    }
}

/// What a reference in the text names: a section by its number ("9.4.2.1", "B", "17"), or a
/// table or figure by its caption number ("Table 9-123"), which stands for the section holding it.
public enum SectionReferenceKey: Hashable, Sendable {
    case number(String)
    case caption(String)
}

/// A document's sections (its outline entries, as `OutlineSections` divides it) with their size
/// and the references each numbered one makes in its text to other sections, tables and figures.
/// Search ranks sections by relevance with it (see `RelevanceRanker`): a section that the other
/// sections holding the search term refer to counts for more.
///
/// References are read from the text ("see 9.4.2.1", "Clause 17", "Annex E", "Section 3.1",
/// "Table 9-123"), not from link annotations, so documents without links have them too, and an
/// amendment's references to the standard it amends are found. They're kept by what they name and
/// matched to sections only when ranking, since another tab can hold the section named.
public struct DocumentSectionGraph: Sendable {
    public struct Section: Sendable {
        /// The number the outline entry's title starts with, if any.
        public let number: String?
        /// Characters of text in the section, not counting its subsections.
        public let length: Int
        /// What the section's text refers to, with how many times. Only numbered sections make
        /// references: the rest are front matter and lists (Contents, Figures), whose entries
        /// would count as references to every section.
        public let references: [SectionReferenceKey: Int]
        /// What a section in another document has to have too for the two to be combined: the
        /// number, with Part or Chapter if it's one of those (Part 1 isn't clause 1).
        public let combiningKey: String?

        public init(number: String?, length: Int, references: [SectionReferenceKey: Int], combiningKey: String? = nil) {
            self.number = number
            self.length = length
            self.references = references
            self.combiningKey = combiningKey ?? number
        }
    }

    /// By `OutlineSections.Section.index`.
    public let sections: [Section]
    /// Characters of text on each page, for results outside any section.
    public let pageLengths: [Int]
    /// The section each table and figure caption ("Table 9-123") is in.
    public let captions: [String: Int]
    /// The sections each number names, in order.
    public let sectionsByNumber: [String: [Int]]

    public init(sections: [Section], pageLengths: [Int], captions: [String: Int]) {
        self.sections = sections
        self.pageLengths = pageLengths
        self.captions = captions
        var byNumber: [String: [Int]] = [:]
        for (index, section) in sections.enumerated() {
            if let number = section.number { byNumber[number, default: []].append(index) }
        }
        self.sectionsByNumber = byNumber
    }

    /// Builds the graph from every page's lines, in page order, with the document's sections.
    public static func build(outlineSections: OutlineSections, pages: [[SectionTextLine]]) -> DocumentSectionGraph {
        let all = outlineSections.sections
        let numbers = all.map { SectionNumbering.number(inTitle: $0.title) }
        var lengths = Array(repeating: 0, count: all.count)
        var references = Array(repeating: [SectionReferenceKey: Int](), count: all.count)
        var captions: [String: Int] = [:]
        var pageLengths: [Int] = []
        pageLengths.reserveCapacity(pages.count)

        for (pageIndex, lines) in pages.enumerated() {
            var pageLength = 0
            var previousLine = ""
            for line in lines {
                let length = line.text.count + 1
                pageLength += length
                guard let section = outlineSections.section(page: pageIndex, y: line.midY) else {
                    previousLine = line.text
                    continue
                }
                lengths[section.index] += length
                if let number = numbers[section.index] {
                    if let caption = SectionReferences.caption(startingLine: line.text), captions[caption] == nil {
                        captions[caption] = section.index
                    }
                    for key in SectionReferences.references(in: line.text, previousLine: previousLine, ownNumber: number) {
                        references[section.index][key, default: 0] += 1
                    }
                }
                previousLine = line.text
            }
            pageLengths.append(pageLength)
        }
        let sections = all.indices.map {
            Section(number: numbers[$0], length: lengths[$0], references: references[$0],
                    combiningKey: SectionNumbering.combiningKey(forTitle: all[$0].title))
        }
        return DocumentSectionGraph(sections: sections, pageLengths: pageLengths, captions: captions)
    }
}

/// The number an outline entry's title starts with: "9.4.2.1 General" is 9.4.2.1, "Annex B
/// (normative) …" and "Appendix A. Examples" are B and A, "2. Normative references" is 2.
public enum SectionNumbering {
    private static let pattern = try! NSRegularExpression(
        pattern: #"^\s*(?:(Annex|Appendix|Clause|Section|Chapter|Part)\s+)?((?:\d{1,3}|[A-Z]{1,2})(?:\.\d{1,3})*)\.?(?=\s|$|[:—–-])"#)

    public static func number(inTitle title: String) -> String? {
        let ns = title as NSString
        guard let match = pattern.firstMatch(in: title, range: NSRange(location: 0, length: ns.length)) else { return nil }
        let number = ns.substring(with: match.range(at: 2))
        let hasPrefix = match.range(at: 1).location != NSNotFound
        // A lone capital is a word ("A Guide to …") unless it follows Annex or Appendix.
        if number.first?.isLetter == true, !number.contains("."), !hasPrefix { return nil }
        return number
    }

    /// The number, after "Part" or "Chapter" if the title has one of those.
    static func combiningKey(forTitle title: String) -> String? {
        guard let number = number(inTitle: title) else { return nil }
        let kind = ["Part", "Chapter"].first { title.trimmingCharacters(in: .whitespaces).hasPrefix($0) }
        return kind.map { "\($0) \(number)" } ?? number
    }

    /// Whether `number` is `ancestor` or inside it: 9.4.2.1 is inside 9.4 and 9.
    static func isWithin(_ number: String, _ ancestor: String) -> Bool {
        number == ancestor || number.hasPrefix(ancestor + ".")
    }
}

/// Finds references to sections, tables and figures in a line of text.
enum SectionReferences {
    private static let reference = try! NSRegularExpression(
        pattern: #"(?<![\w.\-/])(?:(Clause|Clauses|Subclause|Subclauses|Annex|Appendix|Section|Sections|Chapter|Table|Figure|§)\s*)?((?:\d{1,2}|[A-Z]{1,2})(?:\.\d{1,3}){0,8}(?:-\d{1,4}[a-z]?)?)(?![\w.]*\d)(\s*\()?"#)
    /// A number that's a measurement, not a section: "2.4 GHz", "1.5 dB".
    private static let unit = try! NSRegularExpression(
        pattern: #"^\s*(GHz|MHz|kHz|Hz|Mb/s|Gb/s|dBm|dBi|dB|µs|μs|us|ms|ns|s\b|%|m\b|mm\b|cm\b|km\b|×|V\b|W\b|mW\b)"#)
    /// Words that come before a reference written as a bare two-part number ("see 9.4").
    private static let leadIn = try! NSRegularExpression(
        pattern: #"(?i)(see|in|to|of|and|or|per|under|from|by|with|,|–|—)\s*$"#)
    private static let captionLine = try! NSRegularExpression(
        pattern: #"^\s*(Table|Figure)\s+((?:\d{1,2}|[A-Z]{1,2})-\d{1,4}[a-z]?)\s*[—–-]"#)

    /// "Table 9-123" when the line is that table's or figure's caption.
    static func caption(startingLine line: String) -> String? {
        let ns = line as NSString
        guard let match = captionLine.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return "\(ns.substring(with: match.range(at: 1))) \(ns.substring(with: match.range(at: 2)))"
    }

    /// The references in `line`, in order. `ownNumber` is the section the line is in: its own
    /// heading isn't a reference.
    static func references(in line: String, previousLine: String, ownNumber: String?) -> [SectionReferenceKey] {
        let ns = line as NSString
        var keys: [SectionReferenceKey] = []
        for match in reference.matches(in: line, range: NSRange(location: 0, length: ns.length)) {
            let kindRange = match.range(at: 1)
            let kind = kindRange.location == NSNotFound ? nil : ns.substring(with: kindRange)
            let number = ns.substring(with: match.range(at: 2))
            let hasParen = match.range(at: 3).location != NSNotFound
            let isDashed = number.contains("-")

            switch kind {
            case "Table", "Figure":
                if isDashed { keys.append(.caption("\(kind!) \(number)")) }
            case .some:
                if !isDashed { keys.append(.number(number)) }
            case nil:
                guard !isDashed, number.contains("."), !number.hasPrefix("0.") else { continue }
                let after = NSMaxRange(match.range(at: 2))
                let tail = ns.substring(with: NSRange(location: after, length: min(8, ns.length - after)))
                guard unit.firstMatch(in: tail, range: NSRange(location: 0, length: (tail as NSString).length)) == nil else { continue }
                let parts = number.split(separator: ".")
                if parts.count == 2, parts.allSatisfy({ $0.allSatisfy(\.isNumber) }), !hasParen {
                    // "9.4" alone is as likely a value as a section; take it after a lead-in word.
                    let start = match.range.location
                    var before = ns.substring(with: NSRange(location: max(0, start - 12), length: min(12, start)))
                    // First on its line, indented or not: the word is at the end of the line before.
                    if ns.substring(to: start).allSatisfy(\.isWhitespace) { before = String(previousLine.suffix(12)) }
                    guard leadIn.firstMatch(in: before, range: NSRange(location: 0, length: (before as NSString).length)) != nil else { continue }
                }
                // A section's own heading at the start of the line.
                if number == ownNumber, ns.substring(to: match.range.location).trimmingCharacters(in: .whitespaces).isEmpty { continue }
                keys.append(.number(number))
            }
        }
        return keys
    }
}
