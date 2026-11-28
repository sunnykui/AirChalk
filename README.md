# AirChalk

An open-source, native macOS screen annotation and cursor effects toolkit built with Swift, AppKit, SwiftUI, and ScreenCaptureKit — zero third-party dependencies.

## Features

- **Fullscreen Screen Annotation Overlay**
  - Floats above normal and fullscreen apps without stealing application focus (`.nonactivatingPanel` + `.fullScreenAuxiliary`).
  - **5 Drawing Tools**: Freehand (uniform cubic B-spline incremental smoothing), Arrow, Rounded Rectangle, Ellipse/Circle, and Inline Text Notes.
  - **Modifier Enhancements**:
    - `⇧` — Straight freehand lines, perfect squares, and circles
    - `⌥` — Semi-transparent fill for rectangles and circles
    - `⌃` — Temporarily invert auto-fade behavior
    - `⌘` — Marquee / click selection, group drag, offset copy/paste, and targeted delete
  - **Interactive Passthrough Mode**: Hold `Fn` or `Caps Lock` to click through to underlying apps (or invert to interact by default and hold to draw).
  - **Whiteboard, Highlighter, Gradient Ink, Touch Draw, Auto-Fade, Session Persistence, and Full Undo/Redo**.
- **Pointer Effects**
  - **Cursor Highlight (Halo)**: Circle / Squircle / Diamond, customizable color, opacity, solid/dashed border, glow, click scale/rotate animation, click-only pulse, and idle fade.
  - **Spotlight (Beam)**: Fullscreen dim mask with dynamic cutout around the cursor.
  - **Zoom (Loupe)**: Real-time `ScreenCaptureKit` magnification with self-window exclusion, windowed or fullscreen zoom, adjustable magnification (`1.25x`–`6.0x`), and optional outer dimming.
- **Screenshots**
  - Save annotated screen snapshots to a chosen folder (security-scoped bookmark) or copy directly to clipboard.
- **Dual-Layer Shortcuts**
  - Global Carbon hotkeys + overlay-local drawing shortcuts with conflict detection and live recording.

## Requirements

- macOS 13.0+ (macOS 14.0+ recommended for `SCScreenshotManager`)
- Swift 5.9+ / Xcode 15+

## Quick Start

```bash
# Build & run unit tests
make test

# Build signed AirChalk.app bundle
make app

# Run automated smoke & hygiene verification
make smoke

# Launch AirChalk
open build/AirChalk.app
```

## Release Packaging

```bash
make package
```

Produces `dist/AirChalk-<version>-macos.dmg`, `dist/AirChalk-<version>-macos.zip`, and `dist/SHA256SUMS.txt`.

## Default Global Shortcuts

| Action | Shortcut |
| --- | --- |
| Start / Stop Screen Drawing | `⌃⌥A` |
| Toggle Cursor Highlight | `⌃⌥H` |
| Toggle Cursor Spotlight | `⌃⌥S` |
| Toggle Cursor Zoom | `⌃⌥Z` |
| Increase / Decrease Cursor Effect Size | `⌃⌥=` / `⌃⌥-` |
| Increase / Decrease Zoom Level | `⌃⌥]` / `⌃⌥[` |
| Toggle Full Screen Zoom | `⌃⌥F` |

## License

MIT — see [LICENSE](LICENSE).
