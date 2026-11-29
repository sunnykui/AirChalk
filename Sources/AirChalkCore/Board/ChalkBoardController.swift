import AppKit
import QuartzCore

@MainActor
public final class ChalkBoardController: NSViewController {
    public var onRequestStop: (() -> Void)?
    public var onRequestSaveSnapshot: ((NSScreen) -> Void)?
    public var onRequestCopySnapshot: ((NSScreen) -> Void)?
    public var onRequestToggleControls: (() -> Void)?
    public var onRequestToggleCheatsheet: (() -> Void)?
    public var onShowStatusBanner: ((String) -> Void)?

    public let store: CanvasStore
    public let selection: CanvasSelectionController

    private let boardPrefs: BoardPrefs
    private let generalPrefs: GeneralPrefs
    private let hotkeyRegistry: HotkeyRegistry

    private var activeTool: ChalkTool = .freehand
    private var previousDrawingTool: ChalkTool = .freehand
    private var selectedSwatchIndex: Int = 0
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
    // Dedicated layer-hosting subviews keep blur, strokes, notes, selection boxes, dock, and cursor badge deterministically ordered.
    private let strokeHost = NSView()
    private let selectionOverlayHost = NSView()
    private var trackingArea: NSTrackingArea?

    private var localKeyMonitor: Any?
    private var localFlagsMonitor: Any?
    private var globalFlagsMonitor: Any?
    private var observers: [NSObjectProtocol] = []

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
        for obs in observers {
            NotificationCenter.default.removeObserver(obs)
        }
        if let m = localKeyMonitor { NSEvent.removeMonitor(m) }
        if let m = localFlagsMonitor { NSEvent.removeMonitor(m) }
        if let m = globalFlagsMonitor { NSEvent.removeMonitor(m) }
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

        selectionOverlayHost.frame = canvas.bounds
        selectionOverlayHost.autoresizingMask = [.width, .height]
        selectionOverlayHost.wantsLayer = true
        canvas.addSubview(selectionOverlayHost)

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
        store.onItemRemoved = { [weak self] item in
            self?.selection.deselect(item)
        }
        selection.overlayView = selectionOverlayHost
        observeSettings()
    }

    public override func viewDidLayout() {
        super.viewDidLayout()
        store.resizeLayerFrames(to: view.bounds)
        selection.refreshHighlights()
    }

    private func setupPaletteDock() {
        paletteDock.onSelectTool = { [weak self] tool in self?.selectTool(tool) }
        paletteDock.onSelectColorIndex = { [weak self] idx in self?.selectSwatch(index: idx) }
        paletteDock.onToggleGradient = { [weak self] in self?.toggleGradient() }
        paletteDock.onCycleStrokeWidth = { [weak self] in self?.cycleStrokeWidthPreset() }
        paletteDock.onToggleHighlighter = { [weak self] in self?.perform(.toggleHighlighter) }
        paletteDock.onCycleBackdrop = { [weak self] in self?.perform(.toggleWhiteboard) }
        paletteDock.onUndo = { [weak self] in self?.perform(.undo) }
        paletteDock.onRedo = { [weak self] in self?.perform(.redo) }
        paletteDock.onSnapshot = { [weak self] in self?.perform(.saveSnapshot) }
        paletteDock.onErase = { [weak self] in self?.eraseSelectionOrAll() }
        paletteDock.onClose = { [weak self] in self?.onRequestStop?() }
        paletteDock.refreshSwatches(using: boardPrefs)
        paletteDock.refreshTooltips(using: hotkeyRegistry)
        view.addSubview(paletteDock)
        syncPaletteVisualState()
    }

    private func syncPaletteVisualState() {
        paletteDock.updateSelection(
            tool: activeTool,
            selectedSwatchIndex: selectedSwatchIndex,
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
        onShowStatusBanner?(String(format: L10n.text("banner.weight"), Int(next)))
    }

    private func setupCursorBadge() {
        cursorBadge.isHidden = !boardPrefs.showCursorBadge
        cursorBadge.update(tool: activeTool, color: activeColor, isGradient: gradientEnabled)
        view.addSubview(cursorBadge)
    }

    private func observeSettings() {
        let nc = NotificationCenter.default
        observers.append(
            nc.addObserver(forName: AirChalkEvents.paletteUpdated, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    self.paletteDock.refreshSwatches(using: self.boardPrefs)
                    if !self.gradientEnabled {
                        self.activeColor = self.boardPrefs.swatchColor(at: self.selectedSwatchIndex)
                        self.cursorBadge.update(tool: self.activeTool, color: self.activeColor, isGradient: false)
                    }
                }
            }
        )
        observers.append(
            nc.addObserver(forName: AirChalkEvents.boardPrefsUpdated, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.applyLiveBoardPreferences()
                }
            }
        )
        observers.append(
            nc.addObserver(forName: AirChalkEvents.hotkeysUpdated, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    self.paletteDock.refreshTooltips(using: self.hotkeyRegistry)
                }
            }
        )
        observers.append(
            nc.addObserver(forName: AirChalkEvents.appChromeUpdated, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    self.paletteDock.refreshTooltips(using: self.hotkeyRegistry)
                }
            }
        )
    }

    private func applyLiveBoardPreferences() {
        cursorBadge.isHidden = !boardPrefs.showCursorBadge || (view.window?.ignoresMouseEvents ?? false)
        if backdropMode == .whiteboard {
            view.layer?.backgroundColor = boardPrefs.backdropColor.nsColor.withAlphaComponent(1.0).cgColor
        }
        for editor in store.noteEditors {
            editor.applyStyle()
            editor.resizeToFitContent()
        }
        selection.refreshHighlights()
    }

    public func prepareSession(showControls: Bool) {
        cancelOrFinishActiveInteraction()
        touchDrawEnabled = false
        if !boardPrefs.preserveCanvasBetweenSessions {
            clearCanvasImmediate()
            applyBackdropMode(.transparent, announce: false)
        }
        paletteDock.refreshSwatches(using: boardPrefs)
        paletteDock.refreshTooltips(using: hotkeyRegistry)
        paletteDock.isHidden = !showControls
        recenterPaletteDock()
        installTrackingArea()
        installInputMonitors()
        syncPassthroughState(for: NSEvent.modifierFlags)
        cursorBadge.isHidden = !boardPrefs.showCursorBadge || (view.window?.ignoresMouseEvents ?? false)
        cursorBadge.update(tool: activeTool, color: activeColor, isGradient: gradientEnabled)
    }

    public func teardownSession() {
        cancelOrFinishActiveInteraction()
        touchDrawEnabled = false
        removeInputMonitors()
        selection.exitSelectionMode()
        finishActiveNoteEditing()
        view.window?.undoManager?.removeAllActions()
        if !boardPrefs.preserveCanvasBetweenSessions {
            clearCanvasImmediate()
            applyBackdropMode(.transparent, announce: false)
        }
    }

    private func cancelOrFinishActiveInteraction() {
        if activeShapeLayer != nil {
            finishStroke(at: dragOrigin)
        }
        selection.cancelOrCommitActiveDrag()
    }

    public func recenterPaletteDock() {
        let size = paletteDock.frame.size
        let x = max(8, (view.bounds.width - size.width) / 2.0)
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
            guard self.shouldReceiveLocalKeyEvent() else { return event }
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

    private func shouldReceiveLocalKeyEvent() -> Bool {
        // Never hijack keys while a modal dialog (NSOpenPanel/NSAlert) or non-board window (Settings/Cheatsheet) is key.
        guard NSApp.modalWindow == nil else { return false }
        if let keyWin = NSApp.keyWindow, !(keyWin is ChalkBoardPanel) {
            return false
        }
        // If any display's ChalkBoardPanel is currently editing a ChalkNoteEditor, only that panel's controller handles Esc.
        let anyNoteEditingWindow = NSApp.windows.first { ($0 as? ChalkBoardPanel)?.firstResponder is ChalkNoteEditor }
        if let noteWin = anyNoteEditingWindow {
            return view.window === noteWin
        }
        guard let myWin = view.window else { return true }
        if myWin.isKeyWindow { return true }
        if myWin.screen == NSScreen.screenContainingPointer { return true }
        let visibleBoards = NSApp.windows.filter { ($0 is ChalkBoardPanel) && $0.isVisible }
        return visibleBoards.count <= 1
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
        if ignore {
            cancelOrFinishActiveInteraction()
            finishActiveNoteEditing()
        }
        window.ignoresMouseEvents = ignore
        if ignore {
            window.makeFirstResponder(nil)
            window.resignKey()
            cursorBadge.isHidden = true
        } else {
            let isPointerScreen = (window.screen == NSScreen.screenContainingPointer) || NSScreen.screens.count <= 1
            if isPointerScreen {
                NSApp.activate(ignoringOtherApps: true)
                window.makeKeyAndOrderFront(nil)
            }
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

        if let action = hotkeyRegistry.matchBoardAction(for: event) {
            perform(action)
            return true
        }

        // Exact modifier + digits 1...9 sets line weight directly (checked after custom board shortcuts)
        let activeMods = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if activeMods == boardPrefs.lineWeightDigitModifier.eventFlag,
           let chars = event.charactersIgnoringModifiers,
           let digit = Int(chars), (1...9).contains(digit) {
            let width = Double(digit * 3)
            boardPrefs.strokeWidth = width
            onShowStatusBanner?(String(format: L10n.text("banner.weight_digit"), Int(width)))
            return true
        }

        return false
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
            applyBackdropMode(backdropMode.next, announce: true)
        case .toggleTouchDraw:
            touchDrawEnabled.toggle()
            if !touchDrawEnabled, let lastPt = view.window?.mouseLocationOutsideOfEventStream {
                finishStroke(at: view.convert(lastPt, from: nil))
            } else if !touchDrawEnabled {
                cancelOrFinishActiveInteraction()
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
            cancelOrFinishActiveInteraction()
            store.undoManager.undo()
            selection.refreshHighlights()
        case .redo:
            cancelOrFinishActiveInteraction()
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
            if let onRequestToggleControls {
                onRequestToggleControls()
            } else {
                setControlsVisible(paletteDock.isHidden)
            }
        case .toggleCheatsheet:
            onRequestToggleCheatsheet?()
        }
    }

    private func applyBackdropMode(_ mode: CanvasBackdropMode, announce: Bool) {
        backdropMode = mode
        frostedBackdropView?.removeFromSuperview()
        frostedBackdropView = nil

        switch mode {
        case .transparent:
            view.layer?.backgroundColor = NSColor.clear.cgColor
            if announce { onShowStatusBanner?(L10n.text("banner.backdrop_off")) }
        case .whiteboard:
            view.layer?.backgroundColor = boardPrefs.backdropColor.nsColor.withAlphaComponent(1.0).cgColor
            if announce { onShowStatusBanner?(L10n.text("banner.backdrop_whiteboard")) }
        case .blackboard:
            view.layer?.backgroundColor = NSColor(srgbRed: 0.08, green: 0.09, blue: 0.11, alpha: 1.0).cgColor
            if announce { onShowStatusBanner?(L10n.text("banner.backdrop_blackboard")) }
        case .frosted:
            view.layer?.backgroundColor = NSColor.clear.cgColor
            let fx = NSVisualEffectView(frame: view.bounds)
            fx.autoresizingMask = [.width, .height]
            fx.material = .hudWindow
            fx.blendingMode = .behindWindow
            fx.state = .active
            view.addSubview(fx, positioned: .below, relativeTo: strokeHost)
            frostedBackdropView = fx
            if announce { onShowStatusBanner?(L10n.text("banner.backdrop_frosted")) }
        }
        syncPaletteVisualState()
    }

    private func selectTool(_ tool: ChalkTool) {
        cancelOrFinishActiveInteraction()
        if tool != .note {
            finishActiveNoteEditing()
            previousDrawingTool = tool
        }
        activeTool = tool
        syncPaletteVisualState()
        cursorBadge.update(tool: tool, color: activeColor, isGradient: gradientEnabled)
    }

    private func selectSwatch(index: Int) {
        selectedSwatchIndex = index
        gradientEnabled = false
        activeColor = boardPrefs.swatchColor(at: index)
        if let activeEditor = view.window?.firstResponder as? ChalkNoteEditor {
            activeEditor.useRandomGradientText = false
            activeEditor.noteColor = activeColor
            activeEditor.applyStyle()
        }
        syncPaletteVisualState()
        cursorBadge.update(tool: activeTool, color: activeColor, isGradient: false)
    }

    private func toggleGradient() {
        gradientEnabled.toggle()
        if let activeEditor = view.window?.firstResponder as? ChalkNoteEditor {
            activeEditor.useRandomGradientText = gradientEnabled
            if !gradientEnabled { activeEditor.noteColor = activeColor }
            activeEditor.applyStyle()
        }
        syncPaletteVisualState()
        cursorBadge.update(tool: activeTool, color: activeColor, isGradient: gradientEnabled)
    }

    // MARK: - Mouse Lifecycle

    public override func mouseMoved(with event: NSEvent) {
        let pt = view.convert(event.locationInWindow, from: nil)
        let overPalette = !paletteDock.isHidden && paletteDock.frame.contains(pt)
        if boardPrefs.showCursorBadge && !overPalette && !(view.window?.ignoresMouseEvents ?? false) {
            cursorBadge.isHidden = false
            cursorBadge.setFrameOrigin(CGPoint(x: pt.x + 14, y: pt.y - 38))
        } else {
            cursorBadge.isHidden = true
        }
        if touchDrawEnabled && activeTool != .note && activeTool != .stamp {
            if overPalette {
                if activeShapeLayer != nil { finishStroke(at: pt) }
                return
            }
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
            guard let self else { return }
            self.store.cancelAutoFade(for: targetEditor)
            self.finishActiveNoteEditing()
            targetEditor.isEditingLocked = false
            self.view.window?.makeFirstResponder(targetEditor)
        }
        editor.onBoundsChanged = { [weak self] in
            self?.selection.refreshHighlights()
        }
    }

    private func spawnNoteEditor(at point: CGPoint) {
        finishActiveNoteEditing()
        let clampedX = min(max(12, point.x), max(12, view.bounds.width - 252))
        let maxW = max(240, view.bounds.width - clampedX - 20)
        let editor = ChalkNoteEditor(
            origin: CGPoint(x: clampedX, y: point.y),
            fontSize: CGFloat(boardPrefs.noteFontSize),
            color: activeColor,
            randomColor: gradientEnabled,
            maxWidth: maxW,
            showHint: boardPrefs.showNoteHint
        )
        store.addNote(editor)
        editor.resizeToFitContent()
        view.window?.makeFirstResponder(editor)
    }

    public func finishActiveNoteEditing() {
        let activeEditor = view.window?.firstResponder as? ChalkNoteEditor
        view.window?.makeFirstResponder(nil)
        store.finalizeEditedNotes()
        for editor in store.noteEditors {
            editor.setSelectedRange(NSRange(location: editor.string.count, length: 0))
            editor.isEditingLocked = true
        }
        if let committed = activeEditor,
           store.noteEditors.contains(where: { $0 === committed }),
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
        cancelOrFinishActiveInteraction()
        if selection.hasSelection {
            let items = selection.consumeSelectedItemsForRemoval()
            store.removeItems(items)
            return
        }
        clearCanvasImmediate()
    }

    public func clearCanvasImmediate() {
        cancelOrFinishActiveInteraction()
        selection.clearSelection()
        store.clearAll()
    }
}
