import AppKit
import ScreenCaptureKit
import UniformTypeIdentifiers
import UserNotifications

@MainActor
public final class ScreenSnapper {
    public static let shared = ScreenSnapper()

    private let prefs = GeneralPrefs.shared
    private var requestedNotifications = false

    public init() {}

    public func saveSnapshot(of screen: NSScreen) {
        Task {
            guard let image = await captureDisplayImage(screen: screen) else {
                postNotification(body: "Unable to capture screen. Check Screen Recording permission.")
                return
            }
            guard let directory = resolveSaveDirectory() else { return }

            let accessing = directory.startAccessingSecurityScopedResource()
            defer { if accessing { directory.stopAccessingSecurityScopedResource() } }

            let filename = "AirChalk-\(Self.timestampString()).png"
            let dest = directory.appendingPathComponent(filename)
            if writePNG(image, to: dest) {
                playShutterSound()
                postNotification(body: "Saved snapshot to \(dest.lastPathComponent)")
            } else {
                postNotification(body: "Failed to save snapshot.")
            }
        }
    }

    public func copySnapshotToClipboard(of screen: NSScreen) {
        Task {
            guard let image = await captureDisplayImage(screen: screen) else {
                postNotification(body: "Unable to capture screen. Check Screen Recording permission.")
                return
            }
            let nsImage = NSImage(cgImage: image, size: screen.frame.size)
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.writeObjects([nsImage])
            playShutterSound()
            postNotification(body: "Snapshot copied to clipboard.")
        }
    }

    public func chooseSnapshotDirectory() -> URL? {
        let panel = NSOpenPanel()
        panel.title = "Choose Folder for AirChalk Snapshots"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        storeBookmark(for: url)
        return url
    }

    private func resolveSaveDirectory() -> URL? {
        if let data = prefs.snapshotFolderBookmark {
            var stale = false
            if let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &stale) {
                if stale { storeBookmark(for: url) }
                return url
            }
        }
        return chooseSnapshotDirectory()
    }

    private func storeBookmark(for url: URL) {
        if let data = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil) {
            prefs.snapshotFolderBookmark = data
            prefs.snapshotFolderDisplayPath = url.path
        }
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

    private func playShutterSound() {
        NSSound(named: "Tink")?.play()
    }

    private func postNotification(body: String) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let center = UNUserNotificationCenter.current()
        if !requestedNotifications {
            requestedNotifications = true
            center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
        let content = UNMutableNotificationContent()
        content.title = "AirChalk"
        content.body = body
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        center.add(request)
    }

    private static func timestampString() -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd-HHmmss"
        return fmt.string(from: Date())
    }
}
