import AppKit
import QuartzCore

@MainActor
public final class ChalkBoardController: NSViewController {
    public var onRequestStop: (() -> Void)?
    public var onRequestSaveSnapshot: ((NSScreen) -> Void)?
    public var onRequestCopySnapshot: ((NSScreen) -> Void)?
    public var onRequestToggleCheatsheet: (() -> Void)?
    public var onShowStatusBanner: ((String) -> Void)?

    public let store: CanvasStore
    public let selection: CanvasSelectionController

    private let boardPrefs: BoardPrefs
    private let generalPrefs: GeneralPrefs
    private let hotkeyRegistry: HotkeyRegistry

    private var activeTool: ChalkTool = .freehand
    private var previousDrawingTool: ChalkTool = .freehand
    private var activeColor: NSColor
    private var gradientEnabled = false
    private var highlighterEnabled = false
    private var backdropMode: CanvasBackdropMode = .transparent
    private var frostedBackdropView: NSVisualEffectView?
    private var touchDrawEnabled = false

    private var activeSmoother: StrokeSmoother?
    private var activeShapeLayer: CAShapeLayer?
    private var activeGradientLayer: CAGradientLayer?
    private var dragOrigin: CGPoint = .zero
    private var constrainedMode = false
    private var fillShapeMode = false
    private var invertedAutoFade = false

    private let paletteDock = FloatingPaletteView(frame: .zero)
    private let cursorBadge = CursorToolBadgeView(frame: .zero)
    // Strokes live in their own layer-hosting subview so AppKit subview ordering (blur, notes, dock) stays predictable.
    private let strokeHost = NSView()
    private var trackingArea: NSTrackingArea?

    private var localKeyMonitor: Any?
    private var localFlagsMonitor: Any?
    private var globalFlagsMonitor: Any?
    private var paletteObserver: NSObjectProtocol?

    public init(
        boardPrefs: BoardPrefs? = nil,
        generalPrefs: GeneralPrefs? = nil,
        hotkeyRegistry: HotkeyRegistry? = nil,
        store: CanvasStore? = nil
    ) {
        let resolvedBoard = boardPrefs ?? .shared
        let resolvedGeneral = generalPrefs ?? .shared
        let resolvedHotkeys = hotkeyRegistry ?? .shared
        let resolvedStore = store ?? CanvasStore()
        self.boardPrefs = resolvedBoard
        self.generalPrefs = resolvedGeneral
        self.hotkeyRegistry = resolvedHotkeys
        self.store = resolvedStore
        self.selection = CanvasSelectionController(store: resolvedStore)
        self.activeColor = resolvedBoard.swatchColor(at: 0)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Unsupported") }

    deinit {
        if let obs = paletteObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    // MARK: - View & Session Lifecycle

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
        setupPaletteDock()
        setupCursorBadge()
        store.attachViews(canvasView: view, strokeHost: strokeHost, paletteDock: paletteDock)
        store.noteEventWirer = { [weak self] editor in
            self?.wireNoteCallbacks(editor)
        }
        selection.overlayView = view
        observeSettings()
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
        paletteObserver = NotificationCenter.default.addObserver(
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
        selection.exitSelectionMode()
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
        selection.updateCommandModifier(isPressed: flags.contains(.command))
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

    // MARK: - Keyboard & Action Dispatch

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
            if selection.hasSelection {
                selection.exitSelectionMode()
                return true
            }
            onRequestStop?()
            return true
        }

        // Delete / Backspace removes selected annotations
        if selection.hasSelection && (event.keyCode == 51 || event.keyCode == 117) {
            eraseSelectionOrAll()
            return true
        }

        // Arrow keys nudge selected annotations (Shift = 10pt, normal = 2pt)
        if selection.hasSelection {
            let step: CGFloat = event.modifierFlags.contains(.shift) ? 10 : 2
            switch event.keyCode {
            case 123: selection.moveSelection(dx: -step, dy: 0); return true
            case 124: selection.moveSelection(dx: step, dy: 0); return true
            case 125: selection.moveSelection(dx: 0, dy: -step); return true
            case 126: selection.moveSelection(dx: 0, dy: step); return true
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

        guard let action = hotkeyRegistry.matchBoardAction(for: event) else {
            return false
        }
        perform(action)
        return true
    }

    public var currentTool: ChalkTool { activeTool }
    public var strokeCount: Int { store.strokeCount }
    public var noteCount: Int { store.noteCount }
    public var currentBackdropMode: CanvasBackdropMode { backdropMode }
    public var isWhiteboardEnabled: Bool { backdropMode != .transparent }
    public var isHighlighterEnabled: Bool { highlighterEnabled }
    public var isGradientEnabled: Bool { gradientEnabled }
    public var isTouchDrawEnabled: Bool { touchDrawEnabled }
    public var upcomingStampNumber: Int { store.nextStampNumber }
    public var isPaletteDockVisible: Bool { !paletteDock.isHidden }
    public var noteTexts: [String] { store.noteTexts }
    public var selectedCount: Int { selection.selectedCount }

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
            store.undoManager.undo()
            selection.refreshHighlights()
        case .redo:
            store.undoManager.redo()
            selection.refreshHighlights()
        case .copySelection:
            let count = store.copyItems(selection.selectedItems)
            if count > 0 {
                onShowStatusBanner?(String(format: L10n.text("banner.copied"), count))
            }
        case .pasteSelection:
            store.pasteItems(canvasBounds: view.bounds, backingScale: resolvedBackingScale)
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

        if selection.isSelectionModeActive || event.modifierFlags.contains(.command) {
            selection.isSelectionModeActive = true
            selection.handleMouseDown(at: pt, shiftHeld: event.modifierFlags.contains(.shift))
            return
        }

        if selection.hasSelection {
            if selection.tryBeginDirectDragOnSelectedItem(at: pt) {
                return
            }
            selection.clearSelection()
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
        if selection.isSelectionModeActive {
            selection.handleMouseDragged(at: pt)
            return
        }
        let isStylus = event.subtype == .tabletPoint || (event.pressure > 0 && event.pressure < 0.999)
        continueStroke(at: pt, modifiers: event.modifierFlags, pressure: event.pressure, isStylus: isStylus)
    }

    public override func mouseUp(with event: NSEvent) {
        let pt = view.convert(event.locationInWindow, from: nil)
        if selection.isSelectionModeActive {
            selection.handleMouseUp(at: pt, commandHeld: event.modifierFlags.contains(.command))
            return
        }
        finishStroke(at: pt)
    }

    // MARK: - Vector Drawing & Note Spawning

    private var resolvedBackingScale: CGFloat {
        view.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
    }

    public func placeStamp(at point: CGPoint, invertedFade: Bool = false) {
        let number = store.consumeNextStampNumber()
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

        store.attachStampLabel(
            "\(number)",
            fontSize: radius * 1.08,
            to: badge,
            bounds: circleRect,
            backingScale: resolvedBackingScale
        )
        store.addStroke(badge, gradient: nil)

        if boardPrefs.autoFadeEnabled != invertedFade {
            store.scheduleAutoFade(shape: badge, gradient: nil, delaySeconds: boardPrefs.autoFadeSeconds)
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
        let grad: CAGradientLayer? = gradientEnabled ? GradientPalette.makeLayer(bounds: view.bounds, mask: shape) : nil
        activeGradientLayer = grad
        store.addStroke(shape, gradient: grad)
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

        if boardPrefs.autoFadeEnabled != invertedAutoFade {
            store.scheduleAutoFade(shape: shape, gradient: gradient, delaySeconds: boardPrefs.autoFadeSeconds)
        }
    }

    private func wireNoteCallbacks(_ editor: ChalkNoteEditor) {
        editor.onRequestExit = { [weak self] in
            guard let self else { return }
            self.finishActiveNoteEditing()
            self.selectTool(self.previousDrawingTool)
        }
        editor.onRequestReedit = { [weak self] targetEditor in
            self?.finishActiveNoteEditing()
            targetEditor.isEditingLocked = false
            self?.view.window?.makeFirstResponder(targetEditor)
        }
    }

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
        store.addNote(editor)
        view.window?.makeFirstResponder(editor)
    }

    public func finishActiveNoteEditing() {
        let activeEditor = view.window?.firstResponder as? ChalkNoteEditor
        view.window?.makeFirstResponder(nil)
        store.pruneEmptyNotes()
        for editor in store.noteEditors {
            editor.setSelectedRange(NSRange(location: editor.string.count, length: 0))
            editor.isEditingLocked = true
        }
        if let committed = activeEditor,
           !committed.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           boardPrefs.autoFadeEnabled {
            store.scheduleAutoFade(note: committed, delaySeconds: boardPrefs.autoFadeSeconds)
        }
    }

    // MARK: - Delegated Facade Helpers

    public func stampLabels() -> [String] {
        store.stampLabels()
    }

    public func selectAllInRect(_ rect: CGRect) {
        selection.selectAll(in: rect)
    }

    public func moveSelectionBy(dx: CGFloat, dy: CGFloat) {
        selection.moveSelection(dx: dx, dy: dy)
    }

    private func eraseSelectionOrAll() {
        if selection.hasSelection {
            let items = selection.consumeSelectedItemsForRemoval()
            store.removeItems(items)
            return
        }
        clearCanvasImmediate()
    }

    public func clearCanvasImmediate() {
        selection.clearSelection()
        store.clearAll()
    }
}
