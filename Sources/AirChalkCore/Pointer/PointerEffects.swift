import AppKit
import Combine
import CoreImage
import CoreMedia
import ScreenCaptureKit
import SwiftUI

// MARK: - Pure Coordinate & Capture Math

public enum PointerCoordinateMath {
    public static func localPoint(global: CGPoint, in screenFrame: CGRect) -> CGPoint {
        CGPoint(
            x: global.x - screenFrame.origin.x,
            y: screenFrame.height - (global.y - screenFrame.origin.y)
        )
    }

    public static func loupeSourceRect(
        screenFrame: CGRect,
        pointerGlobal: CGPoint,
        diameter: CGFloat,
        magnification: CGFloat,
        fullScreen: Bool
    ) -> CGRect {
        let zoom = max(1.25, magnification)
        let local = localPoint(global: pointerGlobal, in: screenFrame)
        let outputSize = fullScreen ? screenFrame.size : CGSize(width: diameter, height: diameter)
        let srcW = min(screenFrame.width, outputSize.width / zoom)
        let srcH = min(screenFrame.height, outputSize.height / zoom)
        let clampedX = min(max(0, local.x - srcW / 2.0), max(0, screenFrame.width - srcW))
        let clampedY = min(max(0, local.y - srcH / 2.0), max(0, screenFrame.height - srcH))
        return CGRect(x: clampedX, y: clampedY, width: srcW, height: srcH)
    }
}

// MARK: - Shared Pointer State

@MainActor
final class PointerTrackerModel: ObservableObject {
    @Published var localPoint: CGPoint = .zero
    @Published var screenSize: CGSize = CGSize(width: 1440, height: 900)
    @Published var clickPulseCount: Int = 0
    @Published var isClickActive: Bool = false
    @Published var isIdleHidden: Bool = false
    @Published var isVisibleOnScreen: Bool = true
}

// MARK: - 1. Cursor Highlight (Halo)

struct HaloOverlayView: View {
    @ObservedObject var tracker: PointerTrackerModel
    @ObservedObject var prefs = PointerPrefs.shared
    @State private var spinAngle: Double = 0

    var body: some View {
        ZStack {
            if shouldShowHalo {
                haloBody
                    .position(x: tracker.localPoint.x, y: tracker.localPoint.y)
                    .animation(.easeOut(duration: 0.14), value: tracker.isClickActive)
                    .animation(.easeOut(duration: 0.25), value: tracker.isIdleHidden)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
        .onChange(of: tracker.clickPulseCount) { _ in
            if prefs.clickFeedback == .spin {
                withAnimation(.easeOut(duration: 0.32)) {
                    spinAngle += 180
                }
            }
        }
    }

    private var shouldShowHalo: Bool {
        guard tracker.isVisibleOnScreen, !tracker.isIdleHidden else { return false }
        if prefs.pulseOnlyOnClick {
            return tracker.isClickActive
        }
        return true
    }

    private var haloBody: some View {
        let shape = DynamicLensShape(prefs.haloGeometry)
        let baseSize = CGFloat(prefs.haloDiameter)
        let clickScale: CGFloat = (prefs.clickFeedback == .pulseScale && tracker.isClickActive) ? 1.32 : 1.0
        let fillColor = prefs.haloColor.color.opacity(prefs.haloOpacity)

        return ZStack {
            shape
                .fill(fillColor)
            if prefs.haloRingStyle == .solid {
                shape
                    .stroke(prefs.haloColor.color.opacity(min(1.0, prefs.haloOpacity + 0.3)), lineWidth: 2.5)
            } else if prefs.haloRingStyle == .dashed {
                shape
                    .stroke(
                        prefs.haloColor.color.opacity(min(1.0, prefs.haloOpacity + 0.3)),
                        style: StrokeStyle(lineWidth: 2.5, dash: [7, 5])
                    )
            }
        }
        .frame(width: baseSize, height: baseSize)
        .scaleEffect(clickScale)
        .rotationEffect(.degrees(spinAngle))
        .shadow(
            color: prefs.haloGlow ? prefs.haloColor.color.opacity(0.65) : .clear,
            radius: prefs.haloGlow ? 14 : 0
        )
    }
}

@MainActor
public final class HaloEffectController {
    private var panel: PointerFXPanel?
    private let tracker = PointerTrackerModel()
    private var monitors: [Any] = []
    private var screenObservers: [NSObjectProtocol] = []
    private var idleTimer: Timer?
    private var clickResetTimer: Timer?
    private var activeScreen: NSScreen?

    public private(set) var isRunning = false

    public init() {}

    public func toggle() {
        isRunning ? stop() : start()
    }

    public func start() {
        guard !isRunning else { return }
        isRunning = true
        let screen = NSScreen.screenContainingPointer ?? NSScreen.main
        activeScreen = screen
        let frame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        tracker.screenSize = frame.size

        let overlay = PointerFXPanel(frame: frame)
        let hosting = NSHostingView(rootView: HaloOverlayView(tracker: tracker))
        hosting.frame = NSRect(origin: .zero, size: frame.size)
        hosting.autoresizingMask = [.width, .height]
        overlay.contentView = hosting
        overlay.orderFrontRegardless()
        self.panel = overlay

        updatePointer(from: NSEvent.mouseLocation)
        installMonitors()
        installScreenObservers()
        scheduleIdleFade()
    }

    public func stop() {
        guard isRunning else { return }
        isRunning = false
        removeMonitors()
        removeScreenObservers()
        idleTimer?.invalidate()
        idleTimer = nil
        clickResetTimer?.invalidate()
        clickResetTimer = nil
        panel?.orderOut(nil)
        panel = nil
    }

    private func installMonitors() {
        let moveMask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        if let m = NSEvent.addGlobalMonitorForEvents(matching: moveMask, handler: { [weak self] _ in
            Task { @MainActor in self?.handlePointerMove() }
        }) { monitors.append(m) }

        if let m = NSEvent.addLocalMonitorForEvents(matching: moveMask, handler: { [weak self] ev in
            self?.handlePointerMove()
            return ev
        }) { monitors.append(m) }

        let clickMask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown]
        if let m = NSEvent.addGlobalMonitorForEvents(matching: clickMask, handler: { [weak self] _ in
            Task { @MainActor in self?.handlePointerClick() }
        }) { monitors.append(m) }

        if let m = NSEvent.addLocalMonitorForEvents(matching: clickMask, handler: { [weak self] ev in
            self?.handlePointerClick()
            return ev
        }) { monitors.append(m) }
    }

    private func removeMonitors() {
        for m in monitors { NSEvent.removeMonitor(m) }
        monitors.removeAll()
    }

    private func installScreenObservers() {
        let nc = NotificationCenter.default
        let wnc = NSWorkspace.shared.notificationCenter
        screenObservers.append(
            nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.realignPanelToPointerScreen() }
            }
        )
        screenObservers.append(
            wnc.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.panel?.orderFrontRegardless() }
            }
        )
    }

    private func removeScreenObservers() {
        for o in screenObservers {
            NotificationCenter.default.removeObserver(o)
            NSWorkspace.shared.notificationCenter.removeObserver(o)
        }
        screenObservers.removeAll()
    }

    private func handlePointerMove() {
        tracker.isIdleHidden = false
        updatePointer(from: NSEvent.mouseLocation)
        scheduleIdleFade()
    }

    private func handlePointerClick() {
        tracker.isIdleHidden = false
        updatePointer(from: NSEvent.mouseLocation)
        tracker.isClickActive = true
        tracker.clickPulseCount += 1
        clickResetTimer?.invalidate()
        clickResetTimer = Timer.scheduledTimer(withTimeInterval: 0.24, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.tracker.isClickActive = false }
        }
        scheduleIdleFade()
    }

    private func scheduleIdleFade() {
        idleTimer?.invalidate()
        guard PointerPrefs.shared.fadeWhenIdle else {
            tracker.isIdleHidden = false
            return
        }
        idleTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: false) { [weak self] _ in
            Task { @MainActor in
                if PointerPrefs.shared.fadeWhenIdle {
                    self?.tracker.isIdleHidden = true
                }
            }
        }
    }

    private func updatePointer(from globalPoint: CGPoint) {
        if let screen = NSScreen.screenContainingPointer, screen != activeScreen {
            activeScreen = screen
            realignPanelToPointerScreen()
        }
        guard let frame = activeScreen?.frame ?? panel?.frame else { return }
        let localX = globalPoint.x - frame.origin.x
        let localY = frame.height - (globalPoint.y - frame.origin.y)
        tracker.localPoint = CGPoint(x: localX, y: localY)
    }

    private func realignPanelToPointerScreen() {
        guard let screen = activeScreen ?? NSScreen.screenContainingPointer else { return }
        panel?.setFrame(screen.frame, display: true)
        tracker.screenSize = screen.frame.size
        panel?.orderFrontRegardless()
    }
}

// MARK: - 2. Cursor Spotlight (Beam)

struct BeamOverlayView: View {
    @ObservedObject var tracker: PointerTrackerModel
    @ObservedObject var prefs = PointerPrefs.shared

    var body: some View {
        let cutoutSize = CGFloat(prefs.beamDiameter)
        return ZStack {
            Color.black.opacity(prefs.beamDimOpacity)
                .overlay(
                    DynamicLensShape(prefs.beamGeometry)
                        .frame(width: cutoutSize, height: cutoutSize)
                        .position(x: tracker.localPoint.x, y: tracker.localPoint.y)
                        .blendMode(.destinationOut)
                )
                .compositingGroup()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
    }
}

@MainActor
public final class BeamEffectController {
    private var panel: PointerFXPanel?
    private let tracker = PointerTrackerModel()
    private var monitors: [Any] = []
    private var screenObservers: [NSObjectProtocol] = []
    private var activeScreen: NSScreen?

    public private(set) var isRunning = false

    public init() {}

    public func toggle() {
        isRunning ? stop() : start()
    }

    public func start() {
        guard !isRunning else { return }
        isRunning = true
        let screen = NSScreen.screenContainingPointer ?? NSScreen.main
        activeScreen = screen
        let frame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        tracker.screenSize = frame.size

        let overlay = PointerFXPanel(frame: frame)
        let hosting = NSHostingView(rootView: BeamOverlayView(tracker: tracker))
        hosting.frame = NSRect(origin: .zero, size: frame.size)
        hosting.autoresizingMask = [.width, .height]
        overlay.contentView = hosting
        overlay.orderFrontRegardless()
        self.panel = overlay

        updatePointer(from: NSEvent.mouseLocation)
        installMonitors()
        installScreenObservers()
    }

    public func stop() {
        guard isRunning else { return }
        isRunning = false
        for m in monitors { NSEvent.removeMonitor(m) }
        monitors.removeAll()
        for o in screenObservers {
            NotificationCenter.default.removeObserver(o)
            NSWorkspace.shared.notificationCenter.removeObserver(o)
        }
        screenObservers.removeAll()
        panel?.orderOut(nil)
        panel = nil
    }

    private func installMonitors() {
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        if let m = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in
            Task { @MainActor in self?.updatePointer(from: NSEvent.mouseLocation) }
        }) { monitors.append(m) }

        if let m = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] ev in
            self?.updatePointer(from: NSEvent.mouseLocation)
            return ev
        }) { monitors.append(m) }
    }

    private func installScreenObservers() {
        let nc = NotificationCenter.default
        let wnc = NSWorkspace.shared.notificationCenter
        screenObservers.append(
            nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.realignPanel() }
            }
        )
        screenObservers.append(
            wnc.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.panel?.orderFrontRegardless() }
            }
        )
    }

    private func updatePointer(from globalPoint: CGPoint) {
        if let screen = NSScreen.screenContainingPointer, screen != activeScreen {
            activeScreen = screen
            realignPanel()
        }
        guard let frame = activeScreen?.frame ?? panel?.frame else { return }
        let localX = globalPoint.x - frame.origin.x
        let localY = frame.height - (globalPoint.y - frame.origin.y)
        tracker.localPoint = CGPoint(x: localX, y: localY)
    }

    private func realignPanel() {
        guard let screen = activeScreen ?? NSScreen.screenContainingPointer else { return }
        panel?.setFrame(screen.frame, display: true)
        tracker.screenSize = screen.frame.size
        panel?.orderFrontRegardless()
    }
}

// MARK: - 3. Cursor Zoom (Loupe via ScreenCaptureKit)

@MainActor
public final class LoupeCaptureStream: NSObject, ObservableObject {
    @Published public var frameImage: NSImage?
    @Published public var lastErrorMessage: String?

    private var stream: SCStream?
    private let sampleQueue = DispatchQueue(label: "com.airchalk.loupe.samples", qos: .userInteractive)
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])
    private var currentDisplayID: CGDirectDisplayID?
    private var excludedWindowNumber: Int?
    private var pendingConfigTask: Task<Void, Never>?

    public override init() {
        super.init()
    }

    public func start(display: NSScreen, excludingWindowNumber: Int?) async {
        await stop()
        guard let displayID = display.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else {
            lastErrorMessage = "Unable to resolve display identifier."
            return
        }
        self.currentDisplayID = displayID
        self.excludedWindowNumber = excludingWindowNumber

        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let scDisplay = content.displays.first(where: { $0.displayID == displayID }) else {
                lastErrorMessage = "Display not available for capture."
                return
            }
            let excluded = content.windows.filter { win in
                if let num = excludingWindowNumber, Int(win.windowID) == num { return true }
                return false
            }
            let filter = SCContentFilter(display: scDisplay, excludingWindows: excluded)
            let config = makeStreamConfig(for: display, pointerGlobal: NSEvent.mouseLocation)

            let scStream = SCStream(filter: filter, configuration: config, delegate: self)
            try scStream.addStreamOutput(self, type: .screen, sampleHandlerQueue: sampleQueue)
            try await scStream.startCapture()
            self.stream = scStream
            self.lastErrorMessage = nil
        } catch {
            Log.capture.error("Loupe SCStream start failed: \(error.localizedDescription, privacy: .public)")
            self.lastErrorMessage = error.localizedDescription
        }
    }

    public func updateViewport(display: NSScreen, pointerGlobal: CGPoint) {
        guard let stream else { return }
        let config = makeStreamConfig(for: display, pointerGlobal: pointerGlobal)
        pendingConfigTask?.cancel()
        pendingConfigTask = Task {
            try? await stream.updateConfiguration(config)
        }
    }

    public func stop() async {
        pendingConfigTask?.cancel()
        pendingConfigTask = nil
        if let active = stream {
            stream = nil
            try? await active.stopCapture()
        }
        frameImage = nil
    }

    private func makeStreamConfig(for screen: NSScreen, pointerGlobal: CGPoint) -> SCStreamConfiguration {
        let prefs = PointerPrefs.shared
        let zoom = max(1.25, CGFloat(prefs.loupeMagnification))
        let scale = screen.backingScaleFactor
        let frame = screen.frame
        let diameter = CGFloat(prefs.loupeDiameter)

        let outputPointsSize = prefs.loupeFullScreen ? frame.size : CGSize(width: diameter, height: diameter)
        let sourceRect = PointerCoordinateMath.loupeSourceRect(
            screenFrame: frame,
            pointerGlobal: pointerGlobal,
            diameter: diameter,
            magnification: zoom,
            fullScreen: prefs.loupeFullScreen
        )

        let config = SCStreamConfiguration()
        config.sourceRect = sourceRect
        config.width = max(16, Int(outputPointsSize.width * scale))
        config.height = max(16, Int(outputPointsSize.height * scale))
        config.minimumFrameInterval = CMTime(value: 1, timescale: 60)
        config.queueDepth = 3
        config.showsCursor = false
        config.pixelFormat = kCVPixelFormatType_32BGRA
        return config
    }

    nonisolated public func decodeSampleBuffer(_ sampleBuffer: CMSampleBuffer) -> CGImage? {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return nil }
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        return ciContext.createCGImage(ciImage, from: ciImage.extent)
    }

    @discardableResult
    public func ingestSampleBuffer(_ sampleBuffer: CMSampleBuffer) -> Bool {
        guard let cgImage = decodeSampleBuffer(sampleBuffer) else { return false }
        self.frameImage = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        return true
    }
}

extension LoupeCaptureStream: SCStreamOutput, SCStreamDelegate {
    nonisolated public func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen else { return }
        guard let cgImage = decodeSampleBuffer(sampleBuffer) else { return }
        let size = NSSize(width: cgImage.width, height: cgImage.height)
        let image = NSImage(cgImage: cgImage, size: size)
        Task { @MainActor [weak self] in
            self?.frameImage = image
        }
    }

    nonisolated public func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor [weak self] in
            self?.lastErrorMessage = error.localizedDescription
        }
    }
}

struct LoupeOverlayView: View {
    @ObservedObject var tracker: PointerTrackerModel
    @ObservedObject var capture: LoupeCaptureStream
    @ObservedObject var prefs = PointerPrefs.shared

    var body: some View {
        ZStack {
            if prefs.loupeFullScreen {
                if let img = capture.frameImage {
                    Image(nsImage: img)
                        .resizable()
                        .interpolation(.high)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                if prefs.loupeDimOutside {
                    Color.black.opacity(0.45)
                        .overlay(
                            DynamicLensShape(prefs.loupeGeometry)
                                .frame(width: CGFloat(prefs.loupeDiameter), height: CGFloat(prefs.loupeDiameter))
                                .position(x: tracker.localPoint.x, y: tracker.localPoint.y)
                                .blendMode(.destinationOut)
                        )
                        .compositingGroup()
                }
                loupeLens
                    .position(x: tracker.localPoint.x, y: tracker.localPoint.y)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
    }

    private var loupeLens: some View {
        let side = CGFloat(prefs.loupeDiameter)
        let shape = DynamicLensShape(prefs.loupeGeometry)
        return ZStack {
            if let img = capture.frameImage {
                Image(nsImage: img)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: side, height: side)
                    .clipShape(shape)
            } else {
                shape
                    .fill(Color.black.opacity(0.35))
                    .frame(width: side, height: side)
            }
            shape
                .stroke(prefs.loupeBorderColor.color, lineWidth: 3)
                .frame(width: side, height: side)
        }
        .shadow(color: .black.opacity(0.4), radius: 12)
    }
}

@MainActor
public final class LoupeEffectController {
    private var panel: PointerFXPanel?
    private let tracker = PointerTrackerModel()
    private let capture = LoupeCaptureStream()
    private var monitors: [Any] = []
    private var observers: [NSObjectProtocol] = []
    private var activeScreen: NSScreen?

    public private(set) var isRunning = false

    public init() {}

    public func toggle() {
        isRunning ? stop() : start()
    }

    public func start() {
        guard !isRunning else { return }
        isRunning = true
        let screen = NSScreen.screenContainingPointer ?? NSScreen.main
        activeScreen = screen
        let frame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        tracker.screenSize = frame.size

        let overlay = PointerFXPanel(frame: frame)
        let hosting = NSHostingView(rootView: LoupeOverlayView(tracker: tracker, capture: capture))
        hosting.frame = NSRect(origin: .zero, size: frame.size)
        hosting.autoresizingMask = [.width, .height]
        overlay.contentView = hosting
        overlay.orderFrontRegardless()
        self.panel = overlay

        updatePointer(from: NSEvent.mouseLocation)
        installMonitors()
        installObservers()

        if let screen {
            let winNum = overlay.windowNumber
            Task {
                await capture.start(display: screen, excludingWindowNumber: winNum)
            }
        }
    }

    public func stop() {
        guard isRunning else { return }
        isRunning = false
        for m in monitors { NSEvent.removeMonitor(m) }
        monitors.removeAll()
        for o in observers {
            NotificationCenter.default.removeObserver(o)
            NSWorkspace.shared.notificationCenter.removeObserver(o)
        }
        observers.removeAll()
        panel?.orderOut(nil)
        panel = nil
        Task { await capture.stop() }
    }

    private func installMonitors() {
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        if let m = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in
            Task { @MainActor in self?.updatePointer(from: NSEvent.mouseLocation) }
        }) { monitors.append(m) }

        if let m = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] ev in
            self?.updatePointer(from: NSEvent.mouseLocation)
            return ev
        }) { monitors.append(m) }
    }

    private func installObservers() {
        let nc = NotificationCenter.default
        let wnc = NSWorkspace.shared.notificationCenter
        observers.append(
            nc.addObserver(forName: AirChalkEvents.pointerPrefsUpdated, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    guard let self, let screen = self.activeScreen else { return }
                    self.capture.updateViewport(display: screen, pointerGlobal: NSEvent.mouseLocation)
                }
            }
        )
        observers.append(
            nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.switchToPointerScreen() }
            }
        )
        observers.append(
            wnc.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.panel?.orderFrontRegardless() }
            }
        )
    }

    private func updatePointer(from globalPoint: CGPoint) {
        if let screen = NSScreen.screenContainingPointer, screen != activeScreen {
            activeScreen = screen
            switchToPointerScreen()
        }
        guard let screen = activeScreen ?? NSScreen.screenContainingPointer else { return }
        let frame = screen.frame
        let localX = globalPoint.x - frame.origin.x
        let localY = frame.height - (globalPoint.y - frame.origin.y)
        tracker.localPoint = CGPoint(x: localX, y: localY)
        capture.updateViewport(display: screen, pointerGlobal: globalPoint)
    }

    private func switchToPointerScreen() {
        guard let screen = activeScreen ?? NSScreen.screenContainingPointer, let panel else { return }
        panel.setFrame(screen.frame, display: true)
        tracker.screenSize = screen.frame.size
        panel.orderFrontRegardless()
        let winNum = panel.windowNumber
        Task {
            await capture.start(display: screen, excludingWindowNumber: winNum)
        }
    }
}
