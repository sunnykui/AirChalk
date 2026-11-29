import AppKit
import ScreenCaptureKit
import UniformTypeIdentifiers
import UserNotifications

@MainActor
public final class ScreenSnapper {
    public static let shared = ScreenSnapper()

    private static let filenameFormatter: DateFormatter = {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd-HHmmss-SSS"
        return fmt
    }()

    private let prefs: GeneralPrefs
    private var requestedNotifications = false

    public var imageProvider: ((NSScreen) async -> CGImage?)?
    public var folderResolver: (() -> URL?)?
    public var pasteboard: NSPasteboard = .general

    public init(prefs: GeneralPrefs? = nil) {
        self.prefs = prefs ?? .shared
    }

    public func saveSnapshot(of screen: NSScreen) {
        Task {
            _ = await saveSnapshotNow(of: screen)
        }
    }

    @discardableResult
    public func saveSnapshotNow(of screen: NSScreen) async -> URL? {
        let image: CGImage?
        if let provider = imageProvider {
            image = await provider(screen)
        } else {
            image = await captureDisplayImage(screen: screen)
        }
        guard let image else {
            postNotification(body: L10n.text("snap.no_permission"))
            return nil
        }
        guard let directory = folderResolver?() ?? resolveSaveDirectory() else { return nil }

        let accessing = directory.startAccessingSecurityScopedResource()
        defer { if accessing { directory.stopAccessingSecurityScopedResource() } }

        let dest = uniqueDestinationURL(in: directory)
        if writePNG(image, to: dest) {
            playShutterSound()
            postNotification(body: String(format: L10n.text("snap.saved"), dest.lastPathComponent))
            return dest
        } else {
            postNotification(body: L10n.text("snap.failed"))
            return nil
        }
    }

    public func copySnapshotToClipboard(of screen: NSScreen) {
        Task {
            _ = await copySnapshotToClipboardNow(of: screen)
        }
    }

    @discardableResult
    public func copySnapshotToClipboardNow(of screen: NSScreen) async -> Bool {
        let image: CGImage?
        if let provider = imageProvider {
            image = await provider(screen)
        } else {
            image = await captureDisplayImage(screen: screen)
        }
        guard let image else {
            postNotification(body: L10n.text("snap.no_permission"))
            return false
        }
        let nsImage = NSImage(cgImage: image, size: screen.frame.size)
        pasteboard.clearContents()
        let ok = pasteboard.writeObjects([nsImage])
        if ok {
            playShutterSound()
            postNotification(body: L10n.text("snap.copied"))
        }
        return ok
    }

    @discardableResult
    public func chooseSnapshotDirectory() -> URL? {
        let panel = NSOpenPanel()
        panel.title = L10n.text("snap.choose_title")
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        // Elevate above .screenSaver board overlays so modal open panel is never hidden behind whiteboard.
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 4)
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        storeBookmark(for: url)
        return url
    }

    public func resolveSaveDirectory() -> URL? {
        if let data = prefs.snapshotFolderBookmark {
            var stale = false
            if let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &stale) {
                if stale { storeBookmark(for: url) }
                return url
            }
        }
        if let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first,
           FileManager.default.isWritableFile(atPath: desktop.path) {
            return desktop
        }
        return chooseSnapshotDirectory()
    }

    private func storeBookmark(for url: URL) {
        if let data = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil) {
            prefs.snapshotFolderBookmark = data
            prefs.snapshotFolderDisplayPath = url.path
        }
    }

    private func uniqueDestinationURL(in directory: URL) -> URL {
        let base = "AirChalk-\(Self.filenameFormatter.string(from: Date()))"
        var candidate = directory.appendingPathComponent("\(base).png")
        var suffix = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = directory.appendingPathComponent("\(base)-\(suffix).png")
            suffix += 1
        }
        return candidate
    }

    private func captureDisplayImage(screen: NSScreen) async -> CGImage? {
        guard let displayID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else {
            return nil
        }
        if #available(macOS 14.0, *) {
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                guard let display = content.displays.first(where: { $0.displayID == displayID }) else { return nil }
                let filter = SCContentFilter(display: display, excludingWindows: [])
                let config = SCStreamConfiguration()
                config.width = Int(screen.frame.width * screen.backingScaleFactor)
                config.height = Int(screen.frame.height * screen.backingScaleFactor)
                config.showsCursor = false
                return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            } catch {
                Log.capture.error("SCScreenshotManager failed: \(error.localizedDescription, privacy: .public)")
                return nil
            }
        } else {
            return CGDisplayCreateImage(displayID)
        }
    }

    public func encodePNGData(from image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data as CFMutableData, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return data as Data
    }

    public func writePNG(_ image: CGImage, to url: URL) -> Bool {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            return false
        }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest)
    }

    public static func bundledShutterSoundURL(in bundle: Bundle = .main) -> URL? {
        bundle.url(forResource: "shutter", withExtension: "wav")
    }

    public func playShutterSound() {
        guard prefs.playCaptureSound else { return }
        if let url = Self.bundledShutterSoundURL(),
           let customSound = NSSound(contentsOf: url, byReference: true) {
            customSound.play()
            return
        }
        (NSSound(named: "Grab") ?? NSSound(named: "Tink"))?.play()
    }

    private func postNotification(body: String) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        // Avoid posting user notifications when running under xctest / swiftpm test runner.
        guard NSClassFromString("XCTestCase") == nil else { return }
        let center = UNUserNotificationCenter.current()
        let enqueue: @Sendable () -> Void = {
            let content = UNMutableNotificationContent()
            content.title = "AirChalk"
            content.body = body
            let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
            center.add(request)
        }
        if !requestedNotifications {
            requestedNotifications = true
            center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
                if granted { enqueue() }
            }
        } else {
            enqueue()
        }
    }
}
