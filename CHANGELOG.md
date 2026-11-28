# Changelog

## [1.0.0] - 2026-11-28

### Added
- Fullscreen non-activating screen annotation overlay (`ChalkBoardPanel`, `ChalkBoardController`) with uniform cubic B-spline stroke smoothing (`StrokeSmoother`).
- Freehand, arrow, rounded rectangle, circle/ellipse, and inline text note tools (`ChalkNoteEditor`).
- Floating draggable palette dock, cursor tool badge, whiteboard mode, highlighter, gradient ink, touch draw, auto-fade, selection/drag/copy/paste, undo/redo, and interactive passthrough mode.
- Cursor Highlight (Halo), Spotlight (Beam), and ScreenCaptureKit Zoom (Loupe) pointer effects.
- Annotated screen snapshot saving (security-scoped bookmarks) and clipboard copy (`ScreenSnapper`).
- Dual-layer global Carbon and overlay-local shortcut registry with conflict detection (`HotkeyRegistry`).
- 5-tab SwiftUI Settings window, Welcome Onboarding sheet, menu bar & Dock menu integration.
- Programmatic `AppIcon.icns` generator, automated smoke test, DMG/ZIP release packager, `Makefile`, and GitHub Actions CI/CD workflows.
