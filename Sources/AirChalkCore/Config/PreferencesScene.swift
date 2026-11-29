import AppKit
import SwiftUI

public struct PreferencesScene: View {
    public init() {}

    public var body: some View {
        TabView {
            GeneralTab()
                .tabItem { Label(L10n.text("tab.general"), systemImage: "gearshape") }
            BoardTab()
                .tabItem { Label(L10n.text("tab.drawing"), systemImage: "scribble.variable") }
            PointerTab()
                .tabItem { Label(L10n.text("tab.pointer"), systemImage: "cursorarrow.motionlines") }
            HotkeysTab()
                .tabItem { Label(L10n.text("tab.shortcuts"), systemImage: "keyboard") }
            AboutTab()
                .tabItem { Label(L10n.text("tab.about"), systemImage: "info.circle") }
        }
        .padding(16)
        .frame(width: 560, height: 470)
    }
}

private struct GeneralTab: View {
    @ObservedObject private var general = GeneralPrefs.shared
    @State private var showResetAlert = false

    var body: some View {
        Form {
            Section("App") {
                Toggle("Start AirChalk at login", isOn: Binding(
                    get: { general.startAtLogin },
                    set: { general.startAtLogin = $0 }
                ))
                Toggle("Show menu bar icon", isOn: $general.showStatusItem)
                Toggle("Show Dock icon", isOn: $general.showDockTile)
                Toggle("Enable cursor highlight at login", isOn: $general.enableHaloAtLogin)
            }

            Section("Interactive Passthrough") {
                Toggle("Start in Interactive Mode (hold key to draw)", isOn: $general.passthroughFirst)
                Picker("Interactive Mode Key", selection: $general.passthroughKey) {
                    ForEach(PassthroughTriggerKey.allCases, id: \.self) { key in
                        Text(key.label).tag(key)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section("Screenshots") {
                HStack {
                    Text(general.snapshotFolderDisplayPath ?? "Ask every time")
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundColor(.secondary)
                    Spacer()
                    Button("Choose Folder…") {
                        _ = ScreenSnapper.shared.chooseSnapshotDirectory()
                    }
                }
            }

            Section {
                Button("Restore All Defaults", role: .destructive) {
                    showResetAlert = true
                }
            }
        }
        .formStyle(.grouped)
        .alert("Restore all settings to defaults?", isPresented: $showResetAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Restore", role: .destructive) {
                GeneralPrefs.shared.reset()
                BoardPrefs.shared.reset()
                PointerPrefs.shared.reset()
                HotkeyRegistry.shared.resetAllToDefaults()
            }
        }
    }
}

private struct BoardTab: View {
    @ObservedObject private var board = BoardPrefs.shared

    var body: some View {
        Form {
            Section("Stroke & Canvas") {
                Slider(value: $board.strokeWidth, in: 1...30, step: 1) {
                    Text("Line Weight (\(Int(board.strokeWidth)) pt)")
                }
                Toggle("Show tool badge near cursor", isOn: $board.showCursorBadge)
                Toggle("Keep drawings between sessions", isOn: $board.preserveCanvasBetweenSessions)
                ColorPicker("Whiteboard Color", selection: Binding(
                    get: { board.backdropColor.color },
                    set: { board.backdropColor = ColorSwatch(nsColor: NSColor($0)) }
                ))
                Picker("Quick Line Weight Modifier (1–9)", selection: $board.lineWeightDigitModifier) {
                    ForEach(DigitModifierOption.allCases, id: \.self) { opt in
                        Text(opt.label).tag(opt)
                    }
                }
            }

            Section("Auto-Fade") {
                Toggle("Automatically erase strokes", isOn: $board.autoFadeEnabled)
                if board.autoFadeEnabled {
                    Slider(value: $board.autoFadeSeconds, in: 0.5...15, step: 0.5) {
                        Text("Delay (\(String(format: "%.1f", board.autoFadeSeconds)) s)")
                    }
                }
            }

            Section("Text Tool") {
                Toggle("Show placeholder when empty", isOn: $board.showNoteHint)
                Slider(value: $board.noteFontSize, in: 14...72, step: 2) {
                    Text("Default Font Size (\(Int(board.noteFontSize)) pt)")
                }
            }

            Section("Favorite Colors") {
                HStack(spacing: 14) {
                    ForEach(0..<min(5, board.swatches.count), id: \.self) { idx in
                        ColorPicker("", selection: Binding(
                            get: { board.swatches[idx].color },
                            set: { newColor in
                                var copy = board.swatches
                                copy[idx] = ColorSwatch(nsColor: NSColor(newColor))
                                board.swatches = copy
                            }
                        ))
                        .labelsHidden()
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct PointerTab: View {
    @ObservedObject private var ptr = PointerPrefs.shared

    var body: some View {
        Form {
            Section("Highlight") {
                ColorPicker("Color", selection: Binding(
                    get: { ptr.haloColor.color },
                    set: { ptr.haloColor = ColorSwatch(nsColor: NSColor($0)) }
                ))
                Picker("Shape", selection: $ptr.haloGeometry) {
                    ForEach(LensGeometry.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Slider(value: $ptr.haloDiameter, in: 24...160, step: 4) {
                    Text("Size (\(Int(ptr.haloDiameter)) pt)")
                }
                Slider(value: $ptr.haloOpacity, in: 0.1...1.0, step: 0.05) {
                    Text("Opacity (\(Int(ptr.haloOpacity * 100))%)")
                }
                Picker("Border", selection: $ptr.haloRingStyle) {
                    ForEach(RingStrokeStyle.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Picker("Click Animation", selection: $ptr.clickFeedback) {
                    ForEach(ClickFeedbackStyle.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Toggle("Glow effect", isOn: $ptr.haloGlow)
                Toggle("Show only on click", isOn: $ptr.pulseOnlyOnClick)
                Toggle("Hide when inactive", isOn: $ptr.fadeWhenIdle)
            }

            Section("Spotlight") {
                Picker("Shape", selection: $ptr.beamGeometry) {
                    ForEach(LensGeometry.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Slider(value: $ptr.beamDiameter, in: 80...480, step: 10) {
                    Text("Size (\(Int(ptr.beamDiameter)) pt)")
                }
                Slider(value: $ptr.beamDimOpacity, in: 0.2...0.95, step: 0.05) {
                    Text("Dim Opacity (\(Int(ptr.beamDimOpacity * 100))%)")
                }
            }

            Section("Zoom") {
                Picker("Shape", selection: $ptr.loupeGeometry) {
                    ForEach(LensGeometry.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Slider(value: $ptr.loupeDiameter, in: 120...520, step: 10) {
                    Text("Lens Size (\(Int(ptr.loupeDiameter)) pt)")
                }
                Slider(value: $ptr.loupeMagnification, in: 1.5...5.0, step: 0.25) {
                    Text("Magnification (\(String(format: "%.2f", ptr.loupeMagnification))x)")
                }
                ColorPicker("Border Color", selection: Binding(
                    get: { ptr.loupeBorderColor.color },
                    set: { ptr.loupeBorderColor = ColorSwatch(nsColor: NSColor($0)) }
                ))
                Toggle("Full Screen Zoom", isOn: $ptr.loupeFullScreen)
                Toggle("Dim background outside zoom", isOn: $ptr.loupeDimOutside)
            }
        }
        .formStyle(.grouped)
    }
}

private struct HotkeysTab: View {
    @ObservedObject private var registry = HotkeyRegistry.shared
    @State private var conflictMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let conflictMessage {
                Text(conflictMessage)
                    .font(.caption)
                    .foregroundColor(.red)
            }
            List {
                Section("Global Shortcuts") {
                    ForEach(GlobalAction.allCases, id: \.self) { action in
                        HStack {
                            Text(action.title)
                            Spacer()
                            KeyCaptureButton(combo: registry.binding(for: action)) { newCombo in
                                switch registry.setGlobalBinding(newCombo, for: action) {
                                case .assigned:
                                    conflictMessage = nil
                                case .conflict(let existing):
                                    conflictMessage = "Shortcut already used by \(existing)."
                                }
                            }
                        }
                    }
                }
                Section("Drawing Overlay Shortcuts") {
                    ForEach(BoardAction.allCases, id: \.self) { action in
                        HStack {
                            Text(action.title)
                            Spacer()
                            KeyCaptureButton(combo: registry.binding(for: action)) { newCombo in
                                switch registry.setBoardBinding(newCombo, for: action) {
                                case .assigned:
                                    conflictMessage = nil
                                case .conflict(let existing):
                                    conflictMessage = "Shortcut already used by \(existing)."
                                }
                            }
                        }
                    }
                }
            }
            HStack(spacing: 8) {
                Button(L10n.text("shortcuts.clear_global")) {
                    registry.clearAllGlobal()
                    conflictMessage = nil
                }
                Button(L10n.text("shortcuts.clear_cursor")) {
                    registry.clearCursorGlobalShortcuts()
                    conflictMessage = nil
                }
                Button(L10n.text("shortcuts.clear_board")) {
                    registry.clearAllBoard()
                    conflictMessage = nil
                }
                Spacer()
                Button(L10n.text("shortcuts.reset_all")) {
                    registry.resetAllToDefaults()
                    conflictMessage = nil
                }
            }
        }
    }
}

private struct AboutTab: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "scribble.variable")
                .font(.system(size: 52))
                .foregroundColor(.accentColor)
            Text("AirChalk")
                .font(.title.bold())
            Text("Version 1.0.0 — Open-source macOS screen annotation & pointer toolkit.")
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .padding(.top, 32)
    }
}

public struct OnboardingSheet: View {
    let onFinish: () -> Void

    public init(onFinish: @escaping () -> Void) {
        self.onFinish = onFinish
    }

    public var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "scribble.variable")
                .font(.system(size: 48))
                .foregroundColor(.accentColor)
            Text(L10n.text("onboarding.title"))
                .font(.title.bold())
            VStack(alignment: .leading, spacing: 12) {
                Label(L10n.text("onboarding.bullet1"), systemImage: "pencil.tip.crop.circle")
                    .fixedSize(horizontal: false, vertical: true)
                Label(L10n.text("onboarding.bullet2"), systemImage: "cursorarrow.rays")
                    .fixedSize(horizontal: false, vertical: true)
                Label(L10n.text("onboarding.bullet3"), systemImage: "command")
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.system(size: 13))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)

            Button(L10n.text("onboarding.cta")) {
                GeneralPrefs.shared.onboardingCompleted = true
                onFinish()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(24)
        .frame(width: 440, height: 300)
    }
}
