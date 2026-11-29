# AirChalk — Agent Context & Engineering Rules

> Canonical context file for AI coding agents (**Codex**, **Claude Code**, **Cursor**, **Antigravity**, **Windsurf**, etc.). Read this file first, then open the linked `docs/*.md` files relevant to your task.

## 1. Project Overview & North Star

- **What AirChalk Is**: An open-source, **zero-third-party-dependency** native macOS (`macOS 13.0+`) screen annotation and real-time cursor effects app (`com.airchalk.app`, `LSUIElement = true`).
- **Tech Stack**: Pure Swift (`swift-tools-version: 5.9`, Swift 6 concurrency-clean), `AppKit`, `SwiftUI`, `QuartzCore`, `CoreGraphics`, `CoreImage`, `ScreenCaptureKit`, `Carbon` (`RegisterEventHotKey`), `ServiceManagement`, `UserNotifications`, and `Testing` (Swift Testing).
- **Repository**: `https://github.com/sunnykui/AirChalk` (MIT License).
- **Current State**: `v1.0.0` shipped & live on GitHub Releases; modular `Board/` refactor landed on `main` (`31/31` tests passing, `0` warnings, `5/5` smoke checks passing).

## 2. Quick Directory & Module Map

```text
Sources/
├── AirChalk/main.swift                         # 5-line @MainActor bootstrap entry
└── AirChalkCore/                               # All testable production code lives here
    ├── App/
    │   ├── AirChalkBootstrap.swift             # NSApplicationDelegate, status bar, Dock menu, mainMenu (⌘, ⌘W ⌘Q)
    │   ├── StageCoordinator.swift              # Multi-monitor board slots, focus restore, Halo/Beam/Loupe, windows
    │   ├── StageWindow.swift                   # ChalkBoardPanel (alpha=0.005), PointerFXPanel, DynamicLensShape
    │   ├── StatusBannerController.swift        # HUD toast banner with optional "Don't show again" mute
    │   └── UpdateChecker.swift                 # SemVer parser & GitHub Releases latest-version checker
    ├── Board/
    │   ├── ChalkBoardController.swift          # Input routing, active stroke/backdrop state, passthrough, DI facade
    │   ├── CanvasStore.swift                   # Stroke/note storage, stamp counter, clipboard, symmetric Undo/Redo
    │   ├── CanvasSelectionController.swift     # ⌘ hit/marquee selection, highlight boxes, group drag & arrow nudge
    │   ├── StrokeSmoother.swift                # ChalkTool, uniform cubic B-spline -> Bézier smoother, GeometryBuilder
    │   ├── ChalkNoteEditor.swift               # Anchored NSTextView with dark pill, scroll sizing, double-click re-edit
    │   └── FloatingPaletteView.swift           # HUD glass toolbar, CursorToolBadgeView, KeybindingCheatsheetView
    ├── Pointer/PointerEffects.swift            # Coordinate math, Halo, Spotlight (Beam), SCStream Zoom (Loupe)
    ├── Capture/ScreenSnapper.swift             # PNG encoder, security-scoped folder bookmarks, shutter.wav audio
    ├── Hotkeys/HotkeyRegistry.swift            # Carbon global hotkeys + board-local shortcuts & conflict detection
    └── Config/
        ├── PreferencesStore.swift              # OSLog loggers, GeneralPrefs, BoardPrefs, PointerPrefs
        ├── PreferencesScene.swift              # 5-tab localized SwiftUI Settings + live Halo preview + OnboardingSheet
        └── Localization.swift                  # Complete EN + zh-Hans string tables & runtime language override
Tests/AirChalkTests/AirChalkCoreTests.swift     # Swift Testing unit & integration suite (DI + non-TCC mocks)
scripts/                                        # generate-icon.swift, generate-shutter.swift, build-app.sh, smoke-test.sh, package-release.sh
```

## 3. Non-Negotiable Engineering Rules (Red Lines)

1. **Zero Third-Party Dependencies**: Never add external Swift packages in `Package.swift` or third-party GitHub Actions when built-in Apple frameworks or `gh` CLI suffice.
2. **Zero Compiler Warnings & Swift 6 Concurrency Safety**:
   - Keep UI/controller types `@MainActor`.
   - Never reference `@MainActor` singletons (e.g. `= .shared`) or `@MainActor init()` inside default parameter expressions (evaluated in `nonisolated` context in Swift 6); use `param: Foo? = nil` and resolve `param ?? .shared` inside the `@MainActor` initializer body.
3. **Structured Logging Only**: Never use `print()` in `Sources/AirChalkCore/`. Always log via `Log.app`, `Log.board`, `Log.pointer`, `Log.capture`, or `Log.hotkeys` (`OSLog`).
4. **Strict Bilingual Parity (`en` + `zh-Hans`)**: Every user-visible string (menus, Settings, tooltips, HUD banners, alerts) MUST go through `L10n.text("...")` with matching entries in both `enTable` and `zhTable` in `Sources/AirChalkCore/Config/Localization.swift`. Missing keys fail `AirChalkCoreTests` automatically.
5. **Naming & Clean-Room Hygiene**: Keep the repository and compiled binary completely free of third-party competitor app/author names. Always run `make audit` before committing.
6. **macOS TCC & Desktop Safety**:
   - **NEVER** attempt to bypass, spoof, or modify macOS TCC / Screen Recording permission databases or system dialogs. Test capture/zoom pipelines via the injectable seams (`ScreenSnapper.imageProvider`, `LoupeCaptureStream.ingestSampleBuffer`).
   - When running synthetic `CGEvent` live verification on a developer's Mac, wait `>= 3.5s` after launching `AirChalk.app` before posting Carbon hotkeys, clear residual `CGEventFlags` on typed characters, and isolate behind a dedicated demo window so keystrokes or screenshots NEVER touch personal user windows.
7. **Preserve WindowServer & AppKit Invariants**: Before touching `StageWindow.swift`, `ChalkBoardController.swift`, `CanvasStore.swift`, or `ChalkNoteEditor.swift`, **you MUST read [`docs/PITFALLS.md`](docs/PITFALLS.md)** so you do not re-introduce click-through, blur z-order masking, `UndoManager` coalescing, or `NSTextView` focus/jump regressions.

## 4. Essential Commands

```bash
make test       # Build Debug & run Swift Testing suite (~0.5s)
make coverage   # Run full test suite with LLVM code coverage
make app        # Build & sign Release build/AirChalk.app (auto-generates icon & shutter.wav if missing)
make audit      # Run source + documentation naming hygiene check
make smoke      # Build Release app + verify Info.plist, resources, codesign, binary strings & live launch
make package    # Produce dist/AirChalk-<ver>-macos.dmg, .zip, and SHA256SUMS.txt
```

**Definition of Done (Every Code Change)**:
`make coverage && make audit && make smoke` MUST all exit `0` with zero compiler warnings before committing.

## 5. Deep-Dive Context Index (Read on Demand)

- [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) — Module boundaries, window & CALayer z-order hierarchy, multi-monitor coordination, and DI test seams.
- [`docs/PITFALLS.md`](docs/PITFALLS.md) — **Mandatory reading before UI/AppKit edits**: 10 hard-won macOS WindowServer, AppKit, `UndoManager`, `NSTextView`, and `CGEvent` lessons.
- [`docs/WORKFLOW_SOP.md`](docs/WORKFLOW_SOP.md) — Step-by-step SOPs for adding tools/shortcuts/preferences, running safe live desktop verification, and cutting releases.
- [`docs/ROADMAP.md`](docs/ROADMAP.md) — Product goals, current milestone matrix, known technical debt, and `v1.1` / `v2.0` backlog.
