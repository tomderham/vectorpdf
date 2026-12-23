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

/// What Crop Pages starts with.
public struct PageCropRequest: Identifiable, Equatable, Sendable {
    public let id = UUID()
    /// The page shown in the preview.
    public var page: Int
    /// The pages selected in the sidebar when there's more than one, offered as "Selected".
    public var selectedPages: [Int] = []
    /// What to leave of `page`, in its page space, when an area of it was chosen first.
    public var area: CGRect?
}

extension PDFViewerViewModel {
    public var canCropPages: Bool { document?.isPDF == true && !isReadOnlyDocument }

    /// Opens Crop Pages for the page being read, or for `page`, offering to crop the pages
    /// selected in the sidebar with it.
    public func showCropPages(page: Int? = nil, area: CGRect? = nil) {
        guard canCropPages, let doc = document else { return }
        let page = min(max(page ?? currentPageIndex, 0), doc.pageCount - 1)
        let selected = selectedThumbnailPageIndices.filter { $0 < doc.pageCount }.sorted()
        cropRequest = PageCropRequest(page: page, selectedPages: area == nil && selected.count > 1 ? selected : [], area: area)
    }

    /// Crops pages to `margins` of the whole of each, or shows all of them again when it's
    /// empty; anchors and guides stay on what they were on. Returns why it couldn't.
    @discardableResult
    public func cropPages(_ pages: [Int], to margins: PageMargins) -> String? {
        guard canCropPages, let doc = document, !pages.isEmpty else { return nil }
        flushPendingFormEdits()
        let moved: [Int: CGVector]
        do {
            let before = Dictionary(uniqueKeysWithValues: Set(pages).compactMap { page in doc.cropMargins(pageIndex: page).map { (page, $0) } })
            moved = try doc.cropPages(pages, to: margins)
            forgetRedactionMatches()
            // Without a copy to draw and search, the pages have to stay as they were.
            var isSaved = false
            defer { if !isSaved { doc.restoreCrops(before) } }
            let workingPath = workingCopyPath ?? Self.newWorkingCopyPath()
            workingCopyPath = workingPath
            try doc.save(to: workingPath)
            isSaved = true
        } catch {
            return error.localizedDescription
        }
        guard let workingPath = workingCopyPath else { return nil }
        isDocumentEdited = true
        currentWindow?.isDocumentEdited = true

        activeSnapshots = activeSnapshots.map { anchor in moved[anchor.targetPage].map(anchor.moved(by:)) ?? anchor }
        for (page, shift) in moved {
            guard let guides = pageGuides[page] else { continue }
            pageGuides[page] = guides.map { guide in
                var guide = guide
                guide.position += guide.isVertical ? shift.dx : shift.dy
                return guide
            }
        }
        if let selection = activeSelection, moved[selection.pageIndex] != nil || additionalSelectionPages.contains(where: { moved[$0.pageIndex] != nil }) {
            activeSelection = nil
            additionalSelectionPages = []
        }
        invalidateAgentIndex(deleteCache: false)
        recomputeEffectiveLayout()
        let staleOCR = discardOCR(onPages: Set(pages))
        Task { @MainActor in
            await self.reopenActors(at: workingPath)
            // Recognition started before the cropped file was opened read the old one.
            let recognizedMeanwhile = self.discardOCR(onPages: Set(pages))
            self.thumbnailVersion = UUID()
            self.forgetAnnotationEdits()
            for page in pages {
                self.renderedPages.removeValue(forKey: page)
                self.thumbnailImages.removeValue(forKey: page)
                self.pageAnnotations.removeValue(forKey: page)
                self.pageStructuredData.removeValue(forKey: page)
                self.pageFormWidgets.removeValue(forKey: page)
            }
            // Links on any page can point to places on these.
            self.pageLinks.removeAll()
            self.objectWillChange.send()
            for page in self.thumbnailsNearCurrentPage(among: pages) { self.requestThumbnail(for: page) }
            await self.renderPage(self.currentPageIndex)
            self.loadPageMetadata(self.currentPageIndex)
            await self.recognizeAgain(staleOCR.union(recognizedMeanwhile))
        }
        return nil
    }

    /// Those of `pages` whose thumbnails are likely in view; the rest are drawn as they're
    /// scrolled to.
    private func thumbnailsNearCurrentPage(among pages: [Int]) -> [Int] {
        pages.filter { abs($0 - currentPageIndex) <= 12 }
    }

    /// The margins that leave the content of all of `pages`, blank ones aside; nil if they all
    /// are, or if cancelled.
    nonisolated static func contentMargins(of pages: [Int], in doc: PDFDocumentCore) async -> PageMargins? {
        await withTaskGroup(of: PageMargins?.self) { group in
            group.addTask(priority: .userInitiated) {
                var margins: PageMargins?
                for page in pages {
                    if Task.isCancelled { return nil }
                    guard let own = doc.contentMargins(pageIndex: page) else { continue }
                    margins = margins.map { $0.keepingAll(own) } ?? own
                }
                return margins
            }
            return await group.next() ?? nil
        }
    }

    // MARK: - Anchors on pages cropped since the last save

    /// The anchors as they belong with the file on disk, which doesn't have the crops made since
    /// it was saved: what to store, so closing without saving leaves them in place.
    var anchorsForSavedFile: [SnapshotTarget] {
        moving(activeSnapshots) { CGVector(dx: -$0.dx, dy: -$0.dy) }
    }

    /// Stored anchors, moved to where they are on the pages as shown.
    func movedByUnsavedCrops(_ anchors: [SnapshotTarget]) -> [SnapshotTarget] {
        moving(anchors) { $0 }
    }

    private func moving(_ anchors: [SnapshotTarget], by shift: (CGVector) -> CGVector) -> [SnapshotTarget] {
        guard let shifts = document?.unsavedCropShifts, !shifts.isEmpty else { return anchors }
        return anchors.map { anchor in shifts[anchor.targetPage].map { anchor.moved(by: shift($0)) } ?? anchor }
    }
}
