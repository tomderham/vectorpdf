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
import CoreText
import Foundation

/// The made-up documents in the website's pictures: a contract in two versions, a letter with
/// personal details to redact, and a floor plan with layers. The people, companies, addresses and
/// numbers in them are invented (example.com addresses, 555-01xx telephone numbers).
enum SiteSamples {
    // MARK: - Contract

    /// Each clause as it was, and as it is in the revision (nil when it's the same, or, for the
    /// original, when it's new).
    private static let clauses: [(heading: String, original: String?, revised: String?)] = [
        ("Definitions", "In this Agreement, “Goods” means the control units described in Schedule A, “Specification” means the technical specification in Schedule B, and “Delivery Site” means the Buyer’s facility named in Schedule C.", nil),
        ("Supply of Goods", "The Supplier shall supply the Goods in accordance with the Specification and with each purchase order accepted under Clause 3. The Supplier shall not change the design of the Goods without the Buyer’s prior written consent.", nil),
        ("Orders", "The Buyer may order Goods by sending a written purchase order. The Supplier shall accept or reject each order within ten business days of receiving it.",
         "The Buyer may order Goods by sending a written purchase order. The Supplier shall accept or reject each order within five business days of receiving it. An order that is not rejected in that time is accepted."),
        ("Delivery", "The Supplier shall deliver the Goods to the Delivery Site within sixty days of accepting an order. Risk in the Goods passes to the Buyer on delivery.",
         "The Supplier shall deliver the Goods to the Delivery Site within forty-five days of accepting an order. Risk in the Goods passes to the Buyer when the Buyer signs for them."),
        ("Late Delivery", nil, "If the Supplier delivers later than Clause 4 requires, the Buyer may deduct one percent of the price of the late Goods for each full week of delay, up to ten percent."),
        ("Inspection", "The Buyer may inspect the Goods on delivery and may reject any that do not meet the Specification by giving notice within thirty days.", nil),
        ("Price and Payment", "The price of the Goods is set out in Schedule A. The Buyer shall pay each valid invoice within thirty days of receiving it.",
         "The price of the Goods is set out in Schedule A and is fixed for the first two years. The Buyer shall pay each valid invoice within thirty days of receiving it."),
        ("Warranty", "The Supplier warrants that the Goods will meet the Specification for twelve months from delivery, and shall repair or replace any that do not.",
         "The Supplier warrants that the Goods will meet the Specification for twenty-four months from delivery, and shall repair or replace any that do not."),
        ("Confidentiality", "Each party shall keep the other’s confidential information secret, and shall use it only to perform this Agreement.", nil),
        ("Limitation of Liability", "Neither party’s liability under this Agreement shall exceed the total price paid for the Goods in the twelve months before the claim arose.", nil),
        ("Term and Termination", "This Agreement lasts for three years. Either party may end it by giving ninety days’ written notice.",
         "This Agreement lasts for five years. Either party may end it by giving ninety days’ written notice."),
        ("Governing Law", "This Agreement is governed by the law of the place where the Delivery Site is.", nil),
    ]

    static func writeContract(to url: URL, revised: Bool) {
        let text = NSMutableAttributedString()
        text.append(paragraph("Supply Agreement", font: "Times-Bold", size: 24, after: 6))
        text.append(paragraph("between Northgate Instruments Ltd (the Supplier) and Harbour Rail Systems (the Buyer)", font: "Times-Italic", size: 13, after: 18))
        // A new clause takes a letter, as is usual, so the clauses after it keep their numbers.
        var number = 0
        for clause in clauses {
            guard let body = revised ? (clause.revised ?? clause.original) : clause.original else { continue }
            if clause.original != nil { number += 1 }
            let label = clause.original == nil ? "\(number)A" : "\(number)"
            text.append(paragraph("\(label).  \(clause.heading)", font: "Times-Bold", size: 14, after: 4))
            text.append(paragraph(body, font: "Times-Roman", size: 13, after: 13))
        }
        write(text, to: url)
    }

    // MARK: - Letter

    static func writeLetter(to url: URL) {
        let text = NSMutableAttributedString()
        text.append(paragraph("Harbour Rail Systems", font: "Helvetica-Bold", size: 18, after: 2))
        text.append(paragraph("Passenger Claims", font: "Helvetica", size: 12, after: 24))
        let paragraphs = [
            "To: Review Panel\nRe: Claims arising from the platform 4 closure",
            "Three passengers have asked for their claims to be reviewed. Their details are below so that the panel can contact them directly.",
            "Maya Lindqvist first wrote to us in March and can be reached at maya.lindqvist@example.com or on (555) 555-0142. She has asked that we do not telephone before noon.",
            "Tomás Ferreira is represented by his daughter, Inês, at ines.ferreira@example.com. His own address, t.ferreira@example.org, is checked less often. Their shared telephone number is (555) 555-0117.",
            "Samuel Okoro prefers email, at s.okoro@example.net, and asks for copies to be sent to claims@example.com so that his file stays complete.",
            "Please send your findings to panel@example.com. This letter will be published with the panel’s report once personal details have been removed.",
        ]
        for body in paragraphs { text.append(paragraph(body, font: "Helvetica", size: 13, after: 14)) }
        write(text, to: url)
    }

    // MARK: - Floor plan

    /// Page points per metre, at 1:50.
    static let planScale: CGFloat = 2834.64567 / 50
    /// A point of the plan, in metres from its top-left corner, on the page (y down).
    static func plan(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: 80 + x * planScale, y: 66 + y * planScale) }
    /// Where the plan's outlets are, in metres.
    static let outlets: [CGPoint] = [
        CGPoint(x: 1.6, y: 0.32), CGPoint(x: 4.6, y: 0.32), CGPoint(x: 7.9, y: 0.32), CGPoint(x: 0.32, y: 3.4),
        CGPoint(x: 9.7, y: 2.2), CGPoint(x: 2.6, y: 6.75), CGPoint(x: 7.2, y: 6.75),
    ]

    /// An A3 sheet at 1:50 with four layers, written as PDF directly: Core Graphics can't make layers.
    /// `revised` moves the wall between the meeting rooms and changes some furniture. `shift` moves
    /// everything on the sheet, as plotting it again can, by points across and up; without `text`,
    /// it's lines only, as many drawings are. `letter` is the revision's, if not C or D.
    static func writePlan(to url: URL, revised: Bool = false, shift: CGVector = .zero, text: Bool = true, letter: String? = nil, level: Int = 2) throws {
        let height: CGFloat = 842
        func at(_ x: CGFloat, _ y: CGFloat) -> String { let p = plan(x, y); return String(format: "%.2f %.2f", p.x, height - p.y) }
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ op: String) -> String {
            let p = plan(x, y)
            return String(format: "%.2f %.2f %.2f %.2f re %@\n", p.x, height - p.y - h * planScale, w * planScale, h * planScale, op)
        }
        func line(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat) -> String { "\(at(x1, y1)) m \(at(x2, y2)) l S\n" }
        func label(_ s: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat = 11, font: String = "F1") -> String {
            guard text else { return "" }
            let width = NSAttributedString(string: s, attributes: [.font: NSFont(name: font == "F1" ? "Helvetica" : "Helvetica-Bold", size: size)!]).size().width
            let p = plan(x, y)
            return String(format: "BT /%@ %.1f Tf %.2f %.2f Td (%@) Tj ET\n", font, size, p.x - width / 2, height - p.y, s)
        }
        /// A door leaf and its swing: hinged at (x, y), open along `leaf`, closed along `closed`.
        func door(_ x: CGFloat, _ y: CGFloat, leaf: CGVector, closed: CGVector) -> String {
            let k: CGFloat = 0.5523
            let a = CGPoint(x: x + leaf.dx, y: y + leaf.dy), b = CGPoint(x: x + closed.dx, y: y + closed.dy)
            return "0.9 w " + line(x, y, a.x, a.y) + "0.4 w \(at(a.x, a.y)) m \(at(a.x + closed.dx * k, a.y + closed.dy * k)) \(at(b.x + leaf.dx * k, b.y + leaf.dy * k)) \(at(b.x, b.y)) c S\n"
        }

        let meetingWall: CGFloat = revised ? 14.5 : 14
        var walls = "0.16 g\n"
        walls += box(0, 0, 18, 0.25, "f") + box(0, 11.25, 18, 0.25, "f") + box(0, 0, 0.25, 11.5, "f") + box(17.75, 0, 0.25, 11.5, "f")
        walls += box(10, 0, 0.12, 4.5, "f") + box(meetingWall, 0, 0.12, 4.5, "f") + box(10, 4.5, 8, 0.12, "f")
        walls += box(0, 7, 11, 0.12, "f") + box(5, 7, 0.12, 4.5, "f") + box(8, 7, 0.12, 4.5, "f") + box(11, 7, 0.12, 4.5, "f")
        // Openings for doors and windows, cut out of the walls.
        walls += "1 g\n"
        let doors: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [(12.7, 4.5, 0.9, 0.12), (revised ? 15 : 14.5, 4.5, 0.9, 0.12), (3.7, 7, 0.9, 0.12), (5.6, 7, 0.9, 0.12), (9.6, 7, 0.9, 0.12), (17.75, 5.3, 0.25, 1.2)]
        for d in doors { walls += box(d.0, d.1, d.2, d.3, "f") }
        let windows: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [(2, 0, 2.2, 0.25), (6, 0, 2.2, 0.25), (11, 0, 2, 0.25), (15, 0, 2, 0.25), (0, 1.6, 0.25, 1.5), (0, 4.4, 0.25, 1.5), (1.4, 11.25, 2.2, 0.25), (12.6, 11.25, 3.6, 0.25)]
        for w in windows {
            walls += box(w.0, w.1, w.2, w.3, "f") + "0.16 G 0.6 w\n" + box(w.0, w.1, w.2, w.3, "S")
            walls += w.2 > w.3 ? line(w.0, w.1 + w.3 / 2, w.0 + w.2, w.1 + w.3 / 2) : line(w.0 + w.2 / 2, w.1, w.0 + w.2 / 2, w.1 + w.3)
        }
        walls += "0.16 G\n"
        walls += door(12.7, 4.5, leaf: CGVector(dx: 0, dy: -0.9), closed: CGVector(dx: 0.9, dy: 0))
        walls += door(revised ? 15.9 : 15.4, 4.5, leaf: CGVector(dx: 0, dy: -0.9), closed: CGVector(dx: -0.9, dy: 0))
        walls += door(3.7, 7.12, leaf: CGVector(dx: 0, dy: 0.9), closed: CGVector(dx: 0.9, dy: 0))
        walls += door(5.6, 7.12, leaf: CGVector(dx: 0, dy: 0.9), closed: CGVector(dx: 0.9, dy: 0))
        walls += door(10.5, 7.12, leaf: CGVector(dx: 0, dy: 0.9), closed: CGVector(dx: -0.9, dy: 0))
        walls += "0.16 g\n" + label("OPEN OFFICE", 5, 3.65, 13, font: "F2") + label("MEETING 1", 12, 3.4) + label("MEETING 2", revised ? 16.2 : 15.9, 3.4)
        walls += label("KITCHEN", 2.6, 9.4) + label("STORE", 6.6, 9.4) + label("WC", 9.6, 9.4) + label("RECEPTION", 14.4, 8.2, 13, font: "F2")
        walls += "0.16 G 1.2 w 24 24 1143 794 re S\n0.6 w 880 24 287 76 re S 880 62 m 1167 62 l S\n"
        if text { walls += "BT /F2 15 Tf 892 76 Td (Level \(level) Fit-out Plan) Tj ET BT /F1 10 Tf 892 42 Td (Drawing A-20\(level - 1)     Scale 1:50 at A3     Revision \(letter ?? (revised ? "D" : "C"))) Tj ET\n" }

        var furniture = "0.62 G 0.7 w\n"
        for column in 0..<4 {
            for row in 0..<2 {
                let x = 1.0 + CGFloat(column) * 2.2, y = 1.15 + CGFloat(row) * 3.5
                furniture += box(x, y, 1.5, 0.7, "S") + box(x, y + 0.7, 1.5, 0.7, "S")
                furniture += box(x + 0.5, y - 0.45, 0.5, 0.4, "S") + box(x + 0.5, y + 1.45, 0.5, 0.4, "S")
            }
        }
        for x: CGFloat in [11, revised ? 15.2 : 14.9] {
            furniture += box(x, 1.2, 2.1, 1, "S")
            for i in 0..<3 { furniture += box(x + 0.15 + CGFloat(i) * 0.65, 0.7, 0.45, 0.4, "S") + box(x + 0.15 + CGFloat(i) * 0.65, 2.3, 0.45, 0.4, "S") }
        }
        furniture += box(12.4, 9.2, 3.2, 0.8, "S") + box(13.7, 10.1, 0.5, 0.45, "S")
        furniture += box(0.35, 10.6, 4.5, 0.6, "S") + (revised ? "" : box(1.6, 8.2, 1.6, 0.8, "S"))

        var electrical = "0.80 0.33 0 RG 1.1 w\n"
        for o in outlets {
            electrical += box(o.x - 0.1, o.y - 0.1, 0.2, 0.2, "S") + line(o.x - 0.17, o.y - 0.03, o.x + 0.17, o.y - 0.03) + line(o.x - 0.17, o.y + 0.03, o.x + 0.17, o.y + 0.03)
        }

        var plumbing = "0 0.42 0.62 RG 1.1 w\n"
        plumbing += box(8.4, 10.6, 0.5, 0.6, "S") + box(9.3, 10.6, 0.5, 0.6, "S") + box(10.2, 10.7, 0.6, 0.45, "S") + box(3.5, 10.7, 0.7, 0.4, "S")
        plumbing += "[6 3] 0 d " + line(3.85, 11.1, 8.65, 11.1) + "[] 0 d\n"

        let layers = [("Walls and doors", walls), ("Furniture", furniture), ("Electrical", electrical), ("Plumbing", plumbing)]
        let content = String(format: "1 0 0 1 %.3f %.3f cm\n", shift.dx, shift.dy) + layers.enumerated().map { "/OC /L\($0.offset) BDC q\n\($0.element.1)Q EMC\n" }.joined()
        let refs = layers.indices.map { "\($0 + 7) 0 R" }.joined(separator: " ")
        let properties = layers.indices.map { "/L\($0) \($0 + 7) 0 R" }.joined(separator: " ")
        var objects = [
            "<< /Type /Catalog /Pages 2 0 R /OCProperties << /OCGs [\(refs)] /D << /Order [\(refs)] /ON [\(refs)] >> >> >>",
            "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
            "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 1191 842] /Contents 4 0 R /Resources << /Font << /F1 5 0 R /F2 6 0 R >> /Properties << \(properties) >> >> >>",
            "<< /Length \(content.utf8.count) >>\nstream\n\(content)endstream",
            "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
            "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>",
        ]
        objects += layers.map { "<< /Type /OCG /Name (\($0.0)) >>" }
        var pdf = "%PDF-1.7\n", offsets: [Int] = []
        for (i, object) in objects.enumerated() {
            offsets.append(pdf.utf8.count)
            pdf += "\(i + 1) 0 obj\n\(object)\nendobj\n"
        }
        let start = pdf.utf8.count
        pdf += "xref\n0 \(objects.count + 1)\n0000000000 65535 f \n" + offsets.map { String(format: "%010d 00000 n \n", $0) }.joined()
        pdf += "trailer\n<< /Size \(objects.count + 1) /Root 1 0 R >>\nstartxref\n\(start)\n%%EOF\n"
        try Data(pdf.utf8).write(to: url)
    }

    // MARK: - Text

    private static func paragraph(_ string: String, font: String, size: CGFloat, after: CGFloat) -> NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.paragraphSpacing = after
        style.lineSpacing = 3
        return NSAttributedString(string: string + "\n", attributes: [
            .font: NSFont(name: font, size: size)!, .paragraphStyle: style, .foregroundColor: NSColor.black,
        ])
    }

    /// Lays `text` out on Letter pages.
    private static func write(_ text: NSAttributedString, to url: URL) {
        var mediaBox = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let context = CGContext(url as CFURL, mediaBox: &mediaBox, nil) else { fatalError("Can't write \(url.path)") }
        let framesetter = CTFramesetterCreateWithAttributedString(text)
        var start = 0
        while start < text.length {
            context.beginPDFPage(nil)
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: start, length: 0), CGPath(rect: mediaBox.insetBy(dx: 78, dy: 72), transform: nil), nil)
            CTFrameDraw(frame, context)
            context.endPDFPage()
            let drawn = CTFrameGetVisibleStringRange(frame).length
            guard drawn > 0 else { break }
            start += drawn
        }
        context.closePDF()
    }
}
