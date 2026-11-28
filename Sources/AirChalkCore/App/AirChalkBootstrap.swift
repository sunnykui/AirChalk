import AppKit

@MainActor
public final class AirChalkAppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private let coordinator = StageCoordinator.shared
    private var chromeObserver: NSObjectProtocol?

    public func applicationDidFinishLaunching(_ notification: Notification) {
        coordinator.onStateChanged = { [weak self] in
            self?.rebuildStatusMenu()
        }
        chromeObserver = NotificationCenter.default.addObserver(
            forName: AirChalkEvents.appChromeUpdated,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.applyAppChrome() }
        }

        applyAppChrome()
        coordinator.startServices()
        Log.app.info("AirChalk launched.")
    }

    public func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        buildActionMenu(includeQuit: false)
    }

    private func applyAppChrome() {
        let prefs = GeneralPrefs.shared
        NSApp.setActivationPolicy(prefs.showDockTile ? .regular : .accessory)

        if prefs.showStatusItem {
            if statusItem == nil {
                let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
                item.button?.image = NSImage(systemSymbolName: "scribble.variable", accessibilityDescription: "AirChalk")
                item.button?.toolTip = "AirChalk"
                statusItem = item
            }
            rebuildStatusMenu()
        } else if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    private func rebuildStatusMenu() {
        statusItem?.menu = buildActionMenu(includeQuit: true)
    }

    private func buildActionMenu(includeQuit: Bool) -> NSMenu {
        let menu = NSMenu(title: "AirChalk")

        let drawTitle = coordinator.isBoardActive ? "Stop Screen Drawing" : "Draw on Screen"
        let drawItem = NSMenuItem(title: drawTitle, action: #selector(toggleDrawing), keyEquivalent: "")
        drawItem.target = self
        menu.addItem(drawItem)

        if coordinator.isBoardActive {
            let ctrlTitle = coordinator.controlsVisible ? "Hide Drawing Controls" : "Show Drawing Controls"
            let ctrlItem = NSMenuItem(title: ctrlTitle, action: #selector(toggleControls), keyEquivalent: "")
            ctrlItem.target = self
            menu.addItem(ctrlItem)
        }

        menu.addItem(.separator())

        let haloItem = NSMenuItem(
            title: coordinator.isHaloActive ? "Turn Off Cursor Highlight" : "Highlight Cursor",
            action: #selector(toggleHalo),
            keyEquivalent: ""
        )
        haloItem.state = coordinator.isHaloActive ? .on : .off
        haloItem.target = self
        menu.addItem(haloItem)

        let beamItem = NSMenuItem(
            title: coordinator.isBeamActive ? "Turn Off Spotlight" : "Spotlight Cursor",
            action: #selector(toggleBeam),
            keyEquivalent: ""
        )
        beamItem.state = coordinator.isBeamActive ? .on : .off
        beamItem.target = self
        menu.addItem(beamItem)

        let loupeItem = NSMenuItem(
            title: coordinator.isLoupeActive ? "Turn Off Zoom" : "Zoom Cursor",
            action: #selector(toggleLoupe),
            keyEquivalent: ""
        )
        loupeItem.state = coordinator.isLoupeActive ? .on : .off
        loupeItem.target = self
        menu.addItem(loupeItem)

        menu.addItem(.separator())

        let snapSave = NSMenuItem(title: "Save Screenshot", action: #selector(saveScreenshot), keyEquivalent: "")
        snapSave.target = self
        menu.addItem(snapSave)

        let snapCopy = NSMenuItem(title: "Copy Screenshot to Clipboard", action: #selector(copyScreenshot), keyEquivalent: "")
        snapCopy.target = self
        menu.addItem(snapCopy)

        menu.addItem(.separator())

        let shortcutsItem = NSMenuItem(title: "Drawing Shortcuts…", action: #selector(showCheatsheet), keyEquivalent: "")
        shortcutsItem.target = self
        menu.addItem(shortcutsItem)

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let tourItem = NSMenuItem(title: "Welcome Tour…", action: #selector(showTour), keyEquivalent: "")
        tourItem.target = self
        menu.addItem(tourItem)

        if includeQuit {
            menu.addItem(.separator())
            let quitItem = NSMenuItem(title: "Quit AirChalk", action: #selector(quitApp), keyEquivalent: "q")
            quitItem.target = self
            menu.addItem(quitItem)
        }

        return menu
    }

    @objc private func toggleDrawing() { coordinator.toggleBoard(showControls: true) }
    @objc private func toggleControls() { coordinator.toggleBoardControls() }
    @objc private func toggleHalo() { coordinator.toggleHalo() }
    @objc private func toggleBeam() { coordinator.toggleBeam() }
    @objc private func toggleLoupe() { coordinator.toggleLoupe() }
    @objc private func saveScreenshot() {
        if let screen = NSScreen.screenContainingPointer ?? NSScreen.main {
            ScreenSnapper.shared.saveSnapshot(of: screen)
        }
    }
    @objc private func copyScreenshot() {
        if let screen = NSScreen.screenContainingPointer ?? NSScreen.main {
            ScreenSnapper.shared.copySnapshotToClipboard(of: screen)
        }
    }
    @objc private func showCheatsheet() { coordinator.toggleCheatsheet() }
    @objc private func showSettings() { coordinator.showPreferences() }
    @objc private func showTour() { coordinator.showOnboarding() }
    @objc private func quitApp() { NSApp.terminate(nil) }
}

public enum AirChalkBootstrap {
    @MainActor
    public static func launch() {
        let app = NSApplication.shared
        let delegate = AirChalkAppDelegate()
        app.delegate = delegate
        app.run()
    }
}
