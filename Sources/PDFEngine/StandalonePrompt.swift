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

/// A message or question that comes up by itself, such as the updater's or what a crash left unsaved,
/// in an alert that's an ordinary window rather than a modal one, so it doesn't stop anything: a modal alert opened from a task holds up every other task and block on the main queue
/// until it's answered, so documents stop loading, and all the app's windows ignore clicks, which
/// looks like a hang when the alert is on another display or behind a full-screen window.
@MainActor
final class StandalonePrompt: NSObject, NSWindowDelegate {
    /// The one on screen or about to be, then those waiting for it to be answered.
    private static var queue: [StandalonePrompt] = []
    static var current: StandalonePrompt? { queue.first }

    let alert: NSAlert
    private let escapeButton: Int
    private let onAnswer: (Int) -> Void

    private init(alert: NSAlert, escapeButton: Int, onAnswer: @escaping (Int) -> Void) {
        self.alert = alert
        self.escapeButton = escapeButton
        self.onAnswer = onAnswer
    }

    /// Shows a message with `buttons`, the first the default, and calls `onAnswer` with the index of
    /// the one clicked. Escape is `escapeButton`, by default the last; `destructiveButton` is marked as
    /// one that loses something. After any shown before it is answered.
    @discardableResult
    static func show(_ title: String, message: String, style: NSAlert.Style = .informational, buttons: [String] = ["OK"], escapeButton: Int? = nil, destructiveButton: Int? = nil,
                     onAnswer: @escaping (Int) -> Void = { _ in }) -> StandalonePrompt {
        let alert = NSAlert()
        alert.alertStyle = style
        alert.messageText = title
        alert.informativeText = message
        for button in buttons { alert.addButton(withTitle: button) }
        if let destructiveButton { alert.buttons[destructiveButton].hasDestructiveAction = true }
        let prompt = StandalonePrompt(alert: alert, escapeButton: escapeButton ?? buttons.count - 1, onAnswer: onAnswer)
        queue.append(prompt)
        if queue.count == 1 { prompt.openSoon() }
        return prompt
    }

    /// Whether it's still to be answered.
    var isWaiting: Bool { Self.queue.contains { $0 === self } }

    func bringToFront() {
        if alert.window.isVisible { alert.window.makeKeyAndOrderFront(nil) }
    }

    private func openSoon() {
        isOpening = true
        // In the run loop's default mode, so after any modal dialog that's open (saving, printing),
        // which this couldn't be clicked behind.
        RunLoop.main.perform(inModes: [.default]) {
            MainActor.assumeIsolated { self.open() }
        }
    }

    private var isOpening = false

    /// After one before it was answered, whose answer may have shown another.
    private func openSoonUnlessOpen() {
        if !isOpening { openSoon() }
    }

    private func open() {
        for (index, button) in alert.buttons.enumerated() {
            button.tag = index
            button.target = self
            button.action = #selector(clicked)
        }
        if alert.buttons.count > 1 { alert.buttons[escapeButton].keyEquivalent = "\u{1b}" }
        alert.layout()
        let window = alert.window
        window.delegate = self
        // Above Settings, which floats, and on the space being used, even over a full-screen window.
        window.level = .floating
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.center()
        window.makeKeyAndOrderFront(nil)
    }

    @objc private func clicked(_ sender: NSButton) {
        answer(sender.tag)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        answer(escapeButton)
        return false
    }

    private func answer(_ index: Int) {
        guard Self.current === self else { return }
        Self.queue.removeFirst()
        alert.window.delegate = nil
        alert.window.orderOut(nil)
        onAnswer(index)
        Self.current?.openSoonUnlessOpen()
    }
}
