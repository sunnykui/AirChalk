import AppKit
import QuartzCore

@MainActor
public final class CanvasSelectionController {
    private let store: CanvasStore
    public weak var overlayView: NSView?

    public var isSelectionModeActive = false
    public private(set) var isDragging = false
    public private(set) var selectedItems: Set<CanvasItem> = []

    private var highlightFrames: [CanvasItem: CAShapeLayer] = [:]
    private var marqueeLayer: CAShapeLayer?
    private var marqueeOrigin: CGPoint = .zero
    private var dragStart: CGPoint = .zero
    private var lastDragDelta: CGPoint = .zero
    private var savedStrokePaths: [CAShapeLayer: CGPath] = [:]
    private var savedNoteOrigins: [ChalkNoteEditor: CGPoint] = [:]

    public init(store: CanvasStore) {
        self.store = store
    }

    public var selectedCount: Int { selectedItems.count }
    public var hasSelection: Bool { !selectedItems.isEmpty }

    // MARK: - Modifier & Lifecycle Transitions

    public func updateCommandModifier(isPressed: Bool) {
        if isPressed && !isSelectionModeActive {
            isSelectionModeActive = true
            NSCursor.arrow.set()
        } else if !isPressed && isSelectionModeActive && !isDragging {
            // Preserve selected items after releasing ⌘ so Delete / arrows / E / ⌘C still act on them.
            if selectedItems.isEmpty {
                exitSelectionMode()
            } else {
                isSelectionModeActive = false
                removeMarquee()
            }
        }
    }

    public func deselect(_ item: CanvasItem) {
        selectedItems.remove(item)
        if let box = highlightFrames.removeValue(forKey: item) {
            box.removeFromSuperlayer()
        }
    }

    public func cancelOrCommitActiveDrag() {
        if isDragging {
            endDragging()
        }
        removeMarquee()
    }

    public func clearSelection() {
        cancelOrCommitActiveDrag()
        for (_, box) in highlightFrames {
            box.removeFromSuperlayer()
        }
        highlightFrames.removeAll()
        selectedItems.removeAll()
    }

    public func exitSelectionMode() {
        cancelOrCommitActiveDrag()
        isSelectionModeActive = false
        clearSelection()
    }

    public func consumeSelectedItemsForRemoval() -> [CanvasItem] {
        cancelOrCommitActiveDrag()
        let items = Array(selectedItems)
        clearSelection()
        return items
    }

    // MARK: - Mouse Interaction

    public func tryBeginDirectDragOnSelectedItem(at point: CGPoint) -> Bool {
        guard !selectedItems.isEmpty,
              let hit = store.hitTest(at: point),
              selectedItems.contains(hit) else {
            return false
        }
        isSelectionModeActive = true
        beginDragging(from: point)
        return true
    }

    public func handleMouseDown(at point: CGPoint, shiftHeld: Bool) {
        if let hit = store.hitTest(at: point) {
            if !selectedItems.contains(hit) {
                if !shiftHeld { clearSelection() }
                select(hit)
            }
            beginDragging(from: point)
        } else {
            if !shiftHeld { clearSelection() }
            beginMarquee(at: point)
        }
    }

    public func handleMouseDragged(at point: CGPoint) {
        if isDragging {
            continueDragging(to: point)
        } else if marqueeLayer != nil {
            let rect = GeometryBuilder.boundingRect(from: marqueeOrigin, to: point, square: false)
            marqueeLayer?.path = CGPath(rect: rect, transform: nil)
        }
    }

    public func handleMouseUp(at point: CGPoint, commandHeld: Bool) {
        if isDragging {
            endDragging()
        } else if let marquee = marqueeLayer {
            let rect = marquee.path?.boundingBoxOfPath ?? .zero
            removeMarquee()
            for item in store.itemsIntersecting(rect) {
                select(item)
            }
        }
        if !commandHeld {
            isSelectionModeActive = false
        }
    }

    // MARK: - Programmatic Selection & Nudging

    public func selectAll(in rect: CGRect) {
        isSelectionModeActive = true
        clearSelection()
        for item in store.itemsIntersecting(rect) {
            select(item)
        }
    }

    public func moveSelection(dx: CGFloat, dy: CGFloat) {
        guard !selectedItems.isEmpty else { return }
        beginDragging(from: .zero)
        continueDragging(to: CGPoint(x: dx, y: dy))
        endDragging()
    }

    public func refreshHighlights() {
        let hostBounds = overlayView?.bounds ?? .zero
        for item in Array(selectedItems) {
            guard store.contains(item) else {
                deselect(item)
                continue
            }
            if let box = highlightFrames[item] {
                if !hostBounds.isEmpty { box.frame = hostBounds }
                box.path = CGPath(roundedRect: store.bounds(of: item), cornerWidth: 4, cornerHeight: 4, transform: nil)
            }
        }
    }

    // MARK: - Internal Helpers

    private func select(_ item: CanvasItem) {
        selectedItems.insert(item)
        guard highlightFrames[item] == nil, let host = overlayView else { return }
        let box = CAShapeLayer()
        box.frame = host.bounds
        box.path = CGPath(roundedRect: store.bounds(of: item), cornerWidth: 4, cornerHeight: 4, transform: nil)
        box.strokeColor = NSColor.controlAccentColor.cgColor
        box.fillColor = NSColor.clear.cgColor
        box.lineWidth = 1.5
        box.lineDashPattern = [4, 3]
        host.layer?.addSublayer(box)
        highlightFrames[item] = box
    }

    private func beginMarquee(at point: CGPoint) {
        guard let host = overlayView else { return }
        marqueeOrigin = point
        let box = CAShapeLayer()
        box.frame = host.bounds
        box.strokeColor = NSColor.controlAccentColor.cgColor
        box.fillColor = NSColor.controlAccentColor.withAlphaComponent(0.12).cgColor
        box.lineWidth = 1.5
        box.lineDashPattern = [5, 4]
        host.layer?.addSublayer(box)
        marqueeLayer = box
    }

    private func removeMarquee() {
        marqueeLayer?.removeFromSuperlayer()
        marqueeLayer = nil
    }

    private func beginDragging(from point: CGPoint) {
        isDragging = true
        dragStart = point
        lastDragDelta = .zero
        savedStrokePaths.removeAll()
        savedNoteOrigins.removeAll()
        for item in selectedItems {
            switch item {
            case .stroke(let layer):
                if let p = layer.path { savedStrokePaths[layer] = p }
            case .note(let editor):
                savedNoteOrigins[editor] = editor.frame.origin
            }
        }
    }

    private func continueDragging(to point: CGPoint) {
        let dx = point.x - dragStart.x
        let dy = point.y - dragStart.y
        lastDragDelta = CGPoint(x: dx, y: dy)
        var tx = CGAffineTransform(translationX: dx, y: dy)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (layer, originalPath) in savedStrokePaths {
            if let moved = originalPath.copy(using: &tx) {
                layer.path = moved
                store.recenterSublayerLabels(in: layer, bounds: moved.boundingBoxOfPath)
                if let grad = store.gradientMaskPairs[layer] { grad.mask = layer }
            }
        }
        for (editor, originalOrigin) in savedNoteOrigins {
            editor.setFrameOrigin(CGPoint(x: originalOrigin.x + dx, y: originalOrigin.y + dy))
        }
        refreshHighlights()
        CATransaction.commit()
    }

    private func endDragging() {
        isDragging = false
        guard hypot(lastDragDelta.x, lastDragDelta.y) >= 0.5 else { return }
        let previousPaths = savedStrokePaths
        let previousOrigins = savedNoteOrigins
        store.recordTranslationUndo(previousPaths: previousPaths, previousOrigins: previousOrigins) { [weak self] in
            self?.refreshHighlights()
        }
    }
}
