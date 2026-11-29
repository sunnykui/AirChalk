# AirChalk

<p align="center">
  <a href="https://github.com/sunnykui/AirChalk/actions/workflows/ci.yml"><img src="https://github.com/sunnykui/AirChalk/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="https://github.com/sunnykui/AirChalk/releases/latest"><img src="https://img.shields.io/github/v/release/sunnykui/AirChalk?label=release" alt="Latest Release"></a>
  <img src="https://img.shields.io/badge/macOS-13.0%2B-blue" alt="macOS 13.0+">
  <img src="https://img.shields.io/badge/Swift-5.9%2B-F05138?logo=swift&logoColor=white" alt="Swift 5.9+">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-green.svg" alt="MIT License"></a>
</p>

<p align="center">
  <b>English</b> · <a href="README_zh.md">简体中文</a>
</p>

**AirChalk** is an open-source, zero-dependency native macOS screen annotation and cursor effects toolkit built with **Swift**, **AppKit**, **SwiftUI**, **ScreenCaptureKit**, and **Carbon**. Draw over any window or full-screen presentation, spotlight or magnify your cursor in real time, and capture clean annotated screenshots.

![AirChalk Screen Annotation & Cursor Highlight](docs/assets/airchalk-hero.png)

---

## Highlights

### 1. Fullscreen Screen Annotation Overlay
- **Floats Everywhere**: Renders above standard windows, Spaces, and full-screen apps via `.nonactivatingPanel` + `.fullScreenAuxiliary` without disrupting your workflow, and restores focus to your previous app on exit.
- **6 Built-in Tools**:
  - **Freehand (`F`)** — Real-time uniform cubic B-spline to cubic Bézier incremental curve smoothing with micro-jitter filtering and stylus/tablet pressure sensitivity.
  - **Arrow (`A`)** — Crisp vector arrows that scale proportionally with stroke weight.
  - **Rounded Rectangle (`R`)** & **Circle / Ellipse (`C`)** — Clean geometric callouts.
  - **Numbered Stamp (`N`)** — One-click auto-incrementing callout badges (`1`, `2`, `3`…) with smart counter rollback on undo or selective delete.
  - **Inline Text Note (`T`)** — Multi-line text annotations with optional dark pill backdrop, custom font family picker, scroll-wheel font sizing, and double-click re-editing.
- **Modifier Superpowers**:
  - Hold `⇧` — Constrain freehand strokes to straight lines, rectangles to squares, and ellipses to circles.
  - Hold `⌥` — Fill rectangles and circles with semi-transparent color.
  - Hold `⌃` — Temporarily invert auto-fade behavior for the current stroke.
  - Hold `⌘` — Click or marquee-select strokes, stamps, and notes; release `⌘` and use **drag**, **arrow-key nudging** (`⇧` for `10 pt`), **`Delete`**, **offset copy/paste (`⌘C` / `⌘V`)**, or **atomic undo/redo (`⌘Z` / `⇧⌘Z`)**.
- **4 Canvas Backdrops (`W`)**: Cycle seamlessly through **Transparent Overlay** → **Whiteboard** → **Blackboard** → **Frosted Glass (`NSVisualEffectView`)**.
- **Highlighter (`H`), Random Gradient Ink (`G`), Touch Draw (`D` — draw by moving the pointer without holding mouse buttons), Auto-Fade Ink, Session Persistence, and Multi-Monitor Support**.
- **Interactive Passthrough**: Hold `Fn` or `Caps Lock` to click directly into underlying apps while keeping annotations visible (or invert in Settings to interact by default and hold to draw).

### 2. Real-Time Pointer Effects
- **Cursor Highlight (`⌃⌥H`)**: Circle, Squircle, or Diamond halo with customizable color, size, opacity, solid/dashed border, glow, click scale/rotate animation, click-only pulse mode, idle auto-hide, and live preview in Settings.
- **Cursor Spotlight (`⌃⌥S`)**: Full-screen dim mask with a smooth dynamic cutout following your pointer.
- **Cursor Zoom / Loupe (`⌃⌥Z`)**: Low-latency `ScreenCaptureKit` (`SCStream`) live magnification (`1.25x`–`6.0x`) excluding AirChalk's own lens window, supporting both **Windowed Lens** and **Full-Screen Zoom (`⌃⌥F`)**.

<p align="center">
  <img src="docs/assets/airchalk-settings.png" width="620" alt="AirChalk Settings & Live Pointer Preview">
</p>

### 3. Annotated Screenshots & Native UX
- **Instant Capture**: Save PNG snapshots (`⌘S`) to a bookmarked folder or copy directly to the clipboard (`⇧⌘C`) with a synthesized mechanical shutter sound (toggleable in Settings).
- **Dual-Layer Customizable Shortcuts**: Carbon global hotkeys + overlay-local drawing shortcuts with bidirectional conflict detection, group clear, and one-click reset.
- **Bilingual Interface**: Complete **English** and **Simplified Chinese (简体中文)** localization with instant runtime language switching (`Follow System` / `English` / `简体中文`).
- **Privacy First**: Zero third-party dependencies, zero analytics or telemetry. Network access is used *only* when you explicitly click **Check for Updates…** (queries GitHub Releases API).

---

## Installation

### Option 1: Download Prebuilt Release (Recommended)
1. Download the latest **`AirChalk-<version>-macos.dmg`** (or `.zip`) from [**GitHub Releases**](https://github.com/sunnykui/AirChalk/releases/latest).
2. Open the DMG and drag **AirChalk.app** into `/Applications`.
3. **First Launch Note (Gatekeeper)**: Prebuilt community builds use ad-hoc signing unless notarized with an Apple Developer ID certificate. If macOS shows an *"unidentified developer"* or *"damaged"* prompt on first launch, run once in Terminal:
   ```bash
   xattr -cr /Applications/AirChalk.app
   open /Applications/AirChalk.app
   ```
   *(Or Control-click `AirChalk.app` in Finder → **Open**).*
4. Grant **Screen Recording** permission in **System Settings → Privacy & Security → Screen & System Audio Recording** if you use **Cursor Zoom (`⌃⌥Z`)** or **Screenshots (`⌘S`)**.

### Option 2: Build from Source
Requires **macOS 13.0+** and **Xcode 15+ / Swift 5.9+**:

```bash
git clone https://github.com/sunnykui/AirChalk.git
cd AirChalk

# Run unit & integration test suite
make test

# Build & sign Release AirChalk.app bundle
make app

# Run automated bundle, signature & hygiene smoke check
make smoke

# Launch AirChalk
open build/AirChalk.app
```

To build redistributable `.dmg`, `.zip`, and `SHA256SUMS.txt` artifacts in `dist/`:
```bash
make package
```

---

## Default Shortcuts

### Global Shortcuts (Work Anywhere)

| Action | Default Shortcut |
| --- | --- |
| Start / Stop Screen Drawing | `⌃⌥A` |
| Start Drawing (Hide Toolbar) | *(Unassigned — customizable)* |
| Toggle Cursor Highlight | `⌃⌥H` |
| Toggle Cursor Spotlight | `⌃⌥S` |
| Toggle Cursor Zoom (Loupe) | `⌃⌥Z` |
| Increase / Decrease Pointer Effect Size | `⌃⌥=` / `⌃⌥-` |
| Increase / Decrease Zoom Magnification | `⌃⌥]` / `⌃⌥[` |
| Toggle Full-Screen Zoom | `⌃⌥F` |

### Drawing Overlay Shortcuts (While Annotating)

| Action | Default Shortcut |
| --- | --- |
| Freehand / Arrow / Rectangle / Circle | `F` / `A` / `R` / `C` |
| Numbered Stamp (`①②③`) / Inline Text Note | `N` / `T` |
| Favorite Color Swatches 1–5 | `1` – `5` |
| Random Gradient Ink / Highlighter | `G` / `H` |
| Cycle Canvas (Transparent → Whiteboard → Blackboard → Glass) | `W` |
| Toggle Touch Draw (Hover Drawing) | `D` |
| Increase / Decrease Line Weight | `]` / `[` (or `⌥` + `1–9`) |
| Erase Selection / Clear Canvas | `E` (`Delete` / `⌫` erases selection only) |
| Undo / Redo | `⌘Z` / `⇧⌘Z` |
| Copy / Paste Selected Annotations | `⌘C` / `⌘V` |
| Save Screenshot / Copy Screenshot | `⌘S` / `⇧⌘C` |
| Show / Hide Floating Toolbar | `K` |
| Show / Hide Shortcuts Cheatsheet | `I` |
| Commit Note → Clear Selection → Exit Drawing | `Esc` |

---

## Project Architecture

```text
AirChalk/
├── Sources/
│   ├── AirChalk/                # Executable entry point
│   └── AirChalkCore/
│       ├── App/                 # StageWindow, Multi-Monitor StageCoordinator, Menu Bar, UpdateChecker
│       ├── Board/               # ChalkBoardController, CanvasStore, CanvasSelectionController, B-Spline StrokeSmoother, ChalkNoteEditor, HUD Palette
│       ├── Pointer/             # Halo, Spotlight, and ScreenCaptureKit Loupe engines
│       ├── Capture/             # ScreenSnapper PNG encoder, bookmarks & shutter audio player
│       ├── Hotkeys/             # Carbon RegisterEventHotKey & overlay shortcut registry
│       └── Config/              # Persisted preferences, 5-tab SwiftUI Settings & EN/ZH Localization
├── Tests/AirChalkTests/         # Swift Testing unit & integration suite
├── scripts/                     # Icon & shutter WAV generators, app bundler, smoke test & DMG packager
└── .github/workflows/           # Automated CI & Release (DMG/ZIP + optional Apple notarization)
```

---

## Contributing & Security

Contributions, bug reports, and feature requests are welcome! Please read [CONTRIBUTING.md](CONTRIBUTING.md) and [SECURITY.md](SECURITY.md) before opening a pull request or reporting a security issue.

## License

Released under the [MIT License](LICENSE). Copyright (c) 2026 sunnykui.
