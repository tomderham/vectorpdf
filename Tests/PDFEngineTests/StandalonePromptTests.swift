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

/// Dialogs that come up by themselves, the updater's and what a crash left, don't stop the rest of the app.
@MainActor private final class Seen {
    var answers: [Int] = []
    var wasShownOverDialog = true
}

@MainActor @Suite(.serialized) struct StandalonePromptTests {
    private func eventually(_ condition: () -> Bool) async throws -> Bool {
        for _ in 0..<300 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
        return condition()
    }

    @Test(.showsWindows) func theAppGoesOnWhileAnUpdateIsOffered() async throws {
        _ = NSApplication.shared
        let release = try JSONDecoder().decode(GitHubRelease.self, from: Data(#"{"tag_name": "v99.0.0", "assets": []}"#.utf8))
        // As when the check finishes: from a task.
        let updater = GitHubUpdater()
        Task { updater.handleUpdateFound(release: release, downloadUrl: nil) }
        #expect(try await eventually { StandalonePrompt.current?.alert.window.isVisible == true })
        let prompt = try #require(StandalonePrompt.current)
        #expect(NSApp.modalWindow == nil)

        // Other work on the main queue runs while it's up.
        var ran = 0
        Task { ran += 1 }
        DispatchQueue.main.async { ran += 1 }
        #expect(try await eventually { ran == 2 })
        #expect(prompt.alert.window.isVisible)

        // Checking again shows the same one.
        updater.checkForUpdates(isManualCheck: true)
        #expect(!updater.isChecking && StandalonePrompt.current === prompt)

        prompt.alert.buttons[1].performClick(nil)
        #expect(StandalonePrompt.current == nil && !prompt.alert.window.isVisible)
        #expect(!updater.isDownloading)
    }

    /// What a crash left: Escape keeps it, and an update found meanwhile waits for the answer.
    @Test(.showsWindows) func recoveryComesBeforeAnUpdateAndEscapeKeepsTheCopies() async throws {
        _ = NSApplication.shared
        let dir = try makeScratchDirectory()
        defer { try? FileManager.default.removeItem(at: dir); AutosaveRecovery.directoryOverride = nil }
        AutosaveRecovery.directoryOverride = dir
        let record = AutosaveRecovery.Record(id: UUID(), originalPath: dir.appendingPathComponent("Plan.pdf").path, title: "Plan.pdf", savedAt: Date())
        try Data("copy".utf8).write(to: AutosaveRecovery.pdfURL(record.id))
        try JSONEncoder().encode(record).write(to: AutosaveRecovery.recordURL(record.id))

        func offer() async throws -> StandalonePrompt {
            DispatchQueue.main.async { AutosaveRecovery.offer(AutosaveRecovery.records()) }
            #expect(try await eventually { StandalonePrompt.current?.alert.window.isVisible == true })
            return try #require(StandalonePrompt.current)
        }
        let recovery = try await offer()
        #expect(NSApp.modalWindow == nil)
        var answers = 0
        let update = StandalonePrompt.show("Update", message: "Test") { _ in answers += 1 }
        try await Task.sleep(for: .milliseconds(50))
        #expect(!update.alert.window.isVisible && StandalonePrompt.current === recovery)

        #expect(recovery.alert.buttons.map(\.keyEquivalent) == ["\r", "\u{1b}", ""])
        recovery.alert.buttons[1].performClick(nil)
        #expect(AutosaveRecovery.records().count == 1)
        #expect(try await eventually { update.alert.window.isVisible })
        update.alert.buttons[0].performClick(nil)
        #expect(answers == 1 && StandalonePrompt.current == nil)

        let again = try await offer()
        again.alert.buttons[2].performClick(nil)
        #expect(AutosaveRecovery.records().isEmpty)
    }

    @Test(.showsWindows) func itWaitsForADialogThatsOpenAndAnswersOnce() async throws {
        _ = NSApplication.shared
        let dialog = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 80), styleMask: [.titled], backing: .buffered, defer: false)
        dialog.isReleasedWhenClosed = false
        let seen = Seen()
        await withCheckedContinuation { continuation in
            RunLoop.main.perform {
                MainActor.assumeIsolated {
                    Task { _ = StandalonePrompt.show("Update", message: "Test", buttons: ["Yes", "No"]) { seen.answers.append($0) } }
                    let timer = Timer(timeInterval: 0.3, repeats: false) { _ in
                        MainActor.assumeIsolated {
                            seen.wasShownOverDialog = StandalonePrompt.current?.alert.window.isVisible ?? true
                            NSApp.stopModal()
                        }
                    }
                    RunLoop.main.add(timer, forMode: .modalPanel)
                    NSApp.runModal(for: dialog)
                    dialog.close()
                    continuation.resume()
                }
            }
        }
        #expect(!seen.wasShownOverDialog)
        #expect(try await eventually { StandalonePrompt.current?.alert.window.isVisible == true })
        let prompt = try #require(StandalonePrompt.current)
        prompt.alert.buttons[0].performClick(nil)
        prompt.alert.buttons[0].performClick(nil)
        #expect(seen.answers == [0])
    }
}
