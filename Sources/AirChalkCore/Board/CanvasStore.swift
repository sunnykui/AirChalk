import AppKit
import QuartzCore

public enum CanvasItem: Hashable {
    case stroke(CAShapeLayer)
    case note(ChalkNoteEditor)
}

public struct ClipboardSnapshot {
    public let path: CGPath?
    public let strokeColor: CGColor?
    public let fillColor: CGColor?
    public let lineWidth: CGFloat
    public let hasGradient: Bool
    public let gradientColors: [CGColor]?
    public let noteText: String?
    public let noteOrigin: CGPoint?
    public let noteFontSize: CGFloat
    public let noteColor: NSColor
    public let noteRandomColor: Bool
    public var labelText: String? = nil
    public var labelFontSize: CGFloat = 0
    public var shadowOpacity: Float = 0
}

@MainActor
public final class CanvasStore {
    public private(set) var strokeLayers: [CAShapeLayer] = []
    public private(set) var gradientMaskPairs: [CAShapeLayer: CAGradientLayer] = [:]
    public private(set) var noteEditors: [ChalkNoteEditor] = []
    public private(set) var nextStampNumber: Int = 1

    public let undoManager = UndoManager()
    public var noteEventWirer: ((ChalkNoteEditor) -> Void)?

    public weak var canvasView: NSView?
    public weak var strokeHost: NSView?
    public weak var paletteDock: NSView?

    private var clipboardBuffer: [ClipboardSnapshot] = []
    private var consecutivePastes: Int = 0

    public init() {
        undoManager.groupsByEvent = false
    }

    public func attachViews(canvasView: NSView, strokeHost: NSView, paletteDock: NSView) {
        self.canvasView = canvasView
        self.strokeHost = strokeHost
        self.paletteDock = paletteDock
    }

    public var strokeCount: Int { strokeLayers.count }
    public var noteCount: Int { noteEditors.count }
    public var noteTexts: [String] { noteEditors.map(\.string) }

    public func recordUndoGroup(_ body: () -> Void) {
        if undoManager.isUndoing || undoManager.isRedoing {
            body()
            return
        }
        undoManager.beginUndoGrouping()
        body()
        undoManager.endUndoGrouping()
    }

    // MARK: - Stamp Numbering & Labels

    public func consumeNextStampNumber() -> Int {
        let current = nextStampNumber
        nextStampNumber += 1
        return current
    }

    public func recalculateNextStampNumber() {
        let maxExisting = stampLabels().compactMap { Int($0) }.max() ?? 0
        nextStampNumber = maxExisting + 1
    }

    public func stampLabels() -> [String] {
        strokeLayers.compactMap { ($0.sublayers?.compactMap { $0 as? CATextLayer }.first?.string) as? String }
    }

    public func attachStampLabel(
        _ text: String,
        fontSize: CGFloat,
        to layer: CAShapeLayer,
        bounds: CGRect,
        backingScale: CGFloat
    ) {
        let textLayer = CATextLayer()
        textLayer.string = text
        textLayer.font = NSFont.systemFont(ofSize: fontSize, weight: .bold)
        textLayer.fontSize = fontSize
        textLayer.foregroundColor = NSColor.white.cgColor
        textLayer.alignmentMode = .center
        textLayer.contentsScale = backingScale
        layer.addSublayer(textLayer)
        recenterSublayerLabels(in: layer, bounds: bounds)
    }

    public func recenterSublayerLabels(in layer: CAShapeLayer, bounds: CGRect) {
        guard let sublayers = layer.sublayers else { return }
        for sub in sublayers {
            if let text = sub as? CATextLayer {
                text.frame = CGRect(
                    x: bounds.minX,
                    y: bounds.midY - text.fontSize * 0.62,
                    width: bounds.width,
                    height: text.fontSize * 1.25
                )
            }
        }
    }

    // MARK: - Add & Remove Items

    public func addStroke(_ shape: CAShapeLayer, gradient: CAGradientLayer?, recordUndo: Bool = true) {
        strokeLayers.append(shape)
        if let gradient {
            gradient.mask = shape
            gradientMaskPairs[shape] = gradient
            strokeHost?.layer?.addSublayer(gradient)
        } else {
            strokeHost?.layer?.addSublayer(shape)
        }
        recalculateNextStampNumber()
        if recordUndo {
            recordUndoGroup {
                registerAddStrokeUndo(shape: shape, gradient: gradient)
            }
        }
    }

    public func addNote(_ editor: ChalkNoteEditor, recordUndo: Bool = true) {
        noteEventWirer?(editor)
        if let paletteDock {
            canvasView?.addSubview(editor, positioned: .below, relativeTo: paletteDock)
        } else {
            canvasView?.addSubview(editor)
        }
        noteEditors.append(editor)
        if recordUndo {
            recordUndoGroup {
                registerAddNoteUndo(editor)
            }
        }
    }

    public func removeStroke(_ shape: CAShapeLayer) {
        let grad = gradientMaskPairs.removeValue(forKey: shape)
        grad?.removeFromSuperlayer()
        shape.removeFromSuperlayer()
        strokeLayers.removeAll { $0 === shape }
        recalculateNextStampNumber()
    }

    public func removeNote(_ editor: ChalkNoteEditor) {
        editor.removeFromSuperview()
        noteEditors.removeAll { $0 === editor }
    }

    public func pruneEmptyNotes() {
        for editor in noteEditors where editor.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            removeNote(editor)
        }
    }

    public func removeItems(_ items: [CanvasItem]) {
        guard !items.isEmpty else { return }
        var removedStrokes: [(CAShapeLayer, CAGradientLayer?)] = []
        var removedNotes: [ChalkNoteEditor] = []
        for item in items {
            switch item {
            case .stroke(let layer):
                let grad = gradientMaskPairs[layer]
                removedStrokes.append((layer, grad))
                removeStroke(layer)
            case .note(let editor):
                removedNotes.append(editor)
                removeNote(editor)
            }
        }
        recordUndoGroup {
            registerBatchRemoveUndo(strokes: removedStrokes, notes: removedNotes)
        }
    }

    public func clearAll() {
        for shape in strokeLayers {
            gradientMaskPairs[shape]?.removeFromSuperlayer()
            shape.removeFromSuperlayer()
        }
        strokeLayers.removeAll()
        gradientMaskPairs.removeAll()

        for editor in noteEditors {
            editor.removeFromSuperview()
        }
        noteEditors.removeAll()
        nextStampNumber = 1
        undoManager.removeAllActions()
    }

    // MARK: - Hit-Testing & Geometry Queries

    public func hitTest(at point: CGPoint) -> CanvasItem? {
        for note in noteEditors.reversed() where note.frame.insetBy(dx: -6, dy: -6).contains(point) {
            return .note(note)
        }
        for shape in strokeLayers.reversed() {
            if let path = shape.path {
                let hitPath = path.copy(
                    strokingWithWidth: max(12, shape.lineWidth + 8),
                    lineCap: .round,
                    lineJoin: .round,
                    miterLimit: 4
                )
                if hitPath.contains(point) { return .stroke(shape) }
                let filled = (shape.fillColor?.alpha ?? 0) > 0.01
                if filled && path.contains(point) { return .stroke(shape) }
            }
        }
        return nil
    }

    public func itemsIntersecting(_ rect: CGRect) -> [CanvasItem] {
        var hits: [CanvasItem] = []
        for shape in strokeLayers {
            if let bounds = shape.path?.boundingBoxOfPath, bounds.intersects(rect) {
                hits.append(.stroke(shape))
            }
        }
        for note in noteEditors where note.frame.intersects(rect) {
            hits.append(.note(note))
        }
        return hits
    }

    public func bounds(of item: CanvasItem) -> CGRect {
        switch item {
        case .stroke(let layer):
            return (layer.path?.boundingBoxOfPath ?? .zero).insetBy(dx: -6, dy: -6)
        case .note(let editor):
            return editor.frame.insetBy(dx: -4, dy: -4)
        }
    }

    // MARK: - Copy & Paste

    @discardableResult
    public func copyItems(_ items: Set<CanvasItem>) -> Int {
        guard !items.isEmpty else { return 0 }
        consecutivePastes = 0
        clipboardBuffer = items.compactMap { item in
            switch item {
            case .stroke(let layer):
                let grad = gradientMaskPairs[layer]
                let label = layer.sublayers?.compactMap { $0 as? CATextLayer }.first
                return ClipboardSnapshot(
                    path: layer.path,
                    strokeColor: layer.strokeColor,
                    fillColor: layer.fillColor,
                    lineWidth: layer.lineWidth,
                    hasGradient: grad != nil,
                    gradientColors: grad?.colors as? [CGColor],
                    noteText: nil,
                    noteOrigin: nil,
                    noteFontSize: 0,
                    noteColor: .clear,
                    noteRandomColor: false,
                    labelText: label?.string as? String,
                    labelFontSize: label?.fontSize ?? 0,
                    shadowOpacity: layer.shadowOpacity
                )
            case .note(let editor):
                return ClipboardSnapshot(
                    path: nil,
                    strokeColor: nil,
                    fillColor: nil,
                    lineWidth: 0,
                    hasGradient: false,
                    gradientColors: nil,
                    noteText: editor.string,
                    noteOrigin: editor.frame.origin,
                    noteFontSize: editor.noteFontSize,
                    noteColor: editor.noteColor,
                    noteRandomColor: editor.useRandomGradientText
                )
            }
        }
        return clipboardBuffer.count
    }

    public func pasteItems(canvasBounds: CGRect, backingScale: CGFloat) {
        guard !clipboardBuffer.isEmpty else { return }
        consecutivePastes += 1
        let shift = CGFloat(consecutivePastes) * 20.0
        var tx = CGAffineTransform(translationX: shift, y: -shift)

        recordUndoGroup {
            for snap in clipboardBuffer {
                if let path = snap.path, let offsetPath = path.copy(using: &tx) {
                    let clone = CAShapeLayer()
                    clone.frame = canvasBounds
                    clone.path = offsetPath
                    clone.strokeColor = snap.strokeColor
                    clone.fillColor = snap.fillColor
                    clone.lineWidth = snap.lineWidth
                    clone.lineJoin = .round
                    clone.lineCap = .round
                    if snap.shadowOpacity > 0 {
                        clone.shadowColor = NSColor.black.cgColor
                        clone.shadowOpacity = snap.shadowOpacity
                        clone.shadowRadius = 4
                        clone.shadowOffset = CGSize(width: 0, height: -2)
                    }
                    if let labelText = snap.labelText {
                        attachStampLabel(
                            labelText,
                            fontSize: snap.labelFontSize,
                            to: clone,
                            bounds: offsetPath.boundingBoxOfPath,
                            backingScale: backingScale
                        )
                    }

                    if snap.hasGradient {
                        let grad = CAGradientLayer()
                        grad.frame = canvasBounds
                        grad.colors = snap.gradientColors
                        grad.startPoint = CGPoint(x: 0, y: 0)
                        grad.endPoint = CGPoint(x: 1, y: 1)
                        addStroke(clone, gradient: grad, recordUndo: false)
                        registerAddStrokeUndo(shape: clone, gradient: grad)
                    } else {
                        addStroke(clone, gradient: nil, recordUndo: false)
                        registerAddStrokeUndo(shape: clone, gradient: nil)
                    }
                } else if let text = snap.noteText, let origin = snap.noteOrigin {
                    let editor = ChalkNoteEditor(
                        origin: CGPoint(x: origin.x + shift, y: origin.y - shift + snap.noteFontSize * 0.8),
                        fontSize: snap.noteFontSize,
                        color: snap.noteColor,
                        randomColor: snap.noteRandomColor,
                        maxWidth: 400,
                        showHint: false
                    )
                    editor.string = text
                    editor.isEditingLocked = true
                    editor.resizeToFitContent()
                    addNote(editor, recordUndo: false)
                    registerAddNoteUndo(editor)
                }
            }
        }
    }

    // MARK: - Translation Undo & Auto-Fade

    public func recordTranslationUndo(
        previousPaths: [CAShapeLayer: CGPath],
        previousOrigins: [ChalkNoteEditor: CGPoint],
        onChanged: @escaping () -> Void
    ) {
        recordUndoGroup {
            registerTranslationUndoStep(paths: previousPaths, origins: previousOrigins, onChanged: onChanged)
        }
    }

    private func registerTranslationUndoStep(
        paths: [CAShapeLayer: CGPath],
        origins: [ChalkNoteEditor: CGPoint],
        onChanged: @escaping () -> Void
    ) {
        undoManager.registerUndo(withTarget: self) { target in
            var redoPaths: [CAShapeLayer: CGPath] = [:]
            var redoOrigins: [ChalkNoteEditor: CGPoint] = [:]
            for (layer, path) in paths {
                if let cur = layer.path { redoPaths[layer] = cur }
                layer.path = path
                target.recenterSublayerLabels(in: layer, bounds: path.boundingBoxOfPath)
                if let grad = target.gradientMaskPairs[layer] { grad.mask = layer }
            }
            for (editor, origin) in origins {
                redoOrigins[editor] = editor.frame.origin
                editor.setFrameOrigin(origin)
            }
            onChanged()
            target.registerTranslationUndoStep(paths: redoPaths, origins: redoOrigins, onChanged: onChanged)
        }
    }

    public func scheduleAutoFade(shape: CAShapeLayer, gradient: CAGradientLayer?, delaySeconds: Double) {
        let delay = max(0.4, delaySeconds)
        Task { @MainActor [weak self, weak shape, weak gradient] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self, let shape else { return }
            let targetLayer: CALayer = gradient ?? shape
            CATransaction.begin()
            CATransaction.setCompletionBlock { [weak self, weak shape] in
                Task { @MainActor in
                    guard let self, let shape else { return }
                    self.removeStroke(shape)
                }
            }
            let anim = CABasicAnimation(keyPath: "opacity")
            anim.fromValue = 1.0
            anim.toValue = 0.0
            anim.duration = 0.35
            anim.fillMode = .forwards
            anim.isRemovedOnCompletion = false
            targetLayer.add(anim, forKey: "airchalk.fade")
            CATransaction.commit()
        }
    }

    public func scheduleAutoFade(note: ChalkNoteEditor, delaySeconds: Double) {
        let delay = max(0.4, delaySeconds)
        Task { @MainActor [weak self, weak note] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self, let note else { return }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.35
                note.animator().alphaValue = 0.0
            }, completionHandler: { [weak self, weak note] in
                Task { @MainActor in
                    guard let self, let note else { return }
                    self.removeNote(note)
                }
            })
        }
    }

    // MARK: - Undo Registration Helpers

    private func registerAddStrokeUndo(shape: CAShapeLayer, gradient: CAGradientLayer?) {
        undoManager.registerUndo(withTarget: self) { target in
            target.removeStroke(shape)
            target.undoManager.registerUndo(withTarget: target) { redoTarget in
                redoTarget.addStroke(shape, gradient: gradient, recordUndo: false)
                redoTarget.registerAddStrokeUndo(shape: shape, gradient: gradient)
            }
        }
    }

    private func registerAddNoteUndo(_ editor: ChalkNoteEditor) {
        undoManager.registerUndo(withTarget: self) { target in
            target.removeNote(editor)
            target.undoManager.registerUndo(withTarget: target) { redoTarget in
                redoTarget.addNote(editor, recordUndo: false)
                redoTarget.registerAddNoteUndo(editor)
            }
        }
    }

    private func registerBatchRemoveUndo(
        strokes: [(CAShapeLayer, CAGradientLayer?)],
        notes: [ChalkNoteEditor]
    ) {
        undoManager.registerUndo(withTarget: self) { target in
            for (shape, grad) in strokes {
                target.addStroke(shape, gradient: grad, recordUndo: false)
            }
            for note in notes {
                target.addNote(note, recordUndo: false)
            }
            target.undoManager.registerUndo(withTarget: target) { redoTarget in
                for (shape, _) in strokes {
                    redoTarget.removeStroke(shape)
                }
                for note in notes {
                    redoTarget.removeNote(note)
                }
                redoTarget.registerBatchRemoveUndo(strokes: strokes, notes: notes)
            }
        }
    }
}
