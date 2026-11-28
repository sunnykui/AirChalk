import AppKit
import Carbon
import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import AirChalkCore

@Suite("AirChalk Core Engine Tests")
struct AirChalkCoreTests {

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

    @Test("DynamicLensShape generates non-empty paths for all geometries")
    func dynamicLensShapes() {
        let rect = CGRect(x: 0, y: 0, width: 100, height: 100)
        for geometry in LensGeometry.allCases {
            let path = DynamicLensShape(geometry).path(in: rect)
            #expect(!path.isEmpty)
        }
    }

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

    @Test("KeyCombo formats modifier glyphs and key labels")
    func keyComboDisplayFormatting() {
        let combo = KeyCombo(keyCode: 0, carbonModifiers: UInt32(controlKey | optionKey | shiftKey | cmdKey))
        #expect(combo.displayString == "⌃⌥⇧⌘A")
    }

    @Test("HotkeyRegistry detects conflicts, persists bindings, and resets cleanly")
    @MainActor
    func hotkeyRegistryConflictDetectionAndPersistence() {
        let suiteName = "com.airchalk.tests.hotkeys.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let registry = HotkeyRegistry(defaults: defaults)
        let globalToggle = registry.binding(for: .toggleBoard)
        #expect(globalToggle != nil)

        if case .conflict = registry.setGlobalBinding(globalToggle, for: .toggleHalo) {
            // expected
        } else {
            Issue.record("Expected conflict when reusing a global shortcut")
        }

        if case .conflict = registry.setBoardBinding(globalToggle, for: .toolFreehand) {
            // expected
        } else {
            Issue.record("Expected conflict between board and global shortcut")
        }

        let fresh = KeyCombo(keyCode: 46, carbonModifiers: UInt32(cmdKey | shiftKey))
        #expect(registry.setBoardBinding(fresh, for: .toolFreehand) == .assigned)

        // Reload from same UserDefaults suite to verify persistence
        let reloaded = HotkeyRegistry(defaults: defaults)
        #expect(reloaded.binding(for: .toolFreehand) == fresh)

        reloaded.clearAllBoard()
        #expect(reloaded.binding(for: .toolFreehand) == nil)

        reloaded.resetAllToDefaults()
        #expect(reloaded.binding(for: .toolFreehand) == BoardAction.toolFreehand.defaultCombo)
    }

    @Test("PointerPrefs and BoardPrefs clamp ranges and reset cleanly")
    @MainActor
    func prefsClampingAndReset() {
        let suiteName = "com.airchalk.tests.prefs.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let pointer = PointerPrefs(defaults: defaults)
        pointer.loupeMagnification = 99.0
        #expect(pointer.loupeMagnification == 6.0)
        pointer.loupeMagnification = 0.2
        #expect(pointer.loupeMagnification == 1.25)
        pointer.haloDiameter = 150.0
        pointer.reset()
        #expect(pointer.haloDiameter == 64.0)
        #expect(pointer.loupeMagnification == 2.0)

        let board = BoardPrefs(defaults: defaults)
        board.strokeWidth = 22.0
        board.autoFadeEnabled = true
        board.reset()
        #expect(board.strokeWidth == 5.0)
        #expect(board.autoFadeEnabled == false)
    }

    @Test("ChalkBoardController handles tool switches, stroke drawing, undo/redo, and clear")
    @MainActor
    func chalkBoardControllerDrawingAndUndoLifecycle() {
        let controller = ChalkBoardController()
        controller.loadView()
        controller.viewDidLoad()

        #expect(controller.currentTool == .freehand)
        #expect(controller.strokeCount == 0)

        controller.performAction(.toolArrow)
        #expect(controller.currentTool == .arrow)

        controller.performAction(.toggleGradient)
        #expect(controller.isGradientEnabled == true)

        controller.performAction(.toggleHighlighter)
        #expect(controller.isHighlighterEnabled == true)

        controller.performAction(.toggleWhiteboard)
        #expect(controller.isWhiteboardEnabled == true)

        controller.performAction(.toggleTouchDraw)
        #expect(controller.isTouchDrawEnabled == true)
        controller.performAction(.toggleTouchDraw)
        #expect(controller.isTouchDrawEnabled == false)

        // Draw a stroke and verify undo/redo
        controller.performAction(.toolFreehand)
        controller.beginStroke(at: CGPoint(x: 20, y: 20))
        controller.continueStroke(at: CGPoint(x: 60, y: 40))
        controller.continueStroke(at: CGPoint(x: 110, y: 75))
        controller.finishStroke(at: CGPoint(x: 110, y: 75))
        #expect(controller.strokeCount == 1)

        controller.performAction(.undo)
        #expect(controller.strokeCount == 0)

        controller.performAction(.redo)
        #expect(controller.strokeCount == 1)

        controller.clearCanvasImmediate()
        #expect(controller.strokeCount == 0)
    }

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
}
