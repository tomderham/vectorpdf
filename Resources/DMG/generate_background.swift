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
    NSGradient(starting: NSColor(srgbRed: 0.45, green: 0.55, blue: 0.68, alpha: 1),
               ending: NSColor(srgbRed: 0.38, green: 0.48, blue: 0.62, alpha: 1))!.draw(in: bounds, angle: -90)

    func draw(_ text: String, size fontSize: CGFloat, weight: NSFont.Weight, top: CGFloat) {
        let string = NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: fontSize, weight: weight), .foregroundColor: NSColor.white,
        ])
        let width = string.size().width
        string.draw(at: NSPoint(x: (size.width - width) / 2, y: size.height - top - string.size().height))
    }
    draw("To install, drag VectorPDF to Applications", size: 24, weight: .semibold, top: 26)
    draw("Then open it from your Applications folder.", size: 14, weight: .regular, top: 60)

    // The arrow between the icons, whose centers are 195 points down (the positions in make_dmg.sh).
    let y = size.height - 195
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 268, y: y + 11))
    arrow.line(to: NSPoint(x: 350, y: y + 11))
    arrow.line(to: NSPoint(x: 350, y: y + 32))
    arrow.line(to: NSPoint(x: 394, y: y))
    arrow.line(to: NSPoint(x: 350, y: y - 32))
    arrow.line(to: NSPoint(x: 350, y: y - 11))
    arrow.line(to: NSPoint(x: 268, y: y - 11))
    arrow.close()
    arrow.lineJoinStyle = .round
    arrow.lineWidth = 6
    NSColor.white.set()
    arrow.fill()
    arrow.stroke()
    return rep
}

let tiff = NSBitmapImageRep.representationOfImageReps(in: [picture(scale: 1), picture(scale: 2)], using: .tiff,
                                                      properties: [.compressionMethod: NSBitmapImageRep.TIFFCompression.lzw.rawValue])!
try tiff.write(to: URL(fileURLWithPath: "background.tiff"))
