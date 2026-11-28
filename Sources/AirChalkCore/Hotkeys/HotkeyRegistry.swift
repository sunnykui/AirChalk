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
            37: "L", 38: "J", 40: "K", 45: "N", 46: "M", 49: "Space", 51: "⌫", 53: "Esc"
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
        switch self {
        case .toggleBoard: return "Start / Stop Screen Drawing"
        case .toggleBoardQuiet: return "Start Drawing (Hide Controls)"
        case .toggleHalo: return "Toggle Cursor Highlight"
        case .toggleBeam: return "Toggle Cursor Spotlight"
        case .toggleLoupe: return "Toggle Cursor Zoom"
        case .enlargePointerFX: return "Increase Cursor Effect Size"
        case .shrinkPointerFX: return "Decrease Cursor Effect Size"
        case .zoomIn: return "Increase Zoom Level"
        case .zoomOut: return "Decrease Zoom Level"
        case .toggleFullScreenZoom: return "Toggle Full Screen Zoom"
        }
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
        switch self {
        case .toolFreehand: return "Freehand"
        case .toolArrow: return "Arrow"
        case .toolRectangle: return "Rectangle"
        case .toolCircle: return "Circle"
        case .toolNote: return "Text"
        case .swatch1: return "Favorite Color 1"
        case .swatch2: return "Favorite Color 2"
        case .swatch3: return "Favorite Color 3"
        case .swatch4: return "Favorite Color 4"
        case .swatch5: return "Favorite Color 5"
        case .toggleGradient: return "Random Gradient"
        case .toggleHighlighter: return "Highlighter"
        case .toggleWhiteboard: return "Whiteboard"
        case .toggleTouchDraw: return "Touch Draw"
        case .increaseStroke: return "Increase Line Weight"
        case .decreaseStroke: return "Decrease Line Weight"
        case .eraseAll: return "Erase All / Selection"
        case .undo: return "Undo"
        case .redo: return "Redo"
        case .copySelection: return "Copy Selection"
        case .pasteSelection: return "Paste Annotations"
        case .saveSnapshot: return "Save Screenshot"
        case .copySnapshot: return "Copy Screenshot"
        case .toggleControls: return "Show / Hide Controls"
        case .toggleCheatsheet: return "Show / Hide Shortcuts"
        }
    }

    public var defaultCombo: KeyCombo {
        switch self {
        case .toolFreehand: return KeyCombo(keyCode: 3)  // F
        case .toolArrow: return KeyCombo(keyCode: 0)     // A
        case .toolRectangle: return KeyCombo(keyCode: 15)// R
        case .toolCircle: return KeyCombo(keyCode: 8)    // C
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
        case .copySnapshot: return KeyCombo(keyCode: 1, carbonModifiers: UInt32(cmdKey | shiftKey)) // ⇧⌘S
        case .toggleControls: return KeyCombo(keyCode: 40)   // K
        case .toggleCheatsheet: return KeyCombo(keyCode: 34) // I
        }
    }
}

public enum BindingAssignmentResult: Equatable, Sendable {
    case assigned
    case conflict(existingTitle: String)
}

@MainActor
public final class HotkeyRegistry: ObservableObject {
    public static let shared = HotkeyRegistry()

    private let defaults: UserDefaults
    private var globalBindings: [GlobalAction: KeyCombo] = [:]
    private var boardBindings: [BoardAction: KeyCombo] = [:]
    private var carbonRefs: [UInt32: EventHotKeyRef] = [:]
    private var idToAction: [UInt32: GlobalAction] = [:]
    private var eventHandlerRef: EventHandlerRef?
    private var globalHandler: ((GlobalAction) -> Void)?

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

    public func binding(for action: GlobalAction) -> KeyCombo? { globalBindings[action] }
    public func binding(for action: BoardAction) -> KeyCombo? { boardBindings[action] }

    public func setGlobalBinding(_ combo: KeyCombo?, for action: GlobalAction) -> BindingAssignmentResult {
        if let combo {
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

    public func matchBoardAction(for event: NSEvent) -> BoardAction? {
        let combo = KeyCombo(event: event)
        return boardBindings.first(where: { $0.value == combo })?.key
    }

    public func clearAllGlobal() {
        globalBindings.removeAll()
        saveBindings()
        reregisterAllCarbonHotkeys()
        objectWillChange.send()
    }

    public func clearCursorGlobalShortcuts() {
        let cursorActions: [GlobalAction] = [
            .toggleHalo, .toggleBeam, .toggleLoupe,
            .enlargePointerFX, .shrinkPointerFX,
            .zoomIn, .zoomOut, .toggleFullScreenZoom
        ]
        for action in cursorActions {
            globalBindings.removeValue(forKey: action)
        }
        saveBindings()
        reregisterAllCarbonHotkeys()
        objectWillChange.send()
    }

    public func resetGlobalBinding(for action: GlobalAction) -> BindingAssignmentResult {
        setGlobalBinding(action.defaultCombo, for: action)
    }

    public func resetBoardBinding(for action: BoardAction) -> BindingAssignmentResult {
        setBoardBinding(action.defaultCombo, for: action)
    }

    public func clearAllBoard() {
        boardBindings.removeAll()
        saveBindings()
        objectWillChange.send()
    }

    public func resetAllToDefaults() {
        globalBindings = [:]
        for action in GlobalAction.allCases {
            if let def = action.defaultCombo { globalBindings[action] = def }
        }
        boardBindings = [:]
        for action in BoardAction.allCases {
            boardBindings[action] = action.defaultCombo
        }
        saveBindings()
        reregisterAllCarbonHotkeys()
        objectWillChange.send()
    }

    private func loadBindings() {
        if let data = defaults.data(forKey: StoreKey.global),
           let decoded = try? JSONDecoder().decode([String: KeyCombo].self, from: data) {
            globalBindings = Dictionary(uniqueKeysWithValues: decoded.compactMap { k, v in
                GlobalAction(rawValue: k).map { ($0, v) }
            })
        } else {
            for action in GlobalAction.allCases {
                if let def = action.defaultCombo { globalBindings[action] = def }
            }
        }

        if let data = defaults.data(forKey: StoreKey.board),
           let decoded = try? JSONDecoder().decode([String: KeyCombo].self, from: data) {
            boardBindings = Dictionary(uniqueKeysWithValues: decoded.compactMap { k, v in
                BoardAction(rawValue: k).map { ($0, v) }
            })
        } else {
            for action in BoardAction.allCases {
                boardBindings[action] = action.defaultCombo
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
        guard eventHandlerRef == nil else { return }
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
        InstallEventHandler(GetApplicationEventTarget(), callback, 1, &spec, selfPtr, &eventHandlerRef)
    }

    private func reregisterAllCarbonHotkeys() {
        for (_, ref) in carbonRefs {
            UnregisterEventHotKey(ref)
        }
        carbonRefs.removeAll()
        idToAction.removeAll()

        let signature: OSType = 0x4143484B // 'ACHK'
        var nextID: UInt32 = 1
        for (action, combo) in globalBindings {
            let hkID = EventHotKeyID(signature: signature, id: nextID)
            var ref: EventHotKeyRef?
            let err = RegisterEventHotKey(combo.keyCode, combo.carbonModifiers, hkID, GetApplicationEventTarget(), 0, &ref)
            if err == noErr, let ref {
                carbonRefs[nextID] = ref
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

    @State private var isRecording = false
    @State private var monitor: Any?

    public init(combo: KeyCombo?, onRecord: @escaping (KeyCombo?) -> Void) {
        self.combo = combo
        self.onRecord = onRecord
    }

    public var body: some View {
        HStack(spacing: 4) {
            Button(isRecording ? "Press keys…" : (combo?.displayString ?? "Record")) {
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
        isRecording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { // Esc cancels
                stopRecording()
                return nil
            }
            let captured = KeyCombo(event: event)
            stopRecording()
            onRecord(captured)
            return nil
        }
    }

    private func stopRecording() {
        isRecording = false
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }
}
