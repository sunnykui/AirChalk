# Changelog

## [Unreleased]

## [1.0.1] - 2026-11-29

### Changed
- Modularized `Board/` into `CanvasStore`, `CanvasSelectionController`, and `ChalkBoardController` with constructor dependency injection and symmetric Undo/Redo on batch removal, translation, and note edits.
- Hardened multi-monitor key routing, `LoupeCaptureStream` generation-safe `SCStream` lifecycle, `HotkeyRegistry` primary-modifier enforcement, `ScreenSnapper` default `~/Desktop` resolution, and zero-warning Swift 6 concurrency compliance (`-warnings-as-errors`).
- Added comprehensive multi-agent context and engineering SOP documentation (`AGENTS.md`, `CLAUDE.md`, `docs/ARCHITECTURE.md`, `docs/PITFALLS.md`, `docs/WORKFLOW_SOP.md`, `docs/ROADMAP.md`).

## [1.0.0] - 2026-11-29

### Added
- Fullscreen non-activating screen annotation overlay (`ChalkBoardPanel`, `ChalkBoardController`) with uniform cubic B-spline stroke smoothing (`StrokeSmoother`) and multi-monitor stage coordination (`StageCoordinator`).
- 6 annotation tools: Freehand, Arrow, Rounded Rectangle, Circle/Ellipse, Numbered Callout Stamps (`①②③` with undo/erase counter rollback), and Inline Text Notes (`ChalkNoteEditor` with dark pill backdrop, font family picker, scroll-wheel sizing, and double-click re-editing).
- 4-mode canvas backdrop cycling (`W`): Transparent Overlay, Whiteboard, Blackboard, and Frosted Glass (`NSVisualEffectView`).
- HUD glass floating palette dock, cursor tool badge, highlighter, gradient ink, touch draw (`D`), auto-fade, `⌘` marquee/click selection with drag/nudge/delete/copy-paste, atomic undo/redo, and `Fn` / `Caps Lock` interactive passthrough.
- Cursor Highlight (Halo with live preview card in Settings), Spotlight (Beam), and `ScreenCaptureKit` Zoom (Loupe, windowed & full-screen) pointer effects.
- Annotated PNG screenshot saving (security-scoped bookmarks) and clipboard copy (`ScreenSnapper`) with synthesized mechanical camera shutter audio (`shutter.wav`) and sound toggle.
- Dual-layer global Carbon and overlay-local shortcut registry with bidirectional conflict detection (`HotkeyRegistry`).
- Complete English (`en`) and Simplified Chinese (`zh-Hans`) localization with instant runtime language switcher.
- Built-in GitHub Releases version checker (`UpdateChecker`), programmatic `AppIcon.icns` & `shutter.wav` generators, automated smoke test, DMG/ZIP release packager, and GitHub Actions CI + Release workflows (with optional Apple Developer ID signing & notarization).
