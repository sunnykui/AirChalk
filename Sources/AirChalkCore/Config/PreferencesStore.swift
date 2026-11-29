import AppKit
import Combine
import OSLog
import ServiceManagement
import SwiftUI

public enum Log {
    public static let app = Logger(subsystem: "com.airchalk.app", category: "app")
    public static let board = Logger(subsystem: "com.airchalk.app", category: "board")
    public static let pointer = Logger(subsystem: "com.airchalk.app", category: "pointer")
    public static let capture = Logger(subsystem: "com.airchalk.app", category: "capture")
    public static let hotkeys = Logger(subsystem: "com.airchalk.app", category: "hotkeys")
}

public enum DigitModifierOption: Int, CaseIterable, Codable, Sendable {
    case option = 0
    case control = 1
    case command = 2
    case shift = 3

    public var label: String {
        switch self {
        case .option: return "⌥ Option"
        case .control: return "⌃ Control"
        case .command: return "⌘ Command"
        case .shift: return "⇧ Shift"
        }
    }

    public var eventFlag: NSEvent.ModifierFlags {
        switch self {
        case .option: return .option
        case .control: return .control
        case .command: return .command
        case .shift: return .shift
        }
    }
}

public enum PassthroughTriggerKey: Int, CaseIterable, Codable, Sendable {
    case functionKey = 0
    case capsLock = 1

    public var label: String {
        switch self {
        case .functionKey: return "Fn"
        case .capsLock: return "Caps Lock"
        }
    }

    public var eventFlag: NSEvent.ModifierFlags {
        switch self {
        case .functionKey: return .function
        case .capsLock: return .capsLock
        }
    }
}

public enum LensGeometry: Int, CaseIterable, Codable, Sendable {
    case circle = 0
    case squircle = 1
    case diamond = 2

    public var label: String {
        switch self {
        case .circle: return L10n.text("geometry.circle")
        case .squircle: return L10n.text("geometry.squircle")
        case .diamond: return L10n.text("geometry.diamond")
        }
    }
}

public enum RingStrokeStyle: Int, CaseIterable, Codable, Sendable {
    case none = 0
    case solid = 1
    case dashed = 2

    public var label: String {
        switch self {
        case .none: return L10n.text("ring.none")
        case .solid: return L10n.text("ring.solid")
        case .dashed: return L10n.text("ring.dashed")
        }
    }
}

public enum ClickFeedbackStyle: Int, CaseIterable, Codable, Sendable {
    case none = 0
    case pulseScale = 1
    case spin = 2

    public var label: String {
        switch self {
        case .none: return L10n.text("click.none")
        case .pulseScale: return L10n.text("click.scale")
        case .spin: return L10n.text("click.spin")
        }
    }
}

public enum CanvasBackdropMode: Int, CaseIterable, Sendable {
    case transparent = 0
    case whiteboard = 1
    case blackboard = 2
    case frosted = 3

    public var next: CanvasBackdropMode {
        let all = Self.allCases
        let idx = (rawValue + 1) % all.count
        return all[idx]
    }
}

public struct ColorSwatch: Codable, Equatable, Sendable {
    public var r: Double
    public var g: Double
    public var b: Double
    public var a: Double

    public init(r: Double, g: Double, b: Double, a: Double = 1.0) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    public init(nsColor: NSColor) {
        let converted = nsColor.usingColorSpace(.sRGB) ?? nsColor
        self.r = Double(converted.redComponent)
        self.g = Double(converted.greenComponent)
        self.b = Double(converted.blueComponent)
        self.a = Double(converted.alphaComponent)
    }

    public var nsColor: NSColor {
        NSColor(srgbRed: r, green: g, blue: b, alpha: a)
    }

    public var color: Color {
        Color(.sRGB, red: r, green: g, blue: b, opacity: a)
    }
}

public enum AirChalkEvents {
    public static let paletteUpdated = Notification.Name("AirChalk.paletteUpdated")
    public static let boardPrefsUpdated = Notification.Name("AirChalk.boardPrefsUpdated")
    public static let hotkeysUpdated = Notification.Name("AirChalk.hotkeysUpdated")
    public static let beginKeyRecording = Notification.Name("AirChalk.beginKeyRecording")
    public static let pointerPrefsUpdated = Notification.Name("AirChalk.pointerPrefsUpdated")
    public static let appChromeUpdated = Notification.Name("AirChalk.appChromeUpdated")
}

@MainActor
public final class GeneralPrefs: ObservableObject {
    public static let shared = GeneralPrefs()

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.showStatusItem = defaults.object(forKey: Key.showStatusItem) as? Bool ?? true
        self.showDockTile = defaults.object(forKey: Key.showDockTile) as? Bool ?? false
        self.enableHaloAtLogin = defaults.object(forKey: Key.enableHaloAtLogin) as? Bool ?? false
        self.passthroughFirst = defaults.object(forKey: Key.passthroughFirst) as? Bool ?? false
        self.passthroughKey = PassthroughTriggerKey(rawValue: defaults.integer(forKey: Key.passthroughKey)) ?? .functionKey
        self.onboardingCompleted = defaults.bool(forKey: Key.onboardingCompleted)
        self.mutePassthroughBanner = defaults.bool(forKey: Key.mutePassthroughBanner)
        self.snapshotFolderBookmark = defaults.data(forKey: Key.snapshotFolderBookmark)
        self.snapshotFolderDisplayPath = defaults.string(forKey: Key.snapshotFolderDisplayPath)
        self.playCaptureSound = defaults.object(forKey: Key.playCaptureSound) as? Bool ?? true
        let savedLang = LanguagePreference(rawValue: defaults.string(forKey: Key.languagePreference) ?? "system") ?? .system
        self.languagePreference = savedLang
        if defaults === UserDefaults.standard {
            L10n.overrideLanguage = savedLang.appLanguage
        }
    }

    private enum Key {
        static let showStatusItem = "airchalk.v1.general.showStatusItem"
        static let showDockTile = "airchalk.v1.general.showDockTile"
        static let enableHaloAtLogin = "airchalk.v1.general.enableHaloAtLogin"
        static let passthroughFirst = "airchalk.v1.general.passthroughFirst"
        static let passthroughKey = "airchalk.v1.general.passthroughKey"
        static let onboardingCompleted = "airchalk.v1.general.onboardingCompleted"
        static let mutePassthroughBanner = "airchalk.v1.general.mutePassthroughBanner"
        static let snapshotFolderBookmark = "airchalk.v1.capture.folderBookmark"
        static let snapshotFolderDisplayPath = "airchalk.v1.capture.folderPath"
        static let playCaptureSound = "airchalk.v1.capture.playSound"
        static let languagePreference = "airchalk.v1.general.language"
    }

    @Published public var showStatusItem: Bool {
        didSet {
            if !showStatusItem && !showDockTile { showDockTile = true }
            defaults.set(showStatusItem, forKey: Key.showStatusItem)
            NotificationCenter.default.post(name: AirChalkEvents.appChromeUpdated, object: nil)
        }
    }

    @Published public var showDockTile: Bool {
        didSet {
            if !showDockTile && !showStatusItem { showStatusItem = true }
            defaults.set(showDockTile, forKey: Key.showDockTile)
            NotificationCenter.default.post(name: AirChalkEvents.appChromeUpdated, object: nil)
        }
    }

    @Published public var enableHaloAtLogin: Bool {
        didSet { defaults.set(enableHaloAtLogin, forKey: Key.enableHaloAtLogin) }
    }

    @Published public var passthroughFirst: Bool {
        didSet { defaults.set(passthroughFirst, forKey: Key.passthroughFirst) }
    }

    @Published public var passthroughKey: PassthroughTriggerKey {
        didSet { defaults.set(passthroughKey.rawValue, forKey: Key.passthroughKey) }
    }

    @Published public var onboardingCompleted: Bool {
        didSet { defaults.set(onboardingCompleted, forKey: Key.onboardingCompleted) }
    }

    @Published public var mutePassthroughBanner: Bool {
        didSet { defaults.set(mutePassthroughBanner, forKey: Key.mutePassthroughBanner) }
    }

    @Published public var snapshotFolderBookmark: Data? {
        didSet { defaults.set(snapshotFolderBookmark, forKey: Key.snapshotFolderBookmark) }
    }

    @Published public var snapshotFolderDisplayPath: String? {
        didSet { defaults.set(snapshotFolderDisplayPath, forKey: Key.snapshotFolderDisplayPath) }
    }

    @Published public var playCaptureSound: Bool {
        didSet { defaults.set(playCaptureSound, forKey: Key.playCaptureSound) }
    }

    @Published public var languagePreference: LanguagePreference {
        didSet {
            defaults.set(languagePreference.rawValue, forKey: Key.languagePreference)
            if defaults === UserDefaults.standard {
                L10n.overrideLanguage = languagePreference.appLanguage
                NotificationCenter.default.post(name: AirChalkEvents.appChromeUpdated, object: nil)
            }
        }
    }

    public var startAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do {
                if newValue {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                Log.app.error("Login item toggle failed: \(error.localizedDescription, privacy: .public)")
            }
            objectWillChange.send()
        }
    }

    public func reset() {
        showStatusItem = true
        showDockTile = false
        enableHaloAtLogin = false
        passthroughFirst = false
        passthroughKey = .functionKey
        mutePassthroughBanner = false
        snapshotFolderBookmark = nil
        snapshotFolderDisplayPath = nil
        playCaptureSound = true
        languagePreference = .system
    }
}

@MainActor
public final class BoardPrefs: ObservableObject {
    public static let shared = BoardPrefs()

    private let defaults: UserDefaults

    public static let defaultSwatches: [ColorSwatch] = [
        ColorSwatch(r: 0.95, g: 0.26, b: 0.21),
        ColorSwatch(r: 0.14, g: 0.58, b: 0.96),
        ColorSwatch(r: 0.24, g: 0.72, b: 0.38),
        ColorSwatch(r: 1.00, g: 0.74, b: 0.05),
        ColorSwatch(r: 0.64, g: 0.24, b: 0.85)
    ]

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.strokeWidth = defaults.object(forKey: Key.strokeWidth) as? Double ?? 5.0
        self.autoFadeEnabled = defaults.object(forKey: Key.autoFadeEnabled) as? Bool ?? false
        self.autoFadeSeconds = defaults.object(forKey: Key.autoFadeSeconds) as? Double ?? 3.0
        self.preserveCanvasBetweenSessions = defaults.object(forKey: Key.preserveCanvas) as? Bool ?? false
        self.showCursorBadge = defaults.object(forKey: Key.showCursorBadge) as? Bool ?? true
        self.showNoteHint = defaults.object(forKey: Key.showNoteHint) as? Bool ?? true
        self.noteFontFamily = defaults.string(forKey: Key.noteFontFamily) ?? ""
        self.noteFontSize = defaults.object(forKey: Key.noteFontSize) as? Double ?? 28.0
        self.backdropColor = Self.decodeSwatch(defaults: defaults, key: Key.backdropColor)
            ?? ColorSwatch(r: 1.0, g: 1.0, b: 1.0, a: 0.98)
        self.swatches = Self.decodeSwatches(defaults: defaults, key: Key.swatches)
            ?? Self.defaultSwatches
        self.lineWeightDigitModifier = DigitModifierOption(
            rawValue: defaults.object(forKey: Key.lineWeightDigitModifier) as? Int ?? 0
        ) ?? .option
        self.noteBackdropEnabled = defaults.object(forKey: Key.noteBackdropEnabled) as? Bool ?? true
    }

    private enum Key {
        static let strokeWidth = "airchalk.v1.board.strokeWidth"
        static let autoFadeEnabled = "airchalk.v1.board.autoFadeEnabled"
        static let autoFadeSeconds = "airchalk.v1.board.autoFadeSeconds"
        static let preserveCanvas = "airchalk.v1.board.preserveCanvas"
        static let showCursorBadge = "airchalk.v1.board.showCursorBadge"
        static let showNoteHint = "airchalk.v1.board.showNoteHint"
        static let noteFontFamily = "airchalk.v1.board.noteFontFamily"
        static let noteFontSize = "airchalk.v1.board.noteFontSize"
        static let backdropColor = "airchalk.v1.board.backdropColor"
        static let swatches = "airchalk.v1.board.swatches"
        static let lineWeightDigitModifier = "airchalk.v1.board.lineWeightDigitModifier"
        static let noteBackdropEnabled = "airchalk.v1.board.noteBackdropEnabled"
    }

    @Published public var strokeWidth: Double {
        didSet {
            let clamped = min(max(strokeWidth, 1.0), 30.0)
            if clamped != strokeWidth { strokeWidth = clamped; return }
            defaults.set(strokeWidth, forKey: Key.strokeWidth)
            NotificationCenter.default.post(name: AirChalkEvents.boardPrefsUpdated, object: nil)
        }
    }

    @Published public var autoFadeEnabled: Bool {
        didSet { defaults.set(autoFadeEnabled, forKey: Key.autoFadeEnabled) }
    }

    @Published public var autoFadeSeconds: Double {
        didSet { defaults.set(autoFadeSeconds, forKey: Key.autoFadeSeconds) }
    }

    @Published public var preserveCanvasBetweenSessions: Bool {
        didSet { defaults.set(preserveCanvasBetweenSessions, forKey: Key.preserveCanvas) }
    }

    @Published public var showCursorBadge: Bool {
        didSet {
            defaults.set(showCursorBadge, forKey: Key.showCursorBadge)
            NotificationCenter.default.post(name: AirChalkEvents.boardPrefsUpdated, object: nil)
        }
    }

    @Published public var showNoteHint: Bool {
        didSet {
            defaults.set(showNoteHint, forKey: Key.showNoteHint)
            NotificationCenter.default.post(name: AirChalkEvents.boardPrefsUpdated, object: nil)
        }
    }

    @Published public var noteFontFamily: String {
        didSet {
            defaults.set(noteFontFamily, forKey: Key.noteFontFamily)
            NotificationCenter.default.post(name: AirChalkEvents.boardPrefsUpdated, object: nil)
        }
    }

    @Published public var noteFontSize: Double {
        didSet { defaults.set(noteFontSize, forKey: Key.noteFontSize) }
    }

    @Published public var backdropColor: ColorSwatch {
        didSet {
            Self.encodeSwatch(backdropColor, defaults: defaults, key: Key.backdropColor)
            NotificationCenter.default.post(name: AirChalkEvents.boardPrefsUpdated, object: nil)
        }
    }

    @Published public var swatches: [ColorSwatch] {
        didSet {
            Self.encodeSwatches(swatches, defaults: defaults, key: Key.swatches)
            NotificationCenter.default.post(name: AirChalkEvents.paletteUpdated, object: nil)
        }
    }

    @Published public var lineWeightDigitModifier: DigitModifierOption {
        didSet { defaults.set(lineWeightDigitModifier.rawValue, forKey: Key.lineWeightDigitModifier) }
    }

    @Published public var noteBackdropEnabled: Bool {
        didSet {
            defaults.set(noteBackdropEnabled, forKey: Key.noteBackdropEnabled)
            NotificationCenter.default.post(name: AirChalkEvents.boardPrefsUpdated, object: nil)
        }
    }

    public func swatchColor(at index: Int) -> NSColor {
        guard swatches.indices.contains(index) else { return Self.defaultSwatches[0].nsColor }
        return swatches[index].nsColor
    }

    public func reset() {
        strokeWidth = 5.0
        autoFadeEnabled = false
        autoFadeSeconds = 3.0
        preserveCanvasBetweenSessions = false
        showCursorBadge = true
        showNoteHint = true
        noteFontFamily = ""
        noteFontSize = 28.0
        backdropColor = ColorSwatch(r: 1.0, g: 1.0, b: 1.0, a: 0.98)
        swatches = Self.defaultSwatches
        lineWeightDigitModifier = .option
        noteBackdropEnabled = true
    }

    private static func encodeSwatch(_ swatch: ColorSwatch, defaults: UserDefaults, key: String) {
        if let data = try? JSONEncoder().encode(swatch) { defaults.set(data, forKey: key) }
    }

    private static func decodeSwatch(defaults: UserDefaults, key: String) -> ColorSwatch? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(ColorSwatch.self, from: data)
    }

    private static func encodeSwatches(_ swatches: [ColorSwatch], defaults: UserDefaults, key: String) {
        if let data = try? JSONEncoder().encode(swatches) { defaults.set(data, forKey: key) }
    }

    private static func decodeSwatches(defaults: UserDefaults, key: String) -> [ColorSwatch]? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode([ColorSwatch].self, from: data)
    }
}

@MainActor
public final class PointerPrefs: ObservableObject {
    public static let shared = PointerPrefs()

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.haloDiameter = defaults.object(forKey: Key.haloDiameter) as? Double ?? 64.0
        self.haloOpacity = defaults.object(forKey: Key.haloOpacity) as? Double ?? 0.55
        self.haloGeometry = LensGeometry(rawValue: defaults.integer(forKey: Key.haloGeometry)) ?? .circle
        self.haloRingStyle = RingStrokeStyle(rawValue: defaults.integer(forKey: Key.haloRingStyle)) ?? .solid
        self.haloGlow = defaults.object(forKey: Key.haloGlow) as? Bool ?? true
        self.clickFeedback = ClickFeedbackStyle(rawValue: defaults.integer(forKey: Key.clickFeedback)) ?? .pulseScale
        self.pulseOnlyOnClick = defaults.object(forKey: Key.pulseOnlyOnClick) as? Bool ?? false
        self.fadeWhenIdle = defaults.object(forKey: Key.fadeWhenIdle) as? Bool ?? false
        self.haloColor = Self.decodeSwatch(defaults: defaults, key: Key.haloColor)
            ?? ColorSwatch(r: 1.0, g: 0.80, b: 0.0, a: 1.0)

        self.beamDiameter = defaults.object(forKey: Key.beamDiameter) as? Double ?? 220.0
        self.beamDimOpacity = defaults.object(forKey: Key.beamDimOpacity) as? Double ?? 0.65
        self.beamGeometry = LensGeometry(rawValue: defaults.integer(forKey: Key.beamGeometry)) ?? .circle

        self.loupeDiameter = defaults.object(forKey: Key.loupeDiameter) as? Double ?? 260.0
        self.loupeMagnification = defaults.object(forKey: Key.loupeMagnification) as? Double ?? 2.0
        self.loupeGeometry = LensGeometry(rawValue: defaults.integer(forKey: Key.loupeGeometry)) ?? .circle
        self.loupeDimOutside = defaults.object(forKey: Key.loupeDimOutside) as? Bool ?? false
        self.loupeFullScreen = defaults.object(forKey: Key.loupeFullScreen) as? Bool ?? false
        self.loupeBorderColor = Self.decodeSwatch(defaults: defaults, key: Key.loupeBorderColor)
            ?? ColorSwatch(r: 1.0, g: 1.0, b: 1.0, a: 0.92)
    }

    private enum Key {
        static let haloDiameter = "airchalk.v1.pointer.haloDiameter"
        static let haloOpacity = "airchalk.v1.pointer.haloOpacity"
        static let haloGeometry = "airchalk.v1.pointer.haloGeometry"
        static let haloRingStyle = "airchalk.v1.pointer.haloRingStyle"
        static let haloGlow = "airchalk.v1.pointer.haloGlow"
        static let clickFeedback = "airchalk.v1.pointer.clickFeedback"
        static let pulseOnlyOnClick = "airchalk.v1.pointer.pulseOnlyOnClick"
        static let fadeWhenIdle = "airchalk.v1.pointer.fadeWhenIdle"
        static let haloColor = "airchalk.v1.pointer.haloColor"
        static let beamDiameter = "airchalk.v1.pointer.beamDiameter"
        static let beamDimOpacity = "airchalk.v1.pointer.beamDimOpacity"
        static let beamGeometry = "airchalk.v1.pointer.beamGeometry"
        static let loupeDiameter = "airchalk.v1.pointer.loupeDiameter"
        static let loupeMagnification = "airchalk.v1.pointer.loupeMagnification"
        static let loupeGeometry = "airchalk.v1.pointer.loupeGeometry"
        static let loupeDimOutside = "airchalk.v1.pointer.loupeDimOutside"
        static let loupeFullScreen = "airchalk.v1.pointer.loupeFullScreen"
        static let loupeBorderColor = "airchalk.v1.pointer.loupeBorderColor"
    }

    @Published public var haloDiameter: Double { didSet { storeValue(haloDiameter, Key.haloDiameter) } }
    @Published public var haloOpacity: Double { didSet { storeValue(haloOpacity, Key.haloOpacity) } }
    @Published public var haloGeometry: LensGeometry { didSet { storeValue(haloGeometry.rawValue, Key.haloGeometry) } }
    @Published public var haloRingStyle: RingStrokeStyle { didSet { storeValue(haloRingStyle.rawValue, Key.haloRingStyle) } }
    @Published public var haloGlow: Bool { didSet { storeValue(haloGlow, Key.haloGlow) } }
    @Published public var clickFeedback: ClickFeedbackStyle { didSet { storeValue(clickFeedback.rawValue, Key.clickFeedback) } }
    @Published public var pulseOnlyOnClick: Bool { didSet { storeValue(pulseOnlyOnClick, Key.pulseOnlyOnClick) } }
    @Published public var fadeWhenIdle: Bool { didSet { storeValue(fadeWhenIdle, Key.fadeWhenIdle) } }
    @Published public var haloColor: ColorSwatch { didSet { storeSwatch(haloColor, Key.haloColor) } }

    @Published public var beamDiameter: Double { didSet { storeValue(beamDiameter, Key.beamDiameter) } }
    @Published public var beamDimOpacity: Double { didSet { storeValue(beamDimOpacity, Key.beamDimOpacity) } }
    @Published public var beamGeometry: LensGeometry { didSet { storeValue(beamGeometry.rawValue, Key.beamGeometry) } }

    @Published public var loupeDiameter: Double { didSet { storeValue(loupeDiameter, Key.loupeDiameter) } }
    @Published public var loupeMagnification: Double {
        didSet {
            let clamped = min(max(loupeMagnification, 1.25), 6.0)
            if clamped != loupeMagnification { loupeMagnification = clamped; return }
            storeValue(loupeMagnification, Key.loupeMagnification)
        }
    }
    @Published public var loupeGeometry: LensGeometry { didSet { storeValue(loupeGeometry.rawValue, Key.loupeGeometry) } }
    @Published public var loupeDimOutside: Bool { didSet { storeValue(loupeDimOutside, Key.loupeDimOutside) } }
    @Published public var loupeFullScreen: Bool { didSet { storeValue(loupeFullScreen, Key.loupeFullScreen) } }
    @Published public var loupeBorderColor: ColorSwatch { didSet { storeSwatch(loupeBorderColor, Key.loupeBorderColor) } }

    public func reset() {
        haloDiameter = 64.0
        haloOpacity = 0.55
        haloGeometry = .circle
        haloRingStyle = .solid
        haloGlow = true
        clickFeedback = .pulseScale
        pulseOnlyOnClick = false
        fadeWhenIdle = false
        haloColor = ColorSwatch(r: 1.0, g: 0.80, b: 0.0, a: 1.0)
        beamDiameter = 220.0
        beamDimOpacity = 0.65
        beamGeometry = .circle
        loupeDiameter = 260.0
        loupeMagnification = 2.0
        loupeGeometry = .circle
        loupeDimOutside = false
        loupeFullScreen = false
        loupeBorderColor = ColorSwatch(r: 1.0, g: 1.0, b: 1.0, a: 0.92)
    }

    private func storeValue(_ value: Any, _ key: String) {
        defaults.set(value, forKey: key)
        NotificationCenter.default.post(name: AirChalkEvents.pointerPrefsUpdated, object: nil)
    }

    private func storeSwatch(_ swatch: ColorSwatch, _ key: String) {
        if let data = try? JSONEncoder().encode(swatch) { defaults.set(data, forKey: key) }
        NotificationCenter.default.post(name: AirChalkEvents.pointerPrefsUpdated, object: nil)
    }

    private static func decodeSwatch(defaults: UserDefaults, key: String) -> ColorSwatch? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(ColorSwatch.self, from: data)
    }
}
