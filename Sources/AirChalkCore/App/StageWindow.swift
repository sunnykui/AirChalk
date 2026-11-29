import AppKit
import SwiftUI

public extension NSWindow {
    func applyFullscreenStageStyle(level: NSWindow.Level = .screenSaver) {
        collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .ignoresCycle,
            .fullScreenAuxiliary
        ]
        if let panel = self as? NSPanel {
            panel.isFloatingPanel = true
        }
        hidesOnDeactivate = false
        animationBehavior = .none
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        self.level = level
    }
}

public final class ChalkBoardPanel: NSPanel {
    public init(frame: NSRect) {
        super.init(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        applyFullscreenStageStyle(level: .screenSaver)
        // Non-zero alpha ensures macOS WindowServer hit-tests mouse events across the entire overlay.
        backgroundColor = NSColor(white: 0.0, alpha: 0.005)
        acceptsMouseMovedEvents = true
    }

    public override var canBecomeKey: Bool { true }
    public override var canBecomeMain: Bool { false }
}

public final class PointerFXPanel: NSPanel {
    public init(frame: NSRect) {
        super.init(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        applyFullscreenStageStyle(level: NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1))
        ignoresMouseEvents = true
    }

    public override var canBecomeKey: Bool { false }
    public override var canBecomeMain: Bool { false }
}

public final class BannerPanel: NSPanel {
    public init(frame: NSRect) {
        super.init(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        applyFullscreenStageStyle(level: NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 2))
        hasShadow = true
    }

    public override var canBecomeKey: Bool { false }
    public override var canBecomeMain: Bool { false }
}

public struct SquircleGeometry: Shape {
    public init() {}
    public func path(in rect: CGRect) -> Path {
        RoundedRectangle(cornerRadius: min(rect.width, rect.height) * 0.28, style: .continuous)
            .path(in: rect)
    }
}

public struct DiamondGeometry: Shape {
    public init() {}
    public func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        path.closeSubpath()
        return path
    }
}

public struct DynamicLensShape: Shape {
    private let builder: @Sendable (CGRect) -> Path

    public init(_ geometry: LensGeometry) {
        switch geometry {
        case .circle:
            self.builder = { Circle().path(in: $0) }
        case .squircle:
            self.builder = { SquircleGeometry().path(in: $0) }
        case .diamond:
            self.builder = { DiamondGeometry().path(in: $0) }
        }
    }

    public func path(in rect: CGRect) -> Path {
        builder(rect)
    }
}

public final class HostedWindowController<Content: View>: NSWindowController {
    public init(title: String, size: NSSize, resizable: Bool = false, content: Content) {
        var style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable]
        if resizable { style.insert(.resizable) }
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: style,
            backing: .buffered,
            defer: false
        )
        window.title = title
        window.isReleasedWhenClosed = false
        window.center()
        window.contentView = NSHostingView(rootView: content)
        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Unsupported") }

    public func present() {
        window?.center()
        showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

public extension NSScreen {
    static var screenContainingPointer: NSScreen? {
        let loc = NSEvent.mouseLocation
        return screens.first { screen in
            let f = screen.frame
            return loc.x >= f.minX && loc.x <= f.maxX && loc.y >= f.minY && loc.y <= f.maxY
        } ?? main
    }
}
