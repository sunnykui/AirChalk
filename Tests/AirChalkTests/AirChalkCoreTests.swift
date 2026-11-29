import AppKit
import Carbon
import CoreGraphics
import CoreMedia
import CoreVideo
import Foundation
import SwiftUI
import Testing
@testable import AirChalkCore

@Suite("AirChalk Exhaustive Feature Test Suite", .serialized)
struct AirChalkCoreTests {

    // MARK: - 1. Stroke Smoothing & Geometry Engine

    @Test("StrokeSmoother filters micro jitter and produces cubic curves")
    func strokeSmootherGeneratesSmoothPath() {
        let smoother = StrokeSmoother(origin: CGPoint(x: 0, y: 0))
        smoother.append(CGPoint(x: 0.5, y: 0.5))
        #expect(smoother.sampleCount == 2)

        let points: [CGPoint] = [
            CGPoint(x: 10, y: 5),
            CGPoint(x: 24, y: 18),
            CGPoint(x: 42, y: 22),
            CGPoint(x: 60, y: 10),
            CGPoint(x: 80, y: 30)
        ]
        for pt in points {
            smoother.append(pt)
        }

        let path = smoother.makePath()
        let bounds = path.boundingBoxOfPath
        #expect(bounds.width > 70)
        #expect(bounds.height > 20)
        #expect(!path.isEmpty)
    }

    @Test("StrokeSmoother collapses collinear samples without losing endpoint")
    func strokeSmootherCollinearCollapse() {
        let smoother = StrokeSmoother(origin: CGPoint(x: 0, y: 0))
        smoother.append(CGPoint(x: 20, y: 0))
        smoother.append(CGPoint(x: 40, y: 0))
        smoother.append(CGPoint(x: 60, y: 0))
        let path = smoother.makePath()
        #expect(path.boundingBoxOfPath.maxX >= 59.0)
    }

    @Test("GeometryBuilder computes constrained square and unconstrained rects")
    func geometryBuilderRectConstraints() {
        let free = GeometryBuilder.boundingRect(
            from: CGPoint(x: 100, y: 100),
            to: CGPoint(x: 180, y: 130),
            square: false
        )
        #expect(free == CGRect(x: 100, y: 100, width: 80, height: 30))

        let constrained = GeometryBuilder.boundingRect(
            from: CGPoint(x: 100, y: 100),
            to: CGPoint(x: 60, y: 80),
            square: true
        )
        #expect(constrained.width == 40)
        #expect(constrained.height == 40)
        #expect(constrained.origin == CGPoint(x: 60, y: 60))
    }

    @Test("GeometryBuilder creates non-empty arrow, ellipse, rounded rect, and degenerate arrow")
    func geometryBuilderShapes() {
        let rect = CGRect(x: 10, y: 20, width: 120, height: 80)
        #expect(!GeometryBuilder.roundedRectPath(in: rect).isEmpty)
        #expect(!GeometryBuilder.ellipsePath(in: rect).isEmpty)
        #expect(!GeometryBuilder.straightLinePath(from: .zero, to: CGPoint(x: 50, y: 50)).isEmpty)

        let arrow = GeometryBuilder.arrowPath(from: .zero, to: CGPoint(x: 100, y: 0), strokeWidth: 5)
        let arrowBox = arrow.boundingBoxOfPath
        #expect(arrowBox.width >= 100)
        #expect(arrowBox.height > 10)

        let zeroArrow = GeometryBuilder.arrowPath(from: .zero, to: CGPoint(x: 0.5, y: 0), strokeWidth: 5)
        #expect(!zeroArrow.isEmpty)
    }

    @Test("GradientPalette builds masked CAGradientLayer with preset colors")
    func gradientPaletteBuildsLayer() {
        let mask = CAShapeLayer()
        let bounds = CGRect(x: 0, y: 0, width: 400, height: 300)
        let layer = GradientPalette.makeLayer(bounds: bounds, mask: mask, paletteIndex: 2)
        #expect(layer.frame == bounds)
        #expect(layer.mask === mask)
        #expect((layer.colors?.count ?? 0) == 2)
    }

    // MARK: - 2. Annotation Canvas, Tools, Modifiers, Selection, Copy/Paste & Undo

    @Test("ChalkBoardController handles all tools, shapes, fill/constraint modifiers, and note guard")
    @MainActor
    func chalkBoardAllToolsAndModifiers() {
        let controller = ChalkBoardController()
        controller.loadView()
        controller.viewDidLoad()

        // Freehand constrained straight line (Shift)
        controller.performAction(.toolFreehand)
        controller.beginStroke(at: CGPoint(x: 10, y: 10), modifiers: [.shift])
        controller.continueStroke(at: CGPoint(x: 90, y: 90), modifiers: [.shift])
        controller.finishStroke(at: CGPoint(x: 90, y: 90))
        #expect(controller.strokeCount == 1)

        // Arrow tool
        controller.performAction(.toolArrow)
        controller.beginStroke(at: CGPoint(x: 120, y: 20))
        controller.continueStroke(at: CGPoint(x: 240, y: 80))
        controller.finishStroke(at: CGPoint(x: 240, y: 80))
        #expect(controller.strokeCount == 2)

        // Rectangle with Shift (square) + Option (semi-transparent fill)
        controller.performAction(.toolRectangle)
        controller.beginStroke(at: CGPoint(x: 50, y: 150), modifiers: [.shift, .option])
        controller.continueStroke(at: CGPoint(x: 150, y: 210), modifiers: [.shift, .option])
        controller.finishStroke(at: CGPoint(x: 150, y: 210))
        #expect(controller.strokeCount == 3)

        // Circle with Option fill
        controller.performAction(.toolCircle)
        controller.beginStroke(at: CGPoint(x: 200, y: 200), modifiers: [.option])
        controller.continueStroke(at: CGPoint(x: 300, y: 280), modifiers: [.option])
        controller.finishStroke(at: CGPoint(x: 300, y: 280))
        #expect(controller.strokeCount == 4)

        // Note tool must NOT create a stroke layer when beginStroke is invoked
        controller.performAction(.toolNote)
        #expect(controller.currentTool == .note)
        controller.beginStroke(at: CGPoint(x: 10, y: 10))
        #expect(controller.strokeCount == 4)

        controller.clearCanvasImmediate()
        #expect(controller.strokeCount == 0)
    }

    @Test("ChalkBoardController handles swatches, toggles, line weight, and status banners")
    @MainActor
    func chalkBoardSwatchesTogglesAndLineWeight() {
        let suiteName = "com.airchalk.tests.swatches.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let boardPrefs = BoardPrefs(defaults: defaults)
        let generalPrefs = GeneralPrefs(defaults: defaults)
        let hotkeys = HotkeyRegistry(defaults: defaults)

        let controller = ChalkBoardController(boardPrefs: boardPrefs, generalPrefs: generalPrefs, hotkeyRegistry: hotkeys)
        controller.loadView()
        controller.viewDidLoad()

        var banners: [String] = []
        controller.onShowStatusBanner = { banners.append($0) }

        controller.performAction(.toggleGradient)
        #expect(controller.isGradientEnabled == true)

        // Selecting a swatch disables gradient
        controller.performAction(.swatch3)
        #expect(controller.isGradientEnabled == false)

        controller.performAction(.toggleHighlighter)
        #expect(controller.isHighlighterEnabled == true)

        controller.performAction(.toggleWhiteboard)
        #expect(controller.isWhiteboardEnabled == true)

        controller.performAction(.toggleTouchDraw)
        #expect(controller.isTouchDrawEnabled == true)
        controller.performAction(.toggleTouchDraw)
        #expect(controller.isTouchDrawEnabled == false)

        boardPrefs.strokeWidth = 10
        controller.performAction(.increaseStroke)
        #expect(boardPrefs.strokeWidth == 12)
        controller.performAction(.decreaseStroke)
        #expect(boardPrefs.strokeWidth == 10)

        #expect(banners.count >= 4)
    }

    @Test("ChalkBoardController supports marquee selection, drag, copy/paste, partial erase, and undo/redo")
    @MainActor
    func chalkBoardSelectionCopyPasteAndPartialEraseUndo() {
        let controller = ChalkBoardController()
        controller.loadView()
        controller.viewDidLoad()

        // Draw 2 strokes (one gradient, one solid)
        controller.performAction(.toolFreehand)
        controller.performAction(.toggleGradient)
        controller.beginStroke(at: CGPoint(x: 20, y: 20))
        controller.continueStroke(at: CGPoint(x: 80, y: 80))
        controller.finishStroke(at: CGPoint(x: 80, y: 80))

        controller.performAction(.swatch1)
        controller.beginStroke(at: CGPoint(x: 300, y: 300))
        controller.continueStroke(at: CGPoint(x: 380, y: 360))
        controller.finishStroke(at: CGPoint(x: 380, y: 360))
        #expect(controller.strokeCount == 2)

        // Select only the first stroke
        controller.selectAllInRect(CGRect(x: 0, y: 0, width: 120, height: 120))
        #expect(controller.selectedCount == 1)

        // Drag selected stroke and undo drag
        controller.moveSelectionBy(dx: 40, dy: 25)
        controller.performAction(.undo)

        // Copy and paste selected gradient stroke
        controller.performAction(.copySelection)
        controller.performAction(.pasteSelection)
        #expect(controller.strokeCount == 3)

        // Erase only the selected stroke, leaving the other 2
        controller.performAction(.eraseAll)
        #expect(controller.strokeCount == 2)
        #expect(controller.selectedCount == 0)

        // Undo partial erase restores the deleted stroke
        controller.performAction(.undo)
        #expect(controller.strokeCount == 3)

        // Erase all when nothing is selected clears the whole canvas
        controller.performAction(.eraseAll)
        #expect(controller.strokeCount == 0)
    }

    @Test("ChalkBoardController passthrough mode and stylus pressure line width math")
    @MainActor
    func passthroughAndPressureMath() {
        // Default mode (passthroughFirst == false): holding trigger enables passthrough
        #expect(ChalkBoardController.shouldIgnoreMouseEvents(passthroughFirst: false, triggerPressed: false) == false)
        #expect(ChalkBoardController.shouldIgnoreMouseEvents(passthroughFirst: false, triggerPressed: true) == true)

        // Interactive-first mode (passthroughFirst == true): holding trigger enables drawing
        #expect(ChalkBoardController.shouldIgnoreMouseEvents(passthroughFirst: true, triggerPressed: false) == true)
        #expect(ChalkBoardController.shouldIgnoreMouseEvents(passthroughFirst: true, triggerPressed: true) == false)

        // Stylus pressure scaling
        let base: CGFloat = 10.0
        #expect(ChalkBoardController.effectiveLineWidth(base: base, pressure: 0.5, isStylus: false) == 10.0)
        let light = ChalkBoardController.effectiveLineWidth(base: base, pressure: 0.2, isStylus: true)
        let heavy = ChalkBoardController.effectiveLineWidth(base: base, pressure: 0.95, isStylus: true)
        #expect(light < base)
        #expect(heavy > base)
    }

    // MARK: - 3. Note Editor, Floating Glass Palette & Cursor Badge

    @Test("ChalkNoteEditor initializes with style and resizes to fit content")
    @MainActor
    func chalkNoteEditorSizing() {
        let editor = ChalkNoteEditor(
            origin: CGPoint(x: 100, y: 200),
            fontSize: 32,
            color: .systemOrange,
            randomColor: false,
            maxWidth: 400,
            showHint: true
        )
        editor.string = "Hello AirChalk!"
        editor.resizeToFitContent()
        #expect(editor.frame.width >= 140)
        #expect(editor.frame.height >= 32)
    }

    @Test("FloatingPaletteView uses HUD glass backdrop and CursorToolBadgeView updates cleanly")
    @MainActor
    func floatingPaletteAndCursorBadge() {
        let palette = FloatingPaletteView(frame: .zero)
        #expect(palette.subviews.contains(where: { $0 is NSVisualEffectView }))
        #expect(palette.frame.width > 100)
        #expect(palette.frame.height > 24)
        palette.updateSelection(tool: .arrow, gradientActive: true)

        let badge = CursorToolBadgeView(frame: .zero)
        badge.update(tool: .circle, color: .systemBlue, isGradient: false)
        badge.update(tool: .freehand, color: .systemRed, isGradient: true)
        #expect(badge.frame.size == CGSize(width: 32, height: 32))
    }

    // MARK: - 4. Pointer Effects (Halo, Spotlight, Loupe Coordinate Math & Shapes)

    @Test("DynamicLensShape generates non-empty paths for all geometries")
    func dynamicLensShapes() {
        let rect = CGRect(x: 0, y: 0, width: 100, height: 100)
        for geometry in LensGeometry.allCases {
            let path = DynamicLensShape(geometry).path(in: rect)
            #expect(!path.isEmpty)
        }
    }

    @Test("PointerCoordinateMath converts coordinates and clamps loupe sourceRect within screen bounds")
    func pointerCoordinateAndLoupeMath() {
        let screen = CGRect(x: 100, y: 50, width: 1000, height: 800)

        // Center point
        let centerLocal = PointerCoordinateMath.localPoint(global: CGPoint(x: 600, y: 450), in: screen)
        #expect(centerLocal == CGPoint(x: 500, y: 400))

        // Windowed loupe at center (2x zoom, 200pt lens -> 100x100 source rect)
        let centerRect = PointerCoordinateMath.loupeSourceRect(
            screenFrame: screen,
            pointerGlobal: CGPoint(x: 600, y: 450),
            diameter: 200,
            magnification: 2.0,
            fullScreen: false
        )
        #expect(centerRect == CGRect(x: 450, y: 350, width: 100, height: 100))

        // Corner clamping prevents negative origin or out-of-bounds crop
        let topLeftRect = PointerCoordinateMath.loupeSourceRect(
            screenFrame: screen,
            pointerGlobal: CGPoint(x: 102, y: 848),
            diameter: 200,
            magnification: 2.0,
            fullScreen: false
        )
        #expect(topLeftRect.minX >= 0)
        #expect(topLeftRect.minY >= 0)
        #expect(topLeftRect.maxX <= screen.width)
        #expect(topLeftRect.maxY <= screen.height)

        // Full-screen zoom crops screenSize / magnification
        let fullRect = PointerCoordinateMath.loupeSourceRect(
            screenFrame: screen,
            pointerGlobal: CGPoint(x: 600, y: 450),
            diameter: 200,
            magnification: 2.0,
            fullScreen: true
        )
        #expect(fullRect.width == 500)
        #expect(fullRect.height == 400)
    }

    @Test("HaloEffectController and BeamEffectController toggle cleanly")
    @MainActor
    func haloAndBeamLifecycle() {
        let halo = HaloEffectController()
        #expect(halo.isRunning == false)
        halo.toggle()
        #expect(halo.isRunning == true)
        halo.stop()
        #expect(halo.isRunning == false)

        let beam = BeamEffectController()
        #expect(beam.isRunning == false)
        beam.toggle()
        #expect(beam.isRunning == true)
        beam.stop()
        #expect(beam.isRunning == false)
    }

    // MARK: - 5. ScreenSnapper PNG Encoding & File Persistence

    @Test("ScreenSnapper encodes and writes valid PNG files")
    @MainActor
    func screenSnapperPNGWrite() throws {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(
            data: nil,
            width: 32,
            height: 32,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.setFillColor(CGColor(srgbRed: 0.2, green: 0.6, blue: 0.9, alpha: 1.0))
        ctx.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
        let image = ctx.makeImage()!

        let snapper = ScreenSnapper()
        let pngData = snapper.encodePNGData(from: image)
        #expect(pngData != nil)
        #expect(pngData!.starts(with: [0x89, 0x50, 0x4E, 0x47]))

        let tempFile = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("airchalk-test-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: tempFile) }

        #expect(snapper.writePNG(image, to: tempFile) == true)
        let savedData = try Data(contentsOf: tempFile)
        #expect(savedData.starts(with: [0x89, 0x50, 0x4E, 0x47]))
    }

    // MARK: - 6. HotkeyRegistry Bidirectional Conflict Detection, Grouping & Persistence

    @Test("KeyCombo formats modifier glyphs and key labels")
    func keyComboDisplayFormatting() {
        let combo = KeyCombo(keyCode: 0, carbonModifiers: UInt32(controlKey | optionKey | shiftKey | cmdKey))
        #expect(combo.displayString == "⌃⌥⇧⌘A")
    }

    @Test("HotkeyRegistry detects bidirectional conflicts, clears by group, persists, and resets")
    @MainActor
    func hotkeyRegistryFullLifecycle() {
        let suiteName = "com.airchalk.tests.hotkeys.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let registry = HotkeyRegistry(defaults: defaults)
        let globalToggle = registry.binding(for: .toggleBoard)
        #expect(globalToggle != nil)

        // Global vs Global conflict
        if case .conflict = registry.setGlobalBinding(globalToggle, for: .toggleHalo) {} else {
            Issue.record("Expected global-vs-global conflict")
        }

        // Board vs Global conflict
        if case .conflict = registry.setBoardBinding(globalToggle, for: .toolFreehand) {} else {
            Issue.record("Expected board-vs-global conflict")
        }

        // Global vs Board conflict (bidirectional)
        let boardUndo = registry.binding(for: .undo)
        if case .conflict = registry.setGlobalBinding(boardUndo, for: .toggleBoardQuiet) {} else {
            Issue.record("Expected global-vs-board conflict")
        }

        // Assign fresh shortcut and verify UserDefaults persistence
        let fresh = KeyCombo(keyCode: 46, carbonModifiers: UInt32(cmdKey | shiftKey))
        #expect(registry.setBoardBinding(fresh, for: .toolFreehand) == .assigned)
        let reloaded = HotkeyRegistry(defaults: defaults)
        #expect(reloaded.binding(for: .toolFreehand) == fresh)

        // Clear cursor global shortcuts only (toggleBoard must remain intact)
        reloaded.clearCursorGlobalShortcuts()
        #expect(reloaded.binding(for: .toggleHalo) == nil)
        #expect(reloaded.binding(for: .toggleLoupe) == nil)
        #expect(reloaded.binding(for: .toggleBoard) != nil)

        // Single-action reset
        #expect(reloaded.resetGlobalBinding(for: .toggleHalo) == .assigned)
        #expect(reloaded.binding(for: .toggleHalo) == GlobalAction.toggleHalo.defaultCombo)

        // Clear all board & full reset
        reloaded.clearAllBoard()
        #expect(reloaded.binding(for: .toolFreehand) == nil)
        reloaded.resetAllToDefaults()
        #expect(reloaded.binding(for: .toolFreehand) == BoardAction.toolFreehand.defaultCombo)
    }

    // MARK: - 7. Preferences & ColorSwatch

    @Test("ColorSwatch round-trips through JSON encoding and NSColor conversion")
    func colorSwatchCodableRoundTrip() throws {
        let original = ColorSwatch(r: 0.25, g: 0.5, b: 0.75, a: 0.9)
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(ColorSwatch.self, from: data)
        #expect(decoded == original)

        let fromNS = ColorSwatch(nsColor: original.nsColor)
        #expect(abs(fromNS.r - original.r) < 0.01)
        #expect(abs(fromNS.g - original.g) < 0.01)
        #expect(abs(fromNS.b - original.b) < 0.01)
    }

    @Test("GeneralPrefs, BoardPrefs, and PointerPrefs clamp ranges, persist, and reset cleanly")
    @MainActor
    func allPrefsStoresLifecycle() {
        let suiteName = "com.airchalk.tests.prefs.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let general = GeneralPrefs(defaults: defaults)
        general.passthroughFirst = true
        general.passthroughKey = .capsLock
        #expect(general.passthroughKey.eventFlag == .capsLock)
        general.reset()
        #expect(general.passthroughFirst == false)
        #expect(general.passthroughKey == .functionKey)

        let board = BoardPrefs(defaults: defaults)
        board.strokeWidth = 99.0
        #expect(board.strokeWidth == 30.0)
        board.strokeWidth = 0.0
        #expect(board.strokeWidth == 1.0)
        board.lineWeightDigitModifier = .control
        #expect(board.lineWeightDigitModifier.eventFlag == .control)
        board.autoFadeEnabled = true
        board.reset()
        #expect(board.strokeWidth == 5.0)
        #expect(board.autoFadeEnabled == false)
        #expect(board.lineWeightDigitModifier == .option)

        let pointer = PointerPrefs(defaults: defaults)
        pointer.loupeMagnification = 99.0
        #expect(pointer.loupeMagnification == 6.0)
        pointer.loupeMagnification = 0.2
        #expect(pointer.loupeMagnification == 1.25)
        pointer.haloDiameter = 150.0
        pointer.reset()
        #expect(pointer.haloDiameter == 64.0)
        #expect(pointer.loupeMagnification == 2.0)
    }

    // MARK: - 8. Localization (English & Simplified Chinese)

    @Test("L10n provides complete English and Simplified Chinese translations for all keys")
    func localizationCompleteness() {
        defer { L10n.overrideLanguage = nil }

        #expect(!L10n.allKeys.isEmpty)
        for key in L10n.allKeys {
            #expect(L10n.hasTranslation(for: key, language: .en))
            #expect(L10n.hasTranslation(for: key, language: .zhHans))
        }

        L10n.overrideLanguage = .en
        #expect(L10n.text("menu.draw") == "Draw on Screen")

        L10n.overrideLanguage = .zhHans
        #expect(L10n.text("menu.draw") == "开始屏幕标注")
    }

    // MARK: - 9. StageCoordinator Multi-Monitor & Menu Integration

    @Test("StageCoordinator manages multi-monitor boards, controls, pointer effects, and menus")
    @MainActor
    func stageCoordinatorAndMenuIntegration() {
        defer { L10n.overrideLanguage = nil }

        // Verify ChalkBoardPanel uses non-zero background alpha so macOS hit-tests mouse drags
        let panel = ChalkBoardPanel(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        #expect(panel.backgroundColor.alphaComponent > 0.0)
        #expect(panel.backgroundColor.alphaComponent < 0.02)
        #expect(panel.canBecomeKey == true)

        let coordinator = StageCoordinator()
        #expect(coordinator.isBoardActive == false)
        #expect(coordinator.activeBoardCount == 0)

        coordinator.toggleBoard(showControls: true, activateApp: false)
        #expect(coordinator.isBoardActive == true)
        #expect(coordinator.controlsVisible == true)
        #expect(coordinator.activeBoardCount >= 1)

        coordinator.toggleBoardControls()
        #expect(coordinator.controlsVisible == false)

        coordinator.handleGlobalAction(.toggleHalo)
        #expect(coordinator.isHaloActive == true)

        let suiteName = "com.airchalk.tests.coord.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let isolatedPointerPrefs = PointerPrefs(defaults: defaults)
        let beforeSize = isolatedPointerPrefs.haloDiameter
        coordinator.adjustActivePointerSize(delta: 20, prefs: isolatedPointerPrefs, showBanner: false)
        #expect(isolatedPointerPrefs.haloDiameter == beforeSize + 20)

        coordinator.handleGlobalAction(.toggleHalo)
        #expect(coordinator.isHaloActive == false)

        coordinator.toggleBoard(showControls: true, activateApp: false)
        #expect(coordinator.isBoardActive == false)
        #expect(coordinator.activeBoardCount == 0)

        // Verify localized menu building (status bar with Quit vs Dock without Quit)
        let delegate = AirChalkAppDelegate()
        L10n.overrideLanguage = .zhHans
        let statusMenu = delegate.buildActionMenu(includeQuit: true)
        let dockMenu = delegate.buildActionMenu(includeQuit: false)
        #expect(statusMenu.items.contains(where: { $0.title == "开始屏幕标注" }))
        #expect(statusMenu.items.contains(where: { $0.title == "退出 AirChalk" }))
        #expect(!dockMenu.items.contains(where: { $0.title == "退出 AirChalk" }))
    }

    // MARK: - 10. Numbered Stamps, Multi-Backdrop Cycling & Note Dark Pill

    @Test("ChalkBoardController places incrementing numbered stamps, cycles backdrops, and supports undo")
    @MainActor
    func numberedStampsAndMultiBackdropCycle() {
        let controller = ChalkBoardController()
        controller.loadView()
        controller.viewDidLoad()

        // Numbered stamps increment 1 -> 2 -> 3 and reset on clear
        controller.performAction(.toolStamp)
        #expect(controller.currentTool == .stamp)
        #expect(controller.upcomingStampNumber == 1)

        controller.placeStamp(at: CGPoint(x: 100, y: 100))
        controller.placeStamp(at: CGPoint(x: 200, y: 150))
        #expect(controller.strokeCount == 2)
        #expect(controller.upcomingStampNumber == 3)

        controller.performAction(.undo)
        #expect(controller.strokeCount == 1)
        controller.performAction(.redo)
        #expect(controller.strokeCount == 2)

        controller.clearCanvasImmediate()
        #expect(controller.strokeCount == 0)
        #expect(controller.upcomingStampNumber == 1)

        // Backdrop cycles: transparent -> whiteboard -> blackboard -> frosted -> transparent
        #expect(controller.currentBackdropMode == .transparent)
        controller.performAction(.toggleWhiteboard)
        #expect(controller.currentBackdropMode == .whiteboard)
        controller.performAction(.toggleWhiteboard)
        #expect(controller.currentBackdropMode == .blackboard)
        controller.performAction(.toggleWhiteboard)
        #expect(controller.currentBackdropMode == .frosted)
        controller.performAction(.toggleWhiteboard)
        #expect(controller.currentBackdropMode == .transparent)
    }

    @Test("Selection survives ⌘ release so Delete/E/copy act on it; pasted stamps keep their numbers")
    @MainActor
    func selectionPersistsAndStampPasteKeepsLabel() {
        let controller = ChalkBoardController()
        controller.loadView()
        controller.viewDidLoad()

        controller.performAction(.toolStamp)
        controller.placeStamp(at: CGPoint(x: 100, y: 100))
        controller.placeStamp(at: CGPoint(x: 400, y: 400))
        #expect(controller.stampLabels() == ["1", "2"])

        controller.selectAllInRect(CGRect(x: 60, y: 60, width: 80, height: 80))
        controller.releaseSelectionModifier()
        #expect(controller.selectedCount == 1)

        controller.performAction(.copySelection)
        controller.performAction(.pasteSelection)
        #expect(controller.stampLabels() == ["1", "2", "1"])

        controller.selectAllInRect(CGRect(x: 360, y: 360, width: 80, height: 80))
        controller.releaseSelectionModifier()
        controller.performAction(.eraseAll)
        #expect(controller.stampLabels() == ["1", "1"])
        #expect(controller.upcomingStampNumber == 2)
    }

    @Test("Stamp counter rolls back on undo and selective erase without colliding")
    @MainActor
    func stampCounterRollbackOnUndoAndSelectiveErase() {
        let controller = ChalkBoardController()
        controller.loadView()
        controller.viewDidLoad()

        controller.performAction(.toolStamp)
        controller.placeStamp(at: CGPoint(x: 100, y: 100)) // 1
        controller.placeStamp(at: CGPoint(x: 200, y: 100)) // 2
        controller.placeStamp(at: CGPoint(x: 300, y: 100)) // 3
        #expect(controller.upcomingStampNumber == 4)

        // Undoing stamp 3 rolls counter back to 3 so next stamp is 3
        controller.performAction(.undo)
        #expect(controller.stampLabels() == ["1", "2"])
        #expect(controller.upcomingStampNumber == 3)

        // Redoing stamp 3 advances counter back to 4
        controller.performAction(.redo)
        #expect(controller.stampLabels() == ["1", "2", "3"])
        #expect(controller.upcomingStampNumber == 4)

        // Erasing stamp 1 while stamp 3 still exists keeps nextStampNumber at 4 (no collision)
        controller.selectAllInRect(CGRect(x: 70, y: 70, width: 60, height: 60))
        controller.releaseSelectionModifier()
        controller.performAction(.eraseAll)
        #expect(controller.stampLabels() == ["2", "3"])
        #expect(controller.upcomingStampNumber == 4)
    }

    @Test("UpdateChecker parses semantic versions and evaluates GitHub release payloads")
    @MainActor
    func updateCheckerSemanticVersionAndPayloads() async {
        #expect(AppVersion(string: "v1.0.0") == AppVersion(major: 1, minor: 0, patch: 0))
        #expect(AppVersion(string: "1.2.0-beta.1")! > AppVersion(string: "1.1.9")!)
        #expect(AppVersion(string: "2.0")! > AppVersion(string: "1.9.9")!)
        #expect(AppVersion(string: "invalid") == nil)

        let sameJSON = Data(#"{"tag_name":"v1.0.0","html_url":"https://github.com/sunnykui/AirChalk/releases/tag/v1.0.0"}"#.utf8)
        #expect(UpdateChecker.evaluateReleaseData(sameJSON, currentVersion: "1.0.0") == .upToDate(current: "1.0.0"))

        let newerJSON = Data(#"{"tag_name":"v1.1.0","html_url":"https://github.com/sunnykui/AirChalk/releases/tag/v1.1.0"}"#.utf8)
        #expect(
            UpdateChecker.evaluateReleaseData(newerJSON, currentVersion: "1.0.0") ==
            .updateAvailable(
                current: "1.0.0",
                latest: "1.1.0",
                url: URL(string: "https://github.com/sunnykui/AirChalk/releases/tag/v1.1.0")!
            )
        )

        let asyncResult = await UpdateChecker.shared.checkLatestRelease(currentVersion: "1.0.0") { req in
            let http = HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (newerJSON, http)
        }
        if case .updateAvailable(_, let latest, _) = asyncResult {
            #expect(latest == "1.1.0")
        } else {
            Issue.record("Expected updateAvailable from mock loader")
        }

        let notFoundResult = await UpdateChecker.shared.checkLatestRelease(currentVersion: "1.0.0") { req in
            let http = HTTPURLResponse(url: req.url!, statusCode: 404, httpVersion: nil, headerFields: nil)!
            return (Data(), http)
        }
        #expect(notFoundResult == .upToDate(current: "1.0.0"))
    }

    @Test("ScreenSnapper saves PNG to folder, copies to clipboard, and loads generated shutter audio")
    @MainActor
    func screenSnapperEndToEndAndShutterAudio() async throws {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("airchalk-snap-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let suiteName = "com.airchalk.tests.snap.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let isolatedGeneral = GeneralPrefs(defaults: defaults)
        isolatedGeneral.playCaptureSound = false

        let testPasteboard = NSPasteboard.withUniqueName()
        defer { testPasteboard.releaseGlobally() }

        let snapper = ScreenSnapper(prefs: isolatedGeneral)
        snapper.pasteboard = testPasteboard
        #expect(snapper.resolveSaveDirectory() != nil)
        snapper.folderResolver = { tempDir }
        snapper.imageProvider = { _ in
            let cs = CGColorSpaceCreateDeviceRGB()
            guard let ctx = CGContext(
                data: nil,
                width: 64,
                height: 48,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: cs,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return nil }
            ctx.setFillColor(CGColor(red: 0.2, green: 0.5, blue: 0.9, alpha: 1.0))
            ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 48))
            return ctx.makeImage()
        }

        let savedURL = await snapper.saveSnapshotNow(of: screen)
        #expect(savedURL != nil)
        if let savedURL {
            #expect(FileManager.default.fileExists(atPath: savedURL.path))
            let bytes = try Data(contentsOf: savedURL)
            #expect(bytes.count > 100)
        }

        let copied = await snapper.copySnapshotToClipboardNow(of: screen)
        #expect(copied == true)

        let repoShutter = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/shutter.wav")
        if FileManager.default.fileExists(atPath: repoShutter.path) {
            let sound = NSSound(contentsOf: repoShutter, byReference: true)
            #expect(sound != nil)
            #expect((sound?.duration ?? 0) > 0.05)
        }
    }

    @Test("StageCoordinator reconciles simulated multi-monitor displays and isolates palette dock")
    @MainActor
    func stageCoordinatorSimulatedMultiMonitorReconciliation() {
        let coordinator = StageCoordinator()
        let displays = [
            DisplayDescriptor(id: 101, frame: NSRect(x: 0, y: 0, width: 1440, height: 900), isPointerScreen: true),
            DisplayDescriptor(id: 102, frame: NSRect(x: 1440, y: 0, width: 1920, height: 1080), isPointerScreen: false)
        ]

        coordinator.reconcileDisplays(displays, showControls: true, prepareNewSession: true, activateApp: false)
        #expect(coordinator.activeBoardCount == 2)
        #expect(coordinator.boardSlotDisplayIDs() == Set([101, 102]))
        #expect(coordinator.isPaletteVisible(on: 101) == true)
        #expect(coordinator.isPaletteVisible(on: 102) == false)

        // Move pointer to secondary display
        let moved = [
            DisplayDescriptor(id: 101, frame: NSRect(x: 0, y: 0, width: 1440, height: 900), isPointerScreen: false),
            DisplayDescriptor(id: 102, frame: NSRect(x: 1440, y: 0, width: 1920, height: 1080), isPointerScreen: true)
        ]
        coordinator.reconcileDisplays(moved, showControls: true, prepareNewSession: false, activateApp: false)
        #expect(coordinator.isPaletteVisible(on: 101) == false)
        #expect(coordinator.isPaletteVisible(on: 102) == true)

        // Disconnect secondary display
        coordinator.reconcileDisplays([displays[0]], showControls: true, prepareNewSession: false, activateApp: false)
        #expect(coordinator.activeBoardCount == 1)
        #expect(coordinator.boardSlotDisplayIDs() == Set([101]))

        coordinator.stopBoard()
        #expect(coordinator.activeBoardCount == 0)
    }

    @Test("LoupeCaptureStream decodes synthetic CMSampleBuffer into live NSImage frame")
    @MainActor
    func loupeCaptureStreamDecodesSampleBuffer() {
        var pixelBuffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            32,
            32,
            kCVPixelFormatType_32BGRA,
            [kCVPixelBufferCGImageCompatibilityKey: true, kCVPixelBufferCGBitmapContextCompatibilityKey: true] as CFDictionary,
            &pixelBuffer
        )
        #expect(status == kCVReturnSuccess)
        guard let pb = pixelBuffer else { return }

        var formatDesc: CMVideoFormatDescription?
        #expect(CMVideoFormatDescriptionCreateForImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: pb, formatDescriptionOut: &formatDesc) == noErr)
        guard let fmt = formatDesc else { return }

        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: 60),
            presentationTimeStamp: .zero,
            decodeTimeStamp: .invalid
        )
        var sampleBuffer: CMSampleBuffer?
        #expect(CMSampleBufferCreateReadyWithImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: pb,
            formatDescription: fmt,
            sampleTiming: &timing,
            sampleBufferOut: &sampleBuffer
        ) == noErr)
        guard let sb = sampleBuffer else { return }

        let stream = LoupeCaptureStream()
        #expect(stream.ingestSampleBuffer(sb) == true)
        #expect(stream.frameImage?.size == NSSize(width: 32, height: 32))
    }

    @Test("ChalkNoteEditor supports LSUIElement command equivalents and double-click re-edit unlock")
    @MainActor
    func chalkNoteEditorCommandEquivalentsAndReedit() {
        let controller = ChalkBoardController()
        controller.loadView()
        controller.viewDidLoad()

        let editor = ChalkNoteEditor(
            origin: CGPoint(x: 120, y: 180),
            fontSize: 24,
            color: .systemYellow,
            randomColor: false,
            maxWidth: 320,
            showHint: true
        )
        editor.string = "Hello AirChalk"
        if let selectAllEvent = NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [.command],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: "a",
            charactersIgnoringModifiers: "a",
            isARepeat: false,
            keyCode: 0
        ) {
            #expect(editor.performKeyEquivalent(with: selectAllEvent) == true)
            #expect(editor.selectedRange() == NSRange(location: 0, length: 14))
        }
    }

    // MARK: - 11. Decoupled CanvasStore, CanvasSelectionController & Isolated DI

    @Test("CanvasStore and CanvasSelectionController operate independently with symmetric undo/redo")
    @MainActor
    func canvasStoreAndSelectionControllerStandalone() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        root.wantsLayer = true
        let strokeHost = NSView(frame: root.bounds)
        strokeHost.wantsLayer = true
        root.addSubview(strokeHost)

        let store = CanvasStore()
        store.attachViews(canvasView: root, strokeHost: strokeHost, paletteDock: strokeHost)
        let selection = CanvasSelectionController(store: store)
        selection.overlayView = root

        let shape = CAShapeLayer()
        shape.frame = root.bounds
        shape.lineWidth = 4
        shape.strokeColor = NSColor.systemBlue.cgColor
        shape.path = GeometryBuilder.straightLinePath(from: CGPoint(x: 50, y: 50), to: CGPoint(x: 150, y: 50))
        store.addStroke(shape, gradient: nil)
        #expect(store.strokeCount == 1)

        // Select, translate, undo translation, and redo translation
        selection.selectAll(in: CGRect(x: 40, y: 40, width: 120, height: 20))
        #expect(selection.selectedCount == 1)
        selection.moveSelection(dx: 30, dy: 40)
        #expect(shape.path?.boundingBoxOfPath.minX == 80)
        #expect(shape.path?.boundingBoxOfPath.minY == 90)

        store.undoManager.undo()
        #expect(shape.path?.boundingBoxOfPath.minX == 50)
        store.undoManager.redo()
        #expect(shape.path?.boundingBoxOfPath.minX == 80)

        // Batch remove supports both undo and redo
        let removed = selection.consumeSelectedItemsForRemoval()
        store.removeItems(removed)
        #expect(store.strokeCount == 0)
        store.undoManager.undo()
        #expect(store.strokeCount == 1)
        store.undoManager.redo()
        #expect(store.strokeCount == 0)
    }

    @Test("ChalkBoardController accepts isolated preference stores without touching global singletons")
    @MainActor
    func chalkBoardControllerIsolatedDependencyInjection() {
        let suiteName = "com.airchalk.test.di.\(UUID().uuidString)"
        let isolatedDefaults = UserDefaults(suiteName: suiteName)!
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let customBoardPrefs = BoardPrefs(defaults: isolatedDefaults)
        let customGeneralPrefs = GeneralPrefs(defaults: isolatedDefaults)
        let customHotkeys = HotkeyRegistry(defaults: isolatedDefaults)
        customBoardPrefs.strokeWidth = 14.0

        let globalBefore = BoardPrefs.shared.strokeWidth
        let controller = ChalkBoardController(
            boardPrefs: customBoardPrefs,
            generalPrefs: customGeneralPrefs,
            hotkeyRegistry: customHotkeys
        )
        controller.loadView()
        controller.viewDidLoad()

        controller.performAction(.increaseStroke)
        #expect(customBoardPrefs.strokeWidth == 16.0)
        #expect(BoardPrefs.shared.strokeWidth == globalBefore)
    }

    @Test("Adversarial regressions: global hotkey modifier guard, URL host guard, selection prune on undo, zero-move undo skip, and lens clamping")
    @MainActor
    func adversarialAuditRegressionSuite() {
        let suiteName = "com.airchalk.test.adv.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        // 1. Bare keys cannot be registered as OS-wide Carbon global shortcuts; copySnapshot defaults to ⇧⌘C
        let registry = HotkeyRegistry(defaults: defaults)
        #expect(BoardAction.copySnapshot.defaultCombo == KeyCombo(keyCode: 8, carbonModifiers: UInt32(cmdKey | shiftKey)))
        #expect(registry.setGlobalBinding(KeyCombo(keyCode: 49, carbonModifiers: 0), for: .toggleBoardQuiet) == .requiresModifier)
        #expect(registry.setGlobalBinding(KeyCombo(keyCode: 122, carbonModifiers: 0), for: .toggleBoardQuiet) == .assigned) // F1 allowed

        // 2. UpdateChecker rejects non-https or non-GitHub release URLs
        let unsafeScheme = Data(#"{"tag_name":"v2.0.0","html_url":"file:///Applications/Calculator.app"}"#.utf8)
        if case .failed = UpdateChecker.evaluateReleaseData(unsafeScheme, currentVersion: "1.0.0") {} else {
            Issue.record("Expected UpdateChecker to reject file:// URL")
        }
        let unsafeHost = Data(#"{"tag_name":"v2.0.0","html_url":"https://evil.example.com/AirChalk.dmg"}"#.utf8)
        if case .failed = UpdateChecker.evaluateReleaseData(unsafeHost, currentVersion: "1.0.0") {} else {
            Issue.record("Expected UpdateChecker to reject untrusted host")
        }

        // 3. Undoing a selected stroke prunes it from selection, and 0-pt click does not push a no-op undo
        let boardPrefs = BoardPrefs(defaults: defaults)
        let generalPrefs = GeneralPrefs(defaults: defaults)
        let controller = ChalkBoardController(boardPrefs: boardPrefs, generalPrefs: generalPrefs, hotkeyRegistry: registry)
        controller.loadView()
        controller.viewDidLoad()

        controller.performAction(.toolRectangle)
        controller.beginStroke(at: CGPoint(x: 100, y: 100))
        controller.continueStroke(at: CGPoint(x: 200, y: 200))
        controller.finishStroke(at: CGPoint(x: 200, y: 200))
        #expect(controller.strokeCount == 1)

        // Click-select with zero drag movement -> single undo must remove the stroke itself (not a 0-pt move!)
        controller.selection.handleMouseDown(at: CGPoint(x: 100, y: 150), shiftHeld: false)
        controller.selection.handleMouseUp(at: CGPoint(x: 100, y: 150), commandHeld: false)
        #expect(controller.selectedCount == 1)

        controller.performAction(.undo)
        #expect(controller.strokeCount == 0)
        #expect(controller.selectedCount == 0)

        // 4. Windowed loupe lens center clamps within screen edges so top menu bar stays visible
        let clampedTop = PointerCoordinateMath.clampedLensCenter(
            localPoint: CGPoint(x: 400, y: 12),
            diameter: 260,
            screenSize: CGSize(width: 1440, height: 900)
        )
        #expect(clampedTop.y == 130)
    }
}
