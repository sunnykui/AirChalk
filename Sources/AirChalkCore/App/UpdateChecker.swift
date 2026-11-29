import AppKit
import Foundation

public struct AppVersion: Comparable, Equatable, Sendable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int

    public init(major: Int, minor: Int, patch: Int) {
        self.major = major
        self.minor = minor
        self.patch = patch
    }

    public init?(string: String) {
        var cleaned = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("v") || cleaned.hasPrefix("V") {
            cleaned.removeFirst()
        }
        if let dashIndex = cleaned.firstIndex(of: "-") {
            cleaned = String(cleaned[..<dashIndex])
        }
        let parts = cleaned.split(separator: ".")
        guard !parts.isEmpty && parts.count <= 3 else { return nil }
        guard let maj = Int(parts[0]) else { return nil }
        let min = parts.count > 1 ? Int(parts[1]) : 0
        let pat = parts.count > 2 ? Int(parts[2]) : 0
        guard let minorVal = min, let patchVal = pat else { return nil }
        self.major = maj
        self.minor = minorVal
        self.patch = patchVal
    }

    public var description: String {
        "\(major).\(minor).\(patch)"
    }

    public static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        return lhs.patch < rhs.patch
    }
}

public enum UpdateCheckResult: Equatable, Sendable {
    case upToDate(current: String)
    case updateAvailable(current: String, latest: String, url: URL)
    case failed(String)
}

@MainActor
public final class UpdateChecker {
    public static let shared = UpdateChecker()

    public nonisolated static let repositoryURL = URL(string: "https://github.com/sunnykui/AirChalk")!
    public nonisolated static let latestReleaseAPIURL = URL(string: "https://api.github.com/repos/sunnykui/AirChalk/releases/latest")!

    private struct GitHubReleasePayload: Decodable {
        let tag_name: String
        let html_url: String
    }

    public init() {}

    public nonisolated static var currentVersionString: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0.0"
    }

    public nonisolated static var currentBuildString: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "1"
    }

    public nonisolated static func evaluateReleaseData(_ data: Data, currentVersion: String) -> UpdateCheckResult {
        guard let current = AppVersion(string: currentVersion) else {
            return .failed(L10n.text("update.error"))
        }
        guard let payload = try? JSONDecoder().decode(GitHubReleasePayload.self, from: data),
              let latest = AppVersion(string: payload.tag_name),
              let url = URL(string: payload.html_url),
              url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased(),
              (host == "github.com" || host.hasSuffix(".github.com")) else {
            return .failed(L10n.text("update.error"))
        }
        if latest > current {
            return .updateAvailable(current: current.description, latest: latest.description, url: url)
        }
        return .upToDate(current: current.description)
    }

    public func checkLatestRelease(
        currentVersion: String = UpdateChecker.currentVersionString,
        dataLoader: (@Sendable (URLRequest) async throws -> (Data, URLResponse))? = nil
    ) async -> UpdateCheckResult {
        var request = URLRequest(url: Self.latestReleaseAPIURL)
        request.timeoutInterval = 10
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("AirChalk/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        do {
            let loader = dataLoader ?? { req in
                try await URLSession.shared.data(for: req)
            }
            let (data, response) = try await loader(request)
            if let http = response as? HTTPURLResponse, http.statusCode == 404 {
                return .upToDate(current: currentVersion)
            }
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return .failed("HTTP \(http.statusCode)")
            }
            return Self.evaluateReleaseData(data, currentVersion: currentVersion)
        } catch {
            Log.app.error("Update check failed: \(error.localizedDescription, privacy: .public)")
            return .failed(error.localizedDescription)
        }
    }

    public func checkInteractively() {
        Task {
            let result = await checkLatestRelease()
            let alert = NSAlert()
            switch result {
            case .upToDate(let current):
                alert.alertStyle = .informational
                alert.messageText = L10n.text("update.uptodate_title")
                alert.informativeText = String(format: L10n.text("update.uptodate_msg"), current)
                alert.addButton(withTitle: L10n.text("update.ok"))
                alert.runModal()
            case .updateAvailable(let current, let latest, let url):
                alert.alertStyle = .informational
                alert.messageText = String(format: L10n.text("update.available_title"), latest)
                alert.informativeText = String(format: L10n.text("update.available_msg"), current, latest)
                alert.addButton(withTitle: L10n.text("update.download"))
                alert.addButton(withTitle: L10n.text("set.cancel"))
                if alert.runModal() == .alertFirstButtonReturn {
                    NSWorkspace.shared.open(url)
                }
            case .failed(let detail):
                alert.alertStyle = .warning
                alert.messageText = L10n.text("update.failed_title")
                alert.informativeText = detail
                alert.addButton(withTitle: L10n.text("update.ok"))
                alert.runModal()
            }
        }
    }
}
