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

    public static func clampedLensCenter(localPoint: CGPoint, diameter: CGFloat, screenSize: CGSize) -> CGPoint {
        let half = diameter / 2.0
        guard screenSize.width > diameter, screenSize.height > diameter else {
            return CGPoint(x: screenSize.width / 2.0, y: screenSize.height / 2.0)
        }
        return CGPoint(
            x: min(max(half, localPoint.x), screenSize.width - half),
            y: min(max(half, localPoint.y), screenSize.height - half)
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
        let clampedX: CGFloat
        let clampedY: CGFloat
        if fullScreen && screenFrame.width > 0 && screenFrame.height > 0 {
            let normX = min(max(0, local.x / screenFrame.width), 1)
            let normY = min(max(0, local.y / screenFrame.height), 1)
            clampedX = normX * max(0, screenFrame.width - srcW)
            clampedY = normY * max(0, screenFrame.height - srcH)
        } else {
            clampedX = min(max(0, local.x - srcW / 2.0), max(0, screenFrame.width - srcW))
            clampedY = min(max(0, local.y - srcH / 2.0), max(0, screenFrame.height - srcH))
        }
        return CGRect(x: clampedX, y: clampedY, width: srcW, height: srcH)
    }
}

private final class ObserverBag {
    private var pairs: [(NotificationCenter, NSObjectProtocol)] = []
    private var monitors: [Any] = []

    func addObserver(_ center: NotificationCenter, _ token: NSObjectProtocol) {
        pairs.append((center, token))
    }

    func addMonitor(_ monitor: Any?) {
        if let monitor { monitors.append(monitor) }
    }

    func removeAll() {
        for (center, token) in pairs {
            center.removeObserver(token)
        }
        pairs.removeAll()
        for m in monitors {
            NSEvent.removeMonitor(m)
        }
        monitors.removeAll()
    }

    deinit {
        removeAll()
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
            haloBody
                .opacity(shouldShowHalo ? 1.0 : 0.0)
                .position(x: tracker.localPoint.x, y: tracker.localPoint.y)
                .animation(.easeOut(duration: 0.16), value: tracker.isClickActive)
                .animation(.easeOut(duration: 0.25), value: tracker.isIdleHidden)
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
    private let bag = ObserverBag()
    private var idleTask: Task<Void, Never>?
    private var clickResetTask: Task<Void, Never>?
    private var activeScreen: NSScreen?

    public private(set) var isRunning = false

    public init() {}

    deinit {
        idleTask?.cancel()
        clickResetTask?.cancel()
    }

    public func toggle() {
        isRunning ? stop() : start()
    }

    public func start() {
        guard !isRunning else { return }
        isRunning = true
        tracker.isIdleHidden = false
        tracker.isClickActive = false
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
        installMonitorsAndObservers()
        scheduleIdleFade()
    }

    public func stop() {
        guard isRunning else { return }
        isRunning = false
        bag.removeAll()
        idleTask?.cancel()
        idleTask = nil
        clickResetTask?.cancel()
        clickResetTask = nil
        tracker.isIdleHidden = false
        tracker.isClickActive = false
        panel?.orderOut(nil)
        panel = nil
    }

    private func installMonitorsAndObservers() {
        let moveMask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        bag.addMonitor(NSEvent.addGlobalMonitorForEvents(matching: moveMask) { [weak self] _ in
            Task { @MainActor in self?.handlePointerMove() }
        })
        bag.addMonitor(NSEvent.addLocalMonitorForEvents(matching: moveMask) { [weak self] ev in
            self?.handlePointerMove()
            return ev
        })

        let clickMask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown]
        bag.addMonitor(NSEvent.addGlobalMonitorForEvents(matching: clickMask) { [weak self] _ in
            Task { @MainActor in self?.handlePointerClick() }
        })
        bag.addMonitor(NSEvent.addLocalMonitorForEvents(matching: clickMask) { [weak self] ev in
            self?.handlePointerClick()
            return ev
        })

        let nc = NotificationCenter.default
        let wnc = NSWorkspace.shared.notificationCenter
        bag.addObserver(nc, nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.realignPanelToPointerScreen() }
        })
        bag.addObserver(nc, nc.addObserver(forName: AirChalkEvents.pointerPrefsUpdated, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.scheduleIdleFade() }
        })
        bag.addObserver(wnc, wnc.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.panel?.orderFrontRegardless() }
        })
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
        clickResetTask?.cancel()
        clickResetTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(0.34))
            guard !Task.isCancelled else { return }
            self?.tracker.isClickActive = false
        }
        scheduleIdleFade()
    }

    private func scheduleIdleFade() {
        idleTask?.cancel()
        guard PointerPrefs.shared.fadeWhenIdle else {
            tracker.isIdleHidden = false
            return
        }
        idleTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            if PointerPrefs.shared.fadeWhenIdle {
                self?.tracker.isIdleHidden = true
            }
        }
    }

    private func updatePointer(from globalPoint: CGPoint) {
        if let screen = NSScreen.screenContainingPointer, screen != activeScreen {
            activeScreen = screen
            realignPanelToPointerScreen()
        }
        guard let frame = activeScreen?.frame ?? panel?.frame else { return }
        tracker.localPoint = PointerCoordinateMath.localPoint(global: globalPoint, in: frame)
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
    private let bag = ObserverBag()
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
        installMonitorsAndObservers()
    }

    public func stop() {
        guard isRunning else { return }
        isRunning = false
        bag.removeAll()
        panel?.orderOut(nil)
        panel = nil
    }

    private func installMonitorsAndObservers() {
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        bag.addMonitor(NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] _ in
            Task { @MainActor in self?.updatePointer(from: NSEvent.mouseLocation) }
        })
        bag.addMonitor(NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] ev in
            self?.updatePointer(from: NSEvent.mouseLocation)
            return ev
        })

        let nc = NotificationCenter.default
        let wnc = NSWorkspace.shared.notificationCenter
        bag.addObserver(nc, nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.realignPanel() }
        })
        bag.addObserver(wnc, wnc.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.panel?.orderFrontRegardless() }
        })
    }

    private func updatePointer(from globalPoint: CGPoint) {
        if let screen = NSScreen.screenContainingPointer, screen != activeScreen {
            activeScreen = screen
            realignPanel()
        }
        guard let frame = activeScreen?.frame ?? panel?.frame else { return }
        tracker.localPoint = PointerCoordinateMath.localPoint(global: globalPoint, in: frame)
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

    public var onCaptureError: ((String) -> Void)?

    private var stream: SCStream?
    private var streamGeneration: UInt64 = 0
    private let sampleQueue = DispatchQueue(label: "com.airchalk.loupe.samples", qos: .userInteractive)
    private nonisolated let ciContext = CIContext(options: [.useSoftwareRenderer: false])
    private var pendingConfigTask: Task<Void, Never>?

    public override init() {
        super.init()
    }

    public func start(display: NSScreen, excludingWindowNumbers: Set<Int>) async {
        streamGeneration &+= 1
        let myGen = streamGeneration
        await stopInternal(bumpGeneration: false)

        guard let displayID = display.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else {
            lastErrorMessage = "Unable to resolve display identifier."
            return
        }

        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard streamGeneration == myGen, !Task.isCancelled else { return }
            guard let scDisplay = content.displays.first(where: { $0.displayID == displayID }) else {
                lastErrorMessage = "Display not available for capture."
                return
            }
            let myPID = ProcessInfo.processInfo.processIdentifier
            let excluded = content.windows.filter { win in
                if excludingWindowNumbers.contains(Int(win.windowID)) { return true }
                // Exclude AirChalk's own pointer FX & banner panels (above .screenSaver) while keeping board strokes visible!
                if win.owningApplication?.processID == myPID,
                   win.windowLayer > Int(CGWindowLevelForKey(.screenSaverWindow)) {
                    return true
                }
                return false
            }
            let filter = SCContentFilter(display: scDisplay, excludingWindows: excluded)
            let config = makeStreamConfig(for: display, pointerGlobal: NSEvent.mouseLocation)

            let scStream = SCStream(filter: filter, configuration: config, delegate: self)
            try scStream.addStreamOutput(self, type: .screen, sampleHandlerQueue: sampleQueue)
            try await scStream.startCapture()

            guard streamGeneration == myGen, !Task.isCancelled else {
                try? await scStream.stopCapture()
                return
            }
            self.stream = scStream
            self.lastErrorMessage = nil
        } catch {
            guard streamGeneration == myGen else { return }
            Log.capture.error("Loupe SCStream start failed: \(error.localizedDescription, privacy: .public)")
            self.lastErrorMessage = error.localizedDescription
            self.onCaptureError?(L10n.text("snap.no_permission"))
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
        await stopInternal(bumpGeneration: true)
    }

    private func stopInternal(bumpGeneration: Bool) async {
        if bumpGeneration {
            streamGeneration &+= 1
        }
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
            guard let self, self.stream === stream else { return }
            self.frameImage = image
        }
    }

    nonisolated public func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor [weak self] in
            guard let self, self.stream === stream else { return }
            self.lastErrorMessage = error.localizedDescription
        }
    }
}

struct LoupeOverlayView: View {
    @ObservedObject var tracker: PointerTrackerModel
    @ObservedObject var capture: LoupeCaptureStream
    @ObservedObject var prefs = PointerPrefs.shared

    var body: some View {
        let side = CGFloat(prefs.loupeDiameter)
        let lensPos = PointerCoordinateMath.clampedLensCenter(
            localPoint: tracker.localPoint,
            diameter: side,
            screenSize: tracker.screenSize
        )
        return ZStack {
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
                                .frame(width: side, height: side)
                                .position(x: lensPos.x, y: lensPos.y)
                                .blendMode(.destinationOut)
                        )
                        .compositingGroup()
                }
                loupeLens(side: side)
                    .position(x: lensPos.x, y: lensPos.y)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
    }

    private func loupeLens(side: CGFloat) -> some View {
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
    public var onPermissionError: ((String) -> Void)? {
        didSet { capture.onCaptureError = onPermissionError }
    }

    private var panel: PointerFXPanel?
    private let tracker = PointerTrackerModel()
    private let capture = LoupeCaptureStream()
    private let bag = ObserverBag()
    private var startTask: Task<Void, Never>?
    private var activeScreen: NSScreen?

    public private(set) var isRunning = false

    public init() {}

    deinit {
        startTask?.cancel()
    }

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
        installMonitorsAndObservers()

        if let screen {
            let winNum = overlay.windowNumber
            startTask?.cancel()
            startTask = Task { @MainActor [weak self] in
                await self?.capture.start(display: screen, excludingWindowNumbers: [winNum])
            }
        }
    }

    public func stop() {
        guard isRunning else { return }
        isRunning = false
        startTask?.cancel()
        startTask = nil
        bag.removeAll()
        panel?.orderOut(nil)
        panel = nil
        let cap = capture
        Task { await cap.stop() }
    }

    private func installMonitorsAndObservers() {
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        bag.addMonitor(NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] _ in
            Task { @MainActor in self?.updatePointer(from: NSEvent.mouseLocation) }
        })
        bag.addMonitor(NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] ev in
            self?.updatePointer(from: NSEvent.mouseLocation)
            return ev
        })

        let nc = NotificationCenter.default
        let wnc = NSWorkspace.shared.notificationCenter
        bag.addObserver(nc, nc.addObserver(forName: AirChalkEvents.pointerPrefsUpdated, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, let screen = self.activeScreen else { return }
                self.capture.updateViewport(display: screen, pointerGlobal: NSEvent.mouseLocation)
            }
        })
        bag.addObserver(nc, nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.switchToPointerScreen() }
        })
        bag.addObserver(wnc, wnc.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.panel?.orderFrontRegardless() }
        })
    }

    private func updatePointer(from globalPoint: CGPoint) {
        if let screen = NSScreen.screenContainingPointer, screen != activeScreen {
            activeScreen = screen
            switchToPointerScreen()
        }
        guard let screen = activeScreen ?? NSScreen.screenContainingPointer else { return }
        tracker.localPoint = PointerCoordinateMath.localPoint(global: globalPoint, in: screen.frame)
        capture.updateViewport(display: screen, pointerGlobal: globalPoint)
    }

    private func switchToPointerScreen() {
        guard let screen = activeScreen ?? NSScreen.screenContainingPointer, let panel else { return }
        panel.setFrame(screen.frame, display: true)
        tracker.screenSize = screen.frame.size
        panel.orderFrontRegardless()
        let winNum = panel.windowNumber
        startTask?.cancel()
        startTask = Task { @MainActor [weak self] in
            await self?.capture.start(display: screen, excludingWindowNumbers: [winNum])
        }
    }
}
