import AppKit
import SwiftUI

@MainActor
public final class StageCoordinator {
    public static let shared = StageCoordinator()

    public var onStateChanged: (() -> Void)?

    public private(set) var isBoardActive = false
    public private(set) var controlsVisible = true

    public var isHaloActive: Bool { haloController.isRunning }
    public var isBeamActive: Bool { beamController.isRunning }
    public var isLoupeActive: Bool { loupeController.isRunning }

    private var boardPanel: ChalkBoardPanel?
    private let boardController = ChalkBoardController()
    private let haloController = HaloEffectController()
    private let beamController = BeamEffectController()
    private let loupeController = LoupeEffectController()
    private let bannerController = StatusBannerController()

    private var preferencesWindow: HostedWindowController<PreferencesScene>?
    private var cheatsheetWindow: HostedWindowController<KeybindingCheatsheetView>?
    private var onboardingWindow: HostedWindowController<OnboardingSheet>?
    private var spaceObserver: NSObjectProtocol?

    public init() {
        wireBoardCallbacks()
    }

    public func startServices() {
        HotkeyRegistry.shared.installGlobalHandler { [weak self] action in
            self?.handleGlobalAction(action)
        }
        if GeneralPrefs.shared.enableHaloAtLogin {
            haloController.start()
            onStateChanged?()
        }
        if !GeneralPrefs.shared.onboardingCompleted {
            showOnboarding()
        }
    }

    private func wireBoardCallbacks() {
        boardController.onRequestStop = { [weak self] in
            self?.stopBoard()
        }
        boardController.onRequestSaveSnapshot = { screen in
            ScreenSnapper.shared.saveSnapshot(of: screen)
        }
        boardController.onRequestCopySnapshot = { screen in
            ScreenSnapper.shared.copySnapshotToClipboard(of: screen)
        }
        boardController.onRequestToggleCheatsheet = { [weak self] in
            self?.toggleCheatsheet()
        }
        boardController.onShowStatusBanner = { [weak self] message in
            self?.bannerController.show(message: message)
        }
    }

    // MARK: - Board Lifecycle

    public func toggleBoard(showControls: Bool = true) {
        if isBoardActive {
            stopBoard()
        } else {
            startBoard(showControls: showControls)
        }
    }

    public func startBoard(showControls: Bool = true) {
        let screen = NSScreen.screenContainingPointer ?? NSScreen.main
        let frame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        if boardPanel == nil {
            let panel = ChalkBoardPanel(frame: frame)
            panel.contentViewController = boardController
            boardPanel = panel
        } else {
            boardPanel?.setFrame(frame, display: true)
        }

        controlsVisible = showControls
        isBoardActive = true
        boardController.view.frame = NSRect(origin: .zero, size: frame.size)
        boardController.prepareSession(showControls: showControls)

        boardPanel?.orderFrontRegardless()
        if !GeneralPrefs.shared.passthroughFirst {
            boardPanel?.makeKey()
        } else if !GeneralPrefs.shared.mutePassthroughBanner {
            let keyLabel = GeneralPrefs.shared.passthroughKey.label
            bannerController.show(
                message: "Interactive Mode active. Hold \(keyLabel) to draw on screen.",
                duration: 4.0,
                allowMute: true,
                onMute: {
                    GeneralPrefs.shared.mutePassthroughBanner = true
                }
            )
        }

        installSpaceTracking()
        onStateChanged?()
    }

    public func stopBoard() {
        guard isBoardActive else { return }
        isBoardActive = false
        removeSpaceTracking()
        boardController.teardownSession()
        boardPanel?.orderOut(nil)
        onStateChanged?()
    }

    public func toggleBoardControls() {
        guard isBoardActive else { return }
        controlsVisible.toggle()
        boardController.setControlsVisible(controlsVisible)
        onStateChanged?()
    }

    private func installSpaceTracking() {
        removeSpaceTracking()
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isBoardActive else { return }
                self.boardPanel?.orderFrontRegardless()
            }
        }
    }

    private func removeSpaceTracking() {
        if let obs = spaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
            spaceObserver = nil
        }
    }

    // MARK: - Pointer Effects

    public func toggleHalo() {
        haloController.toggle()
        onStateChanged?()
    }

    public func toggleBeam() {
        beamController.toggle()
        onStateChanged?()
    }

    public func toggleLoupe() {
        loupeController.toggle()
        onStateChanged?()
    }

    public func adjustActivePointerSize(delta: Double) {
        let prefs = PointerPrefs.shared
        if loupeController.isRunning {
            prefs.loupeDiameter = min(max(prefs.loupeDiameter + delta, 120), 600)
            bannerController.show(message: "Zoom size: \(Int(prefs.loupeDiameter)) pt", duration: 1.5)
        } else if beamController.isRunning {
            prefs.beamDiameter = min(max(prefs.beamDiameter + delta, 80), 600)
            bannerController.show(message: "Spotlight size: \(Int(prefs.beamDiameter)) pt", duration: 1.5)
        } else if haloController.isRunning {
            prefs.haloDiameter = min(max(prefs.haloDiameter + delta, 24), 220)
            bannerController.show(message: "Highlight size: \(Int(prefs.haloDiameter)) pt", duration: 1.5)
        }
    }

    public func adjustZoomMagnification(delta: Double) {
        guard loupeController.isRunning else { return }
        let prefs = PointerPrefs.shared
        prefs.loupeMagnification = min(max(prefs.loupeMagnification + delta, 1.25), 6.0)
        bannerController.show(message: String(format: "Zoom level: %.1fx", prefs.loupeMagnification), duration: 1.5)
    }

    public func toggleFullScreenZoom() {
        let prefs = PointerPrefs.shared
        prefs.loupeFullScreen.toggle()
        if !loupeController.isRunning {
            loupeController.start()
            onStateChanged?()
        }
        bannerController.show(
            message: prefs.loupeFullScreen ? "Full Screen Zoom enabled" : "Windowed Zoom enabled",
            duration: 1.8
        )
    }

    // MARK: - Windows

    public func showPreferences() {
        if preferencesWindow == nil {
            preferencesWindow = HostedWindowController(
                title: "AirChalk Settings",
                size: NSSize(width: 580, height: 500),
                resizable: false,
                content: PreferencesScene()
            )
        }
        preferencesWindow?.present()
    }

    public func toggleCheatsheet() {
        if let win = cheatsheetWindow?.window, win.isVisible {
            win.orderOut(nil)
            return
        }
        if cheatsheetWindow == nil {
            cheatsheetWindow = HostedWindowController(
                title: "AirChalk Shortcuts",
                size: NSSize(width: 380, height: 480),
                resizable: false,
                content: KeybindingCheatsheetView()
            )
        }
        cheatsheetWindow?.present()
    }

    public func showOnboarding() {
        if onboardingWindow == nil {
            onboardingWindow = HostedWindowController(
                title: "Welcome to AirChalk",
                size: NSSize(width: 460, height: 320),
                resizable: false,
                content: OnboardingSheet { [weak self] in
                    self?.onboardingWindow?.window?.close()
                }
            )
        }
        onboardingWindow?.present()
    }

    // MARK: - Global Action Dispatch

    private func handleGlobalAction(_ action: GlobalAction) {
        switch action {
        case .toggleBoard:
            toggleBoard(showControls: true)
        case .toggleBoardQuiet:
            toggleBoard(showControls: false)
        case .toggleHalo:
            toggleHalo()
        case .toggleBeam:
            toggleBeam()
        case .toggleLoupe:
            toggleLoupe()
        case .enlargePointerFX:
            adjustActivePointerSize(delta: 20)
        case .shrinkPointerFX:
            adjustActivePointerSize(delta: -20)
        case .zoomIn:
            adjustZoomMagnification(delta: 0.5)
        case .zoomOut:
            adjustZoomMagnification(delta: -0.5)
        case .toggleFullScreenZoom:
            toggleFullScreenZoom()
        }
    }
}
