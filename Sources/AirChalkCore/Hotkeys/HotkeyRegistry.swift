import AppKit
import Carbon
import SwiftUI

public struct KeyCombo: Codable, Equatable, Hashable, Sendable {
    public var keyCode: UInt32
    public var carbonModifiers: UInt32

    public init(keyCode: UInt32, carbonModifiers: UInt32 = 0) {
        self.keyCode = keyCode
        self.carbonModifiers = carbonModifiers
    }

    public init(event: NSEvent) {
        self.keyCode = UInt32(event.keyCode)
        self.carbonModifiers = Self.carbonFlags(from: event.modifierFlags)
    }

    public var hasPrimaryModifier: Bool {
        let primaryMask = UInt32(cmdKey | optionKey | controlKey)
        return (carbonModifiers & primaryMask) != 0 || Self.isFunctionKey(keyCode)
    }

    public static func isFunctionKey(_ keyCode: UInt32) -> Bool {
        let fKeys: Set<UInt32> = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]
        return fKeys.contains(keyCode)
    }

    public static func carbonFlags(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var mask: UInt32 = 0
        if flags.contains(.command) { mask |= UInt32(cmdKey) }
        if flags.contains(.option) { mask |= UInt32(optionKey) }
        if flags.contains(.control) { mask |= UInt32(controlKey) }
        if flags.contains(.shift) { mask |= UInt32(shiftKey) }
        return mask
    }

    public var displayString: String {
        var parts = ""
        if carbonModifiers & UInt32(controlKey) != 0 { parts += "⌃" }
        if carbonModifiers & UInt32(optionKey) != 0 { parts += "⌥" }
        if carbonModifiers & UInt32(shiftKey) != 0 { parts += "⇧" }
        if carbonModifiers & UInt32(cmdKey) != 0 { parts += "⌘" }
        parts += Self.keyLabel(for: keyCode)
        return parts
    }

    public static func keyLabel(for keyCode: UInt32) -> String {
        let map: [UInt32: String] = [
            0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
            11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T",
            18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7",
            27: "-", 28: "8", 29: "0", 30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P",
            36: "↩", 37: "L", 38: "J", 39: "'", 40: "K", 41: ";", 42: "\\", 43: ",", 44: "/",
            45: "N", 46: "M", 47: ".", 48: "⇥", 49: "Space", 50: "`", 51: "⌫", 53: "Esc",
            96: "F5", 97: "F6", 98: "F7", 99: "F3", 100: "F8", 101: "F9", 103: "F11",
            109: "F10", 111: "F12", 117: "⌦", 118: "F4", 120: "F2", 122: "F1",
            123: "←", 124: "→", 125: "↓", 126: "↑"
        ]
        return map[keyCode] ?? "#\(keyCode)"
    }
}

public enum GlobalAction: String, CaseIterable, Codable, Sendable {
    case toggleBoard
    case toggleBoardQuiet
    case toggleHalo
    case toggleBeam
    case toggleLoupe
    case enlargePointerFX
    case shrinkPointerFX
    case zoomIn
    case zoomOut
    case toggleFullScreenZoom

    public var title: String {
        L10n.text("act.g.\(rawValue)")
    }

    public var defaultCombo: KeyCombo? {
        switch self {
        case .toggleBoard: return KeyCombo(keyCode: 0, carbonModifiers: UInt32(controlKey | optionKey)) // ⌃⌥A
        case .toggleBoardQuiet: return nil
        case .toggleHalo: return KeyCombo(keyCode: 4, carbonModifiers: UInt32(controlKey | optionKey)) // ⌃⌥H
        case .toggleBeam: return KeyCombo(keyCode: 1, carbonModifiers: UInt32(controlKey | optionKey)) // ⌃⌥S
        case .toggleLoupe: return KeyCombo(keyCode: 6, carbonModifiers: UInt32(controlKey | optionKey)) // ⌃⌥Z
        case .enlargePointerFX: return KeyCombo(keyCode: 24, carbonModifiers: UInt32(controlKey | optionKey)) // ⌃⌥=
        case .shrinkPointerFX: return KeyCombo(keyCode: 27, carbonModifiers: UInt32(controlKey | optionKey)) // ⌃⌥-
        case .zoomIn: return KeyCombo(keyCode: 30, carbonModifiers: UInt32(controlKey | optionKey)) // ⌃⌥]
        case .zoomOut: return KeyCombo(keyCode: 33, carbonModifiers: UInt32(controlKey | optionKey)) // ⌃⌥[
        case .toggleFullScreenZoom: return KeyCombo(keyCode: 3, carbonModifiers: UInt32(controlKey | optionKey)) // ⌃⌥F
        }
    }
}

public enum BoardAction: String, CaseIterable, Codable, Sendable {
    case toolFreehand
    case toolArrow
    case toolRectangle
    case toolCircle
    case toolStamp
    case toolNote
    case swatch1
    case swatch2
    case swatch3
    case swatch4
    case swatch5
    case toggleGradient
    case toggleHighlighter
    case toggleWhiteboard
    case toggleTouchDraw
    case increaseStroke
    case decreaseStroke
    case eraseAll
    case undo
    case redo
    case copySelection
    case pasteSelection
    case saveSnapshot
    case copySnapshot
    case toggleControls
    case toggleCheatsheet

    public var title: String {
        L10n.text("act.b.\(rawValue)")
    }

    public var defaultCombo: KeyCombo {
        switch self {
        case .toolFreehand: return KeyCombo(keyCode: 3)  // F
        case .toolArrow: return KeyCombo(keyCode: 0)     // A
        case .toolRectangle: return KeyCombo(keyCode: 15)// R
        case .toolCircle: return KeyCombo(keyCode: 8)    // C
        case .toolStamp: return KeyCombo(keyCode: 45)    // N
        case .toolNote: return KeyCombo(keyCode: 17)     // T
        case .swatch1: return KeyCombo(keyCode: 18)      // 1
        case .swatch2: return KeyCombo(keyCode: 19)      // 2
        case .swatch3: return KeyCombo(keyCode: 20)      // 3
        case .swatch4: return KeyCombo(keyCode: 21)      // 4
        case .swatch5: return KeyCombo(keyCode: 23)      // 5
        case .toggleGradient: return KeyCombo(keyCode: 5)    // G
        case .toggleHighlighter: return KeyCombo(keyCode: 4) // H
        case .toggleWhiteboard: return KeyCombo(keyCode: 13) // W
        case .toggleTouchDraw: return KeyCombo(keyCode: 2)   // D
        case .increaseStroke: return KeyCombo(keyCode: 30)   // ]
        case .decreaseStroke: return KeyCombo(keyCode: 33)   // [
        case .eraseAll: return KeyCombo(keyCode: 14)         // E
        case .undo: return KeyCombo(keyCode: 6, carbonModifiers: UInt32(cmdKey)) // ⌘Z
        case .redo: return KeyCombo(keyCode: 6, carbonModifiers: UInt32(cmdKey | shiftKey)) // ⇧⌘Z
        case .copySelection: return KeyCombo(keyCode: 8, carbonModifiers: UInt32(cmdKey)) // ⌘C
        case .pasteSelection: return KeyCombo(keyCode: 9, carbonModifiers: UInt32(cmdKey)) // ⌘V
        case .saveSnapshot: return KeyCombo(keyCode: 1, carbonModifiers: UInt32(cmdKey)) // ⌘S
        case .copySnapshot: return KeyCombo(keyCode: 8, carbonModifiers: UInt32(cmdKey | shiftKey)) // ⇧⌘C
        case .toggleControls: return KeyCombo(keyCode: 40)   // K
        case .toggleCheatsheet: return KeyCombo(keyCode: 34) // I
        }
    }
}

public enum BindingAssignmentResult: Equatable, Sendable {
    case assigned
    case conflict(existingTitle: String)
    case requiresModifier
}

private final class CarbonCleanupBox {
    var carbonRefs: [UInt32: EventHotKeyRef] = [:]
    var eventHandlerRef: EventHandlerRef?

    func unregisterAll() {
        for (_, ref) in carbonRefs {
            UnregisterEventHotKey(ref)
        }
        carbonRefs.removeAll()
    }

    deinit {
        unregisterAll()
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
    }
}

@MainActor
public final class HotkeyRegistry: ObservableObject {
    public static let shared = HotkeyRegistry()

    private let defaults: UserDefaults
    private var globalBindings: [GlobalAction: KeyCombo] = [:]
    private var boardBindings: [BoardAction: KeyCombo] = [:]
    private let carbonBox = CarbonCleanupBox()
    private var idToAction: [UInt32: GlobalAction] = [:]
    private var globalHandler: ((GlobalAction) -> Void)?
    private var isSuspendedForRecording = false

    private enum StoreKey {
        static let global = "airchalk.v1.hotkeys.global"
        static let board = "airchalk.v1.hotkeys.board"
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        loadBindings()
    }

    public func installGlobalHandler(_ handler: @escaping (GlobalAction) -> Void) {
        self.globalHandler = handler
        installCarbonEventDispatcher()
        reregisterAllCarbonHotkeys()
    }

    public func setSuspendedForRecording(_ suspended: Bool) {
        guard isSuspendedForRecording != suspended else { return }
        isSuspendedForRecording = suspended
        if suspended {
            carbonBox.unregisterAll()
        } else {
            reregisterAllCarbonHotkeys()
        }
    }

    public func binding(for action: GlobalAction) -> KeyCombo? { globalBindings[action] }
    public func binding(for action: BoardAction) -> KeyCombo? { boardBindings[action] }

    public func setGlobalBinding(_ combo: KeyCombo?, for action: GlobalAction) -> BindingAssignmentResult {
        if let combo {
            guard combo.hasPrimaryModifier else {
                return .requiresModifier
            }
            if let conflict = globalBindings.first(where: { $0.key != action && $0.value == combo }) {
                return .conflict(existingTitle: conflict.key.title)
            }
            if let boardConflict = boardBindings.first(where: { $0.value == combo }) {
                return .conflict(existingTitle: boardConflict.key.title)
            }
            globalBindings[action] = combo
        } else {
            globalBindings.removeValue(forKey: action)
        }
        saveBindings()
        reregisterAllCarbonHotkeys()
        objectWillChange.send()
        NotificationCenter.default.post(name: AirChalkEvents.hotkeysUpdated, object: nil)
        return .assigned
    }

    public func setBoardBinding(_ combo: KeyCombo?, for action: BoardAction) -> BindingAssignmentResult {
        if let combo {
            if let conflict = boardBindings.first(where: { $0.key != action && $0.value == combo }) {
                return .conflict(existingTitle: conflict.key.title)
            }
            if let globalConflict = globalBindings.first(where: { $0.value == combo }) {
                return .conflict(existingTitle: globalConflict.key.title)
            }
            boardBindings[action] = combo
        } else {
            boardBindings.removeValue(forKey: action)
        }
        saveBindings()
        objectWillChange.send()
        NotificationCenter.default.post(name: AirChalkEvents.hotkeysUpdated, object: nil)
        return .assigned
    }

    public func clearAllGlobal() {
        globalBindings.removeAll()
        saveBindings()
        reregisterAllCarbonHotkeys()
        objectWillChange.send()
        NotificationCenter.default.post(name: AirChalkEvents.hotkeysUpdated, object: nil)
    }

    public func clearCursorGlobalShortcuts() {
        let cursorActions: [GlobalAction] = [
            .toggleHalo, .toggleBeam, .toggleLoupe,
            .enlargePointerFX, .shrinkPointerFX,
            .zoomIn, .zoomOut, .toggleFullScreenZoom
        ]
        for act in cursorActions { globalBindings.removeValue(forKey: act) }
        saveBindings()
        reregisterAllCarbonHotkeys()
        objectWillChange.send()
        NotificationCenter.default.post(name: AirChalkEvents.hotkeysUpdated, object: nil)
    }

    public func clearAllBoard() {
        boardBindings.removeAll()
        saveBindings()
        objectWillChange.send()
        NotificationCenter.default.post(name: AirChalkEvents.hotkeysUpdated, object: nil)
    }

    @discardableResult
    public func resetGlobalBinding(for action: GlobalAction) -> BindingAssignmentResult {
        setGlobalBinding(action.defaultCombo, for: action)
    }

    @discardableResult
    public func resetBoardBinding(for action: BoardAction) -> BindingAssignmentResult {
        setBoardBinding(action.defaultCombo, for: action)
    }

    public func resetAllToDefaults() {
        defaults.removeObject(forKey: StoreKey.global)
        defaults.removeObject(forKey: StoreKey.board)
        loadBindings()
        reregisterAllCarbonHotkeys()
        objectWillChange.send()
        NotificationCenter.default.post(name: AirChalkEvents.hotkeysUpdated, object: nil)
    }

    public func matchBoardAction(for event: NSEvent) -> BoardAction? {
        let incoming = KeyCombo(event: event)
        return boardBindings.first(where: { $0.value == incoming })?.key
    }

    private func loadBindings() {
        globalBindings.removeAll()
        boardBindings.removeAll()

        if let data = defaults.data(forKey: StoreKey.global),
           let decoded = try? JSONDecoder().decode([String: KeyCombo].self, from: data) {
            for (k, v) in decoded {
                if let act = GlobalAction(rawValue: k), v.hasPrimaryModifier { globalBindings[act] = v }
            }
        } else {
            for act in GlobalAction.allCases {
                if let def = act.defaultCombo { globalBindings[act] = def }
            }
        }

        if let data = defaults.data(forKey: StoreKey.board),
           let decoded = try? JSONDecoder().decode([String: KeyCombo].self, from: data) {
            for (k, v) in decoded {
                if let act = BoardAction(rawValue: k) { boardBindings[act] = v }
            }
        } else {
            for act in BoardAction.allCases {
                boardBindings[act] = act.defaultCombo
            }
        }
    }

    private func saveBindings() {
        let gDict = Dictionary(uniqueKeysWithValues: globalBindings.map { ($0.key.rawValue, $0.value) })
        if let data = try? JSONEncoder().encode(gDict) { defaults.set(data, forKey: StoreKey.global) }

        let bDict = Dictionary(uniqueKeysWithValues: boardBindings.map { ($0.key.rawValue, $0.value) })
        if let data = try? JSONEncoder().encode(bDict) { defaults.set(data, forKey: StoreKey.board) }
    }

    private func installCarbonEventDispatcher() {
        guard carbonBox.eventHandlerRef == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        let callback: EventHandlerUPP = { _, eventRef, userData in
            guard let eventRef, let userData else { return OSStatus(eventNotHandledErr) }
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(
                eventRef,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            guard status == noErr else { return status }
            let registry = Unmanaged<HotkeyRegistry>.fromOpaque(userData).takeUnretainedValue()
            Task { @MainActor in
                if let action = registry.idToAction[hotKeyID.id] {
                    registry.globalHandler?(action)
                }
            }
            return noErr
        }
        InstallEventHandler(GetApplicationEventTarget(), callback, 1, &spec, selfPtr, &carbonBox.eventHandlerRef)
    }

    private func reregisterAllCarbonHotkeys() {
        carbonBox.unregisterAll()
        idToAction.removeAll()
        // Only register OS-level Carbon hotkeys when a live global handler is installed and not recording.
        guard globalHandler != nil, !isSuspendedForRecording else { return }

        let signature: OSType = 0x4143484B // 'ACHK'
        var nextID: UInt32 = 1
        for (action, combo) in globalBindings {
            let hkID = EventHotKeyID(signature: signature, id: nextID)
            var ref: EventHotKeyRef?
            let err = RegisterEventHotKey(combo.keyCode, combo.carbonModifiers, hkID, GetApplicationEventTarget(), 0, &ref)
            if err == noErr, let ref {
                carbonBox.carbonRefs[nextID] = ref
                idToAction[nextID] = action
            } else {
                Log.hotkeys.warning("Failed to register hotkey for \(action.rawValue, privacy: .public) status=\(err)")
            }
            nextID += 1
        }
    }
}

public struct KeyCaptureButton: View {
    let combo: KeyCombo?
    let onRecord: (KeyCombo?) -> Void

    @State private var buttonID = UUID()
    @State private var isRecording = false
    @State private var monitor: Any?
    @State private var observers: [NSObjectProtocol] = []

    public init(combo: KeyCombo?, onRecord: @escaping (KeyCombo?) -> Void) {
        self.combo = combo
        self.onRecord = onRecord
    }

    public var body: some View {
        HStack(spacing: 4) {
            Button(isRecording ? L10n.text("rec.press") : (combo?.displayString ?? L10n.text("rec.record"))) {
                toggleRecording()
            }
            .buttonStyle(.bordered)
            .font(.system(size: 12, design: .monospaced))

            if combo != nil {
                Button {
                    stopRecording()
                    onRecord(nil)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .onDisappear { stopRecording() }
    }

    private func toggleRecording() {
        if isRecording {
            stopRecording()
            return
        }
        let myID = buttonID
        NotificationCenter.default.post(name: AirChalkEvents.beginKeyRecording, object: myID)
        HotkeyRegistry.shared.setSuspendedForRecording(true)
        isRecording = true

        let nc = NotificationCenter.default
        observers.append(
            nc.addObserver(forName: AirChalkEvents.beginKeyRecording, object: nil, queue: .main) { note in
                if (note.object as? UUID) != myID {
                    Task { @MainActor in stopRecording(resumeCarbon: false) }
                }
            }
        )
        observers.append(
            nc.addObserver(forName: NSWindow.didResignKeyNotification, object: nil, queue: .main) { _ in
                Task { @MainActor in stopRecording() }
            }
        )
        observers.append(
            nc.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { _ in
                Task { @MainActor in stopRecording() }
            }
        )

        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { // Esc cancels recording
                stopRecording()
                return nil
            }
            let captured = KeyCombo(event: event)
            // Bare Delete / Forward Delete clears the binding
            if captured.carbonModifiers == 0 && (captured.keyCode == 51 || captured.keyCode == 117) {
                stopRecording()
                onRecord(nil)
                return nil
            }
            stopRecording()
            onRecord(captured)
            return nil
        }
    }

    private func stopRecording(resumeCarbon: Bool = true) {
        let wasRecording = isRecording
        isRecording = false
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        for obs in observers {
            NotificationCenter.default.removeObserver(obs)
        }
        observers.removeAll()
        if wasRecording && resumeCarbon {
            HotkeyRegistry.shared.setSuspendedForRecording(false)
        }
    }
}
