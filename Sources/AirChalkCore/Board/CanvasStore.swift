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
    public let noteContainerWidth: CGFloat
    public let noteFontSize: CGFloat
    public let noteColor: NSColor
    public let noteRandomColor: Bool
    public var labelText: String? = nil
    public var labelFontSize: CGFloat = 0
    public var shadowOpacity: Float = 0
}

private struct StrokeUndoPayload: @unchecked Sendable {
    let shape: CAShapeLayer
    let gradient: CAGradientLayer?
}

private struct NoteUndoPayload: @unchecked Sendable {
    let editor: ChalkNoteEditor
}

private struct BatchRemovePayload: @unchecked Sendable {
    let strokes: [(CAShapeLayer, CAGradientLayer?)]
    let notes: [ChalkNoteEditor]
}

private struct TranslationUndoPayload: @unchecked Sendable {
    let paths: [CAShapeLayer: CGPath]
    let origins: [ChalkNoteEditor: CGPoint]
    let onChanged: @MainActor () -> Void
}

private struct NoteTextUndoPayload: @unchecked Sendable {
    let editor: ChalkNoteEditor
    let targetText: String
    let inverseText: String
}

@MainActor
public final class CanvasStore {
    public private(set) var strokeLayers: [CAShapeLayer] = []
    public private(set) var gradientMaskPairs: [CAShapeLayer: CAGradientLayer] = [:]
    public private(set) var noteEditors: [ChalkNoteEditor] = []
    public private(set) var nextStampNumber: Int = 1

    public let undoManager = UndoManager()
    public var noteEventWirer: ((ChalkNoteEditor) -> Void)?
    public var onItemRemoved: ((CanvasItem) -> Void)?

    public weak var canvasView: NSView?
    public weak var strokeHost: NSView?
    public weak var paletteDock: NSView?

    private var clipboardBuffer: [ClipboardSnapshot] = []
    private var consecutivePastes: Int = 0
    private var autoFadeTasks: [ObjectIdentifier: Task<Void, Never>] = [:]

    public init() {
        undoManager.groupsByEvent = false
    }

    deinit {
        for (_, task) in autoFadeTasks {
            task.cancel()
        }
    }

    public func attachViews(canvasView: NSView, strokeHost: NSView, paletteDock: NSView) {
        self.canvasView = canvasView
        self.strokeHost = strokeHost
        self.paletteDock = paletteDock
    }

    public var strokeCount: Int { strokeLayers.count }
    public var noteCount: Int { noteEditors.count }
    public var noteTexts: [String] { noteEditors.map(\.string) }

    public func contains(_ item: CanvasItem) -> Bool {
        switch item {
        case .stroke(let layer):
            return strokeLayers.contains { $0 === layer }
        case .note(let editor):
            return noteEditors.contains { $0 === editor }
        }
    }

    public func resizeLayerFrames(to newBounds: CGRect) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for shape in strokeLayers {
            shape.frame = newBounds
            gradientMaskPairs[shape]?.frame = newBounds
        }
        CATransaction.commit()
    }

    public func recordUndoGroup(_ body: () -> Void) {
        if undoManager.isUndoing || undoManager.isRedoing {
            body()
            return
        }
        undoManager.beginUndoGrouping()
        body()
        undoManager.endUndoGrouping()
    }

    // MARK: - Stamp Numbering & Adaptive Contrast Labels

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
        textLayer.foregroundColor = Self.contrastingLabelColor(for: layer.fillColor)
        textLayer.alignmentMode = .center
        textLayer.contentsScale = backingScale
        layer.addSublayer(textLayer)
        recenterSublayerLabels(in: layer, bounds: bounds)
    }

    private static func contrastingLabelColor(for fill: CGColor?) -> CGColor {
        guard let fill,
              let rgb = NSColor(cgColor: fill)?.usingColorSpace(.sRGB) else {
            return NSColor.white.cgColor
        }
        let lum = 0.2126 * rgb.redComponent + 0.7152 * rgb.greenComponent + 0.0722 * rgb.blueComponent
        return lum > 0.68
            ? NSColor(srgbRed: 0.08, green: 0.09, blue: 0.11, alpha: 1.0).cgColor
            : NSColor.white.cgColor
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

    public func cancelAutoFade(for object: AnyObject) {
        let id = ObjectIdentifier(object)
        autoFadeTasks[id]?.cancel()
        autoFadeTasks.removeValue(forKey: id)
    }

    public func addStroke(_ shape: CAShapeLayer, gradient: CAGradientLayer?, recordUndo: Bool = true) {
        cancelAutoFade(for: shape)
        shape.removeAnimation(forKey: "airchalk.fade")
        shape.opacity = 1.0
        gradient?.removeAnimation(forKey: "airchalk.fade")
        gradient?.opacity = 1.0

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
        cancelAutoFade(for: editor)
        editor.alphaValue = 1.0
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
        cancelAutoFade(for: shape)
        let grad = gradientMaskPairs.removeValue(forKey: shape)
        grad?.removeFromSuperlayer()
        shape.removeFromSuperlayer()
        strokeLayers.removeAll { $0 === shape }
        recalculateNextStampNumber()
        onItemRemoved?(.stroke(shape))
    }

    public func removeNote(_ editor: ChalkNoteEditor) {
        cancelAutoFade(for: editor)
        editor.removeFromSuperview()
        noteEditors.removeAll { $0 === editor }
        onItemRemoved?(.note(editor))
    }

    public func finalizeEditedNotes() {
        for editor in noteEditors {
            let trimmed = editor.string.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                if let previous = editor.preEditSnapshotText, !previous.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    // User cleared a previously committed note during re-edit: restore text onto editor before recording undoable removal!
                    editor.string = previous
                    editor.preEditSnapshotText = nil
                    editor.resizeToFitContent()
                    removeItems([.note(editor)])
                } else {
                    removeNote(editor)
                }
            } else if let previous = editor.preEditSnapshotText, previous != editor.string {
                let newText = editor.string
                editor.preEditSnapshotText = nil
                recordNoteTextUndo(editor: editor, from: previous, to: newText)
            } else {
                editor.preEditSnapshotText = nil
            }
        }
    }

    public func removeItems(_ items: [CanvasItem]) {
        guard !items.isEmpty else { return }
        var removedStrokes: [(CAShapeLayer, CAGradientLayer?)] = []
        var removedNotes: [ChalkNoteEditor] = []
        for item in items where contains(item) {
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
        guard !removedStrokes.isEmpty || !removedNotes.isEmpty else { return }
        recordUndoGroup {
            registerBatchRemoveUndo(strokes: removedStrokes, notes: removedNotes)
        }
    }

    public func clearAll() {
        for (_, task) in autoFadeTasks {
            task.cancel()
        }
        autoFadeTasks.removeAll()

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
        let valid = items.filter { contains($0) }
        guard !valid.isEmpty else { return 0 }
        consecutivePastes = 0
        clipboardBuffer = valid.compactMap { item in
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
                    noteContainerWidth: 0,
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
                    noteContainerWidth: editor.textContainer?.size.width ?? 400,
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
                        origin: origin,
                        fontSize: snap.noteFontSize,
                        color: snap.noteColor,
                        randomColor: snap.noteRandomColor,
                        maxWidth: max(240, snap.noteContainerWidth),
                        showHint: false
                    )
                    editor.string = text
                    editor.isEditingLocked = true
                    addNote(editor, recordUndo: false)
                    editor.setFrameOrigin(CGPoint(x: origin.x + shift, y: origin.y - shift))
                    editor.resizeToFitContent()
                    registerAddNoteUndo(editor)
                }
            }
        }
    }

    // MARK: - Translation & Text Undo + Auto-Fade

    public func recordTranslationUndo(
        previousPaths: [CAShapeLayer: CGPath],
        previousOrigins: [ChalkNoteEditor: CGPoint],
        onChanged: @escaping @MainActor () -> Void
    ) {
        recordUndoGroup {
            registerTranslationUndoStep(paths: previousPaths, origins: previousOrigins, onChanged: onChanged)
        }
    }

    private func registerTranslationUndoStep(
        paths: [CAShapeLayer: CGPath],
        origins: [ChalkNoteEditor: CGPoint],
        onChanged: @escaping @MainActor () -> Void
    ) {
        let payload = TranslationUndoPayload(paths: paths, origins: origins, onChanged: onChanged)
        undoManager.registerUndo(withTarget: self) { target in
            MainActor.assumeIsolated {
                var redoPaths: [CAShapeLayer: CGPath] = [:]
                var redoOrigins: [ChalkNoteEditor: CGPoint] = [:]
                for (layer, path) in payload.paths {
                    if let cur = layer.path { redoPaths[layer] = cur }
                    layer.path = path
                    target.recenterSublayerLabels(in: layer, bounds: path.boundingBoxOfPath)
                    if let grad = target.gradientMaskPairs[layer] { grad.mask = layer }
                }
                for (editor, origin) in payload.origins {
                    redoOrigins[editor] = editor.frame.origin
                    editor.setFrameOrigin(origin)
                }
                payload.onChanged()
                target.registerTranslationUndoStep(paths: redoPaths, origins: redoOrigins, onChanged: payload.onChanged)
            }
        }
    }

    private func recordNoteTextUndo(editor: ChalkNoteEditor, from oldText: String, to newText: String) {
        recordUndoGroup {
            registerNoteTextStep(editor: editor, targetText: oldText, inverseText: newText)
        }
    }

    private func registerNoteTextStep(editor: ChalkNoteEditor, targetText: String, inverseText: String) {
        let payload = NoteTextUndoPayload(editor: editor, targetText: targetText, inverseText: inverseText)
        undoManager.registerUndo(withTarget: self) { target in
            MainActor.assumeIsolated {
                payload.editor.string = payload.targetText
                payload.editor.resizeToFitContent()
                target.registerNoteTextStep(
                    editor: payload.editor,
                    targetText: payload.inverseText,
                    inverseText: payload.targetText
                )
            }
        }
    }

    public func scheduleAutoFade(shape: CAShapeLayer, gradient: CAGradientLayer?, delaySeconds: Double) {
        cancelAutoFade(for: shape)
        let id = ObjectIdentifier(shape)
        let delay = max(0.4, delaySeconds)
        autoFadeTasks[id] = Task { @MainActor [weak self, weak shape, weak gradient] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self, let shape, self.strokeLayers.contains(where: { $0 === shape }) else { return }
            let targetLayer: CALayer = gradient ?? shape
            CATransaction.begin()
            CATransaction.setCompletionBlock { [weak self, weak shape] in
                Task { @MainActor in
                    guard let self, let shape, self.strokeLayers.contains(where: { $0 === shape }) else { return }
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
        cancelAutoFade(for: note)
        let id = ObjectIdentifier(note)
        let delay = max(0.4, delaySeconds)
        autoFadeTasks[id] = Task { @MainActor [weak self, weak note] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self, let note, self.noteEditors.contains(where: { $0 === note }) else { return }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.35
                note.animator().alphaValue = 0.0
            }, completionHandler: { [weak self, weak note] in
                Task { @MainActor in
                    guard let self, let note, self.noteEditors.contains(where: { $0 === note }) else { return }
                    self.removeNote(note)
                }
            })
        }
    }

    // MARK: - Concurrency-Safe Undo Registration Helpers

    private func registerAddStrokeUndo(shape: CAShapeLayer, gradient: CAGradientLayer?) {
        let payload = StrokeUndoPayload(shape: shape, gradient: gradient)
        undoManager.registerUndo(withTarget: self) { target in
            MainActor.assumeIsolated {
                target.removeStroke(payload.shape)
                target.undoManager.registerUndo(withTarget: target) { redoTarget in
                    MainActor.assumeIsolated {
                        redoTarget.addStroke(payload.shape, gradient: payload.gradient, recordUndo: false)
                        redoTarget.registerAddStrokeUndo(shape: payload.shape, gradient: payload.gradient)
                    }
                }
            }
        }
    }

    private func registerAddNoteUndo(_ editor: ChalkNoteEditor) {
        let payload = NoteUndoPayload(editor: editor)
        undoManager.registerUndo(withTarget: self) { target in
            MainActor.assumeIsolated {
                target.removeNote(payload.editor)
                target.undoManager.registerUndo(withTarget: target) { redoTarget in
                    MainActor.assumeIsolated {
                        redoTarget.addNote(payload.editor, recordUndo: false)
                        redoTarget.registerAddNoteUndo(payload.editor)
                    }
                }
            }
        }
    }

    private func registerBatchRemoveUndo(
        strokes: [(CAShapeLayer, CAGradientLayer?)],
        notes: [ChalkNoteEditor]
    ) {
        let payload = BatchRemovePayload(strokes: strokes, notes: notes)
        undoManager.registerUndo(withTarget: self) { target in
            MainActor.assumeIsolated {
                for (shape, grad) in payload.strokes {
                    target.addStroke(shape, gradient: grad, recordUndo: false)
                }
                for note in payload.notes {
                    target.addNote(note, recordUndo: false)
                }
                target.undoManager.registerUndo(withTarget: target) { redoTarget in
                    MainActor.assumeIsolated {
                        for (shape, _) in payload.strokes {
                            redoTarget.removeStroke(shape)
                        }
                        for note in payload.notes {
                            redoTarget.removeNote(note)
                        }
                        redoTarget.registerBatchRemoveUndo(strokes: payload.strokes, notes: payload.notes)
                    }
                }
            }
        }
    }
}
