import AppKit
import SwiftUI

public struct PreferencesScene: View {
    @ObservedObject private var general = GeneralPrefs.shared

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
        .id(general.languagePreference)
        .padding(16)
        .frame(width: 580, height: 500)
    }
}

private struct GeneralTab: View {
    @ObservedObject private var general = GeneralPrefs.shared
    @State private var showResetAlert = false

    var body: some View {
        Form {
            Section(L10n.text("sec.app")) {
                Picker(L10n.text("lang.label"), selection: $general.languagePreference) {
                    ForEach(LanguagePreference.allCases, id: \.self) { pref in
                        Text(pref.label).tag(pref)
                    }
                }
                Toggle(L10n.text("set.launch_login"), isOn: Binding(
                    get: { general.startAtLogin },
                    set: { general.startAtLogin = $0 }
                ))
                Toggle(L10n.text("set.show_menubar"), isOn: $general.showStatusItem)
                Toggle(L10n.text("set.show_dock"), isOn: $general.showDockTile)
                Toggle(L10n.text("set.halo_login"), isOn: $general.enableHaloAtLogin)
            }

            Section(L10n.text("sec.interaction")) {
                Toggle(L10n.text("set.passthrough_first"), isOn: $general.passthroughFirst)
                Picker(L10n.text("set.passthrough_key"), selection: $general.passthroughKey) {
                    ForEach(PassthroughTriggerKey.allCases, id: \.self) { key in
                        Text(key.label).tag(key)
                    }
                }
                Text(L10n.text("set.passthrough_hint"))
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section(L10n.text("sec.screenshots")) {
                HStack {
                    Text(L10n.text("set.save_folder"))
                    Spacer()
                    Text(general.snapshotFolderDisplayPath ?? "~/Desktop")
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Button(L10n.text("set.choose_folder")) {
                        _ = ScreenSnapper.shared.chooseSnapshotDirectory()
                    }
                }
                Toggle(L10n.text("set.capture_sound"), isOn: $general.playCaptureSound)
            }

            Section(L10n.text("sec.reset")) {
                Button(L10n.text("set.reset_all"), role: .destructive) {
                    showResetAlert = true
                }
            }
        }
        .formStyle(.grouped)
        .alert(L10n.text("set.reset_confirm"), isPresented: $showResetAlert) {
            Button(L10n.text("set.cancel"), role: .cancel) {}
            Button(L10n.text("set.confirm_reset"), role: .destructive) {
                GeneralPrefs.shared.reset()
                BoardPrefs.shared.reset()
                PointerPrefs.shared.reset()
                HotkeyRegistry.shared.resetAllToDefaults()
            }
        } message: {
            Text(L10n.text("set.reset_msg"))
        }
    }
}

private struct BoardTab: View {
    @ObservedObject private var board = BoardPrefs.shared
    private let fontFamilies: [String] = NSFontManager.shared.availableFontFamilies.sorted()

    var body: some View {
        Form {
            Section(L10n.text("sec.stroke_canvas")) {
                Slider(value: $board.strokeWidth, in: 1...30, step: 1) {
                    Text("\(L10n.text("set.line_weight")) (\(Int(board.strokeWidth)) pt)")
                }
                Toggle(L10n.text("set.cursor_badge"), isOn: $board.showCursorBadge)
                Toggle(L10n.text("set.keep_drawings"), isOn: $board.preserveCanvasBetweenSessions)
                ColorPicker(L10n.text("set.whiteboard_color"), selection: Binding(
                    get: { board.backdropColor.color },
                    set: { board.backdropColor = ColorSwatch(nsColor: NSColor($0)) }
                ))
                Picker(L10n.text("set.quick_weight_mod"), selection: $board.lineWeightDigitModifier) {
                    ForEach(DigitModifierOption.allCases, id: \.self) { opt in
                        Text(opt.label).tag(opt)
                    }
                }
            }

            Section(L10n.text("sec.autofade")) {
                Toggle(L10n.text("set.autofade_toggle"), isOn: $board.autoFadeEnabled)
                if board.autoFadeEnabled {
                    Slider(value: $board.autoFadeSeconds, in: 0.5...15, step: 0.5) {
                        Text("\(L10n.text("set.autofade_delay")) (\(String(format: "%.1f", board.autoFadeSeconds)) s)")
                    }
                }
            }

            Section(L10n.text("sec.text_tool")) {
                Toggle(L10n.text("set.note_hint"), isOn: $board.showNoteHint)
                Toggle(L10n.text("set.note_backdrop"), isOn: $board.noteBackdropEnabled)
                Picker(L10n.text("set.note_font"), selection: $board.noteFontFamily) {
                    Text(L10n.text("set.note_font_system")).tag("")
                    ForEach(fontFamilies, id: \.self) { family in
                        Text(family).tag(family)
                    }
                }
                Slider(value: $board.noteFontSize, in: 14...72, step: 2) {
                    Text("\(L10n.text("set.note_size")) (\(Int(board.noteFontSize)) pt)")
                }
            }

            Section(L10n.text("sec.favorite_colors")) {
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

private struct PointerHaloPreviewCard: View {
    @ObservedObject var ptr: PointerPrefs
    @State private var pulseActive = false

    var body: some View {
        let previewSize = min(max(CGFloat(ptr.haloDiameter) * 0.72, 22), 76)
        let shape = DynamicLensShape(ptr.haloGeometry)
        let strokeDash: [CGFloat] = ptr.haloRingStyle == .dashed ? [6, 4] : []
        let lineWidth: CGFloat = ptr.haloRingStyle == .none ? 0 : 2.5

        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(nsColor: .controlBackgroundColor), Color.black.opacity(0.35)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 110, height: 86)

                shape
                    .fill(ptr.haloColor.color.opacity(ptr.haloOpacity))
                    .overlay(
                        shape.stroke(
                            ptr.haloColor.color,
                            style: StrokeStyle(lineWidth: lineWidth, dash: strokeDash)
                        )
                    )
                    .shadow(color: ptr.haloGlow ? ptr.haloColor.color.opacity(0.85) : .clear, radius: ptr.haloGlow ? 10 : 0)
                    .frame(width: previewSize, height: previewSize)
                    .scaleEffect(pulseActive && ptr.clickFeedback == .pulseScale ? 1.28 : 1.0)
                    .rotationEffect(.degrees(pulseActive && ptr.clickFeedback == .spin ? 180 : 0))
                    .animation(.easeOut(duration: 0.24), value: pulseActive)

                Image(systemName: "cursorarrow")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.6), radius: 2)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("\(ptr.haloGeometry.label) · \(Int(ptr.haloDiameter)) pt · \(Int(ptr.haloOpacity * 100))%")
                    .font(.headline)
                Text("\(ptr.haloRingStyle.label) · \(ptr.clickFeedback.label)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Button(L10n.text("set.test_click")) {
                    pulseActive = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        pulseActive = false
                    }
                }
                .controlSize(.small)
            }
            Spacer()
        }
        .padding(.vertical, 4)
    }
}

private struct PointerTab: View {
    @ObservedObject private var ptr = PointerPrefs.shared

    var body: some View {
        Form {
            Section(L10n.text("sec.preview")) {
                PointerHaloPreviewCard(ptr: ptr)
            }

            Section(L10n.text("sec.highlight")) {
                ColorPicker(L10n.text("set.color"), selection: Binding(
                    get: { ptr.haloColor.color },
                    set: { ptr.haloColor = ColorSwatch(nsColor: NSColor($0)) }
                ))
                Picker(L10n.text("set.shape"), selection: $ptr.haloGeometry) {
                    ForEach(LensGeometry.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Slider(value: $ptr.haloDiameter, in: 24...220, step: 4) {
                    Text("\(L10n.text("set.size")) (\(Int(ptr.haloDiameter)) pt)")
                }
                Slider(value: $ptr.haloOpacity, in: 0.1...1.0, step: 0.05) {
                    Text("\(L10n.text("set.opacity")) (\(Int(ptr.haloOpacity * 100))%)")
                }
                Picker(L10n.text("set.border"), selection: $ptr.haloRingStyle) {
                    ForEach(RingStrokeStyle.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Picker(L10n.text("set.click_anim"), selection: $ptr.clickFeedback) {
                    ForEach(ClickFeedbackStyle.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Toggle(L10n.text("set.glow"), isOn: $ptr.haloGlow)
                Toggle(L10n.text("set.click_only"), isOn: $ptr.pulseOnlyOnClick)
                Toggle(L10n.text("set.idle_hide"), isOn: $ptr.fadeWhenIdle)
            }

            Section(L10n.text("sec.spotlight")) {
                Picker(L10n.text("set.shape"), selection: $ptr.beamGeometry) {
                    ForEach(LensGeometry.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Slider(value: $ptr.beamDiameter, in: 80...600, step: 10) {
                    Text("\(L10n.text("set.size")) (\(Int(ptr.beamDiameter)) pt)")
                }
                Slider(value: $ptr.beamDimOpacity, in: 0.2...0.95, step: 0.05) {
                    Text("\(L10n.text("set.dim_opacity")) (\(Int(ptr.beamDimOpacity * 100))%)")
                }
            }

            Section(L10n.text("sec.zoom")) {
                Picker(L10n.text("set.shape"), selection: $ptr.loupeGeometry) {
                    ForEach(LensGeometry.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Slider(value: $ptr.loupeDiameter, in: 120...600, step: 10) {
                    Text("\(L10n.text("set.lens_size")) (\(Int(ptr.loupeDiameter)) pt)")
                }
                Slider(value: $ptr.loupeMagnification, in: 1.25...6.0, step: 0.25) {
                    Text("\(L10n.text("set.magnification")) (\(String(format: "%.2f", ptr.loupeMagnification))x)")
                }
                ColorPicker(L10n.text("set.border_color"), selection: Binding(
                    get: { ptr.loupeBorderColor.color },
                    set: { ptr.loupeBorderColor = ColorSwatch(nsColor: NSColor($0)) }
                ))
                Toggle(L10n.text("set.fullscreen_zoom"), isOn: $ptr.loupeFullScreen)
                Toggle(L10n.text("set.dim_outside"), isOn: $ptr.loupeDimOutside)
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
                Section(L10n.text("sec.global_shortcuts")) {
                    ForEach(GlobalAction.allCases, id: \.self) { action in
                        HStack {
                            Text(action.title)
                            Spacer()
                            KeyCaptureButton(combo: registry.binding(for: action)) { newCombo in
                                switch registry.setGlobalBinding(newCombo, for: action) {
                                case .assigned:
                                    conflictMessage = nil
                                case .conflict(let existing):
                                    conflictMessage = "\(L10n.text("shortcuts.conflict_prefix"))\(existing)"
                                case .requiresModifier:
                                    conflictMessage = L10n.text("shortcuts.modifier_required")
                                }
                            }
                        }
                    }
                }
                Section(L10n.text("sec.board_shortcuts")) {
                    ForEach(BoardAction.allCases, id: \.self) { action in
                        HStack {
                            Text(action.title)
                            Spacer()
                            KeyCaptureButton(combo: registry.binding(for: action)) { newCombo in
                                switch registry.setBoardBinding(newCombo, for: action) {
                                case .assigned:
                                    conflictMessage = nil
                                case .conflict(let existing):
                                    conflictMessage = "\(L10n.text("shortcuts.conflict_prefix"))\(existing)"
                                case .requiresModifier:
                                    conflictMessage = L10n.text("shortcuts.modifier_required")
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
    @State private var isChecking = false
    @State private var statusMessage: String?
    @State private var availableReleaseURL: URL?

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "scribble.variable")
                .font(.system(size: 52))
                .foregroundColor(.accentColor)
            Text("AirChalk")
                .font(.title.bold())
            Text(String(format: L10n.text("about.version_fmt"), UpdateChecker.currentVersionString, UpdateChecker.currentBuildString))
                .font(.subheadline.monospacedDigit())
                .foregroundColor(.secondary)
            Text(L10n.text("about.subtitle"))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            HStack(spacing: 12) {
                Button {
                    checkForUpdates()
                } label: {
                    if isChecking {
                        ProgressView().controlSize(.small)
                    } else {
                        Label(L10n.text("menu.check_updates"), systemImage: "arrow.triangle.2.circlepath")
                    }
                }
                .disabled(isChecking)

                Button {
                    NSWorkspace.shared.open(UpdateChecker.repositoryURL)
                } label: {
                    Label(L10n.text("about.github"), systemImage: "link")
                }
            }
            .padding(.top, 6)

            if let msg = statusMessage {
                VStack(spacing: 8) {
                    Text(msg)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    if let url = availableReleaseURL {
                        Button(L10n.text("update.download")) {
                            NSWorkspace.shared.open(url)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }
                .padding(.top, 2)
            }

            Spacer()
        }
        .padding(.top, 28)
    }

    private func checkForUpdates() {
        isChecking = true
        statusMessage = nil
        availableReleaseURL = nil
        Task {
            let result = await UpdateChecker.shared.checkLatestRelease()
            isChecking = false
            switch result {
            case .upToDate(let current):
                statusMessage = String(format: L10n.text("update.uptodate_msg"), current)
            case .updateAvailable(_, let latest, let url):
                statusMessage = String(format: L10n.text("update.available_title"), latest)
                availableReleaseURL = url
            case .failed(let err):
                statusMessage = "\(L10n.text("update.failed_title")): \(err)"
            }
        }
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
    }
}
