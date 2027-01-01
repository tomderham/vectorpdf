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

extension PDFCanvasView {
    /// Draws the grid (View > Show Grid) and the page's guides over it.
    func drawGridAndGuides(onPage page: Int) {
        let coordinator = PDFViewerAppCoordinator.shared
        var guides = viewModel.guides(onPage: page)
        if let preview = guidePreview, preview.pageIndex == page {
            guides.removeAll { $0.id == preview.guide.id }
            guides.append(preview.guide)
        }
        guard coordinator.showsGrid || !guides.isEmpty, let geometry = pageGeometry(for: page) else { return }
        let bounds = geometry.pageBounds
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSBezierPath(rect: geometry.frame).addClip()

        func line(_ isVertical: Bool, _ position: CGFloat) -> (NSPoint, NSPoint) {
            let a = isVertical ? CGPoint(x: position, y: bounds.minY) : CGPoint(x: bounds.minX, y: position)
            let b = isVertical ? CGPoint(x: position, y: bounds.maxY) : CGPoint(x: bounds.maxX, y: position)
            return (geometry.canvasPoint(forPagePoint: a), geometry.canvasPoint(forPagePoint: b))
        }

        if coordinator.showsGrid {
            let spacing = CGFloat(coordinator.gridSpacing)
            // Skipped when its lines would be under 6 pixels apart.
            if spacing * geometry.zoom >= 6 {
                let minor = NSBezierPath(), major = NSBezierPath()
                minor.lineWidth = 0.5
                major.lineWidth = 0.75
                for isVertical in [true, false] {
                    let length = isVertical ? bounds.width : bounds.height
                    let count = Int(length / spacing)
                    guard count < 4000 else { continue }
                    for i in 0...count {
                        let (a, b) = line(isVertical, (isVertical ? bounds.minX : bounds.minY) + CGFloat(i) * spacing)
                        let path = i % 5 == 0 ? major : minor
                        path.move(to: a)
                        path.line(to: b)
                    }
                }
                NSColor.systemTeal.withAlphaComponent(0.18).setStroke()
                minor.stroke()
                NSColor.systemTeal.withAlphaComponent(0.32).setStroke()
                major.stroke()
            }
        }

        for guide in guides {
            let (a, b) = line(guide.isVertical, guide.position)
            let path = NSBezierPath()
            path.move(to: a)
            path.line(to: b)
            path.lineWidth = 1
            let isMoving = guidePreview?.guide.id == guide.id
            (isMoving ? NSColor.controlAccentColor : NSColor.systemPink).withAlphaComponent(0.85).setStroke()
            path.stroke()
        }
    }

    /// The guide within a few pixels of `canvasPoint`, while the rulers show.
    func guide(at canvasPoint: CGPoint) -> (pageIndex: Int, guide: PageGuide)? {
        guard PDFViewerAppCoordinator.shared.showsRulers,
              let (page, _, pagePoint) = pageInfo(at: canvasPoint) else { return nil }
        let reach = 4 / max(viewModel.effectiveZoom, 0.01)
        return viewModel.guides(onPage: page)
            .first { abs(($0.isVertical ? pagePoint.x : pagePoint.y) - $0.position) <= reach }
            .map { (page, $0) }
    }

    func beginGuideDrag(at canvasPoint: CGPoint) -> Bool {
        guard viewModel.canvasMode == .select, let (page, guide) = guide(at: canvasPoint) else { return false }
        activeGuideDrag = (page, guide.id)
        guidePreview = (page, guide)
        NSCursor.closedHand.set()
        return true
    }

    func continueGuideDrag(_ event: NSEvent) -> Bool {
        guard let drag = activeGuideDrag, var guide = guidePreview?.guide else { return false }
        let point = convert(event.locationInWindow, from: nil)
        if let pagePoint = pagePoint(forCanvasPoint: point, onPage: drag.pageIndex) {
            guide.position = guide.isVertical ? pagePoint.x : pagePoint.y
            guidePreview = (drag.pageIndex, guide)
        }
        needsDisplay = true
        return true
    }

    func endGuideDrag(_ event: NSEvent) -> Bool {
        guard let drag = activeGuideDrag else { return false }
        activeGuideDrag = nil
        let point = convert(event.locationInWindow, from: nil)
        // Dropped off its page: removed, as in drawing apps.
        if let (page, _, _) = pageInfo(at: point), page == drag.pageIndex, let guide = guidePreview?.guide {
            viewModel.moveGuide(drag.id, onPage: drag.pageIndex, to: guide.position)
        } else {
            viewModel.removeGuide(drag.id, onPage: drag.pageIndex)
        }
        guidePreview = nil
        NSCursor.openHand.set()
        needsDisplay = true
        return true
    }
}

// MARK: - Shapes and callouts

extension PDFCanvasView {
    /// `point` on the page's guides and grid, where it's near them, for starting a shape or callout.
    func snappedToGuides(_ point: CGPoint, onPage page: Int) -> CGPoint {
        viewModel.snapToGuidesAndGrid(point, onPage: page) ?? point
    }

    /// The end of a shape held to a square or an angle by Shift, moved along the line from `start`
    /// to where it meets the nearest guide or grid line, so that it keeps its proportions.
    func snappedToGuides(_ end: CGPoint, keepingDirectionFrom start: CGPoint, onPage page: Int) -> CGPoint {
        let snapped = snappedToGuides(end, onPage: page)
        let (dx, dy) = (end.x - start.x, end.y - start.y)
        // How far along to go, as a share of the way to `end`: for the x snapped to, or the y. A
        // direction level with a guide never meets it.
        var stretches: [CGFloat] = []
        if snapped.x != end.x, abs(dx) > 0.01 { stretches.append((snapped.x - start.x) / dx) }
        if snapped.y != end.y, abs(dy) > 0.01 { stretches.append((snapped.y - start.y) / dy) }
        guard let stretch = stretches.filter({ $0 > 0 }).min(by: { abs($0 - 1) < abs($1 - 1) }) else { return end }
        return CGPoint(x: start.x + dx * stretch, y: start.y + dy * stretch)
    }

    /// The end of a new callout's drag, where its note goes: the note's left and top edges snap.
    func snappedCalloutEnd(_ end: CGPoint, onPage page: Int) -> CGPoint {
        let corner = snappedToGuides(CGPoint(x: end.x, y: end.y - Self.newCalloutRise), onPage: page)
        return CGPoint(x: corner.x, y: corner.y + Self.newCalloutRise)
    }

    /// How far above the end of the drag a new callout's note starts.
    static var newCalloutRise: CGFloat { 12 }

    /// A drag of `part` of `annotation` by `delta`, changed so the edges, or the point, being dragged
    /// go to a guide or grid line they're near.
    func snappedToGuides(_ delta: CGSize, dragging part: DraggingAnnotationPart, of annotation: PDFAnnotation, onPage page: Int) -> CGSize {
        // A click that slips a little isn't a drag, and moves nothing.
        guard hypot(delta.width, delta.height) * viewModel.effectiveZoom > 3 else { return delta }
        var best = CGSize(width: CGFloat.infinity, height: CGFloat.infinity)
        for point in guideSnapPoints(of: annotation, dragging: part) {
            let moved = CGPoint(x: point.x + delta.width, y: point.y + delta.height)
            guard let snapped = viewModel.snapToGuidesAndGrid(moved, onPage: page) else { continue }
            // An axis that nothing is near comes back as it was.
            if snapped.x != moved.x, abs(snapped.x - moved.x) < abs(best.width) { best.width = snapped.x - moved.x }
            if snapped.y != moved.y, abs(snapped.y - moved.y) < abs(best.height) { best.height = snapped.y - moved.y }
        }
        return CGSize(width: delta.width + (best.width.isFinite ? best.width : 0),
                      height: delta.height + (best.height.isFinite ? best.height : 0))
    }

    /// The points of `annotation` that snap as `part` is dragged. None for what's drawn freehand,
    /// notes, whose icon has no edge to line up, and measurements, whose points snap on their own.
    private func guideSnapPoints(of annotation: PDFAnnotation, dragging part: DraggingAnnotationPart) -> [CGPoint] {
        guard !annotation.isMeasurement else { return [] }
        switch annotation.type {
        case .square, .circle, .line, .polygon, .polyline, .callout, .freeText, .stamp: break
        default: return []
        }
        let isDrawnThroughPoints = annotation.type == .line || annotation.isPolyShape
        let rect = isDrawnThroughPoints && !annotation.inkPoints.isEmpty ? CGRect(enclosing: annotation.inkPoints) : annotation.rect
        let edges = rect.map { [CGPoint(x: $0.minX, y: $0.minY), CGPoint(x: $0.maxX, y: $0.maxY)] } ?? []
        // The page's y runs down it, so a handle named for the bottom is at the smaller y.
        switch part {
        case .entireAnnotation: return edges + (annotation.type == .callout ? [annotation.targetPoint].compactMap { $0 } : [])
        case .calloutTextBox: return edges
        case .resizeBottomLeft: return annotation.rect.map { [CGPoint(x: $0.minX, y: $0.minY)] } ?? []
        case .resizeBottomRight: return annotation.rect.map { [CGPoint(x: $0.maxX, y: $0.minY)] } ?? []
        case .resizeTopLeft: return annotation.rect.map { [CGPoint(x: $0.minX, y: $0.maxY)] } ?? []
        case .resizeTopRight: return annotation.rect.map { [CGPoint(x: $0.maxX, y: $0.maxY)] } ?? []
        case .calloutTargetPoint: return [annotation.targetPoint].compactMap { $0 }
        case .calloutKneePoint: return [annotation.kneePoint].compactMap { $0 }
        case .lineStart: return Array(annotation.inkPoints.prefix(1))
        case .lineEnd: return Array(annotation.inkPoints.suffix(1))
        case .measurementPoint, .measurementLeader: return []
        }
    }
}
