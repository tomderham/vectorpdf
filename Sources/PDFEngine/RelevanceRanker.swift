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

import Foundation

/// Orders the sections holding search results by relevance, across one or more documents.
///
/// A section scores on how densely it holds the results (BM25 over its length), nudged up when the
/// other sections holding results refer to it: personalized PageRank over the documents' section
/// references (`DocumentSectionGraph`), started from the sections with results in proportion to
/// their text score. Tried on 802.11 REVmf with 11bn (7,800 pages): against text alone it brings
/// the main clause for a term ahead of field definitions that mention it as often, and leaves
/// sections that only mention it where they were (FUTURE_FEATURES.md, section 16).
public enum RelevanceRanker {
    /// Where results are, in one document: a section, or a page outside any section.
    public enum Place: Hashable, Sendable, Comparable {
        case section(Int)
        case page(Int)
    }

    /// A document's graph (nil when it has none, e.g. no outline) and how many results each place
    /// in it holds.
    public struct Document: Sendable {
        public let graph: DocumentSectionGraph?
        public let hits: [Place: Int]

        public init(graph: DocumentSectionGraph?, hits: [Place: Int]) {
            self.graph = graph
            self.hits = hits
        }
    }

    /// Places ranked together: one, or with `combiningNumbers` every document's section with the
    /// same number.
    public struct Group: Sendable, Equatable {
        /// (document index, place), in document order.
        public let members: [Member]
        public let score: Double
    }

    public struct Member: Sendable, Hashable {
        public let document: Int
        public let place: Place
    }

    /// How quickly a section's text score stops growing with its results. BM25's usual 1.2 bunches
    /// scores together, letting references reorder sections whose results are far apart in
    /// density; 3 keeps most of the gain from references with few such jumps.
    static let k1 = 3.0
    /// How much a section's length lowers its score (BM25's usual value).
    static let b = 0.75
    /// The walk's chance of going back to a section with results at each step.
    static let restart = 0.2
    /// How much references count against the text score.
    static let referenceWeight = 0.25

    /// The places with results, most relevant first. With `combiningNumbers`, sections with the
    /// same number in different documents are one (a standard and its amendments), and references
    /// in one document count towards sections in another.
    public static func rank(_ documents: [Document], combiningNumbers: Bool) -> [Group] {
        var nodeIndex: [NodeKey: Int] = [:]
        var members: [[Member]] = []
        var lengths: [Double] = []
        var hits: [Double] = []

        func node(_ key: NodeKey) -> Int {
            if let index = nodeIndex[key] { return index }
            nodeIndex[key] = members.count
            members.append([])
            lengths.append(0)
            hits.append(0)
            return members.count - 1
        }
        // Combining is across documents: where one uses a number again (a book numbering each part's
        // chapters from 1), only its first section with it is combined.
        let combined: [[Int: String]] = documents.map { document in
            guard combiningNumbers, let graph = document.graph else { return [:] }
            var used: Set<String> = []
            var keys: [Int: String] = [:]
            for (s, section) in graph.sections.enumerated() {
                if let key = section.combiningKey, used.insert(key).inserted { keys[s] = key }
            }
            return keys
        }
        func key(document: Int, section: Int) -> NodeKey {
            combined[document][section].map { .number($0) } ?? .place(document, .section(section))
        }

        // Every section is a node, results or not, so references can pass through it.
        for (d, document) in documents.enumerated() {
            if let graph = document.graph {
                for (s, section) in graph.sections.enumerated() {
                    let n = node(key(document: d, section: s))
                    members[n].append(Member(document: d, place: .section(s)))
                    lengths[n] += Double(section.length)
                }
            }
            for (place, count) in document.hits where count > 0 {
                let n: Int
                switch place {
                case .section(let s) where document.graph.map({ s < $0.sections.count }) ?? false:
                    n = node(key(document: d, section: s))
                default:
                    n = node(.place(d, place))
                    if members[n].isEmpty {
                        members[n].append(Member(document: d, place: place))
                        if case .page(let p) = place, let pageLengths = document.graph?.pageLengths, p < pageLengths.count {
                            lengths[n] = Double(pageLengths[p])
                        }
                    }
                }
                hits[n] += Double(count)
            }
        }
        let count = members.count
        guard count > 0 else { return [] }

        // References, as weighted edges between nodes.
        var edges: [Int: [Int: Double]] = [:]
        for (d, document) in documents.enumerated() {
            guard let graph = document.graph else { continue }
            for (s, section) in graph.sections.enumerated() where !section.references.isEmpty {
                guard let ownNumber = section.number else { continue }
                let from = nodeIndex[key(document: d, section: s)]!
                for (reference, times) in section.references {
                    guard let (target, targetNumber) = resolve(reference, from: d, in: documents, combiningNumbers: combiningNumbers),
                          let to = nodeIndex[key(document: target.document, section: target.section)], to != from else { continue }
                    // A section's references to its own parents are about where it sits, not what it's about.
                    if let targetNumber, SectionNumbering.isWithin(ownNumber, targetNumber) { continue }
                    edges[from, default: [:]][to, default: 0] += Double(times)
                }
            }
        }

        // Text score: BM25 for one term, without its inverse document frequency, which is the same
        // for every section.
        let hitNodes = (0..<count).filter { hits[$0] > 0 }
        guard !hitNodes.isEmpty else { return [] }
        let measured = lengths.filter { $0 > 0 }
        let averageLength = measured.isEmpty ? 1 : measured.reduce(0, +) / Double(measured.count)
        var text = Array(repeating: 0.0, count: count)
        for n in hitNodes {
            let length = lengths[n] > 0 ? lengths[n] : averageLength
            text[n] = hits[n] * (k1 + 1) / (hits[n] + k1 * (1 - b + b * length / averageLength))
        }

        let pi = personalizedPageRank(nodeCount: count, edges: edges, seeds: hitNodes, weights: text)
        let scale = Double(hitNodes.count)
        let groups = hitNodes.map { n in
            Group(members: members[n].sorted { ($0.document, $0.place) < ($1.document, $1.place) },
                  score: text[n] * (1 + referenceWeight * log1p(pi[n] * scale)))
        }
        return groups.sorted { a, c in
            if a.score != c.score { return a.score > c.score }
            let fa = a.members[0], fc = c.members[0]
            return (fa.document, fa.place) < (fc.document, fc.place)
        }
    }

    private enum NodeKey: Hashable {
        case number(String)
        case place(Int, Place)
    }

    /// The section a reference names, and its number: by number in the referring document, or in
    /// any document when combining; a caption in the referring document first, then the others.
    private static func resolve(_ reference: SectionReferenceKey, from document: Int, in documents: [Document],
                                combiningNumbers: Bool) -> ((document: Int, section: Int), String?)? {
        let order = combiningNumbers ? [document] + documents.indices.filter { $0 != document } : [document]
        for d in order {
            guard let graph = documents[d].graph else { continue }
            switch reference {
            case .number(let number):
                if let section = graph.sectionsByNumber[number]?.first { return ((d, section), number) }
            case .caption(let caption):
                if let section = graph.captions[caption] { return ((d, section), graph.sections[section].number) }
            }
        }
        return nil
    }

    /// Where a walk that follows references, and goes back to a section with results (chosen by
    /// `weights`) one step in five, spends its time. Sections without references send the walk back
    /// too. Each pass is one sweep over the references; it settles in 40–50.
    static func personalizedPageRank(nodeCount: Int, edges: [Int: [Int: Double]], seeds: [Int], weights: [Double],
                                     maxPasses: Int = 100, tolerance: Double = 1e-9) -> [Double] {
        var seed = Array(repeating: 0.0, count: nodeCount)
        let total = seeds.reduce(0) { $0 + weights[$1] }
        guard total > 0 else { return seed }
        for n in seeds { seed[n] = weights[n] / total }

        // Flattened, each source's weights as shares of what it sends.
        var from: [Int] = [], to: [Int] = [], share: [Double] = []
        for (source, targets) in edges {
            let sum = targets.values.reduce(0, +)
            for (target, weight) in targets {
                from.append(source); to.append(target); share.append(weight / sum)
            }
        }

        var pi = seed
        var next = Array(repeating: 0.0, count: nodeCount)
        for _ in 0..<maxPasses {
            for i in 0..<nodeCount { next[i] = 0 }
            var moved = 0.0
            for e in 0..<from.count {
                let amount = (1 - restart) * pi[from[e]] * share[e]
                next[to[e]] += amount
                moved += amount
            }
            // What didn't follow a reference goes back to the sections with results.
            let back = 1 - moved
            var change = 0.0
            for i in 0..<nodeCount {
                next[i] += back * seed[i]
                change += abs(next[i] - pi[i])
            }
            swap(&pi, &next)
            if change < tolerance { break }
        }
        return pi
    }
}
