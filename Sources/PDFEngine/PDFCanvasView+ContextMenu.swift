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
import Combine
import CoreGraphics
import MuPDFBridge

extension PDFCanvasView {
    // MARK: - Native Context Menu

    public override func menu(for event: NSEvent) -> NSMenu? {
        let point = convert(event.locationInWindow, from: nil)
        self.lastContextMenuLocation = point
        // A document TeX built with SyncTeX on offers its source, at the top of the menu.
        let showInEditorItem = makeShowInEditorItem(at: point)
        // Inspect, at the bottom of the menu, wherever on a page.
        let inspectItem: NSMenuItem? = pageInfo(at: point).map { _ in
            let item = NSMenuItem(title: "Inspect", action: #selector(inspectAction(_:)), keyEquivalent: "")
            item.image = NSImage(systemSymbolName: "info.circle", accessibilityDescription: nil)
            item.target = self
            return item
        }
        func withShowInEditor(_ menu: NSMenu) -> NSMenu {
            if let inspectItem {
                if menu.numberOfItems > 0 { menu.addItem(.separator()) }
                menu.addItem(inspectItem)
            }
            guard let showInEditorItem else { return menu }
            menu.insertItem(showInEditorItem, at: 0)
            if menu.items.count > 1 { menu.insertItem(NSMenuItem.separator(), at: 1) }
            return menu
        }

        // An active selection takes priority over a coincidental cross-reference link at the same
        // point.
        if let sel = viewModel.activeSelection, !sel.result.highlightQuads.isEmpty || !viewModel.additionalSelectionPages.isEmpty {
            let menu = buildSelectionMenu(for: sel)
            if sel.result.mode != .rectangularArea, var reference = ReferenceExtractor.references(in: sel.result.text).first {
                reference.sourceRect = sel.result.boundingRect
                insertCrossDocReferenceItems(into: menu, reference: reference, pageIndex: sel.pageIndex)
            }
            return withShowInEditor(menu)
        }

        // Right-clicking a cross-reference link (with no active selection) offers anchor & open actions.
        if let link = internalLinkInfo(at: point) {
            let menu = NSMenu(title: "Anchor")

            if !viewModel.isTransientWindow {
                let snapItem = NSMenuItem(title: "Create Anchor", action: #selector(snapshotTargetAction(_:)), keyEquivalent: "")
                snapItem.image = NSImage.anchorIcon
                snapItem.target = self
                snapItem.representedObject = link
                menu.addItem(snapItem)

                let snapAndOpenItem = NSMenuItem(title: "Create Anchor and Open in New Window", action: #selector(snapshotAndOpenTargetAction(_:)), keyEquivalent: "")
                snapAndOpenItem.image = NSImage.anchorIcon
                snapAndOpenItem.target = self
                snapAndOpenItem.representedObject = link
                menu.addItem(snapAndOpenItem)

                menu.addItem(NSMenuItem.separator())
            }

            menu.addItem(makeOpenInNewWindowItem(target: link))
            return menu
        }

        // Right-clicking an existing annotation offers removal
        if let (pIdx, _, pPoint) = pageInfo(at: point),
           let hitAnnot = annotationForCommands(at: pPoint, pageIndex: pIdx) {
            let menu = NSMenu(title: "Annotation")
            if hitAnnot.documentObjectNumber != nil {
                menu.addItem(makeCommentsItem(representing: (pIdx, hitAnnot.documentObjectNumber ?? 0)))
                menu.addItem(NSMenuItem.separator())
            }
            if (hitAnnot.type == .freeText || hitAnnot.type == .callout) && !hitAnnot.isFromFile {
                let editTitle = hitAnnot.type == .callout ? "Edit Callout Note" : "Edit Text Box"
                let editItem = NSMenuItem(title: editTitle, action: #selector(editHitAnnotationAction(_:)), keyEquivalent: "")
                editItem.image = NSImage(systemSymbolName: "pencil", accessibilityDescription: nil)
                editItem.target = self
                editItem.representedObject = hitAnnot
                menu.addItem(editItem)
                if hitAnnot.type == .callout {
                    menu.addItem(makeLineEndingItem(for: hitAnnot))
                }
                menu.addItem(NSMenuItem.separator())
            }
            if hitAnnot.type == .line {
                menu.addItem(makeLineEndingItem(for: hitAnnot))
                menu.addItem(NSMenuItem.separator())
            }
            if let number = hitAnnot.documentObjectNumber, let layerItem = makeLayerItem(pageIndex: pIdx, objectNumber: number) {
                menu.addItem(layerItem)
                menu.addItem(NSMenuItem.separator())
            }
            var removeTitle: String
            switch hitAnnot.type {
            case .highlight: removeTitle = "Remove Highlight"
            case .underline: removeTitle = "Remove Underline"
            case .strikeout: removeTitle = "Remove Strikethrough"
            case .ink: removeTitle = "Delete Drawing"
            case .freeText: removeTitle = "Delete Text Box"
            case .callout: removeTitle = "Delete Callout"
            case .stamp: removeTitle = "Delete Signature"
            case .note: removeTitle = "Delete Note"
            case .cloud: removeTitle = "Delete Revision Cloud"
            case .polygon: removeTitle = "Delete Polygon"
            case .polyline: removeTitle = "Delete Polyline"
            case .other: removeTitle = "Delete Annotation"
            case .square: removeTitle = "Delete Rectangle"
            case .circle: removeTitle = "Delete Oval"
            case .line: removeTitle = hitAnnot.lineEnding == PDFLineEnding.none ? "Delete Line" : "Delete Arrow"
            case .measureLength: removeTitle = "Delete Dimension"
            case .measurePerimeter: removeTitle = "Delete Perimeter"
            case .measureArea: removeTitle = "Delete Area Takeoff"
            case .measureAngle: removeTitle = "Delete Angle Measurement"
            case .measureCount: removeTitle = "Delete Count Marker"
            }
            switch hitAnnot.measuredShape?.kind {
            case .rectangle: removeTitle = "Delete Rectangle Area"
            case .circle: removeTitle = "Delete Circle Measurement"
            case .arc: removeTitle = "Delete Arc Length"
            case nil: break
            }
            // One of several selected: commands for all of them.
            if isAnnotationSelected(hitAnnot.id), !groupSelection.isEmpty {
                let count = allSelectedAnnotationIDs.count
                menu.addItem(makeAlignItem(count: count))
                menu.addItem(NSMenuItem.separator())
                let deleteAll = NSMenuItem(title: "Delete \(count) Annotations", action: #selector(deleteSelectedAnnotationsAction(_:)), keyEquivalent: "")
                deleteAll.image = NSImage(systemSymbolName: "trash", accessibilityDescription: nil)
                deleteAll.target = self
                menu.addItem(deleteAll)
                return menu
            }
            let removeItem = NSMenuItem(title: removeTitle, action: #selector(removeHitAnnotationAction(_:)), keyEquivalent: "")
            removeItem.image = NSImage(systemSymbolName: "trash", accessibilityDescription: nil)
            removeItem.target = self
            removeItem.representedObject = hitAnnot
            menu.addItem(removeItem)
            return menu
        }

        // An annotation that came with the file can't be edited on the canvas, but it can be read,
        // answered and given a status. It can be large, so the page's commands stay available.
        var fileCommentsItem: NSMenuItem?
        var fileLayerItem: NSMenuItem?
        if let (pIdx, _, pPoint) = pageInfo(at: point),
           let thread = viewModel.annotationThread(pageIndex: pIdx, at: pPoint) {
            fileCommentsItem = makeCommentsItem(representing: (pIdx, thread.root.objectNumber))
            fileLayerItem = makeLayerItem(pageIndex: pIdx, objectNumber: thread.root.objectNumber)
        }

        // No link, no selection — offer to create an anchor from surrounding text or open here in a new window.
        if let target = pointTarget(at: point) {
            let menu = NSMenu(title: "Page")
            if let fileCommentsItem {
                menu.addItem(fileCommentsItem)
                if let fileLayerItem { menu.addItem(fileLayerItem) }
                menu.addItem(NSMenuItem.separator())
            }
            if let (reference, pageIndex) = crossDocReference(at: point) {
                insertCrossDocReferenceItems(into: menu, reference: reference, pageIndex: pageIndex)
            }

            if !viewModel.isTransientWindow {
                let snapItem = NSMenuItem(title: "Create Anchor", action: #selector(snapshotTargetAction(_:)), keyEquivalent: "")
                snapItem.image = NSImage.anchorIcon
                snapItem.target = self
                snapItem.representedObject = target
                menu.addItem(snapItem)

                let snapAndOpenItem = NSMenuItem(title: "Create Anchor and Open in New Window", action: #selector(snapshotAndOpenTargetAction(_:)), keyEquivalent: "")
                snapAndOpenItem.image = NSImage.anchorIcon
                snapAndOpenItem.target = self
                snapAndOpenItem.representedObject = target
                menu.addItem(snapAndOpenItem)

                menu.addItem(NSMenuItem.separator())
            }

            menu.addItem(makeOpenInNewWindowItem(target: target))
            return withShowInEditor(menu)
        }
        return showInEditorItem == nil && inspectItem == nil ? nil : withShowInEditor(NSMenu(title: "Page"))
    }

    private func makeCommentsItem(representing target: (pageIndex: Int, objectNumber: Int)) -> NSMenuItem {
        let item = NSMenuItem(title: "Comments…", action: #selector(showCommentsAction(_:)), keyEquivalent: "")
        item.image = NSImage(systemSymbolName: "text.bubble", accessibilityDescription: nil)
        item.target = self
        item.representedObject = [target.pageIndex, target.objectNumber]
        return item
    }

    @objc private func showCommentsAction(_ sender: NSMenuItem) {
        guard let target = sender.representedObject as? [Int], target.count == 2 else { return }
        showComments(pageIndex: target[0], objectNumber: target[1])
    }

    /// The topmost annotation at a point, for its right-click commands. One that came with the
    /// file is found as precisely as the document allows, and picked up so it has the same ones.
    private func annotationForCommands(at pagePoint: CGPoint, pageIndex: Int) -> PDFAnnotation? {
        let fileHit = viewModel.document?.annotationObjectNumber(pageIndex: pageIndex, at: pagePoint)
        let shown = viewModel.shownAnnotations(onPage: pageIndex).last { annot in
            annot.isFromFile ? annot.documentObjectNumber == fileHit : annot.contains(pagePoint: pagePoint)
        }
        return shown ?? fileHit.flatMap { viewModel.pickUpFileAnnotation(pageIndex: pageIndex, objectNumber: $0) }
    }

    /// Layer ▸ None, or each layer, to move an annotation onto. Only in a document with layers,
    /// so other documents' menus stay as they are.
    private func makeLayerItem(pageIndex: Int, objectNumber: Int) -> NSMenuItem? {
        let layers = viewModel.annotationLayers
        guard !layers.isEmpty, !viewModel.isReadOnlyDocument, let doc = viewModel.document else { return nil }
        let current = doc.annotationLayer(pageIndex: pageIndex, objectNumber: objectNumber)
        let item = NSMenuItem(title: "Layer", action: nil, keyEquivalent: "")
        item.image = NSImage(systemSymbolName: "square.3.layers.3d", accessibilityDescription: nil)
        let submenu = NSMenu(title: "Layer")
        func choice(_ title: String, layer: Int?) -> NSMenuItem {
            let entry = NSMenuItem(title: title, action: #selector(moveToLayerAction(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = [pageIndex, objectNumber, layer ?? 0]
            entry.state = current == layer ? .on : .off
            return entry
        }
        submenu.addItem(choice("None", layer: nil))
        submenu.addItem(NSMenuItem.separator())
        for layer in layers {
            submenu.addItem(choice(layer.displayName, layer: layer.objectNumber))
        }
        item.submenu = submenu
        return item
    }

    @objc private func moveToLayerAction(_ sender: NSMenuItem) {
        guard let target = sender.representedObject as? [Int], target.count == 3 else { return }
        viewModel.moveAnnotation(pageIndex: target[0], objectNumber: target[1], toLayer: target[2] > 0 ? target[2] : nil)
        // Moved onto a hidden layer, it's gone from the page.
        if let sel = selectedAnnotation, !viewModel.shownAnnotations(onPage: sel.pageIndex).contains(where: { $0.id == sel.id }) {
            selectedAnnotation = nil
        }
        needsDisplay = true
    }

    private func makeLineEndingItem(for annot: PDFAnnotation) -> NSMenuItem {
        let item = NSMenuItem(title: "Line Ending", action: nil, keyEquivalent: "")
        let submenu = NSMenu(title: "Line Ending")
        for ending in PDFLineEnding.allCases {
            let choice = NSMenuItem(title: ending.displayName, action: #selector(setLineEndingAction(_:)), keyEquivalent: "")
            choice.target = self
            choice.tag = Int(ending.rawValue)
            choice.representedObject = annot
            choice.state = ending == (annot.lineEnding ?? (annot.type == .line ? PDFLineEnding.none : .closedArrow)) ? .on : .off
            submenu.addItem(choice)
        }
        item.submenu = submenu
        return item
    }

    @objc private func setLineEndingAction(_ sender: NSMenuItem) {
        guard let annot = sender.representedObject as? PDFAnnotation,
              let ending = PDFLineEnding(rawValue: Int32(sender.tag)),
              ending != annot.lineEnding else { return }
        if annot.isFromFile {
            viewModel.editFileAnnotation(annot) { try $0.restyleAnnotation(pageIndex: annot.pageIndex, objectNumber: $1, lineEnding: ending) }
            needsDisplay = true
            return
        }
        if annot.type == .line {
            viewModel.beginReplacingAnnotation(annot)
            defer { viewModel.finishReplacingAnnotation() }
            if let updated = viewModel.addRestyledShape(annot, lineEnding: ending) {
                selectedAnnotation = (id: updated.id, pageIndex: annot.pageIndex)
            }
            needsDisplay = true
            return
        }
        guard let rect = annot.rect, let target = annot.targetPoint, let knee = annot.kneePoint else { return }
        viewModel.beginReplacingAnnotation(annot)
        defer { viewModel.finishReplacingAnnotation() }
        if let updated = viewModel.addCalloutAnnotation(
            pageIndex: annot.pageIndex,
            targetPoint: target,
            kneePoint: knee,
            textBoxRect: rect,
            text: annot.text,
            fontSize: annot.fontSize ?? viewModel.selectedFontSize,
            color: annot.color,
            lineEnding: ending
        ) {
            selectedAnnotation = (id: updated.id, pageIndex: annot.pageIndex)
        }
        needsDisplay = true
    }

    private func buildSelectionMenu(for sel: (pageIndex: Int, result: SelectionResult)) -> NSMenu {
        let menu = NSMenu(title: "Selection")

        if sel.result.mode == .rectangularArea {
            // A highlight of the area itself, for figures, scans and drawings.
            if !viewModel.isReadOnlyDocument {
                let highlightItem = NSMenuItem(title: "Highlight Area", action: #selector(highlightSelection(_:)), keyEquivalent: "")
                highlightItem.image = NSImage(systemSymbolName: "highlighter", accessibilityDescription: nil)
                highlightItem.target = self
                menu.addItem(highlightItem)
                menu.addItem(.separator())
            }
            if !sel.result.text.isEmpty {
                let copyTextItem = NSMenuItem(title: "Copy Extracted Text", action: #selector(copyTextAction(_:)), keyEquivalent: "")
                copyTextItem.image = NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: nil)
                copyTextItem.target = self
                menu.addItem(copyTextItem)
            }

            let copyScreenshotItem = NSMenuItem(title: "Copy Screenshot", action: #selector(copyScreenshotAction(_:)), keyEquivalent: "c")
            copyScreenshotItem.image = NSImage(systemSymbolName: "camera", accessibilityDescription: nil)
            copyScreenshotItem.target = self
            menu.addItem(copyScreenshotItem)

            let saveScreenshotItem = NSMenuItem(title: "Save Screenshot As...", action: #selector(saveScreenshotAction(_:)), keyEquivalent: "s")
            saveScreenshotItem.image = NSImage(systemSymbolName: "arrow.down.doc", accessibilityDescription: nil)
            saveScreenshotItem.target = self
            menu.addItem(saveScreenshotItem)

            if viewModel.canCropPages, !viewModel.isTransientWindow {
                let cropItem = NSMenuItem(title: "Crop Page to Area…", action: #selector(cropToSelectionAction(_:)), keyEquivalent: "")
                cropItem.image = NSImage(systemSymbolName: "crop", accessibilityDescription: nil)
                cropItem.target = self
                menu.addItem(cropItem)
            }

            if !viewModel.isTransientWindow {
                menu.addItem(NSMenuItem.separator())

                let snapItem = NSMenuItem(title: "Create Anchor", action: #selector(snapshotAction(_:)), keyEquivalent: "")
                snapItem.image = NSImage.anchorIcon
                snapItem.target = self
                menu.addItem(snapItem)

                let snapAndOpenItem = NSMenuItem(title: "Create Anchor and Open in New Window", action: #selector(snapshotAndOpenSelectionAction(_:)), keyEquivalent: "")
                snapAndOpenItem.image = NSImage.anchorIcon
                snapAndOpenItem.target = self
                menu.addItem(snapAndOpenItem)
            }
        } else {
            // Only include Copy Text if extracted text is non-empty across all spanned pages.
            if !viewModel.activeSelectionCombinedText.isEmpty {
                let copyItem = NSMenuItem(title: "Copy Text", action: #selector(copyTextAction(_:)), keyEquivalent: "c")
                copyItem.image = NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: nil)
                copyItem.target = self
                menu.addItem(copyItem)

                let rawSelectedText = viewModel.activeSelectionCombinedText.trimmingCharacters(in: .whitespacesAndNewlines)
                let truncated = rawSelectedText.truncatedAtWordBoundary(maxLength: 24)

                let lookUpItem = NSMenuItem(title: "Look Up \"\(truncated)\"", action: #selector(lookUpSelectionAction(_:)), keyEquivalent: "")
                lookUpItem.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)
                lookUpItem.target = self
                menu.addItem(lookUpItem)

                let translateItem = NSMenuItem(title: "Translate Selection", action: #selector(translateSelectionAction(_:)), keyEquivalent: "t")
                translateItem.keyEquivalentModifierMask = [.control, .option]
                translateItem.image = NSImage(systemSymbolName: "character.bubble", accessibilityDescription: nil)
                translateItem.target = self
                menu.addItem(translateItem)

                if PDFSpeechCoordinator.shared.isSpeaking {
                    let stopItem = NSMenuItem(title: "Stop Speaking", action: #selector(stopSpeakingAction(_:)), keyEquivalent: "")
                    stopItem.image = NSImage(systemSymbolName: "speaker.slash.fill", accessibilityDescription: nil)
                    stopItem.target = self
                    menu.addItem(stopItem)
                } else {
                    let startItem = NSMenuItem(title: "Start Speaking", action: #selector(startSpeakingAction(_:)), keyEquivalent: "")
                    startItem.image = NSImage(systemSymbolName: "speaker.wave.2.fill", accessibilityDescription: nil)
                    startItem.target = self
                    menu.addItem(startItem)
                }

                // Markup writes to the file, which EPUB, XPS, CBZ and FB2 can't be.
                if !viewModel.isReadOnlyDocument {
                    menu.addItem(NSMenuItem.separator())

                    // Highlight submenu with colors
                    let highlightMenu = NSMenu(title: "Highlight")
                    for color in AnnotationColor.allCases {
                        let colorItem = NSMenuItem(title: color.displayName, action: #selector(highlightWithColorAction(_:)), keyEquivalent: "")
                        colorItem.image = color.menuIcon
                        colorItem.target = self
                        colorItem.representedObject = color
                        highlightMenu.addItem(colorItem)
                    }
                    let highlightParentItem = NSMenuItem(title: "Highlight", action: #selector(highlightDefaultAction(_:)), keyEquivalent: "h")
                    highlightParentItem.keyEquivalentModifierMask = [.command, .shift]
                    highlightParentItem.image = NSImage(systemSymbolName: "highlighter", accessibilityDescription: nil)
                    highlightParentItem.target = self
                    highlightParentItem.submenu = highlightMenu
                    menu.addItem(highlightParentItem)

                    // Underline submenu with colors
                    let underlineMenu = NSMenu(title: "Underline")
                    for color in AnnotationColor.allCases {
                        let colorItem = NSMenuItem(title: color.displayName, action: #selector(underlineWithColorAction(_:)), keyEquivalent: "")
                        colorItem.image = color.menuIcon
                        colorItem.target = self
                        colorItem.representedObject = color
                        underlineMenu.addItem(colorItem)
                    }
                    let underlineParentItem = NSMenuItem(title: "Underline", action: #selector(underlineDefaultAction(_:)), keyEquivalent: "u")
                    underlineParentItem.keyEquivalentModifierMask = [.command, .shift]
                    underlineParentItem.image = NSImage(systemSymbolName: "underline", accessibilityDescription: nil)
                    underlineParentItem.target = self
                    underlineParentItem.submenu = underlineMenu
                    menu.addItem(underlineParentItem)

                    // Strikethrough submenu with colors
                    let strikeMenu = NSMenu(title: "Strikethrough")
                    for color in AnnotationColor.allCases {
                        let colorItem = NSMenuItem(title: color.displayName, action: #selector(strikethroughWithColorAction(_:)), keyEquivalent: "")
                        colorItem.image = color.menuIcon
                        colorItem.target = self
                        colorItem.representedObject = color
                        strikeMenu.addItem(colorItem)
                    }
                    let strikeParentItem = NSMenuItem(title: "Strikethrough", action: #selector(strikethroughDefaultAction(_:)), keyEquivalent: "x")
                    strikeParentItem.keyEquivalentModifierMask = [.command, .shift]
                    strikeParentItem.image = NSImage(systemSymbolName: "strikethrough", accessibilityDescription: nil)
                    strikeParentItem.target = self
                    strikeParentItem.submenu = strikeMenu
                    menu.addItem(strikeParentItem)
                }
            }

            if !viewModel.isTransientWindow {
                if !viewModel.activeSelectionCombinedText.isEmpty {
                    menu.addItem(NSMenuItem.separator())
                }

                let snapItem = NSMenuItem(title: "Create Anchor", action: #selector(snapshotAction(_:)), keyEquivalent: "")
                snapItem.image = NSImage.anchorIcon
                snapItem.target = self
                menu.addItem(snapItem)

                let snapAndOpenItem = NSMenuItem(title: "Create Anchor and Open in New Window", action: #selector(snapshotAndOpenSelectionAction(_:)), keyEquivalent: "")
                snapAndOpenItem.image = NSImage.anchorIcon
                snapAndOpenItem.target = self
                menu.addItem(snapAndOpenItem)
            }
        }

        if menu.numberOfItems > 0 {
            menu.addItem(NSMenuItem.separator())
        }

        // Available for any selection (text or area), not just cross-reference links
        let openWindowItem = NSMenuItem(title: "Open in New Window", action: #selector(openSelectionInNewWindowAction(_:)), keyEquivalent: "")
        openWindowItem.image = NSImage(systemSymbolName: "macwindow.badge.plus", accessibilityDescription: nil)
        openWindowItem.target = self
        menu.addItem(openWindowItem)

        return menu
    }

    /// Opens the Inspector on what was right-clicked: the page's content there.
    @objc private func inspectAction(_ sender: NSMenuItem) {
        guard let (pageIdx, _, pagePoint) = pageInfo(at: lastContextMenuLocation) else { return }
        viewModel.isInspectorVisible = true
        viewModel.rightColumnPane = .inspector
        viewModel.inspectContent(pageIndex: pageIdx, at: pagePoint)
    }

    @objc private func lookUpSelectionAction(_ sender: NSMenuItem) {
        let text = viewModel.activeSelectionCombinedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let targetPoint = (lastContextMenuLocation != .zero) ? lastContextMenuLocation : currentSelectionAnchorPoint()
        self.showDefinition(for: NSAttributedString(string: text), at: targetPoint)
    }

    @objc private func translateSelectionAction(_ sender: NSMenuItem) {
        viewModel.translateSelection()
    }

    @objc private func startSpeakingAction(_ sender: NSMenuItem) {
        viewModel.startSpeakingSelection()
    }

    @objc private func stopSpeakingAction(_ sender: NSMenuItem) {
        viewModel.stopSpeaking()
    }

    @objc public func startSpeaking(_ sender: Any?) {
        viewModel.startSpeakingSelection()
    }

    @objc public func stopSpeaking(_ sender: Any?) {
        viewModel.stopSpeaking()
    }

    @objc public func highlightSelection(_ sender: Any?) {
        viewModel.highlightSelection(color: viewModel.toolColor(.highlight))
        needsDisplay = true
    }

    @objc public func underlineSelection(_ sender: Any?) {
        viewModel.underlineSelection(color: viewModel.toolColor(.underline))
        needsDisplay = true
    }

    @objc public func strikethroughSelection(_ sender: Any?) {
        viewModel.strikethroughSelection(color: viewModel.toolColor(.strikethrough))
        needsDisplay = true
    }

    private func currentSelectionAnchorPoint() -> CGPoint {
        if let sel = viewModel.activeSelection, let firstQuad = sel.result.highlightQuads.first,
           let geometry = pageGeometry(for: sel.pageIndex) {
            return geometry.canvasPoint(forPagePoint: firstQuad.ul)
        }
        return CGPoint(x: bounds.midX, y: bounds.midY)
    }

    @objc private func snapshotTargetAction(_ sender: NSMenuItem) {
        guard let target = sender.representedObject as? SnapshotTarget else { return }
        viewModel.addSnapshotTarget(target)
    }

    @objc private func snapshotAndOpenTargetAction(_ sender: NSMenuItem) {
        guard let target = sender.representedObject as? SnapshotTarget else { return }
        viewModel.addSnapshotAndOpen(target)
    }

    @objc private func snapshotAndOpenSelectionAction(_ sender: Any) {
        viewModel.addSnapshotAndOpenFromSelection()
    }

    @objc func openTargetInNewWindowAction(_ sender: NSMenuItem) {
        guard let target = sender.representedObject as? SnapshotTarget else { return }
        viewModel.openSnapshotInNewWindow(target)
    }

    @objc public override func selectAll(_ sender: Any?) {
        viewModel.selectAllOnCurrentPage()
    }

    @objc public func copy(_ sender: Any?) {
        if let sel = viewModel.activeSelection, sel.result.mode == .rectangularArea {
            viewModel.copyActiveScreenshot()
        } else {
            viewModel.copyActiveSelection()
        }
    }
    
    @objc private func copyScreenshotAction(_ sender: Any) {
        viewModel.copyActiveScreenshot()
    }
    
    @objc private func saveScreenshotAction(_ sender: Any) {
        viewModel.saveActiveScreenshot()
    }
    
    @objc private func copyTextAction(_ sender: Any) {
        viewModel.copyActiveSelection()
    }
    
    @objc private func cropToSelectionAction(_ sender: Any) {
        guard let selection = viewModel.activeSelection else { return }
        viewModel.showCropPages(page: selection.pageIndex, area: selection.result.boundingRect)
    }

    @objc private func snapshotAction(_ sender: Any) {
        viewModel.addSnapshotFromSelection()
    }

    @objc private func openSelectionInNewWindowAction(_ sender: Any) {
        viewModel.openSelectionInNewWindow()
    }

    @objc private func highlightDefaultAction(_ sender: Any) {
        viewModel.highlightSelection(color: viewModel.toolColor(.highlight))
        needsDisplay = true
    }

    @objc private func highlightWithColorAction(_ sender: NSMenuItem) {
        guard let color = sender.representedObject as? AnnotationColor else { return }
        viewModel.rememberToolColor(color, for: .highlight)
        viewModel.highlightSelection(color: color)
        needsDisplay = true
    }

    @objc private func underlineDefaultAction(_ sender: Any) {
        viewModel.underlineSelection(color: viewModel.toolColor(.underline))
        needsDisplay = true
    }

    @objc private func underlineWithColorAction(_ sender: NSMenuItem) {
        guard let color = sender.representedObject as? AnnotationColor else { return }
        viewModel.rememberToolColor(color, for: .underline)
        viewModel.underlineSelection(color: color)
        needsDisplay = true
    }

    @objc private func strikethroughDefaultAction(_ sender: Any) {
        viewModel.strikethroughSelection(color: viewModel.toolColor(.strikethrough))
        needsDisplay = true
    }

    @objc private func strikethroughWithColorAction(_ sender: NSMenuItem) {
        guard let color = sender.representedObject as? AnnotationColor else { return }
        viewModel.rememberToolColor(color, for: .strikethrough)
        viewModel.strikethroughSelection(color: color)
        needsDisplay = true
    }

    @objc private func removeHitAnnotationAction(_ sender: NSMenuItem) {
        guard let annot = sender.representedObject as? PDFAnnotation else { return }
        viewModel.removeAnnotation(annot)
        needsDisplay = true
    }

    @objc private func editHitAnnotationAction(_ sender: NSMenuItem) {
        guard let annot = sender.representedObject as? PDFAnnotation else { return }
        startInlineEditing(annotation: annot, pageIndex: annot.pageIndex)
    }
}

extension PDFCanvasView {
    private static let alignments: [(String, String, AnnotationAlignment)] = [
        ("Align Left Edges", "align.horizontal.left", .left),
        ("Align Centers Horizontally", "align.horizontal.center", .centerX),
        ("Align Right Edges", "align.horizontal.right", .right),
        ("Align Top Edges", "align.vertical.top", .top),
        ("Align Centers Vertically", "align.vertical.center", .centerY),
        ("Align Bottom Edges", "align.vertical.bottom", .bottom),
    ]

    /// Align ▸ for several selected annotations, and Distribute for three or more.
    func makeAlignItem(count: Int) -> NSMenuItem {
        let item = NSMenuItem(title: "Align", action: nil, keyEquivalent: "")
        item.image = NSImage(systemSymbolName: "align.horizontal.left", accessibilityDescription: nil)
        let submenu = NSMenu(title: "Align")
        for (index, (title, symbol, _)) in Self.alignments.enumerated() {
            let entry = NSMenuItem(title: title, action: #selector(alignSelectedAction(_:)), keyEquivalent: "")
            entry.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            entry.target = self
            entry.tag = index
            submenu.addItem(entry)
            if index == 2 { submenu.addItem(.separator()) }
        }
        if count >= 3 {
            submenu.addItem(.separator())
            for (tag, title, symbol) in [(100, "Distribute Horizontally", "distribute.horizontal.center"), (101, "Distribute Vertically", "distribute.vertical.center")] {
                let entry = NSMenuItem(title: title, action: #selector(alignSelectedAction(_:)), keyEquivalent: "")
                entry.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
                entry.target = self
                entry.tag = tag
                submenu.addItem(entry)
            }
        }
        item.submenu = submenu
        return item
    }

    @objc func alignSelectedAction(_ sender: NSMenuItem) {
        let alignment: AnnotationAlignment
        switch sender.tag {
        case 100: alignment = .distributeX
        case 101: alignment = .distributeY
        default:
            guard Self.alignments.indices.contains(sender.tag) else { return }
            alignment = Self.alignments[sender.tag].2
        }
        alignSelectedAnnotations(alignment)
    }

    @objc func deleteSelectedAnnotationsAction(_ sender: Any?) {
        forEachSelectedAnnotation { deleteSelectedAnnotation() }
    }
}

