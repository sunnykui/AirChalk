import AppKit
import SwiftUI

public struct DisplayDescriptor: Equatable, Sendable {
    public let id: CGDirectDisplayID
    public let frame: NSRect
    public let isPointerScreen: Bool

    public init(id: CGDirectDisplayID, frame: NSRect, isPointerScreen: Bool) {
        self.id = id
        self.frame = frame
        self.isPointerScreen = isPointerScreen
    }
}

@MainActor
public final class StageCoordinator {
    public static let shared = StageCoordinator()

    private struct ScreenBoardSlot {
        let panel: ChalkBoardPanel
        let controller: ChalkBoardController
    }

    public var onStateChanged: (() -> Void)?

    public private(set) var isBoardActive = false
    public private(set) var controlsVisible = true
    public var activeBoardCount: Int { isBoardActive ? boardSlots.count : 0 }

    public var isHaloActive: Bool { haloController.isRunning }
    public var isBeamActive: Bool { beamController.isRunning }
    public var isLoupeActive: Bool { loupeController.isRunning }

    private var boardSlots: [CGDirectDisplayID: ScreenBoardSlot] = [:]
    private let haloController = HaloEffectController()
    private let beamController = BeamEffectController()
    private let loupeController = LoupeEffectController()
    private let bannerController = StatusBannerController()

    private var preferencesWindow: HostedWindowController<PreferencesScene>?
    private var cheatsheetWindow: HostedWindowController<KeybindingCheatsheetView>?
    private var onboardingWindow: HostedWindowController<OnboardingSheet>?
    private var spaceObserver: NSObjectProtocol?
    private var screenObserver: NSObjectProtocol?
    private var previousFrontApp: NSRunningApplication?

    public init() {}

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

    private func wireBoardCallbacks(for controller: ChalkBoardController) {
        controller.onRequestStop = { [weak self] in
            self?.stopBoard()
        }
        controller.onRequestSaveSnapshot = { screen in
            ScreenSnapper.shared.saveSnapshot(of: screen)
        }
        controller.onRequestCopySnapshot = { screen in
            ScreenSnapper.shared.copySnapshotToClipboard(of: screen)
        }
        controller.onRequestToggleCheatsheet = { [weak self] in
            self?.toggleCheatsheet()
        }
        controller.onShowStatusBanner = { [weak self] message in
            self?.bannerController.show(message: message)
        }
    }

    private static func displayID(for screen: NSScreen, fallbackIndex: Int) -> CGDirectDisplayID {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID)
            ?? CGDirectDisplayID(fallbackIndex + 1)
    }

    // MARK: - Board Lifecycle (Multi-Monitor)

    public func toggleBoard(showControls: Bool = true) {
        if isBoardActive {
            stopBoard()
        } else {
            startBoard(showControls: showControls)
        }
    }

    public func startBoard(showControls: Bool = true) {
        let front = NSWorkspace.shared.frontmostApplication
        if front?.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousFrontApp = front
        }
        controlsVisible = showControls
        isBoardActive = true
        reconcileBoardScreens(showControls: showControls, prepareNewSession: true)

        if GeneralPrefs.shared.passthroughFirst && !GeneralPrefs.shared.mutePassthroughBanner {
            let keyLabel = GeneralPrefs.shared.passthroughKey.label
            bannerController.show(
                message: String(format: L10n.text("banner.interactive"), keyLabel),
                duration: 4.0,
                allowMute: true,
                onMute: {
                    GeneralPrefs.shared.mutePassthroughBanner = true
                }
            )
        }

        installSpaceAndScreenTracking()
        onStateChanged?()
    }

    private func reconcileBoardScreens(showControls: Bool, prepareNewSession: Bool) {
        let screens = NSScreen.screens
        let pointerScreen = NSScreen.screenContainingPointer ?? NSScreen.main ?? screens.first
        let descriptors: [DisplayDescriptor] = screens.enumerated().map { index, screen in
            DisplayDescriptor(
                id: Self.displayID(for: screen, fallbackIndex: index),
                frame: screen.frame,
                isPointerScreen: screen == pointerScreen
            )
        }
        reconcileDisplays(descriptors, showControls: showControls, prepareNewSession: prepareNewSession, activateApp: true)
    }

    public func reconcileDisplays(
        _ displays: [DisplayDescriptor],
        showControls: Bool,
        prepareNewSession: Bool,
        activateApp: Bool = false
    ) {
        isBoardActive = true
        controlsVisible = showControls
        var activeIDs = Set<CGDirectDisplayID>()
        var keyPanel: ChalkBoardPanel?

        if displays.isEmpty {
            let fallbackID: CGDirectDisplayID = 0
            activeIDs.insert(fallbackID)
            let frame = NSRect(x: 0, y: 0, width: 1440, height: 900)
            let slot = obtainSlot(for: fallbackID, frame: frame)
            slot.panel.setFrame(frame, display: true)
            slot.controller.view.frame = NSRect(origin: .zero, size: frame.size)
            if prepareNewSession {
                slot.controller.prepareSession(showControls: showControls)
            } else {
                slot.controller.setControlsVisible(showControls)
            }
            slot.panel.orderFrontRegardless()
            keyPanel = slot.panel
        } else {
            for desc in displays {
                activeIDs.insert(desc.id)
                let slot = obtainSlot(for: desc.id, frame: desc.frame)
                slot.panel.setFrame(desc.frame, display: true)
                slot.controller.view.frame = NSRect(origin: .zero, size: desc.frame.size)
                let isPrimaryDockScreen = desc.isPointerScreen || displays.count <= 1
                let showDockHere = showControls && isPrimaryDockScreen
                if prepareNewSession {
                    slot.controller.prepareSession(showControls: showDockHere)
                } else {
                    slot.controller.setControlsVisible(showDockHere)
                }
                slot.panel.orderFrontRegardless()
                if desc.isPointerScreen {
                    keyPanel = slot.panel
                }
            }
        }

        for (id, slot) in boardSlots where !activeIDs.contains(id) {
            slot.controller.teardownSession()
            slot.panel.orderOut(nil)
            boardSlots.removeValue(forKey: id)
        }

        if activateApp && !GeneralPrefs.shared.passthroughFirst {
            NSApp.activate(ignoringOtherApps: true)
            keyPanel?.makeKeyAndOrderFront(nil)
        }
    }

    public func boardSlotDisplayIDs() -> Set<CGDirectDisplayID> {
        Set(boardSlots.keys)
    }

    public func isPaletteVisible(on displayID: CGDirectDisplayID) -> Bool {
        boardSlots[displayID]?.controller.isPaletteDockVisible ?? false
    }

    private func obtainSlot(for id: CGDirectDisplayID, frame: NSRect) -> ScreenBoardSlot {
        if let existing = boardSlots[id] {
            return existing
        }
        let controller = ChalkBoardController()
        wireBoardCallbacks(for: controller)
        let panel = ChalkBoardPanel(frame: frame)
        panel.contentViewController = controller
        let slot = ScreenBoardSlot(panel: panel, controller: controller)
        boardSlots[id] = slot
        return slot
    }

    public func stopBoard() {
        guard isBoardActive else { return }
        isBoardActive = false
        removeSpaceAndScreenTracking()
        for slot in boardSlots.values {
            slot.controller.teardownSession()
            slot.panel.orderOut(nil)
        }
        previousFrontApp?.activate()
        previousFrontApp = nil
        onStateChanged?()
    }

    public func toggleBoardControls() {
        guard isBoardActive else { return }
        controlsVisible.toggle()
        for slot in boardSlots.values {
            slot.controller.setControlsVisible(controlsVisible)
        }
        onStateChanged?()
    }

    private func installSpaceAndScreenTracking() {
        removeSpaceAndScreenTracking()
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isBoardActive else { return }
                for slot in self.boardSlots.values {
                    slot.panel.orderFrontRegardless()
                }
            }
        }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isBoardActive else { return }
                self.reconcileBoardScreens(showControls: self.controlsVisible, prepareNewSession: false)
            }
        }
    }

    private func removeSpaceAndScreenTracking() {
        if let obs = spaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
            spaceObserver = nil
        }
        if let obs = screenObserver {
            NotificationCenter.default.removeObserver(obs)
            screenObserver = nil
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
            bannerController.show(message: String(format: L10n.text("banner.zoom_size"), Int(prefs.loupeDiameter)), duration: 1.5)
        } else if beamController.isRunning {
            prefs.beamDiameter = min(max(prefs.beamDiameter + delta, 80), 600)
            bannerController.show(message: String(format: L10n.text("banner.spot_size"), Int(prefs.beamDiameter)), duration: 1.5)
        } else if haloController.isRunning {
            prefs.haloDiameter = min(max(prefs.haloDiameter + delta, 24), 220)
            bannerController.show(message: String(format: L10n.text("banner.halo_size"), Int(prefs.haloDiameter)), duration: 1.5)
        }
    }

    public func adjustZoomMagnification(delta: Double) {
        guard loupeController.isRunning else { return }
        let prefs = PointerPrefs.shared
        prefs.loupeMagnification = min(max(prefs.loupeMagnification + delta, 1.25), 6.0)
        bannerController.show(message: String(format: L10n.text("banner.zoom_level"), prefs.loupeMagnification), duration: 1.5)
    }

    public func toggleFullScreenZoom() {
        let prefs = PointerPrefs.shared
        prefs.loupeFullScreen.toggle()
        if !loupeController.isRunning {
            loupeController.start()
            onStateChanged?()
        }
        bannerController.show(
            message: prefs.loupeFullScreen ? L10n.text("banner.fullscreen_zoom_on") : L10n.text("banner.fullscreen_zoom_off"),
            duration: 1.8
        )
    }

    // MARK: - Windows

    public func showPreferences() {
        if preferencesWindow == nil {
            preferencesWindow = HostedWindowController(
                title: L10n.text("settings.title"),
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
            let controller = HostedWindowController(
                title: L10n.text("cheatsheet.title"),
                size: NSSize(width: 380, height: 480),
                resizable: false,
                content: KeybindingCheatsheetView()
            )
            controller.window?.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 3)
            controller.window?.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            cheatsheetWindow = controller
        }
        cheatsheetWindow?.present()
    }

    public func showOnboarding() {
        if onboardingWindow == nil {
            onboardingWindow = HostedWindowController(
                title: L10n.text("onboarding.title"),
                size: NSSize(width: 480, height: 370),
                resizable: false,
                content: OnboardingSheet { [weak self] in
                    self?.onboardingWindow?.window?.close()
                }
            )
        }
        onboardingWindow?.present()
    }

    // MARK: - Global Action Dispatch

    public func handleGlobalAction(_ action: GlobalAction) {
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
