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
import ObjectiveC

/// Keeps the windows tests open on the Mac's built-in display, when it has another one too, so
/// they don't cover work on that one. Only in the test process; without a built-in display, or
/// with only that, nothing changes.
@MainActor enum TestWindowPlacement {
    private static var isInstalled = false

    static func install() {
        guard !isInstalled else { return }
        isInstalled = true
        guard NSScreen.screens.count > 1, builtInScreen != nil else { return }
        exchange(object_getClass(NSScreen.self)!, #selector(getter: NSScreen.main), #selector(getter: NSScreen.testMain))
        exchange(NSWindow.self, #selector(NSWindow.makeKeyAndOrderFront(_:)), #selector(NSWindow.test_makeKeyAndOrderFront(_:)))
        exchange(NSWindow.self, #selector(NSWindow.orderFront(_:)), #selector(NSWindow.test_orderFront(_:)))
        exchange(NSWindow.self, #selector(NSWindow.orderFrontRegardless), #selector(NSWindow.test_orderFrontRegardless))
        exchange(NSWindow.self, #selector(NSWindow.order(_:relativeTo:)), #selector(NSWindow.test_order(_:relativeTo:)))
    }

    nonisolated static var builtInScreen: NSScreen? {
        NSScreen.screens.first { screen in
            (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID).map { CGDisplayIsBuiltin($0) != 0 } ?? false
        }
    }

    private static func exchange(_ type: AnyClass, _ original: Selector, _ replacement: Selector) {
        guard let a = class_getInstanceMethod(type, original), let b = class_getInstanceMethod(type, replacement) else { return }
        method_exchangeImplementations(a, b)
    }

    /// Moves `window` to the built-in display, as near to where it was on its own as fits. One that's
    /// off every screen, on purpose, is left there.
    static func bring(_ window: NSWindow) {
        guard let target = builtInScreen?.visibleFrame,
              let current = NSScreen.screens.max(by: { area($0.frame, window.frame) < area($1.frame, window.frame) }),
              area(current.frame, window.frame) > 0, !target.contains(window.frame.origin) else { return }
        let from = current.visibleFrame, size = window.frame.size
        let x = target.minX + min(max(0, window.frame.minX - from.minX), max(0, target.width - size.width))
        let y = target.minY + min(max(0, window.frame.minY - from.minY), max(0, target.height - size.height))
        window.setFrameOrigin(NSPoint(x: x, y: y))
    }

    private static func area(_ a: NSRect, _ b: NSRect) -> CGFloat {
        let both = a.intersection(b)
        return both.isNull ? 0 : both.width * both.height
    }
}

// Exchanged with the originals, so each calls the original by its own name.
private extension NSScreen {
    @objc class var testMain: NSScreen? { TestWindowPlacement.builtInScreen }
}

private extension NSWindow {
    @objc func test_makeKeyAndOrderFront(_ sender: Any?) {
        TestWindowPlacement.bring(self)
        test_makeKeyAndOrderFront(sender)
    }

    @objc func test_orderFront(_ sender: Any?) {
        TestWindowPlacement.bring(self)
        test_orderFront(sender)
    }

    @objc func test_orderFrontRegardless() {
        TestWindowPlacement.bring(self)
        test_orderFrontRegardless()
    }

    @objc func test_order(_ place: NSWindow.OrderingMode, relativeTo other: Int) {
        if place != .out { TestWindowPlacement.bring(self) }
        test_order(place, relativeTo: other)
    }
}
