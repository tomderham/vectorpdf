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
import AVFoundation
import SwiftUI
import Testing
@testable import PDFEngine

extension Trait where Self == ConditionTrait {
    /// For the website's pictures: they put real windows on screen and need permission to record
    /// it. Run them with `Scripts/make_site_pictures.sh`.
    static var drawsSitePictures: Self {
        .enabled(if: ProcessInfo.processInfo.environment["VECTORPDF_SITE_PICTURES"] != nil,
                 "Draws the website's pictures; run Scripts/make_site_pictures.sh")
    }
}

/// Puts the app's real windows into a state worth showing, and takes pictures of them, in the
/// light and the dark appearance. Only those windows are captured, never the rest of the screen.
@MainActor
final class SitePictureStudio {
    enum Problem: Error { case noRetinaScreen, notOnScreen, noSidebarTab, noLink(String), timedOut(String), badCapture, video }

    let output: URL
    /// Where this scene's documents are, so that nothing is remembered about anyone's own.
    let documents: URL
    private let screen: NSScreen
    private var windows: [NSWindow] = []
    static let scale: CGFloat = 2

    init() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        TestWindowPlacement.install()
        output = URL(fileURLWithPath: ProcessInfo.processInfo.environment["VECTORPDF_SITE_PICTURES"]!)
        documents = try makeScratchDirectory()
        // Pictures are twice the size they're shown at, so they need a Retina display.
        guard let screen = NSScreen.screens.first(where: { $0.backingScaleFactor >= Self.scale }) else { throw Problem.noRetinaScreen }
        self.screen = screen
        ActiveLook.install()
        setAuthor("Priya Shah")
    }

    /// Settings for this process only, whatever this Mac's are; nothing is written.
    func setAuthor(_ name: String) {
        UserDefaults.standard.setVolatileDomain([
            "AppleShowScrollBars": "WhenScrolling",
            PDFViewerViewModel.annotationAuthorDefaultsKey: name,
            WindowSearch.lastSideKey: false,
        ], forName: UserDefaults.argumentDomain)
    }

    func close() {
        ActiveLook.front = nil
        SnapshotWindowManager.shared.closeAll()
        for window in windows {
            let model = viewModel(window)
            model.isDocumentEdited = false
            window.isDocumentEdited = false
            model.clearAllSnapshots()
            window.close()
        }
        try? FileManager.default.removeItem(at: documents)
    }

    // MARK: - Windows

    /// A public document fetched by Scripts/fetch_demo_pdfs.sh, copied for this scene.
    func demo(_ name: String) throws -> URL {
        let source = Fixture.directory.appendingPathComponent("../../docs/demo/pdfs/\(name)").standardizedFileURL
        let copy = documents.appendingPathComponent(name)
        try FileManager.default.copyItem(at: source, to: copy)
        return copy
    }

    func viewModel(_ window: NSWindow) -> PDFViewerViewModel {
        (window.contentViewController as! NSHostingController<PDFViewerMainView>).rootView.viewModel
    }

    /// Opens `urls` as tabs of one window, with the first in front.
    func open(_ urls: [URL], size: NSSize) async throws -> NSWindow {
        let window = DocumentWindowing.makeWindow(for: urls[0])
        place(window, size: size)
        for url in urls.dropFirst() {
            DocumentWindowing.addTab(url: url, to: window)
        }
        windows += window.tabbedWindows ?? [window]
        window.tabGroup?.selectedWindow = window
        ActiveLook.makeFront(window)
        for tab in window.tabbedWindows ?? [window] {
            let model = viewModel(tab)
            try await wait("document to open") { model.document != nil }
        }
        try await showTabBar(window)
        return window
    }

    func adopt(_ window: NSWindow, size: NSSize) async throws {
        windows.append(window)
        place(window, size: size)
        ActiveLook.makeFront(window)
        try await showTabBar(window)
    }

    /// As the app does at launch.
    private func showTabBar(_ window: NSWindow) async throws {
        window.tabbingMode = .preferred
        if window.tabGroup?.isTabBarVisible != true { window.toggleTabBar(nil) }
        TabBarAppearanceHelper.refreshTabs(for: window)
        try await settle()
    }

    private func place(_ window: NSWindow, size: NSSize) {
        let area = screen.visibleFrame
        // In the screen's corner, where the app keeps link previews within the window's edges.
        window.setFrame(NSRect(x: area.maxX - size.width, y: area.minY, width: size.width, height: size.height), display: true)
        window.orderFrontRegardless()
    }

    func canvas(_ window: NSWindow) throws -> PDFCanvasView {
        guard let canvas = viewModel(window).hostScrollView?.documentView as? PDFCanvasView else { throw Problem.notOnScreen }
        return canvas
    }

    /// Scrolls so that `y` on `page` is at the top of the page area, and the page is centred.
    func scroll(_ window: NSWindow, toPage page: Int, y: CGFloat) async throws {
        let model = viewModel(window)
        model.jumpToPage(page)
        try await settle()
        guard let scrollView = model.hostScrollView, let geometry = try canvas(window).pageGeometry(for: page) else { throw Problem.notOnScreen }
        let target = geometry.canvasRect(forPageRect: CGRect(x: 0, y: y, width: 1, height: 1))
        let clip = scrollView.contentView
        let x = max(0, (scrollView.documentView!.frame.width - clip.bounds.width) / 2)
        clip.scroll(to: NSPoint(x: x, y: target.minY - scrollView.contentInsets.top))
        scrollView.reflectScrolledClipView(clip)
        try await settle()
    }

    enum SidebarTab: Int { case outline, search, anchors, document, comments }

    /// Clicks one of the tabs at the top of the sidebar.
    func showSidebar(_ tab: SidebarTab, in window: NSWindow) async throws {
        func controls(_ view: NSView) -> [NSSegmentedControl] {
            ((view as? NSSegmentedControl).map { [$0] } ?? []) + view.subviews.flatMap(controls)
        }
        // A short document opens without it.
        viewModel(window).isSidebarVisible = true
        try await settle(.seconds(1))
        // The Document tab is there only when the document has something for it.
        let hasDocumentTab = !viewModel(window).documentSidebarSections.isEmpty
        let index = tab == .comments && !hasDocumentTab ? tab.rawValue - 1 : tab.rawValue
        guard let control = controls(window.contentView!).first(where: { $0.segmentCount > 2 && !$0.isHiddenOrHasHiddenAncestor }),
              index < control.segmentCount else { throw Problem.noSidebarTab }
        control.selectedSegment = index
        _ = control.sendAction(control.action, to: control.target)
        try await settle()
    }

    func settle(_ duration: Duration = .milliseconds(700)) async throws { try await Task.sleep(for: duration) }

    func wait(_ what: String, until done: () -> Bool) async throws {
        for _ in 0..<600 {
            if done() { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw Problem.timedOut(what)
    }

    /// Runs `body` in the light appearance, then the dark one, where pages are dark too.
    func inEachAppearance(_ body: @MainActor (_ suffix: String) async throws -> Void) async throws {
        // Windows drawn before they looked active are drawn again when the appearance changes.
        NSApp.appearance = NSAppearance(named: .darkAqua)
        try await settle(.milliseconds(300))
        for (name, suffix) in [(NSAppearance.Name.aqua, "light"), (.darkAqua, "dark")] {
            NSApp.appearance = NSAppearance(named: name)
            // Text drawn outside a window's own drawing, such as a preview's caption, uses this one.
            // Its setter is deprecated, and the replacement can't be used around code that waits.
            _ = (NSAppearance.self as AnyObject).perform?(NSSelectorFromString("setCurrentAppearance:"), with: NSApp.appearance)
            if let front = ActiveLook.front { TabBarAppearanceHelper.refreshTabs(for: front) }
            // Long enough for the page indicator to fade, and the pages to be drawn again.
            try await settle(.seconds(3))
            try await body(suffix)
        }
    }

    // MARK: - Pictures

    /// `window`, with `others` (popups, or windows opened from it) where they are over it.
    func picture(of window: NSWindow, with others: [NSWindow] = []) async throws -> CGImage {
        let all = [window] + others
        let bounds = all.dropFirst().reduce(window.frame) { $0.union($1.frame) }
        let context = Self.context(width: bounds.width, height: bounds.height)
        for (index, window) in all.enumerated() {
            let image = try await capture(window)
            context.saveGState()
            if index > 0 {
                context.setShadow(offset: CGSize(width: 0, height: -16), blur: 60, color: NSColor.black.withAlphaComponent(0.45).cgColor)
            }
            let frame = window.frame.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
            context.draw(image, in: frame)
            context.restoreGState()
            // The edge macOS gives dark windows, which is drawn with the shadow left out above.
            if index > 0, window.styleMask.contains(.titled), window.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua {
                context.setStrokeColor(NSColor(white: 1, alpha: 0.25).cgColor)
                context.setLineWidth(1)
                context.addPath(CGPath(roundedRect: frame.insetBy(dx: 0.5, dy: 0.5), cornerWidth: 16, cornerHeight: 16, transform: nil))
                context.strokePath()
            }
        }
        return context.makeImage()!
    }

    /// The system's own tool, since ScreenCaptureKit stalls when several processes ask it for
    /// pictures at once, as they do when the scenes are drawn together.
    private func capture(_ window: NSWindow) async throws -> CGImage {
        let file = documents.appendingPathComponent("capture.png")
        try? FileManager.default.removeItem(at: file)
        let tool = Process()
        tool.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        tool.arguments = ["-x", "-o", "-l\(window.windowNumber)", file.path]
        try tool.run()
        try await wait("screen capture") { !tool.isRunning }
        guard let image = NSBitmapImageRep(data: try Data(contentsOf: file))?.cgImage,
              image.width == Int(window.frame.width * Self.scale) else { throw Problem.badCapture }
        return image
    }

    /// A bitmap measured in points, `scale` pixels to each.
    static func context(width: CGFloat, height: CGFloat) -> CGContext {
        let context = CGContext(data: nil, width: Int(width * scale), height: Int(height * scale), bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.scaleBy(x: scale, y: scale)
        context.interpolationQuality = .high
        return context
    }

    func save(_ image: CGImage, as name: String) throws {
        let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
        try data.write(to: output.appendingPathComponent(name + ".png"))
    }

    // MARK: - Link Peek

    /// Holds Command over the link on `page` whose text starts with `label`, as far as the app
    /// can tell, and returns its preview's window and the link's place on screen.
    func peek(_ window: NSWindow, page: Int, link label: String) async throws -> (panel: NSWindow, link: NSRect) {
        let canvas = try canvas(window), model = viewModel(window)
        try await wait("links") { model.pageLinks[page]?.isEmpty == false }
        guard let link = model.pageLinks[page]?.first(where: { $0.label.hasPrefix(label) || $0.sourceText(in: model).hasPrefix(label) }),
              let rect = link.sourceRect, let geometry = canvas.pageGeometry(for: page) else { throw Problem.noLink(label) }
        canvas.linkPeek.dismiss()
        canvas.linkPeek.request(link, immediate: true, parent: window) { [weak canvas] link in
            link.targetPage >= 0 ? await canvas?.linkPeekContent(for: link) : await canvas?.crossDocLinkPeekContent(for: link)
        }
        try await wait("preview of \(label)") { canvas.linkPeek.isShowing }
        guard let panel = window.childWindows?.last else { throw Problem.notOnScreen }
        // It hides while its app isn't in front, which this one never is.
        panel.hidesOnDeactivate = false
        // Attached, it would be in the window's own picture too.
        window.removeChildWindow(panel)
        panel.orderFrontRegardless()
        try await settle(.milliseconds(400))
        return (panel, window.convertToScreen(canvas.convert(geometry.canvasRect(forPageRect: rect), to: nil)))
    }

    /// Holds Command over the reference `text`, on `page`, which has no link.
    func peekPlainReference(_ window: NSWindow, page: Int, text: String) async throws -> (panel: NSWindow, link: NSRect) {
        let canvas = try canvas(window), model = viewModel(window)
        guard let hit = await model.searchWholeDocument(text).first(where: { $0.pageIndex == page }),
              let geometry = canvas.pageGeometry(for: page) else { throw Problem.noLink(text) }
        let rect = hit.boundingRect
        let middle = CGPoint(x: rect.midX, y: rect.midY)
        guard let (hovered, link) = canvas.plainReference(at: geometry.canvasRect(forPageRect: CGRect(origin: middle, size: .zero)).origin) else { throw Problem.noLink(text) }
        canvas.linkPeek.dismiss()
        canvas.linkPeek.request(link, immediate: true, parent: window) { [weak canvas] in await canvas?.plainReferencePeekContent(for: hovered, link: $0) }
        try await wait("preview of \(text)") { canvas.linkPeek.isShowing }
        guard let panel = window.childWindows?.last else { throw Problem.notOnScreen }
        panel.hidesOnDeactivate = false
        window.removeChildWindow(panel)
        panel.orderFrontRegardless()
        try await settle(.milliseconds(400))
        return (panel, window.convertToScreen(canvas.convert(geometry.canvasRect(forPageRect: rect), to: nil)))
    }
}

private extension SnapshotTarget {
    /// The text the link is on.
    @MainActor func sourceText(in model: PDFViewerViewModel) -> String {
        guard let rect = sourceRect, let page = model.pageStructuredData[sourcePage] ?? model.document?.loadStructuredPage(for: sourcePage) else { return "" }
        return SpatialTextSelector().selectText(on: page, from: CGPoint(x: rect.minX + 1, y: rect.midY), to: CGPoint(x: rect.maxX - 1, y: rect.midY)).text
    }
}

/// Makes a window look as it does when its app is in front, without taking the focus from
/// whatever is: AppKit asks these methods. Only this process is affected.
@MainActor
enum ActiveLook {
    nonisolated(unsafe) static weak var front: NSWindow?
    private static var isInstalled = false

    static func install() {
        guard !isInstalled else { return }
        isInstalled = true
        let isFront: @convention(block) (AnyObject) -> Bool = { $0 === ActiveLook.front }
        for name in ["isKeyWindow", "isMainWindow", "hasKeyAppearance", "hasMainAppearance", "_hasActiveAppearance", "_hasKeyAppearance", "_hasMainAppearance",
                     "_hasActiveControls", "_hasActiveAppearanceIgnoringKeyFocus", "_isKeyWindow"] {
            replace(name, in: NSWindow.self, with: isFront)
        }
        let yes: @convention(block) (AnyObject) -> Bool = { _ in true }
        replace("isActive", in: NSApplication.self, with: yes)
    }

    private static func replace(_ name: String, in type: AnyClass, with block: Any) {
        guard let method = class_getInstanceMethod(type, NSSelectorFromString(name)) else { return }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }

    static func makeFront(_ window: NSWindow) {
        front = window
        let center = NotificationCenter.default
        center.post(name: NSApplication.didBecomeActiveNotification, object: NSApp)
        center.post(name: NSWindow.didBecomeKeyNotification, object: window)
        center.post(name: NSWindow.didBecomeMainNotification, object: window)
        window.contentView?.superview?.needsDisplay = true
    }
}

/// The animation at the top of the website: the pointer moves between references with Command
/// held, and each one's preview appears. Drawn from pictures of the real thing.
struct PeekAnimation {
    struct Stop {
        /// With this link's preview showing.
        let picture: CGImage
        /// Where the pointer is, in points from the picture's bottom-left corner.
        let pointer: CGPoint
    }

    let resting: CGImage
    let start: CGPoint
    let stops: [Stop]
    let isDark: Bool

    private static let fps: Int32 = 30
    private static let moving = 0.8, showing = 1.9, fade = 0.12, ending = 1.2

    var duration: Double { 0.6 + Double(stops.count) * (Self.moving + Self.showing) + Self.ending }

    @MainActor func write(to url: URL) async throws {
        try? FileManager.default.removeItem(at: url)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = true
        let width = resting.width, height = resting.height
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 1_600_000, AVVideoMaxKeyFrameIntervalKey: 300,
                                              AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel],
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
        ])
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? SitePictureStudio.Problem.video }
        writer.startSession(atSourceTime: .zero)
        let frames = Int(duration * Double(Self.fps))
        for frame in 0..<frames {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(2)) }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
            guard let buffer else { throw SitePictureStudio.Problem.video }
            CVPixelBufferLockBaseAddress(buffer, [])
            let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: width, height: height, bitsPerComponent: 8,
                                    bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
            draw(at: Double(frame) / Double(Self.fps), in: context, size: CGSize(width: width, height: height))
            CVPixelBufferUnlockBaseAddress(buffer, [])
            adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: Self.fps))
        }
        input.markAsFinished()
        await writer.finishWriting()
        if writer.status != .completed { throw writer.error ?? SitePictureStudio.Problem.video }
    }

    @MainActor private func draw(at time: Double, in context: CGContext, size: CGSize) {
        // The first and last frames match, so the loop doesn't jump.
        let scale = SitePictureStudio.scale
        var picture = resting, previous = resting, blend = 1.0, pointer = start, overLink = false
        var t = time - 0.6
        let commandHeld = time > 0.35 && time < duration - Self.ending + 0.05
        if t >= 0 {
            var from = start
            for (index, stop) in stops.enumerated() {
                let before = index == 0 ? resting : stops[index - 1].picture
                if t < Self.moving {
                    // The last preview closes as the pointer leaves its link.
                    let p = t / Self.moving, eased = p * p * (3 - 2 * p)
                    pointer = CGPoint(x: from.x + (stop.pointer.x - from.x) * eased, y: from.y + (stop.pointer.y - from.y) * eased)
                    (previous, picture, blend) = (before, resting, min(1, t / Self.fade))
                    overLink = p > 0.97 || (index > 0 && p < 0.03)
                    t = -1
                    break
                }
                t -= Self.moving
                pointer = stop.pointer
                if t < Self.showing {
                    (previous, picture, blend) = (resting, stop.picture, min(1, t / Self.fade))
                    overLink = true
                    t = -1
                    break
                }
                t -= Self.showing
                from = stop.pointer
            }
            if t >= 0, let last = stops.last {
                let p = min(1, max(0, (t - 0.2) / 0.8)), eased = p * p * (3 - 2 * p)
                pointer = CGPoint(x: last.pointer.x + (start.x - last.pointer.x) * eased, y: last.pointer.y + (start.y - last.pointer.y) * eased)
                (previous, picture, blend) = (last.picture, resting, min(1, t / Self.fade))
                overLink = p < 0.03
            }
        }
        let bounds = CGRect(origin: .zero, size: size)
        context.setFillColor(isDark ? .black : .white)
        context.fill(bounds)
        context.draw(previous, in: bounds)
        context.setAlpha(blend)
        context.draw(picture, in: bounds)
        context.setAlpha(1)
        context.scaleBy(x: scale, y: scale)
        drawKey(held: commandHeld, in: context)
        drawPointer(overLink ? .pointingHand : .arrow, at: pointer, in: context)
    }

    @MainActor private func drawPointer(_ cursor: NSCursor, at point: CGPoint, in context: CGContext) {
        let size = cursor.image.size, enlarged: CGFloat = 1.35
        let rect = CGRect(x: point.x - cursor.hotSpot.x * enlarged, y: point.y - (size.height - cursor.hotSpot.y) * enlarged,
                          width: size.width * enlarged, height: size.height * enlarged)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        cursor.image.draw(in: rect)
        NSGraphicsContext.restoreGraphicsState()
    }

    /// The Command key, in the corner, lit while it's held.
    @MainActor private func drawKey(held: Bool, in context: CGContext) {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        let rect = NSRect(x: 24, y: 24, width: 138, height: 44)
        let key = NSBezierPath(roundedRect: rect, xRadius: 11, yRadius: 11)
        (held ? NSColor.systemBlue : NSColor(white: isDark ? 0.28 : 0.88, alpha: 1)).setFill()
        key.fill()
        let color = held || isDark ? NSColor.white : NSColor(white: 0.35, alpha: 1)
        let text = NSAttributedString(string: "⌘ command", attributes: [.font: NSFont.systemFont(ofSize: 18, weight: .medium), .foregroundColor: color])
        let size = text.size()
        text.draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2))
        NSGraphicsContext.restoreGraphicsState()
    }
}
