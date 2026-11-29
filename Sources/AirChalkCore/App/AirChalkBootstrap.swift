import AppKit

@MainActor
public final class AirChalkAppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private let coordinator = StageCoordinator.shared
    private var chromeObserver: NSObjectProtocol?

    deinit {
        if let obs = chromeObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        coordinator.onStateChanged = { [weak self] in
            self?.rebuildStatusMenu()
        }
        chromeObserver = NotificationCenter.default.addObserver(
            forName: AirChalkEvents.appChromeUpdated,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.applyMainMenu()
                self?.applyAppChrome()
                self?.coordinator.refreshLocalizedWindowTitles()
            }
        }

        applyMainMenu()
        applyAppChrome()
        coordinator.startServices()
        Log.app.info("AirChalk launched.")
    }

    public func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        buildActionMenu(includeQuit: false)
    }

    private func applyMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "AirChalk")
        let prefsItem = NSMenuItem(title: L10n.text("menu.settings"), action: #selector(showSettings), keyEquivalent: ",")
        prefsItem.target = self
        appMenu.addItem(prefsItem)
        appMenu.addItem(.separator())
        let quitItem = NSMenuItem(title: L10n.text("menu.quit"), action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        appMenu.addItem(quitItem)
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: L10n.text("menu.window"))
        windowMenu.addItem(withTitle: L10n.text("menu.close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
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

    public func buildActionMenu(includeQuit: Bool) -> NSMenu {
        let menu = NSMenu(title: "AirChalk")

        let drawTitle = coordinator.isBoardActive ? L10n.text("menu.stop_draw") : L10n.text("menu.draw")
        let drawItem = NSMenuItem(title: drawTitle, action: #selector(toggleDrawing), keyEquivalent: "")
        drawItem.target = self
        menu.addItem(drawItem)

        if coordinator.isBoardActive {
            let ctrlTitle = coordinator.controlsVisible ? L10n.text("menu.hide_controls") : L10n.text("menu.show_controls")
            let ctrlItem = NSMenuItem(title: ctrlTitle, action: #selector(toggleControls), keyEquivalent: "")
            ctrlItem.target = self
            menu.addItem(ctrlItem)
        }

        menu.addItem(.separator())

        let haloItem = NSMenuItem(
            title: coordinator.isHaloActive ? L10n.text("menu.halo_off") : L10n.text("menu.halo_on"),
            action: #selector(toggleHalo),
            keyEquivalent: ""
        )
        haloItem.state = coordinator.isHaloActive ? .on : .off
        haloItem.target = self
        menu.addItem(haloItem)

        let beamItem = NSMenuItem(
            title: coordinator.isBeamActive ? L10n.text("menu.beam_off") : L10n.text("menu.beam_on"),
            action: #selector(toggleBeam),
            keyEquivalent: ""
        )
        beamItem.state = coordinator.isBeamActive ? .on : .off
        beamItem.target = self
        menu.addItem(beamItem)

        let loupeItem = NSMenuItem(
            title: coordinator.isLoupeActive ? L10n.text("menu.loupe_off") : L10n.text("menu.loupe_on"),
            action: #selector(toggleLoupe),
            keyEquivalent: ""
        )
        loupeItem.state = coordinator.isLoupeActive ? .on : .off
        loupeItem.target = self
        menu.addItem(loupeItem)

        menu.addItem(.separator())

        let snapSave = NSMenuItem(title: L10n.text("menu.save_snapshot"), action: #selector(saveScreenshot), keyEquivalent: "")
        snapSave.target = self
        menu.addItem(snapSave)

        let snapCopy = NSMenuItem(title: L10n.text("menu.copy_snapshot"), action: #selector(copyScreenshot), keyEquivalent: "")
        snapCopy.target = self
        menu.addItem(snapCopy)

        menu.addItem(.separator())

        let shortcutsItem = NSMenuItem(title: L10n.text("menu.shortcuts"), action: #selector(showCheatsheet), keyEquivalent: "")
        shortcutsItem.target = self
        menu.addItem(shortcutsItem)

        let settingsItem = NSMenuItem(title: L10n.text("menu.settings"), action: #selector(showSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let tourItem = NSMenuItem(title: L10n.text("menu.tour"), action: #selector(showTour), keyEquivalent: "")
        tourItem.target = self
        menu.addItem(tourItem)

        let updateItem = NSMenuItem(title: L10n.text("menu.check_updates"), action: #selector(checkUpdates), keyEquivalent: "")
        updateItem.target = self
        menu.addItem(updateItem)

        if includeQuit {
            menu.addItem(.separator())
            let quitItem = NSMenuItem(title: L10n.text("menu.quit"), action: #selector(quitApp), keyEquivalent: "q")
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
    @objc private func checkUpdates() { UpdateChecker.shared.checkInteractively() }
    @objc private func quitApp() { NSApp.terminate(nil) }
}

public enum AirChalkBootstrap {
    @MainActor
    private static var retainedDelegate: AirChalkAppDelegate?

    @MainActor
    public static func launch() {
        let app = NSApplication.shared
        let delegate = AirChalkAppDelegate()
        retainedDelegate = delegate
        app.delegate = delegate
        app.run()
    }
}
