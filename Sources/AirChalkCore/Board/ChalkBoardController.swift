import AppKit
import QuartzCore

@MainActor
public final class ChalkBoardController: NSViewController {
    private enum CanvasItem: Hashable {
        case stroke(CAShapeLayer)
        case note(ChalkNoteEditor)
    }

    private struct ClipboardSnapshot {
        let path: CGPath?
        let strokeColor: CGColor?
        let fillColor: CGColor?
        let lineWidth: CGFloat
        let hasGradient: Bool
        let gradientColors: [CGColor]?
        let noteText: String?
        let noteOrigin: CGPoint?
        let noteFontSize: CGFloat
        let noteColor: NSColor
        let noteRandomColor: Bool
        var labelText: String? = nil
        var labelFontSize: CGFloat = 0
        var shadowOpacity: Float = 0
    }

    public var onRequestStop: (() -> Void)?
    public var onRequestSaveSnapshot: ((NSScreen) -> Void)?
    public var onRequestCopySnapshot: ((NSScreen) -> Void)?
    public var onRequestToggleCheatsheet: (() -> Void)?
    public var onShowStatusBanner: ((String) -> Void)?

    private let boardPrefs = BoardPrefs.shared
    private let generalPrefs = GeneralPrefs.shared

    private var activeTool: ChalkTool = .freehand
    private var previousDrawingTool: ChalkTool = .freehand
    private var activeColor: NSColor = BoardPrefs.shared.swatchColor(at: 0)
    private var gradientEnabled = false
    private var highlighterEnabled = false
    private var backdropMode: CanvasBackdropMode = .transparent
    private var frostedBackdropView: NSVisualEffectView?
    private var touchDrawEnabled = false
    private var nextStampNumber = 1

    private var activeSmoother: StrokeSmoother?
    private var activeShapeLayer: CAShapeLayer?
    private var activeGradientLayer: CAGradientLayer?
    private var dragOrigin: CGPoint = .zero
    private var constrainedMode = false
    private var fillShapeMode = false
    private var invertedAutoFade = false

    private var gradientMaskPairs: [CAShapeLayer: CAGradientLayer] = [:]
    private var strokeLayers: [CAShapeLayer] = []
    private var noteEditors: [ChalkNoteEditor] = []

    private var selectionMode = false
    private var selectedItems: Set<CanvasItem> = []
    private var highlightFrames: [CanvasItem: CAShapeLayer] = [:]
    private var marqueeLayer: CAShapeLayer?
    private var marqueeOrigin: CGPoint = .zero
    private var draggingSelection = false
    private var selectionDragStart: CGPoint = .zero
    private var savedStrokePaths: [CAShapeLayer: CGPath] = [:]
    private var savedNoteOrigins: [ChalkNoteEditor: CGPoint] = [:]

    private var clipboardBuffer: [ClipboardSnapshot] = []
    private var consecutivePastes = 0

    private let paletteDock = FloatingPaletteView(frame: .zero)
    private let cursorBadge = CursorToolBadgeView(frame: .zero)
    // Strokes live in their own layer-hosting subview so AppKit subview ordering (blur, notes, dock) stays predictable.
    private let strokeHost = NSView()
    private var trackingArea: NSTrackingArea?

    private var localKeyMonitor: Any?
    private var localFlagsMonitor: Any?
    private var globalFlagsMonitor: Any?

    private let canvasUndo = UndoManager()

    public override func loadView() {
        let canvas = NSView(frame: NSRect(x: 0, y: 0, width: 1280, height: 800))
        canvas.wantsLayer = true
        canvas.layer?.backgroundColor = NSColor.clear.cgColor
        strokeHost.frame = canvas.bounds
        strokeHost.autoresizingMask = [.width, .height]
        strokeHost.wantsLayer = true
        canvas.addSubview(strokeHost)
        self.view = canvas
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        canvasUndo.groupsByEvent = false
        setupPaletteDock()
        setupCursorBadge()
        observeSettings()
    }

    private func recordUndoGroup(_ body: () -> Void) {
        if canvasUndo.isUndoing || canvasUndo.isRedoing {
            body()
            return
        }
        canvasUndo.beginUndoGrouping()
        body()
        canvasUndo.endUndoGrouping()
    }

    private func setupPaletteDock() {
        paletteDock.onSelectTool = { [weak self] tool in self?.selectTool(tool) }
        paletteDock.onSelectColorIndex = { [weak self] idx in self?.selectSwatch(index: idx) }
        paletteDock.onToggleGradient = { [weak self] in self?.toggleGradient() }
        paletteDock.onCycleStrokeWidth = { [weak self] in self?.cycleStrokeWidthPreset() }
        paletteDock.onToggleHighlighter = { [weak self] in self?.perform(.toggleHighlighter) }
        paletteDock.onCycleBackdrop = { [weak self] in self?.perform(.toggleWhiteboard) }
        paletteDock.onUndo = { [weak self] in self?.perform(.undo) }
        paletteDock.onSnapshot = { [weak self] in self?.perform(.saveSnapshot) }
        paletteDock.onErase = { [weak self] in self?.eraseSelectionOrAll() }
        paletteDock.onClose = { [weak self] in self?.onRequestStop?() }
        view.addSubview(paletteDock)
        syncPaletteVisualState()
    }

    private func syncPaletteVisualState() {
        paletteDock.updateSelection(
            tool: activeTool,
            gradientActive: gradientEnabled,
            highlighterActive: highlighterEnabled,
            backdropActive: backdropMode != .transparent
        )
    }

    private func cycleStrokeWidthPreset() {
        let presets: [Double] = [3, 6, 12, 20]
        let current = boardPrefs.strokeWidth
        let next = presets.first(where: { $0 > current + 0.5 }) ?? presets[0]
        boardPrefs.strokeWidth = next
        onShowStatusBanner?("\(L10n.text("set.line_weight")): \(Int(next)) pt")
    }

    private func setupCursorBadge() {
        cursorBadge.isHidden = !boardPrefs.showCursorBadge
        cursorBadge.update(tool: activeTool, color: activeColor, isGradient: gradientEnabled)
        view.addSubview(cursorBadge)
    }

    private func observeSettings() {
        NotificationCenter.default.addObserver(
            forName: AirChalkEvents.paletteUpdated,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.paletteDock.refreshSwatches()
            }
        }
    }

    public func prepareSession(showControls: Bool) {
        if !boardPrefs.preserveCanvasBetweenSessions {
            clearCanvasImmediate()
        }
        paletteDock.isHidden = !showControls
        recenterPaletteDock()
        installTrackingArea()
        installInputMonitors()
        syncPassthroughState(for: NSEvent.modifierFlags)
        cursorBadge.isHidden = !boardPrefs.showCursorBadge
        cursorBadge.update(tool: activeTool, color: activeColor, isGradient: gradientEnabled)
    }

    public func teardownSession() {
        removeInputMonitors()
        exitSelectionMode()
        finishActiveNoteEditing()
    }

    public func recenterPaletteDock() {
        let size = paletteDock.frame.size
        let x = max(12, (view.bounds.width - size.width) / 2.0)
        var y: CGFloat = 44
        if let screen = view.window?.screen ?? NSScreen.screenContainingPointer {
            let bottomInset = max(0, screen.visibleFrame.minY - screen.frame.minY)
            y = max(44, bottomInset + 24)
        }
        paletteDock.setFrameOrigin(CGPoint(x: x, y: y))
    }

    public func setControlsVisible(_ visible: Bool) {
        paletteDock.isHidden = !visible
        if visible { recenterPaletteDock() }
    }

    private func installTrackingArea() {
        if let existing = trackingArea { view.removeTrackingArea(existing) }
        let area = NSTrackingArea(
            rect: view.bounds,
            options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        view.addTrackingArea(area)
        trackingArea = area
    }

    private func installInputMonitors() {
        removeInputMonitors()
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if self.handleKeyDown(event) { return nil }
            return event
        }
        localFlagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handleModifierChange(event.modifierFlags)
            return event
        }
        globalFlagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            Task { @MainActor in
                self?.handleModifierChange(event.modifierFlags)
            }
        }
    }

    private func removeInputMonitors() {
        if let m = localKeyMonitor { NSEvent.removeMonitor(m); localKeyMonitor = nil }
        if let m = localFlagsMonitor { NSEvent.removeMonitor(m); localFlagsMonitor = nil }
        if let m = globalFlagsMonitor { NSEvent.removeMonitor(m); globalFlagsMonitor = nil }
    }

    // MARK: - Passthrough & Modifiers

    private func handleModifierChange(_ flags: NSEvent.ModifierFlags) {
        syncPassthroughState(for: flags)
        let cmdDown = flags.contains(.command)
        if cmdDown && !selectionMode {
            selectionMode = true
            NSCursor.arrow.set()
        } else if !cmdDown && selectionMode && !draggingSelection {
            // Keep the selection after releasing ⌘ so Delete / arrows / E / ⌘C still act on it.
            if selectedItems.isEmpty {
                exitSelectionMode()
            } else {
                selectionMode = false
                marqueeLayer?.removeFromSuperlayer()
                marqueeLayer = nil
            }
        }
    }

    public func releaseSelectionModifier() {
        handleModifierChange([])
    }

    public static func shouldIgnoreMouseEvents(passthroughFirst: Bool, triggerPressed: Bool) -> Bool {
        passthroughFirst ? !triggerPressed : triggerPressed
    }

    public static func effectiveLineWidth(base: CGFloat, pressure: Float, isStylus: Bool) -> CGFloat {
        guard isStylus && pressure > 0 else { return base }
        let clamped = CGFloat(min(max(pressure, 0.15), 1.0))
        return max(1.0, base * (0.45 + clamped * 1.15))
    }

    private func syncPassthroughState(for flags: NSEvent.ModifierFlags) {
        let triggerPressed = flags.contains(generalPrefs.passthroughKey.eventFlag)
        let shouldIgnore = Self.shouldIgnoreMouseEvents(
            passthroughFirst: generalPrefs.passthroughFirst,
            triggerPressed: triggerPressed
        )
        applyMousePassthrough(shouldIgnore)
    }

    private func applyMousePassthrough(_ ignore: Bool) {
        guard let window = view.window else { return }
        guard window.ignoresMouseEvents != ignore else { return }
        window.ignoresMouseEvents = ignore
        if ignore {
            window.makeFirstResponder(nil)
            window.resignKey()
            cursorBadge.isHidden = true
        } else {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            cursorBadge.isHidden = !boardPrefs.showCursorBadge
        }
    }

    // MARK: - Keyboard Commands

    private func isNoteFieldFocused() -> Bool {
        guard let responder = view.window?.firstResponder else { return false }
        return responder is ChalkNoteEditor
    }

    private func handleKeyDown(_ event: NSEvent) -> Bool {
        if isNoteFieldFocused() {
            if event.keyCode == 53 { // Escape
                finishActiveNoteEditing()
                selectTool(previousDrawingTool)
                return true
            }
            return false
        }

        if event.keyCode == 53 { // Escape clears selection first, then exits board
            if !selectedItems.isEmpty {
                exitSelectionMode()
                return true
            }
            onRequestStop?()
            return true
        }

        // Delete / Backspace removes selected annotations
        if !selectedItems.isEmpty && (event.keyCode == 51 || event.keyCode == 117) {
            eraseSelectionOrAll()
            return true
        }

        // Arrow keys nudge selected annotations (Shift = 10pt, normal = 2pt)
        if !selectedItems.isEmpty {
            let step: CGFloat = event.modifierFlags.contains(.shift) ? 10 : 2
            switch event.keyCode {
            case 123: moveSelectionBy(dx: -step, dy: 0); return true
            case 124: moveSelectionBy(dx: step, dy: 0); return true
            case 125: moveSelectionBy(dx: 0, dy: -step); return true
            case 126: moveSelectionBy(dx: 0, dy: step); return true
            default: break
            }
        }

        // Configurable modifier + digits 1...9 sets line weight directly
        if event.modifierFlags.contains(boardPrefs.lineWeightDigitModifier.eventFlag),
           let chars = event.charactersIgnoringModifiers,
           let digit = Int(chars), (1...9).contains(digit) {
            boardPrefs.strokeWidth = Double(digit * 3)
            onShowStatusBanner?(String(format: L10n.text("banner.weight_digit"), digit))
            return true
        }

        guard let action = HotkeyRegistry.shared.matchBoardAction(for: event) else {
            return false
        }
        perform(action)
        return true
    }

    public var currentTool: ChalkTool { activeTool }
    public var strokeCount: Int { strokeLayers.count }
    public var noteCount: Int { noteEditors.count }
    public var currentBackdropMode: CanvasBackdropMode { backdropMode }
    public var isWhiteboardEnabled: Bool { backdropMode != .transparent }
    public var isHighlighterEnabled: Bool { highlighterEnabled }
    public var isGradientEnabled: Bool { gradientEnabled }
    public var isTouchDrawEnabled: Bool { touchDrawEnabled }
    public var upcomingStampNumber: Int { nextStampNumber }
    public var isPaletteDockVisible: Bool { !paletteDock.isHidden }
    public var noteTexts: [String] { noteEditors.map(\.string) }

    public func performAction(_ action: BoardAction) {
        perform(action)
    }

    private func perform(_ action: BoardAction) {
        switch action {
        case .toolFreehand: selectTool(.freehand)
        case .toolArrow: selectTool(.arrow)
        case .toolRectangle: selectTool(.rectangle)
        case .toolCircle: selectTool(.circle)
        case .toolStamp: selectTool(.stamp)
        case .toolNote: selectTool(.note)
        case .swatch1: selectSwatch(index: 0)
        case .swatch2: selectSwatch(index: 1)
        case .swatch3: selectSwatch(index: 2)
        case .swatch4: selectSwatch(index: 3)
        case .swatch5: selectSwatch(index: 4)
        case .toggleGradient: toggleGradient()
        case .toggleHighlighter:
            highlighterEnabled.toggle()
            syncPaletteVisualState()
            onShowStatusBanner?(highlighterEnabled ? L10n.text("banner.highlighter_on") : L10n.text("banner.highlighter_off"))
        case .toggleWhiteboard:
            applyBackdropMode(backdropMode.next)
        case .toggleTouchDraw:
            touchDrawEnabled.toggle()
            if !touchDrawEnabled, let lastPt = view.window?.mouseLocationOutsideOfEventStream {
                finishStroke(at: view.convert(lastPt, from: nil))
            }
            onShowStatusBanner?(touchDrawEnabled ? L10n.text("banner.touch_on") : L10n.text("banner.touch_off"))
        case .increaseStroke:
            boardPrefs.strokeWidth = min(30, boardPrefs.strokeWidth + 2)
            onShowStatusBanner?(String(format: L10n.text("banner.weight"), Int(boardPrefs.strokeWidth)))
        case .decreaseStroke:
            boardPrefs.strokeWidth = max(1, boardPrefs.strokeWidth - 2)
            onShowStatusBanner?(String(format: L10n.text("banner.weight"), Int(boardPrefs.strokeWidth)))
        case .eraseAll:
            eraseSelectionOrAll()
        case .undo:
            canvasUndo.undo()
        case .redo:
            canvasUndo.redo()
        case .copySelection:
            copySelectedItems()
        case .pasteSelection:
            pasteClipboardItems()
        case .saveSnapshot:
            if let screen = view.window?.screen ?? NSScreen.screenContainingPointer {
                onRequestSaveSnapshot?(screen)
            }
        case .copySnapshot:
            if let screen = view.window?.screen ?? NSScreen.screenContainingPointer {
                onRequestCopySnapshot?(screen)
            }
        case .toggleControls:
            setControlsVisible(paletteDock.isHidden)
        case .toggleCheatsheet:
            onRequestToggleCheatsheet?()
        }
    }

    private func applyBackdropMode(_ mode: CanvasBackdropMode) {
        backdropMode = mode
        frostedBackdropView?.removeFromSuperview()
        frostedBackdropView = nil

        switch mode {
        case .transparent:
            view.layer?.backgroundColor = NSColor.clear.cgColor
            onShowStatusBanner?(L10n.text("banner.backdrop_off"))
        case .whiteboard:
            view.layer?.backgroundColor = boardPrefs.backdropColor.nsColor.withAlphaComponent(1.0).cgColor
            onShowStatusBanner?(L10n.text("banner.backdrop_whiteboard"))
        case .blackboard:
            view.layer?.backgroundColor = NSColor(srgbRed: 0.08, green: 0.09, blue: 0.11, alpha: 1.0).cgColor
            onShowStatusBanner?(L10n.text("banner.backdrop_blackboard"))
        case .frosted:
            view.layer?.backgroundColor = NSColor.clear.cgColor
            let fx = NSVisualEffectView(frame: view.bounds)
            fx.autoresizingMask = [.width, .height]
            fx.material = .hudWindow
            fx.blendingMode = .behindWindow
            fx.state = .active
            view.addSubview(fx, positioned: .below, relativeTo: strokeHost)
            frostedBackdropView = fx
            onShowStatusBanner?(L10n.text("banner.backdrop_frosted"))
        }
        syncPaletteVisualState()
    }

    private func selectTool(_ tool: ChalkTool) {
        if tool != .note { previousDrawingTool = tool }
        activeTool = tool
        syncPaletteVisualState()
        cursorBadge.update(tool: tool, color: activeColor, isGradient: gradientEnabled)
    }

    private func selectSwatch(index: Int) {
        gradientEnabled = false
        activeColor = boardPrefs.swatchColor(at: index)
        syncPaletteVisualState()
        cursorBadge.update(tool: activeTool, color: activeColor, isGradient: false)
    }

    private func toggleGradient() {
        gradientEnabled.toggle()
        syncPaletteVisualState()
        cursorBadge.update(tool: activeTool, color: activeColor, isGradient: gradientEnabled)
    }

    // MARK: - Mouse Lifecycle

    public override func mouseMoved(with event: NSEvent) {
        let pt = view.convert(event.locationInWindow, from: nil)
        if boardPrefs.showCursorBadge && !paletteDock.frame.contains(pt) {
            cursorBadge.isHidden = false
            cursorBadge.setFrameOrigin(CGPoint(x: pt.x + 14, y: pt.y - 38))
        } else {
            cursorBadge.isHidden = true
        }
        if touchDrawEnabled && activeTool != .note && activeTool != .stamp {
            if activeShapeLayer == nil {
                beginStroke(at: pt, modifiers: event.modifierFlags)
            } else {
                continueStroke(at: pt, modifiers: event.modifierFlags)
            }
        }
    }

    public override func mouseDown(with event: NSEvent) {
        let pt = view.convert(event.locationInWindow, from: nil)
        if !paletteDock.isHidden && paletteDock.frame.contains(pt) { return }

        if selectionMode || event.modifierFlags.contains(.command) {
            selectionMode = true
            handleSelectionMouseDown(at: pt, shiftHeld: event.modifierFlags.contains(.shift))
            return
        }

        if !selectedItems.isEmpty {
            if let hit = itemAt(pt), selectedItems.contains(hit) {
                selectionMode = true
                beginDraggingSelection(from: pt)
                return
            }
            clearSelection()
        }

        if activeTool == .note {
            spawnNoteEditor(at: pt)
            return
        }

        if activeTool == .stamp {
            finishActiveNoteEditing()
            placeStamp(at: pt, invertedFade: event.modifierFlags.contains(.control))
            return
        }

        finishActiveNoteEditing()
        beginStroke(at: pt, modifiers: event.modifierFlags)
    }

    public override func mouseDragged(with event: NSEvent) {
        let pt = view.convert(event.locationInWindow, from: nil)
        if selectionMode {
            handleSelectionMouseDragged(at: pt)
            return
        }
        let isStylus = event.subtype == .tabletPoint || (event.pressure > 0 && event.pressure < 0.999)
        continueStroke(at: pt, modifiers: event.modifierFlags, pressure: event.pressure, isStylus: isStylus)
    }

    public override func mouseUp(with event: NSEvent) {
        let pt = view.convert(event.locationInWindow, from: nil)
        if selectionMode {
            handleSelectionMouseUp(at: pt)
            if !event.modifierFlags.contains(.command) { selectionMode = false }
            return
        }
        finishStroke(at: pt)
    }

    // MARK: - Vector Drawing Pipeline

    public func placeStamp(at point: CGPoint, invertedFade: Bool = false) {
        let number = nextStampNumber
        nextStampNumber += 1

        let radius: CGFloat = max(16, min(32, CGFloat(boardPrefs.strokeWidth) * 2.4 + 10))
        let circleRect = CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)

        let badge = CAShapeLayer()
        badge.frame = view.bounds
        badge.path = CGPath(ellipseIn: circleRect, transform: nil)
        let fill = gradientEnabled ? (GradientPalette.presets.randomElement()?.first ?? activeColor) : activeColor
        badge.fillColor = fill.cgColor
        badge.strokeColor = NSColor.white.cgColor
        badge.lineWidth = 2.2
        badge.shadowColor = NSColor.black.cgColor
        badge.shadowOpacity = 0.35
        badge.shadowRadius = 4
        badge.shadowOffset = CGSize(width: 0, height: -2)

        attachStampLabel("\(number)", fontSize: radius * 1.08, to: badge, bounds: circleRect)

        strokeLayers.append(badge)
        strokeHost.layer?.addSublayer(badge)
        recordUndoGroup {
            registerAddStrokeUndo(shape: badge, gradient: nil)
        }

        let shouldAutoFade = boardPrefs.autoFadeEnabled != invertedFade
        if shouldAutoFade {
            scheduleAutoFade(shape: badge, gradient: nil)
        }
    }

    public func beginStroke(at point: CGPoint, modifiers: NSEvent.ModifierFlags = [], pressure: Float = 0, isStylus: Bool = false) {
        guard activeTool != .note && activeTool != .stamp else { return }
        dragOrigin = point
        constrainedMode = modifiers.contains(.shift)
        fillShapeMode = modifiers.contains(.option)
        invertedAutoFade = modifiers.contains(.control)

        let shape = CAShapeLayer()
        shape.frame = view.bounds
        shape.lineWidth = Self.effectiveLineWidth(base: CGFloat(boardPrefs.strokeWidth), pressure: pressure, isStylus: isStylus)
        shape.lineJoin = .round
        shape.lineCap = .round

        let strokeNSColor = highlighterEnabled ? activeColor.withAlphaComponent(0.38) : activeColor
        shape.strokeColor = strokeNSColor.cgColor
        shape.fillColor = (fillShapeMode && (activeTool == .rectangle || activeTool == .circle))
            ? activeColor.withAlphaComponent(0.28).cgColor
            : NSColor.clear.cgColor

        if activeTool == .freehand && !constrainedMode {
            let smoother = StrokeSmoother(origin: point)
            activeSmoother = smoother
            shape.path = smoother.makePath()
        } else {
            activeSmoother = nil
            shape.path = GeometryBuilder.straightLinePath(from: point, to: point)
        }

        activeShapeLayer = shape
        strokeLayers.append(shape)

        if gradientEnabled {
            let grad = GradientPalette.makeLayer(bounds: view.bounds, mask: shape)
            activeGradientLayer = grad
            gradientMaskPairs[shape] = grad
            strokeHost.layer?.addSublayer(grad)
        } else {
            activeGradientLayer = nil
            strokeHost.layer?.addSublayer(shape)
        }

        recordUndoGroup {
            registerAddStrokeUndo(shape: shape, gradient: activeGradientLayer)
        }
    }

    public func continueStroke(at point: CGPoint, modifiers: NSEvent.ModifierFlags = [], pressure: Float = 0, isStylus: Bool = false) {
        guard let shape = activeShapeLayer else { return }
        constrainedMode = modifiers.contains(.shift)
        if isStylus && pressure > 0 {
            shape.lineWidth = Self.effectiveLineWidth(base: CGFloat(boardPrefs.strokeWidth), pressure: pressure, isStylus: true)
        }

        let updatedPath: CGPath
        switch activeTool {
        case .freehand:
            if constrainedMode {
                updatedPath = GeometryBuilder.straightLinePath(from: dragOrigin, to: point)
            } else {
                if activeSmoother == nil { activeSmoother = StrokeSmoother(origin: dragOrigin) }
                activeSmoother?.append(point)
                updatedPath = activeSmoother?.makePath() ?? GeometryBuilder.straightLinePath(from: dragOrigin, to: point)
            }
        case .arrow:
            updatedPath = GeometryBuilder.arrowPath(from: dragOrigin, to: point, strokeWidth: shape.lineWidth)
        case .rectangle:
            let rect = GeometryBuilder.boundingRect(from: dragOrigin, to: point, square: constrainedMode)
            updatedPath = GeometryBuilder.roundedRectPath(in: rect)
        case .circle:
            let rect = GeometryBuilder.boundingRect(from: dragOrigin, to: point, square: constrainedMode)
            updatedPath = GeometryBuilder.ellipsePath(in: rect)
        case .stamp, .note:
            return
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shape.path = updatedPath
        if let grad = activeGradientLayer {
            grad.mask = shape
        }
        CATransaction.commit()
    }

    public func finishStroke(at point: CGPoint) {
        guard let shape = activeShapeLayer else { return }
        let gradient = activeGradientLayer
        activeShapeLayer = nil
        activeGradientLayer = nil
        activeSmoother = nil

        let shouldAutoFade = boardPrefs.autoFadeEnabled != invertedAutoFade
        if shouldAutoFade {
            scheduleAutoFade(shape: shape, gradient: gradient)
        }
    }

    private func scheduleAutoFade(shape: CAShapeLayer, gradient: CAGradientLayer?) {
        let delay = max(0.4, boardPrefs.autoFadeSeconds)
        Task { @MainActor [weak self, weak shape, weak gradient] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self, let shape else { return }
            let targetLayer: CALayer = gradient ?? shape
            CATransaction.begin()
            CATransaction.setCompletionBlock { [weak self, weak shape] in
                Task { @MainActor in
                    guard let self, let shape else { return }
                    self.removeStrokeLayer(shape)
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

    // MARK: - Inline Note Editor

    private func spawnNoteEditor(at point: CGPoint) {
        finishActiveNoteEditing()
        let maxW = max(240, view.bounds.width - point.x - 24)
        let editor = ChalkNoteEditor(
            origin: point,
            fontSize: CGFloat(boardPrefs.noteFontSize),
            color: activeColor,
            randomColor: gradientEnabled,
            maxWidth: maxW,
            showHint: boardPrefs.showNoteHint
        )
        editor.onRequestExit = { [weak self] in
            self?.finishActiveNoteEditing()
            if let prev = self?.previousDrawingTool { self?.selectTool(prev) }
        }
        editor.onRequestReedit = { [weak self] targetEditor in
            self?.finishActiveNoteEditing()
            targetEditor.isEditingLocked = false
            self?.view.window?.makeFirstResponder(targetEditor)
        }
        view.addSubview(editor, positioned: .below, relativeTo: paletteDock)
        noteEditors.append(editor)
        view.window?.makeFirstResponder(editor)
        recordUndoGroup {
            registerAddNoteUndo(editor)
        }
    }

    public func finishActiveNoteEditing() {
        let activeEditor = view.window?.firstResponder as? ChalkNoteEditor
        view.window?.makeFirstResponder(nil)
        for editor in noteEditors where editor.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            removeNoteEditor(editor)
        }
        for editor in noteEditors {
            editor.setSelectedRange(NSRange(location: editor.string.count, length: 0))
            editor.isEditingLocked = true
        }
        if let committed = activeEditor,
           !committed.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           boardPrefs.autoFadeEnabled {
            scheduleAutoFade(note: committed)
        }
    }

    private func scheduleAutoFade(note: ChalkNoteEditor) {
        let delay = max(0.4, boardPrefs.autoFadeSeconds)
        Task { @MainActor [weak self, weak note] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self, let note else { return }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.35
                note.animator().alphaValue = 0.0
            }, completionHandler: { [weak self, weak note] in
                Task { @MainActor in
                    guard let self, let note else { return }
                    self.removeNoteEditor(note)
                }
            })
        }
    }

    // MARK: - Selection, Dragging, Copy/Paste

    private func handleSelectionMouseDown(at point: CGPoint, shiftHeld: Bool) {
        if let hit = itemAt(point) {
            if !selectedItems.contains(hit) {
                if !shiftHeld { clearSelection() }
                selectedItems.insert(hit)
                addHighlightBox(for: hit)
            }
            beginDraggingSelection(from: point)
        } else {
            if !shiftHeld { clearSelection() }
            beginMarquee(at: point)
        }
    }

    private func handleSelectionMouseDragged(at point: CGPoint) {
        if draggingSelection {
            continueDraggingSelection(to: point)
        } else if marqueeLayer != nil {
            let rect = GeometryBuilder.boundingRect(from: marqueeOrigin, to: point, square: false)
            marqueeLayer?.path = CGPath(rect: rect, transform: nil)
        }
    }

    private func handleSelectionMouseUp(at point: CGPoint) {
        if draggingSelection {
            endDraggingSelection()
        } else if let marquee = marqueeLayer {
            let rect = marquee.path?.boundingBoxOfPath ?? .zero
            marquee.removeFromSuperlayer()
            marqueeLayer = nil
            selectItemsIntersecting(rect)
        }
    }

    private func beginMarquee(at point: CGPoint) {
        marqueeOrigin = point
        let box = CAShapeLayer()
        box.frame = view.bounds
        box.strokeColor = NSColor.controlAccentColor.cgColor
        box.fillColor = NSColor.controlAccentColor.withAlphaComponent(0.12).cgColor
        box.lineWidth = 1.5
        box.lineDashPattern = [5, 4]
        view.layer?.addSublayer(box)
        marqueeLayer = box
    }

    private func itemAt(_ point: CGPoint) -> CanvasItem? {
        for note in noteEditors.reversed() where note.frame.insetBy(dx: -6, dy: -6).contains(point) {
            return .note(note)
        }
        for shape in strokeLayers.reversed() {
            if let path = shape.path {
                let hitPath = path.copy(strokingWithWidth: max(12, shape.lineWidth + 8), lineCap: .round, lineJoin: .round, miterLimit: 4)
                if hitPath.contains(point) { return .stroke(shape) }
                let filled = (shape.fillColor?.alpha ?? 0) > 0.01
                if filled && path.contains(point) { return .stroke(shape) }
            }
        }
        return nil
    }

    private func selectItemsIntersecting(_ rect: CGRect) {
        for shape in strokeLayers {
            if let bounds = shape.path?.boundingBoxOfPath, bounds.intersects(rect) {
                let item = CanvasItem.stroke(shape)
                selectedItems.insert(item)
                addHighlightBox(for: item)
            }
        }
        for note in noteEditors where note.frame.intersects(rect) {
            let item = CanvasItem.note(note)
            selectedItems.insert(item)
            addHighlightBox(for: item)
        }
    }

    private func boundsOf(_ item: CanvasItem) -> CGRect {
        switch item {
        case .stroke(let layer):
            return (layer.path?.boundingBoxOfPath ?? .zero).insetBy(dx: -6, dy: -6)
        case .note(let editor):
            return editor.frame.insetBy(dx: -4, dy: -4)
        }
    }

    private func addHighlightBox(for item: CanvasItem) {
        guard highlightFrames[item] == nil else { return }
        let box = CAShapeLayer()
        box.frame = view.bounds
        box.path = CGPath(roundedRect: boundsOf(item), cornerWidth: 4, cornerHeight: 4, transform: nil)
        box.strokeColor = NSColor.controlAccentColor.cgColor
        box.fillColor = NSColor.clear.cgColor
        box.lineWidth = 1.5
        box.lineDashPattern = [4, 3]
        view.layer?.addSublayer(box)
        highlightFrames[item] = box
    }

    private func refreshHighlightBoxes() {
        for (item, box) in highlightFrames {
            box.path = CGPath(roundedRect: boundsOf(item), cornerWidth: 4, cornerHeight: 4, transform: nil)
        }
    }

    private func beginDraggingSelection(from point: CGPoint) {
        draggingSelection = true
        selectionDragStart = point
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

    private func continueDraggingSelection(to point: CGPoint) {
        let dx = point.x - selectionDragStart.x
        let dy = point.y - selectionDragStart.y
        var tx = CGAffineTransform(translationX: dx, y: dy)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (layer, originalPath) in savedStrokePaths {
            if let moved = originalPath.copy(using: &tx) {
                layer.path = moved
                recenterSublayerLabels(in: layer, bounds: moved.boundingBoxOfPath)
                if let grad = gradientMaskPairs[layer] { grad.mask = layer }
            }
        }
        for (editor, originalOrigin) in savedNoteOrigins {
            editor.setFrameOrigin(CGPoint(x: originalOrigin.x + dx, y: originalOrigin.y + dy))
        }
        refreshHighlightBoxes()
        CATransaction.commit()
    }

    private func endDraggingSelection() {
        draggingSelection = false
        let previousPaths = savedStrokePaths
        let previousOrigins = savedNoteOrigins
        recordUndoGroup {
            canvasUndo.registerUndo(withTarget: self) { target in
                for (layer, path) in previousPaths {
                    layer.path = path
                    target.recenterSublayerLabels(in: layer, bounds: path.boundingBoxOfPath)
                    if let grad = target.gradientMaskPairs[layer] { grad.mask = layer }
                }
                for (editor, origin) in previousOrigins {
                    editor.setFrameOrigin(origin)
                }
                target.refreshHighlightBoxes()
            }
        }
    }

    private func attachStampLabel(_ text: String, fontSize: CGFloat, to layer: CAShapeLayer, bounds: CGRect) {
        let textLayer = CATextLayer()
        textLayer.string = text
        textLayer.font = NSFont.systemFont(ofSize: fontSize, weight: .bold)
        textLayer.fontSize = fontSize
        textLayer.foregroundColor = NSColor.white.cgColor
        textLayer.alignmentMode = .center
        textLayer.contentsScale = view.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        layer.addSublayer(textLayer)
        recenterSublayerLabels(in: layer, bounds: bounds)
    }

    public func stampLabels() -> [String] {
        strokeLayers.compactMap { ($0.sublayers?.compactMap { $0 as? CATextLayer }.first?.string) as? String }
    }

    private func recenterSublayerLabels(in layer: CAShapeLayer, bounds: CGRect) {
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

    private func clearSelection() {
        for (_, box) in highlightFrames { box.removeFromSuperlayer() }
        highlightFrames.removeAll()
        selectedItems.removeAll()
    }

    private func exitSelectionMode() {
        selectionMode = false
        draggingSelection = false
        marqueeLayer?.removeFromSuperlayer()
        marqueeLayer = nil
        clearSelection()
    }

    private func copySelectedItems() {
        guard !selectedItems.isEmpty else { return }
        consecutivePastes = 0
        clipboardBuffer = selectedItems.compactMap { item in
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
        onShowStatusBanner?(String(format: L10n.text("banner.copied"), clipboardBuffer.count))
    }

    private func pasteClipboardItems() {
        guard !clipboardBuffer.isEmpty else { return }
        consecutivePastes += 1
        let shift = CGFloat(consecutivePastes) * 20.0
        var tx = CGAffineTransform(translationX: shift, y: -shift)

        recordUndoGroup {
            for snap in clipboardBuffer {
                if let path = snap.path, let offsetPath = path.copy(using: &tx) {
                    let clone = CAShapeLayer()
                    clone.frame = view.bounds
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
                        attachStampLabel(labelText, fontSize: snap.labelFontSize, to: clone, bounds: offsetPath.boundingBoxOfPath)
                    }
                    strokeLayers.append(clone)

                    if snap.hasGradient {
                        let grad = CAGradientLayer()
                        grad.frame = view.bounds
                        grad.colors = snap.gradientColors
                        grad.startPoint = CGPoint(x: 0, y: 0)
                        grad.endPoint = CGPoint(x: 1, y: 1)
                        grad.mask = clone
                        gradientMaskPairs[clone] = grad
                        strokeHost.layer?.addSublayer(grad)
                        registerAddStrokeUndo(shape: clone, gradient: grad)
                    } else {
                        strokeHost.layer?.addSublayer(clone)
                        registerAddStrokeUndo(shape: clone, gradient: nil)
                    }
                } else if let text = snap.noteText, let origin = snap.noteOrigin {
                    let editor = ChalkNoteEditor(
                        origin: CGPoint(x: origin.x + shift, y: origin.y - shift + snap.noteFontSize * 1.4),
                        fontSize: snap.noteFontSize,
                        color: snap.noteColor,
                        randomColor: snap.noteRandomColor,
                        maxWidth: 400,
                        showHint: false
                    )
                    editor.string = text
                    editor.isEditingLocked = true
                    editor.resizeToFitContent()
                    editor.onRequestExit = { [weak self] in
                        self?.finishActiveNoteEditing()
                        if let prev = self?.previousDrawingTool { self?.selectTool(prev) }
                    }
                    editor.onRequestReedit = { [weak self] targetEditor in
                        self?.finishActiveNoteEditing()
                        targetEditor.isEditingLocked = false
                        self?.view.window?.makeFirstResponder(targetEditor)
                    }
                    view.addSubview(editor, positioned: .below, relativeTo: paletteDock)
                    noteEditors.append(editor)
                    registerAddNoteUndo(editor)
                }
            }
        }
    }

    // MARK: - Selection Test & Programmatic Helpers

    public var selectedCount: Int { selectedItems.count }

    public func selectAllInRect(_ rect: CGRect) {
        selectionMode = true
        clearSelection()
        selectItemsIntersecting(rect)
    }

    public func moveSelectionBy(dx: CGFloat, dy: CGFloat) {
        guard !selectedItems.isEmpty else { return }
        beginDraggingSelection(from: .zero)
        continueDraggingSelection(to: CGPoint(x: dx, y: dy))
        endDraggingSelection()
    }

    // MARK: - Erase & Undo

    private func eraseSelectionOrAll() {
        if !selectedItems.isEmpty {
            let toRemove = Array(selectedItems)
            clearSelection()
            var removedStrokes: [(CAShapeLayer, CAGradientLayer?)] = []
            var removedNotes: [ChalkNoteEditor] = []
            for item in toRemove {
                switch item {
                case .stroke(let layer):
                    let grad = gradientMaskPairs[layer]
                    removedStrokes.append((layer, grad))
                    removeStrokeLayer(layer)
                case .note(let editor):
                    removedNotes.append(editor)
                    removeNoteEditor(editor)
                }
            }
            recordUndoGroup {
                canvasUndo.registerUndo(withTarget: self) { target in
                    for (shape, grad) in removedStrokes {
                        target.strokeLayers.append(shape)
                        if let grad {
                            grad.mask = shape
                            target.gradientMaskPairs[shape] = grad
                            target.strokeHost.layer?.addSublayer(grad)
                        } else {
                            target.strokeHost.layer?.addSublayer(shape)
                        }
                    }
                    for note in removedNotes {
                        target.view.addSubview(note, positioned: .below, relativeTo: target.paletteDock)
                        target.noteEditors.append(note)
                    }
                    target.recalculateNextStampNumber()
                }
            }
            return
        }
        clearCanvasImmediate()
    }

    public func clearCanvasImmediate() {
        clearSelection()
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
        canvasUndo.removeAllActions()
    }

    private func recalculateNextStampNumber() {
        let maxExisting = stampLabels().compactMap { Int($0) }.max() ?? 0
        nextStampNumber = maxExisting + 1
    }

    private func removeStrokeLayer(_ shape: CAShapeLayer) {
        let grad = gradientMaskPairs.removeValue(forKey: shape)
        grad?.removeFromSuperlayer()
        shape.removeFromSuperlayer()
        strokeLayers.removeAll { $0 === shape }
        recalculateNextStampNumber()
    }

    private func removeNoteEditor(_ editor: ChalkNoteEditor) {
        editor.removeFromSuperview()
        noteEditors.removeAll { $0 === editor }
    }

    private func registerAddStrokeUndo(shape: CAShapeLayer, gradient: CAGradientLayer?) {
        canvasUndo.registerUndo(withTarget: self) { target in
            target.removeStrokeLayer(shape)
            target.canvasUndo.registerUndo(withTarget: target) { redoTarget in
                redoTarget.strokeLayers.append(shape)
                if let gradient {
                    gradient.mask = shape
                    redoTarget.gradientMaskPairs[shape] = gradient
                    redoTarget.strokeHost.layer?.addSublayer(gradient)
                } else {
                    redoTarget.strokeHost.layer?.addSublayer(shape)
                }
                redoTarget.recalculateNextStampNumber()
                redoTarget.registerAddStrokeUndo(shape: shape, gradient: gradient)
            }
        }
    }

    private func registerAddNoteUndo(_ editor: ChalkNoteEditor) {
        canvasUndo.registerUndo(withTarget: self) { target in
            target.removeNoteEditor(editor)
            target.canvasUndo.registerUndo(withTarget: target) { redoTarget in
                redoTarget.view.addSubview(editor, positioned: .below, relativeTo: redoTarget.paletteDock)
                redoTarget.noteEditors.append(editor)
                redoTarget.registerAddNoteUndo(editor)
            }
        }
    }
}
