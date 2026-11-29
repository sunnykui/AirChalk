# AirChalk Goals, Status & Roadmap

## 1. Product Vision & Design Principles

AirChalk aims to be the **fastest, cleanest, most reliable open-source screen annotation and cursor presentation toolkit for macOS**:

1. **Zero Friction**: Instant global hotkeys over any window, Space, or full-screen keynote without focus thrashing.
2. **Zero Bloat & Zero Dependencies**: 100% native Swift + Apple frameworks (`< 6,500` LOC core, sub-second test suite, tiny binary footprint, zero telemetry).
3. **Bilingual & Accessible Out of the Box**: First-class English and Simplified Chinese UX with full shortcut customization.

---

## 2. Current Milestone Status (`main` / `v1.0.0+`)

| Capability Area | Status | Implementation & Verification Notes |
| --- | --- | --- |
| Fullscreen Non-Activating Overlay & Focus Restore | Done | `ChalkBoardPanel` (`alpha = 0.005`), multi-monitor `StageCoordinator` slots, `previousFrontApp` restore |
| 6 Annotation Tools (Freehand, Arrow, Rect, Circle, Stamp `①②③`, Text) | Done | B-spline smoother, stylus pressure, stamp undo counter rollback, anchored `ChalkNoteEditor` with double-click re-edit |
| Canvas Backdrops (`W`: Transparent, Whiteboard, Blackboard, Frosted Glass) | Done | Deterministic z-order via `strokeHost` above `NSVisualEffectView` |
| Modifiers (`⇧` constrain, `⌥` fill, `⌃` invert fade, `⌘` select/drag/copy-paste) | Done | Modularized into `CanvasStore` + `CanvasSelectionController` with symmetric Undo/Redo |
| Interactive Passthrough (`Fn` / `Caps Lock`) & Touch Draw (`D`) | Done | Verified via unit tests + live macOS `CGEvent` click-through harness |
| Pointer Effects: Highlight (`⌃⌥H`), Spotlight (`⌃⌥S`), `SCStream` Zoom (`⌃⌥Z`) | Done | Circle/Squircle/Diamond shapes, click scale/spin, live preview in Settings, windowed & full-screen zoom |
| Annotated Screenshots (`⌘S` / `⇧⌘C`) & Custom Shutter Sound | Done | Security-scoped bookmarks, clipboard copy, programmatic `shutter.wav` + Settings toggle |
| Dual-Layer Shortcuts & Conflict Detection | Done | Carbon `RegisterEventHotKey` + board shortcuts, group clear, live recorder |
| Bilingual UI (`en` + `zh-Hans`) & GitHub Update Checker | Done | Runtime language switcher, SemVer `UpdateChecker` querying GitHub Releases API |
| Automated Testing, CI/CD & Open-Source Release | Done | `31/31` Swift Testing tests, `5/5` smoke checks, GitHub Actions `CI` + `Release` (`DMG`/`ZIP`/`SHA256SUMS.txt`) |

---

## 3. Known Architectural Trade-Offs & Technical Debt Ledger

1. **Remaining Singleton Reads Outside `Board/`**:
   - `ChalkBoardController` now supports constructor dependency injection (`boardPrefs`, `generalPrefs`, `hotkeyRegistry`, `store`), while `StageCoordinator`, `PointerEffects`, and `PreferencesScene` still reference `.shared` directly.
   - *Planned improvement*: Introduce a lightweight `AppEnvironment` container passed down from `AirChalkBootstrap` / `StageCoordinator`.
2. **Non-ANSI Keyboard Keycap Labels (`HotkeyRegistry.keyLabel`)**:
   - Keycap display strings currently map US/ANSI virtual keyCodes statically. On QWERTZ / AZERTY layouts, the physical keycap character can differ.
   - *Planned improvement*: Resolve localized keycap glyphs dynamically via Carbon `TISCopyCurrentKeyboardLayoutInputSource()` + `UCKeyTranslate`.
3. **Static In-Memory Localization Tables (`Localization.swift`)**:
   - Ideal and fast for 2 languages (`en`, `zh-Hans`) with compile-free SwiftPM builds; if expanding beyond 4–5 languages, migrate to `.xcstrings` String Catalogs with Bundle resource packaging in `build-app.sh`.
4. **Declarative SwiftUI Settings Snapshot Coverage**:
   - `PreferencesStore` logic has ~79% line coverage, whereas `PreferencesScene` SwiftUI view builders rely on manual/live visual inspection rather than automated image snapshot tests.

---

## 4. Prioritized Future Roadmap

### `v1.1` — Precision Editing & Presentation Polish
- [ ] **Stroke / Partial Eraser Tool (`X`)**: Drag across individual strokes to erase intersected items (or split freehand paths) with atomic Undo/Redo in `CanvasStore`.
- [ ] **Laser Pointer Trail Tool (`L`)**: High-glow temporary pointer trail with rapid tail decay (independent of global `autoFadeEnabled`).
- [ ] **Selection Resize Handles**: 8-point bounding-box handles in `CanvasSelectionController` to scale selected rectangles, circles, arrows, and stroke groups.
- [ ] **`UCKeyTranslate` Keyboard Layout Labels**: Dynamic keycap rendering for international keyboard layouts.

### `v1.2` — Architecture & Distribution Enhancements
- [ ] **Full `AppEnvironment` Dependency Container**: Eliminate remaining `.shared` reads across `StageCoordinator` and `PointerEffects`.
- [ ] **Preset Profiles / Palettes**: Switch between saved color swatch sets (e.g., Dark Code Review, Light Keynote, High-Contrast).
- [ ] **Homebrew Tap Formula (`brew install --cask airchalk`)**: Automated cask bump step in `.github/workflows/release.yml`.
