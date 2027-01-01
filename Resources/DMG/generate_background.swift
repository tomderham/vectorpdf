// Draws background.tiff, the picture behind the icons in the DMG's window (Scripts/make_dmg.sh), at
// 1x and 2x. Run it from this folder: swift generate_background.swift
//
// Finder draws the icons' names in black or white, depending on the Mac's appearance, so the
// picture is of a middling brightness that either can be read on. Everything is in the top 300 points:
// Finder's tab and path bars, for those who show them, cover the rest.
import AppKit

let size = NSSize(width: 660, height: 400)

func picture(scale: CGFloat) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let bounds = NSRect(origin: .zero, size: size)
    NSGradient(starting: NSColor(srgbRed: 0.42, green: 0.55, blue: 0.74, alpha: 1),
               ending: NSColor(srgbRed: 0.36, green: 0.46, blue: 0.64, alpha: 1))!.draw(in: bounds, angle: -90)

    func text(_ text: String, size fontSize: CGFloat, weight: NSFont.Weight) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: fontSize, weight: weight), .foregroundColor: NSColor.white])
    }
    // The steps, each after its number in a circle, one under the other.
    let steps = [("1", text("Drag VectorPDF onto the Applications folder", size: 21, weight: .semibold), CGFloat(38)),
                 ("2", text("Open it from Applications, not from this window", size: 14, weight: .regular), 72)]
    let left = (size.width - steps[0].1.size().width - 34) / 2
    for (number, step, middle) in steps {
        let y = size.height - middle
        let circle = NSRect(x: left, y: y - 11, width: 22, height: 22)
        NSColor.white.setFill()
        NSBezierPath(ovalIn: circle).fill()
        let digit = NSAttributedString(string: number, attributes: [
            .font: NSFont.systemFont(ofSize: 14, weight: .bold), .foregroundColor: NSColor(srgbRed: 0.30, green: 0.42, blue: 0.62, alpha: 1),
        ])
        digit.draw(at: NSPoint(x: circle.midX - digit.size().width / 2, y: circle.midY - digit.size().height / 2))
        step.draw(at: NSPoint(x: left + 34, y: y - step.size().height / 2))
    }

    // The icons' centers are 195 points down (the positions in make_dmg.sh): the app's at 170 across
    // and Applications at 490, which is drawn as the place to drop it.
    let y = size.height - 195
    let target = NSBezierPath(roundedRect: NSRect(x: 490 - 92, y: y - 104, width: 184, height: 190), xRadius: 24, yRadius: 24)
    NSColor.white.withAlphaComponent(0.16).setFill()
    target.fill()
    target.lineWidth = 3
    target.setLineDash([11, 8], count: 2, phase: 0)
    target.lineCapStyle = .round
    NSColor.white.setStroke()
    target.stroke()

    // An arrow from the app into the target, fading in from the app.
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 246, y: y + 11))
    arrow.line(to: NSPoint(x: 342, y: y + 11))
    arrow.line(to: NSPoint(x: 342, y: y + 32))
    arrow.line(to: NSPoint(x: 383, y: y))
    arrow.line(to: NSPoint(x: 342, y: y - 32))
    arrow.line(to: NSPoint(x: 342, y: y - 11))
    arrow.line(to: NSPoint(x: 246, y: y - 11))
    arrow.close()
    NSGradient(colors: [NSColor.white.withAlphaComponent(0.05), .white, .white], atLocations: [0, 0.6, 1], colorSpace: .sRGB)!.draw(in: arrow, angle: 0)
    return rep
}

let tiff = NSBitmapImageRep.representationOfImageReps(in: [picture(scale: 1), picture(scale: 2)], using: .tiff,
                                                      properties: [.compressionMethod: NSBitmapImageRep.TIFFCompression.lzw.rawValue])!
try tiff.write(to: URL(fileURLWithPath: "background.tiff"))
