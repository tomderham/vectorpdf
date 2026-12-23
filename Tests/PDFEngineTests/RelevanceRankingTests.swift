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
import Testing
@testable import PDFEngine

/// Section numbers and references read from text, and ranking sections by relevance with them.
struct SectionReferenceTests {

    @Test func sectionNumbersComeFromTheStartOfOutlineTitles() {
        #expect(SectionNumbering.number(inTitle: "9.4.2.1 General") == "9.4.2.1")
        #expect(SectionNumbering.number(inTitle: "3.1. Members of a Problem Details Object") == "3.1")
        #expect(SectionNumbering.number(inTitle: "2. Normative references") == "2")
        #expect(SectionNumbering.number(inTitle: "Annex B (normative) Protocol Implementation Conformance Statement") == "B")
        #expect(SectionNumbering.number(inTitle: "Annex B") == "B")
        #expect(SectionNumbering.number(inTitle: "Appendix A. JSON Schema") == "A")
        #expect(SectionNumbering.number(inTitle: "B.4.3 IUT configuration") == "B.4.3")
        // Words, not numbers.
        #expect(SectionNumbering.number(inTitle: "A Guide to the Standard") == nil)
        #expect(SectionNumbering.number(inTitle: "Introduction") == nil)
        #expect(SectionNumbering.number(inTitle: "2026 roadmap") == nil)
    }

    @Test func referencesAreReadFromText() {
        func refs(_ line: String, previous: String = "", own: String? = "1") -> [SectionReferenceKey] {
            SectionReferences.references(in: line, previousLine: previous, ownNumber: own)
        }
        #expect(refs("as defined in 9.4.2.1 (General)") == [.number("9.4.2.1")])
        #expect(refs("9.4 applies", previous: "as described in") == [.number("9.4")])
        #expect(refs("    9.4 applies", previous: "as described in ") == [.number("9.4")])
        #expect(refs("    9.4 applies", previous: "a value").isEmpty)
        #expect(refs("(see 11.3.5)") == [.number("11.3.5")])
        #expect(refs("described in Clause 17 and Annex E") == [.number("17"), .number("E")])
        #expect(refs("as given in Section 3.1 and Appendix B.") == [.number("3.1"), .number("B")])
        #expect(refs("listed in Table 9-123 and shown in Figure 10-4a") == [.caption("Table 9-123"), .caption("Figure 10-4a")])
        // Values aren't references.
        #expect(refs("operates in the 2.4 GHz band at 5.9 GHz").isEmpty)
        #expect(refs("a value of 0.013 is below 1.5 here").isEmpty)
        // A bare two-part number counts after a lead-in word, or before a title in brackets.
        #expect(refs("the version is 4.2 today").isEmpty)
        #expect(refs("see 4.2 for details") == [.number("4.2")])
        #expect(refs("4.2 (Registered Problem Types)") == [.number("4.2")])
        #expect(refs("4.2 for details", previous: "this is described in") == [.number("4.2")])
        // A section's own heading isn't a reference to itself.
        #expect(refs("9.4.2.1 General", own: "9.4.2.1").isEmpty)
    }

    @Test func captionsAreFoundAtTheStartOfALine() {
        #expect(SectionReferences.caption(startingLine: "Table 9-123—Element IDs") == "Table 9-123")
        #expect(SectionReferences.caption(startingLine: "Figure 10-4 - Example") == "Figure 10-4")
        #expect(SectionReferences.caption(startingLine: "as shown in Table 9-123—") == nil)
    }

    /// An outline of numbered sections, one per page, and the graph built from lines on them.
    private func graph(_ titles: [String], pages: [[String]]) -> (OutlineSections, DocumentSectionGraph) {
        let outline = titles.enumerated().map { PDFOutlineNode(title: $0.element, targetPage: $0.offset, targetY: 10) }
        let sections = OutlineSections(outline: outline)
        let lines = pages.map { page in page.enumerated().map { SectionTextLine(text: $0.element, midY: 20 + CGFloat($0.offset) * 12) } }
        return (sections, DocumentSectionGraph.build(outlineSections: sections, pages: lines))
    }

    @Test func theGraphCountsEachSectionsReferencesAndCaptions() {
        let (_, g) = graph(["Contents", "1 Scope", "2 Frames", "3 Procedures"], pages: [
            ["1 Scope ........ 3", "2 Frames ........ 4"],
            ["1 Scope", "This standard covers frames (see 2) and procedures in 3.1 (Setup)."],
            ["2 Frames", "Table 2-1—Frame types", "The fields are listed in Table 2-1."],
            ["3 Procedures", "Frames are described in Clause 2; see Clause 2 and Table 2-1."],
        ])
        #expect(g.sections.map(\.number) == [nil, "1", "2", "3"])
        // Contents has no number, so its entries aren't references.
        #expect(g.sections[0].references.isEmpty)
        #expect(g.sections[1].references[.number("3.1")] == 1)
        #expect(g.sections[3].references[.number("2")] == 2)
        #expect(g.sections[3].references[.caption("Table 2-1")] == 1)
        #expect(g.captions["Table 2-1"] == 2)
        #expect(g.sectionsByNumber["2"] == [2])
        #expect(g.sections.allSatisfy { $0.length > 0 })
        #expect(g.pageLengths.count == 4)
    }

    // MARK: Ranking

    /// Sections of equal length numbered 1…n, with the given references.
    private func document(_ count: Int, length: Int = 1000, references: [Int: [SectionReferenceKey: Int]] = [:], captions: [String: Int] = [:], numbers: [String]? = nil) -> DocumentSectionGraph {
        let numbers = numbers ?? (1...count).map(String.init)
        let sections = (0..<count).map { DocumentSectionGraph.Section(number: numbers[$0], length: length, references: references[$0] ?? [:]) }
        return DocumentSectionGraph(sections: sections, pageLengths: [], captions: captions)
    }

    @Test func denserSectionsRankFirstWithoutReferences() {
        let doc = RelevanceRanker.Document(graph: document(3), hits: [.section(0): 2, .section(1): 9, .section(2): 4])
        let ranked = RelevanceRanker.rank([doc], combiningNumbers: false)
        #expect(ranked.map(\.members.first!.place) == [.section(1), .section(2), .section(0)])
    }

    @Test func referencesFromSectionsWithResultsLiftASectionAheadOfOneAsDense() {
        // Sections 1 and 2 hold as many results; sections 3–6 also hold some and refer to 2.
        let refs: [Int: [SectionReferenceKey: Int]] = [2: [.number("2"): 3], 3: [.number("2"): 3], 4: [.number("2"): 3], 5: [.number("2"): 3]]
        let doc = RelevanceRanker.Document(graph: document(6, references: refs),
                                           hits: [.section(0): 5, .section(1): 5, .section(2): 1, .section(3): 1, .section(4): 1, .section(5): 1])
        let ranked = RelevanceRanker.rank([doc], combiningNumbers: false)
        #expect(ranked.first?.members.first?.place == .section(1))
    }

    @Test func referencesDontLiftASectionPastOnesFarDenser() {
        // The TDLS case: a much-referenced section with a fifth of the results' density stays below.
        let refs: [Int: [SectionReferenceKey: Int]] = Dictionary(uniqueKeysWithValues: (2..<8).map { ($0, [SectionReferenceKey.number("2"): 5]) })
        let doc = RelevanceRanker.Document(graph: document(8, references: refs),
                                           hits: [.section(0): 50, .section(1): 10].merging((2..<8).map { (.section($0), 1) }) { a, _ in a })
        let ranked = RelevanceRanker.rank([doc], combiningNumbers: false)
        #expect(ranked.first?.members.first?.place == .section(0))
    }

    @Test func referencesToASectionsOwnParentsAreLeftOut() {
        let doc = document(3, references: [2: [.number("1"): 10]], numbers: ["1", "2", "1.1"])
        let ranked = RelevanceRanker.rank([RelevanceRanker.Document(graph: doc, hits: [.section(0): 3, .section(1): 3, .section(2): 1])],
                                          combiningNumbers: false)
        // 1.1 refers only to its parent: no lift, so 1 and 2 tie and stay in document order.
        #expect(ranked.map(\.members.first!.place).prefix(2) == [.section(0), .section(1)])
        #expect(abs(ranked[0].score - ranked[1].score) < 1e-12)
    }

    @Test func combiningMakesSectionsWithTheSameNumberOneAcrossDocuments() {
        let base = document(3, numbers: ["9.4.2.1", "9.4.2.2", "10.1"])
        let amendment = document(2, references: [1: [.number("9.4.2.2"): 2]], numbers: ["9.4.2.1", "37.1"])
        let docs = [RelevanceRanker.Document(graph: base, hits: [.section(0): 3, .section(1): 1]),
                    RelevanceRanker.Document(graph: amendment, hits: [.section(0): 2, .section(1): 1])]

        let separate = RelevanceRanker.rank(docs, combiningNumbers: false)
        #expect(separate.count == 4)
        #expect(separate.allSatisfy { $0.members.count == 1 })

        let combined = RelevanceRanker.rank(docs, combiningNumbers: true)
        #expect(combined.count == 3)
        let merged = combined.first { $0.members.count == 2 }
        #expect(merged?.members == [.init(document: 0, place: .section(0)), .init(document: 1, place: .section(0))])
    }

    /// Combining is across documents: a number used twice in one stays two sections, and a part or
    /// chapter isn't the clause with its number.
    @Test func combiningKeepsOneDocumentsSectionsApart() {
        let book = document(2, numbers: ["1", "1"]), other = document(1, numbers: ["1"])
        let ranked = RelevanceRanker.rank([RelevanceRanker.Document(graph: book, hits: [.section(0): 1, .section(1): 1]),
                                           RelevanceRanker.Document(graph: other, hits: [.section(0): 1])], combiningNumbers: true)
        #expect(ranked.count == 2)
        #expect(ranked.allSatisfy { Set($0.members.map(\.document)).count == $0.members.count })
        #expect(SectionNumbering.combiningKey(forTitle: "Part 1 Basics") == "Part 1")
        #expect(SectionNumbering.combiningKey(forTitle: "Section 1 Scope") == "1")
        #expect(SectionNumbering.combiningKey(forTitle: "1 Scope") == "1")
    }

    @Test func combiningLetsAnAmendmentsReferencesReachTheBase() {
        // 37.1 in the amendment refers to 9.4.2.2, only in the base: with combining it lifts it.
        let base = document(2, numbers: ["9.4.2.1", "9.4.2.2"])
        let amendment = document(4, references: [1: [.number("9.4.2.2"): 4], 2: [.number("9.4.2.2"): 4], 3: [.number("9.4.2.2"): 4]],
                                 numbers: ["37.0", "37.1", "37.2", "37.3"])
        let docs = [RelevanceRanker.Document(graph: base, hits: [.section(0): 4, .section(1): 4]),
                    RelevanceRanker.Document(graph: amendment, hits: [.section(1): 1, .section(2): 1, .section(3): 1])]
        #expect(RelevanceRanker.rank(docs, combiningNumbers: false).first?.members.first == .init(document: 0, place: .section(0)))
        #expect(RelevanceRanker.rank(docs, combiningNumbers: true).first?.members.first == .init(document: 0, place: .section(1)))
    }

    @Test func pagesOutsideSectionsAndDocumentsWithoutGraphsAreRankedByText() {
        let docs = [RelevanceRanker.Document(graph: nil, hits: [.page(4): 1, .page(7): 6]),
                    RelevanceRanker.Document(graph: document(2), hits: [.section(1): 2])]
        let ranked = RelevanceRanker.rank(docs, combiningNumbers: true)
        #expect(ranked.count == 3)
        #expect(ranked.first?.members.first == .init(document: 0, place: .page(7)))
    }

    @Test func pageRankSumsToOneAndFavoursWhatIsReferenced() {
        let pi = RelevanceRanker.personalizedPageRank(nodeCount: 3, edges: [0: [2: 1], 1: [2: 1]], seeds: [0, 1], weights: [1, 1, 0])
        #expect(abs(pi.reduce(0, +) - 1) < 1e-9)
        #expect(pi[2] > pi[0] && pi[2] > pi[1])
    }

    // MARK: A real document

    @MainActor
    @Test func anRFCsGraphHasItsSectionsAndReferences() async throws {
        let vm = PDFViewerViewModel()
        await vm.loadDocument(from: Fixture.url("rfc9457.pdf").path)
        let graph = try #require(await vm.sectionGraph())
        let numbers = Set(graph.sections.compactMap(\.number))
        #expect(numbers.isSuperset(of: ["1", "3.1", "4.2", "A", "B"]))
        // "Section 4.2" and "Appendix B" are referred to in the text.
        let referenced = graph.sections.flatMap(\.references.keys)
        #expect(referenced.contains(.number("4.2")))
        #expect(referenced.contains(.number("B")))
        // Kept for the next search.
        #expect(vm.sectionGraphCache != nil)
    }
}

/// Find in All Tabs: one search of every tab, ranked once all are searched.
@Suite(.serialized)
struct AllTabsSearchTests {

    @MainActor
    private func open(_ name: String) async -> PDFViewerViewModel {
        let vm = PDFViewerViewModel()
        await vm.loadDocument(from: Fixture.url(name).path)
        return vm
    }

    @MainActor
    private func waitUntilDone(_ search: WindowSearch) async {
        for _ in 0..<600 where search.isSearching {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    @MainActor
    @Test func searchesEveryTabRanksTheResultsAndGivesEachTabItsOwn() async throws {
        let rfc = await open("rfc9457.pdf"), lcms = await open("lcms2-tutorial.pdf")
        let search = WindowSearch(members: { [rfc, lcms] })
        search.query = "the"
        search.search(debounce: .zero)
        await waitUntilDone(search)

        #expect(search.isRanked)
        #expect(!search.groups.isEmpty)
        let tabs = Set(search.orderedResults.compactMap { $0.document.viewModel.map(ObjectIdentifier.init) })
        #expect(tabs == [ObjectIdentifier(rfc), ObjectIdentifier(lcms)])
        // Each tab has its own results, to highlight and list.
        #expect(rfc.searchQuery == "the" && !rfc.searchResults.isEmpty)
        #expect(lcms.searchQuery == "the" && !lcms.searchResults.isEmpty)
        let total = rfc.searchResults.count + lcms.searchResults.count
        #expect(search.orderedResults.count == total)

        // Return goes to the first result in the ranked list, then the next.
        search.next()
        let first = search.orderedResults[0]
        #expect(search.activeResultId == first.result.id)
        #expect(first.document.viewModel?.activeSearchMatchId == first.result.id)
        search.next()
        #expect(search.activeIndex == 1)
        search.previous()
        search.previous()
        #expect(search.activeIndex == total - 1)
    }

    @MainActor
    @Test func combiningMergesSectionsWithTheSameNumberAcrossTabs() async throws {
        // The same RFC twice: every numbered section is in both.
        let a = await open("rfc9457.pdf"), b = await open("rfc9457.pdf")
        let search = WindowSearch(members: { [a, b] })
        search.query = "problem type"
        search.search(debounce: .zero)
        await waitUntilDone(search)
        let separate = search.groups.count
        #expect(search.groups.allSatisfy { $0.parts.count == 1 })

        search.combinesSectionNumbers = true
        for _ in 0..<100 where search.groups.count == separate {
            try? await Task.sleep(for: .milliseconds(20))
        }
        #expect(search.groups.count < separate)
        #expect(search.groups.contains { $0.parts.count == 2 })
        // Nothing was searched again: the same results, ranked differently.
        #expect(search.orderedResults.count == a.searchResults.count + b.searchResults.count)
    }

    @MainActor
    @Test func sectionsCanBeSteppedThroughAndClosed() async throws {
        let rfc = await open("rfc9457.pdf"), lcms = await open("lcms2-tutorial.pdf")
        let search = WindowSearch(members: { [rfc, lcms] })
        search.query = "the"
        search.search(debounce: .zero)
        await waitUntilDone(search)
        try #require(search.groups.count > 2)
        func groupOfActive() -> String? { search.activeGroupId }

        // The first time, the section with the current result; then the next, and round.
        search.nextSection()
        #expect(groupOfActive() == search.groups[0].id && search.activeIndex == 0)
        search.nextSection()
        #expect(groupOfActive() == search.groups[1].id)
        #expect(search.orderedResults[search.activeIndex!].result.id == search.groups[1].parts[0].pages[0].matches[0].id)
        search.previousSection()
        search.previousSection()
        #expect(groupOfActive() == search.groups.last?.id)

        // Show Sections Only closes every section; one can be opened; turning it off resets them.
        search.showsSectionsOnly = true
        #expect(search.groups.allSatisfy(search.isCollapsed))
        search.toggle(search.groups[1])
        #expect(!search.isCollapsed(search.groups[1]) && search.isCollapsed(search.groups[0]))
        search.showsSectionsOnly = false
        #expect(!search.groups.contains(where: search.isCollapsed))
        search.toggle(search.groups[0])
        #expect(search.isCollapsed(search.groups[0]))

        // Clicking a section's bar goes to its first result.
        search.goToFirstResult(of: search.groups[2])
        #expect(groupOfActive() == search.groups[2].id)
    }

    @MainActor
    @Test func aDocumentsSearchSectionsCanBeSteppedThroughAndClosed() async throws {
        let rfc = await open("rfc9457.pdf")
        rfc.showSearchResults(await rfc.searchWholeDocument("problem"), for: "problem", options: SearchOptions(), recognizedPages: [])
        let groups = rfc.searchSectionGroups.filter { $0.section != nil }
        try #require(groups.count > 2)

        rfc.nextSearchSection()
        let first = try #require(rfc.activeSearchSectionGroupId)
        rfc.nextSearchSection()
        let second = try #require(rfc.activeSearchSectionGroupId)
        #expect(first != second)
        let all = rfc.searchSectionGroups
        #expect(all.firstIndex { $0.id == second } == (all.firstIndex { $0.id == first }! + 1) % all.count)
        #expect(rfc.activeSearchMatchId == all.first { $0.id == second }?.pages.first?.matches.first?.id)
        rfc.previousSearchSection()
        #expect(rfc.activeSearchSectionGroupId == first)

        rfc.showsSearchSectionsOnly = true
        #expect(groups.allSatisfy(rfc.isSearchSectionCollapsed))
        rfc.toggleSearchSection(groups[0])
        #expect(!rfc.isSearchSectionCollapsed(groups[0]) && rfc.isSearchSectionCollapsed(groups[1]))
        rfc.showsSearchSectionsOnly = false
        #expect(!groups.contains(where: rfc.isSearchSectionCollapsed))
    }

    @MainActor
    @Test func aTabComingToTheFrontIsToldWhereTheListWas() async {
        let rfc = await open("rfc9457.pdf")
        let search = WindowSearch(members: { [rfc] })
        let before = search.alignRevision
        search.alignList()
        #expect(search.alignRevision == before)
        search.topVisibleResultId = UUID()
        search.alignList()
        #expect(search.alignRevision == before + 1)
    }

    @MainActor
    @Test func anEmptyQueryClearsTheResults() async {
        let rfc = await open("rfc9457.pdf")
        let search = WindowSearch(members: { [rfc] })
        search.query = "problem"
        search.search(debounce: .zero)
        await waitUntilDone(search)
        #expect(!search.groups.isEmpty)
        search.query = "  "
        search.search(debounce: .zero)
        #expect(search.groups.isEmpty && search.orderedResults.isEmpty && !search.isSearching)
    }

    @Test func tabGroupsSavedBeforeTheOptionDecodeWithItOff() throws {
        let json = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"Specs","documentPaths":["/Users/example/a.pdf"],"dateAdded":0,"dateModified":0}"#
        let group = try JSONDecoder().decode(TabGroup.self, from: Data(json.utf8))
        #expect(group.combinesSectionNumbers == nil && group.searchOnRight == nil)
        var changed = group
        changed.combinesSectionNumbers = true
        changed.searchOnRight = true
        let again = try JSONDecoder().decode(TabGroup.self, from: JSONEncoder().encode(changed))
        #expect(again.combinesSectionNumbers == true && again.searchOnRight == true)
    }
}
