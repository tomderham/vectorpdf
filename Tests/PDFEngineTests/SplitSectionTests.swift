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
import Testing
@testable import PDFEngine

/// Splitting a document into a file for each of its outline's top entries (`SplitSection`).
struct SplitSectionTests {
    private func pages(_ outline: [PDFOutlineNode], count: Int, sharing: Set<Int> = []) -> [String: [Int]] {
        let sections = SplitSection.sections(outline: outline, pageCount: count) { page, _, _ in sharing.contains(page) }
        return Dictionary(uniqueKeysWithValues: sections.map { ($0.title, $0.pages) })
    }

    /// A PDF whose pages hold the given text at the given places, measured down from the top.
    private func makePDF(at url: URL, pages: [[(text: String, x: CGFloat, y: CGFloat)]]) throws -> PDFDocumentCore {
        var mediaBox = CGRect(x: 0, y: 0, width: 612, height: 792)
        let context = try #require(CGContext(url as CFURL, mediaBox: &mediaBox, nil))
        let saved = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        defer { NSGraphicsContext.current = saved }
        for page in pages {
            context.beginPDFPage(nil)
            for item in page {
                (item.text as NSString).draw(at: NSPoint(x: item.x, y: 792 - item.y - 14),
                                             withAttributes: [.font: NSFont.systemFont(ofSize: 12)])
            }
            context.endPDFPage()
        }
        context.closePDF()
        return try PDFDocumentCore(filePath: url.path)
    }

    @Test func topEntriesDivideThePages() {
        let outline = [
            PDFOutlineNode(title: "One", targetPage: 2, children: [PDFOutlineNode(title: "1.1", targetPage: 3)]),
            // Listed out of page order.
            PDFOutlineNode(title: "Three", targetPage: 7),
            // Only groups others, so it starts where they do.
            PDFOutlineNode(title: "Two", children: [PDFOutlineNode(title: "2.1", targetPage: 5)]),
            PDFOutlineNode(title: "Website", uri: "https://example.com"),
        ]
        #expect(pages(outline, count: 9) == ["Front Matter": [0, 1], "One": [2, 3, 4], "Two": [5, 6], "Three": [7, 8]])
        #expect(pages(outline, count: 9, sharing: [5]) == ["Front Matter": [0, 1], "One": [2, 3, 4, 5], "Two": [5, 6], "Three": [7, 8]])
        #expect(pages([], count: 9).isEmpty)
    }

    @Test func sectionsStartingOnOnePageEachGetIt() {
        let outline = [
            PDFOutlineNode(title: "A", targetPage: 0, targetY: 100),
            PDFOutlineNode(title: "B", targetPage: 0, targetY: 300),
            PDFOutlineNode(title: "C", targetPage: 0, targetY: 500),
        ]
        #expect(pages(outline, count: 3, sharing: [0]) == ["A": [0], "B": [0], "C": [0, 1, 2]])
    }

    @Test func fileNamesAreSafeAndDistinct() {
        #expect(SplitSection.fileNamePart(for: " Input/Output:\n overview ") == "Input-Output- overview")
        #expect(SplitSection.fileNamePart(for: "  ") == "Untitled")
        #expect(SplitSection.fileNamePart(for: String(repeating: "章", count: 200)).utf8.count <= 120)
        #expect(SplitSection.uniqueNames(["Notes", "notes", "Notes 2", "Other"]) == ["Notes", "notes 2", "Notes 2 2", "Other"])
    }

    @Test func aPageIsSharedOnlyWhenTheSectionBeforeIsOnIt() throws {
        let dir = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        // A running header lower than the usual margin, on every page.
        func header(_ page: Int) -> (text: String, x: CGFloat, y: CGFloat) { ("Annual Report \(page)", 72, 70) }
        let column = "Text filling the left-hand column here"
        let doc = try makePDF(at: dir.appendingPathComponent("Report.pdf"), pages: [
            [header(1), ("Introduction", 72, 110), ("Body text", 72, 140)],
            [header(2), ("The introduction ends", 72, 110), ("Methods", 72, 300), ("Body text", 72, 330)],
            [header(3), ("Results", 72, 110), ("Body text", 72, 140)],
            [header(4), (column, 60, 110), (column, 60, 130), ("Discussion", 330, 110), ("Body text", 330, 130)],
        ])
        let outline = [
            PDFOutlineNode(title: "Introduction", targetPage: 0, targetY: 108),
            PDFOutlineNode(title: "Methods", targetPage: 1, targetY: 298),
            PDFOutlineNode(title: "Results", targetPage: 2, targetY: 108),
            PDFOutlineNode(title: "Discussion", targetPage: 3, targetY: 108),
        ]
        let expected = [[0, 1], [1], [2, 3], [3]]
        #expect(doc.splitSections(outline: outline).map(\.pages) == expected)
        // Entries pointing at baselines, or only at pages, divide it the same way.
        let baselines = outline.map { PDFOutlineNode(title: $0.title, targetPage: $0.targetPage, targetY: $0.targetY.map { $0 + 14 }) }
        #expect(doc.splitSections(outline: baselines).map(\.pages) == expected)
        let pagesOnly = outline.map { PDFOutlineNode(title: $0.title, targetPage: $0.targetPage) }
        #expect(doc.splitSections(outline: pagesOnly).map(\.pages) == expected)
    }

    @Test func splittingWritesAFileForEachSection() throws {
        let dir = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("Source.pdf")
        let labels = ["Alpha", "Bravo", "Charlie", "Delta"]
        makeLabelledPDF(at: url, labels: labels)
        let doc = try PDFDocumentCore(filePath: url.path)
        try doc.addOutlineEntry(title: "First", page: 1, y: 0, at: [0])
        try doc.addOutlineEntry(title: "Second", page: 3, y: 0, at: [1])

        let sections = doc.splitSections(outline: doc.outline)
        #expect(sections.map(\.title) == ["Front Matter", "First", "Second"])
        let files = try doc.split(pageRanges: sections.map(\.pages), outputDirectory: dir, fileNames: sections.map { "\($0.title).pdf" })
        let contents = try files.map { try pageLabels(ofFileAt: $0, among: labels) }
        #expect(contents == [["Alpha"], ["Bravo", "Charlie"], ["Delta"]])
    }
}
