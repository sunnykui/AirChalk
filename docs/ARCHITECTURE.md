# AirChalk Architecture Guide

This document explains how AirChalk's subsystems fit together, how macOS windows and Core Animation layers are stacked, and how hardware/permission boundaries are isolated for deterministic unit testing.

---

## 1. Subsystem Topology

AirChalk is structured as a minimal executable target (`AirChalk`) wrapping a single framework-free library target (`AirChalkCore`) so 99.9% of application logic is directly importable by `AirChalkTests`.

```mermaid
flowchart TD
    Main["AirChalk/main.swift"] --> Boot["App/AirChalkBootstrap"]
    Boot --> Coord["App/StageCoordinator"]
    Boot --> Menu["Status Bar / Dock / Main Menu"]
    Boot --> Updater["App/UpdateChecker"]

    Coord --> BoardPanel["App/ChalkBoardPanel (per display)"]
    Coord --> Halo["Pointer/HaloEffectController"]
    Coord --> Beam["Pointer/BeamEffectController"]
    Coord --> Loupe["Pointer/LoupeEffectController + LoupeCaptureStream"]
    Coord --> Banner["App/StatusBannerController"]
    Coord --> Snap["Capture/ScreenSnapper"]
    Coord --> Hotkeys["Hotkeys/HotkeyRegistry"]

    BoardPanel --> BoardVC["Board/ChalkBoardController"]
    BoardVC --> Store["Board/CanvasStore"]
    BoardVC --> Sel["Board/CanvasSelectionController"]
    BoardVC --> Smooth["Board/StrokeSmoother & GeometryBuilder"]
    BoardVC --> Note["Board/ChalkNoteEditor"]
    BoardVC --> Dock["Board/FloatingPaletteView & CursorToolBadgeView"]

    BoardVC -.-> Prefs["Config/PreferencesStore + Localization"]
    Halo -.-> Prefs
    Beam -.-> Prefs
    Loupe -.-> Prefs
    Snap -.-> Prefs
```

### Module Responsibilities

| Directory | Files | Core Responsibility |
| --- | --- | --- |
| `App/` | `AirChalkBootstrap`, `StageCoordinator`, `StageWindow`, `StatusBannerController`, `UpdateChecker` | App lifecycle, menu bar / Dock / `mainMenu`, multi-monitor board slot reconciliation, focus save/restore, window subclasses, HUD banners, GitHub release check |
| `Board/` | `ChalkBoardController`, `CanvasStore`, `CanvasSelectionController`, `StrokeSmoother`, `ChalkNoteEditor`, `FloatingPaletteView` | Vector drawing pipeline, B-spline curve smoothing, document storage & symmetric Undo/Redo, `⌘` selection/drag/clipboard, anchored inline text editor, HUD glass palette |
| `Pointer/` | `PointerEffects` | Global/local mouse coordinate conversion (`PointerCoordinateMath`), Halo ring/click animations, Spotlight dim cutout, `ScreenCaptureKit` real-time Loupe magnification |
| `Capture/` | `ScreenSnapper` | `SCScreenshotManager` / `CGDisplayCreateImage` screen capture, PNG encoding, security-scoped folder bookmarks, `shutter.wav` playback |
| `Hotkeys/` | `HotkeyRegistry` | Carbon `RegisterEventHotKey` global shortcuts + overlay-local `BoardAction` bindings, bidirectional conflict checker, `KeyCaptureButton` recorder |
| `Config/` | `PreferencesStore`, `PreferencesScene`, `Localization` | `UserDefaults`-backed `ObservableObject` stores (`GeneralPrefs`, `BoardPrefs`, `PointerPrefs`), 5-tab SwiftUI Settings UI, `en` / `zh-Hans` `L10n` dictionary |

---

## 2. Window & View Layering Hierarchy (Critical Z-Order)

### 2.1 Global `NSWindow.Level` Stack

AirChalk uses elevated borderless `NSPanel`s with `[.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]` so overlays work across Spaces and over native macOS full-screen apps:

| Level Expression | Numeric Offset | Window / Panel | Mouse Hit-Testing |
| --- | --- | --- | --- |
| `.screenSaver` | `+0` (`1000`) | `ChalkBoardPanel` (1 per connected display) | Captures mouse (`alpha = 0.005`) unless `Fn`/`Caps Lock` passthrough sets `ignoresMouseEvents = true` |
| `.screenSaver + 1` | `+1` (`1001`) | `PointerFXPanel` (Halo, Spotlight, Loupe) | Always `ignoresMouseEvents = true` (pure visual overlay) |
| `.screenSaver + 2` | `+2` (`1002`) | `BannerPanel` (`StatusBannerController`) | Interactive only inside toast frame (for mute/close button) |
| `.screenSaver + 3` | `+3` (`1003`) | `cheatsheetWindow` (`KeybindingCheatsheetView`) | Standard window above board strokes so `I` cheatsheet is never covered by ink |

### 2.2 Subview & Sublayer Order Inside `ChalkBoardController.view`

AppKit manages `NSView` backing layers differently from raw `CALayer` sublayers (`NSVisualEffectView` will paint above raw sublayers added to a parent layer). Therefore, `ChalkBoardController.view` strictly maintains this bottom-to-top **subview** order:

1. **`view.layer.backgroundColor`** — `.clear` (Transparent / Frosted), opaque `backdropColor` (Whiteboard), or opaque charcoal `#14171C` (Blackboard).
2. **`frostedBackdropView` (`NSVisualEffectView`, optional)** — Inserted `.below` `strokeHost` only when `backdropMode == .frosted`.
3. **`strokeHost` (`NSView`)** — Dedicated layer-hosting view holding all `CAShapeLayer` strokes, stamp badges (`CATextLayer` child), and `CAGradientLayer` (masked by `CAShapeLayer`).
4. **`selectionOverlayHost` (`NSView`)** — Dedicated layer-hosting view holding dashed `CAShapeLayer` selection boxes (`highlightFrames`) and `marqueeLayer` managed by `CanvasSelectionController`.
5. **`ChalkNoteEditor` instances (`NSTextView`)** — Inserted `.below` `paletteDock` (so notes sit above strokes and below the toolbar).
6. **`paletteDock` (`FloatingPaletteView`)** — Draggable HUD glass toolbar (pinned to `.darkAqua` appearance), offset above `screen.visibleFrame.minY` to avoid overlapping the macOS Dock.
7. **`cursorBadge` (`CursorToolBadgeView`)** — Floating tool/swatch indicator tracking `mouseMoved`.

---

## 3. Multi-Monitor & Focus Lifecycle

1. **Entering Annotation Mode (`StageCoordinator.startBoard`)**:
   - Captures `NSWorkspace.shared.frontmostApplication` (if not AirChalk itself) into `previousFrontApp`.
   - Builds `[DisplayDescriptor]` for all connected `NSScreen`s and calls `reconcileDisplays(...)`.
   - Creates/updates one `ChalkBoardPanel` + `ChalkBoardController` slot per `CGDirectDisplayID`.
   - Shows `FloatingPaletteView` **only on the display containing the mouse pointer** (preventing duplicate toolbars across multi-monitor setups).
   - Unless `passthroughFirst` is enabled, activates `AirChalk` and makes the pointer display's `ChalkBoardPanel` key so single-key board shortcuts (`F`, `A`, `R`, `C`, `N`, `T`, etc.) are captured by AirChalk and never leak into background apps.
2. **Exiting Annotation Mode (`StageCoordinator.stopBoard`)**:
   - Removes local/global key & modifier monitors, exits selection mode, commits any active note, orders out panels, and calls `previousFrontApp?.activate()` to seamlessly return keyboard focus to the user's underlying app.

---

## 4. Testability & Dependency Injection Seams

Because CI runners and local unit tests must run headless/non-interactively in `< 1s` without triggering macOS TCC Screen Recording prompts or mutating user preferences, `AirChalkCore` exposes explicit seams:

| Subsystem | Seam / Entry Point | Purpose in `AirChalkCoreTests` |
| --- | --- | --- |
| Preferences & Hotkeys | `GeneralPrefs(defaults:)`, `BoardPrefs(defaults:)`, `PointerPrefs(defaults:)`, `HotkeyRegistry(defaults:)` + `ChalkBoardController(boardPrefs:generalPrefs:hotkeyRegistry:store:)` | Run tests against ephemeral `UserDefaults(suiteName:)` suites without touching `UserDefaults.standard` |
| Canvas Model & Selection | `CanvasStore` + `CanvasSelectionController` | Test stroke/note storage, stamp rollback, clipboard offset paste, and symmetric Undo/Redo without spinning up windows |
| Multi-Monitor Stage | `StageCoordinator.reconcileDisplays(_:showControls:prepareNewSession:activateApp:)` | Simulate 2+ displays, pointer migration across screens, and monitor hot-unplug deterministically |
| Screen Snapshots | `ScreenSnapper.imageProvider` & `ScreenSnapper.folderResolver` + `saveSnapshotNow` / `copySnapshotToClipboardNow` | Test PNG writing and clipboard copy end-to-end with synthetic `CGContext` images (zero TCC prompt) |
| Live Cursor Zoom | `LoupeCaptureStream.ingestSampleBuffer(_:)` | Feed synthetic `CVPixelBuffer` → `CMSampleBuffer` frames into Core Image decoding pipeline (zero TCC prompt) |
| Release Updates | `UpdateChecker.evaluateReleaseData(_:currentVersion:)` & `checkLatestRelease(dataLoader:)` | Test semantic version comparison and HTTP `200`/`404`/`500` handling offline |
