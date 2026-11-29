# AirChalk Engineering Pitfalls & Lessons Learned

Every item below documents a **real bug encountered during development or live macOS verification**, its underlying macOS / AppKit / Swift root cause, and the mandatory pattern that prevents regression. **Read this before modifying windowing, layer management, note editing, undo, or automation scripts.**

---

## 1. Borderless `NSPanel` with `alpha == 0` Passes Clicks Through

- **Symptom**: Drawing over transparent areas of the screen failed to start strokes; mouse clicks fell straight through to desktop icons or browser windows underneath.
- **Root Cause**: macOS `WindowServer` treats completely transparent pixels (`alpha == 0.0`) in non-opaque borderless windows (`isOpaque = false`, `backgroundColor = .clear`) as click-through hit-test misses.
- **Mandatory Pattern**: `ChalkBoardPanel` (`Sources/AirChalkCore/App/StageWindow.swift`) MUST set `backgroundColor = NSColor(white: 0.0, alpha: 0.005)`. `0.005` (`~1/255` alpha) is completely imperceptible to the human eye while guaranteeing 100% `WindowServer` mouse hit-testing across the entire screen. Never change `ChalkBoardPanel.backgroundColor` back to `.clear`.

---

## 2. `.nonactivatingPanel` Leaks Single-Key Shortcuts Without App Activation

- **Symptom**: Pressing single-key drawing shortcuts (`A`, `R`, `C`, `G`, `T`, `N`) while the overlay was visible typed letters into an active text input in the browser window behind AirChalk.
- **Root Cause**: `.nonactivatingPanel` allows a panel to appear without deactivating the frontmost app, which means keyboard events still route to the previous app unless AirChalk activates and makes the board panel key.
- **Mandatory Pattern**: On `startBoard` (when `passthroughFirst == false`), `StageCoordinator` saves `NSWorkspace.shared.frontmostApplication` into `previousFrontApp`, calls `NSApp.activate(ignoringOtherApps: true)` + `keyPanel?.makeKeyAndOrderFront(nil)`, and restores `previousFrontApp?.activate()` in `stopBoard()`. When `Fn` passthrough activates (`applyMousePassthrough(true)`), resign key; when `Fn` releases, re-activate.

---

## 3. `NSVisualEffectView` Hides Raw `CALayer` Strokes Regardless of `zPosition`

- **Symptom**: Switching canvas backdrop (`W`) to Frosted Glass (`NSVisualEffectView`) hid all previously drawn strokes and numbered stamps behind the blur layer, even when setting `fx.layer?.zPosition = -1000`.
- **Root Cause**: AppKit manages subview-backed layers separately from raw `CALayer` sublayers added directly to `view.layer`, painting newly added `NSVisualEffectView` subviews above raw root sublayers.
- **Mandatory Pattern**: Keep all `CAShapeLayer` and `CAGradientLayer` strokes inside the dedicated `strokeHost: NSView` subview, and insert `frostedBackdropView` explicitly via `view.addSubview(fx, positioned: .below, relativeTo: strokeHost)`. Never add strokes directly to `ChalkBoardController.view.layer`.

---

## 4. `UndoManager` Implicitly Coalesces Operations in the Same RunLoop Turn

- **Symptom**: Drawing or pasting multiple items programmatically (or rapidly within one event cycle) caused a single `⌘Z` to undo all of them at once instead of undoing one item at a time.
- **Root Cause**: Foundation's `UndoManager.groupsByEvent` defaults to `true`, automatically opening one undo group per RunLoop tick and merging every `registerUndo` call in that tick.
- **Mandatory Pattern**: `CanvasStore.init()` sets `undoManager.groupsByEvent = false`, and every atomic user operation wraps its `registerUndo` registration in `recordUndoGroup { ... }` (which skips nested grouping when `isUndoing || isRedoing`).

---

## 5. `NSTextView` in Standalone Overlay Jumps 45pt Upward & Ignores `⌘A/C/V/X/Z`

- **Symptom 1**: Clicking with the Text tool (`T`) and typing the first character jumped the `ChalkNoteEditor` box ~45pt upward away from the click point.
- **Root Cause 1**: Enabling `isVerticallyResizable = true` on an `NSTextView` outside an `NSScrollView` causes AppKit's internal `sizeToFit()` in an unflipped superview to fight custom frame calculations and shift `frame.origin.y`.
- **Mandatory Pattern 1**: Keep `isVerticallyResizable = false` and `isHorizontallyResizable = false` in `ChalkNoteEditor`; compute exact size in `resizeToFitContent()` while pinning `anchorTopY` (`frame.origin.y = anchorTopY - targetHeight`).

- **Symptom 2**: Pressing `⌘A`, `⌘C`, `⌘V`, `⌘X`, or `⌘Z` while editing a text note did nothing, and toggling `editor.isEditable = false` broke subsequent double-click text entry.
- **Root Cause 2**: As an `LSUIElement` menu-bar app without a `.xib` Edit menu, `NSTextView` has no menu items bound to `selectAll:`/`copy:`/`paste:`. Furthermore, setting `NSTextView.isEditable = false` tears down its `NSTextInputContext` in a borderless panel.
- **Mandatory Pattern 2**: Override `performKeyEquivalent(with:)` on `ChalkNoteEditor` to handle `⌘A/C/V/X/Z` and `⇧⌘Z` directly, and gate post-commit locking via `isEditingLocked: Bool` (keeping `NSTextView.isEditable = true` always).

---

## 6. Selection Lost on `⌘` Key-Up & Filled Stamp Center Click Miss

- **Symptom**: Users held `⌘` to click or marquee-select items, released `⌘` to press `Delete` or `E`, and the selection vanished on `⌘` key-up (` eraseAll` then wiped the entire board!). Also, `⌘`-clicking the center of a numbered stamp missed because `hitPath` only stroked the outer circle perimeter.
- **Mandatory Pattern**:
  - `CanvasSelectionController.updateCommandModifier(isPressed: false)` MUST retain `selectedItems` and `highlightFrames` when `!selectedItems.isEmpty`, only clearing `isSelectionModeActive` and any in-progress marquee.
  - `CanvasStore.hitTest(at:)` MUST check both the widened stroke outline (`copy(strokingWithWidth:)`) AND `if filled && path.contains(point)` so filled shapes and stamps are clickable anywhere inside their interior.

---

## 7. Floating Palette Overlapping macOS Dock & Cheatsheet Behind Ink

- **Symptom**: Near the bottom of the screen, `FloatingPaletteView` overlapped the macOS Dock; pressing `I` opened the Shortcuts Cheatsheet behind `.screenSaver`-level strokes.
- **Mandatory Pattern**:
  - `recenterPaletteDock()` offsets `y` above `max(0, screen.visibleFrame.minY - screen.frame.minY) + 24`.
  - `cheatsheetWindow` sets `window?.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 3)`.

---

## 8. Swift 6 `@MainActor` Isolation Errors in `main.swift` & Default Arguments

- **Symptom**: Calling `@MainActor AirChalkBootstrap.launch()` from top-level `main.swift` or writing `init(boardPrefs: BoardPrefs = .shared)` on a `@MainActor` class produced `ActorIsolatedCall` errors/warnings.
- **Mandatory Pattern**:
  - Wrap `main.swift` entry in `MainActor.assumeIsolated { AirChalkBootstrap.launch() }`.
  - In `@MainActor` initializers, declare optional defaults (`boardPrefs: BoardPrefs? = nil`) and resolve `boardPrefs ?? .shared` inside the initializer body. For `UpdateChecker` static bundle version strings used in default arguments, mark them `nonisolated`.

---

## 9. Synthetic `CGEvent` Live Testing Pitfalls (Warm-Up, Modifier Latching, Display Bounds)

- **Symptoms Encountered During Desktop E2E**:
  1. Posting Carbon hotkey `CGEvent`s `< 2s` after `open -n build/AirChalk.app` dropped the hotkey before `applicationDidFinishLaunching` finished registering `RegisterEventHotKey`.
  2. Calling `NSScreen.main?.frame` inside a standalone CLI helper without `NSApplication` returned `nil` (falling back to `1440×900` on a `2560×1080` ultrawide display).
  3. Creating Unicode `CGEvent`s via `CGEventSource(stateID: .hidSystemState)` right after posting `⌘A` (`flags = [.maskCommand]`) inherited `.maskCommand` on every subsequent character (`⌘P`, `⌘9`, ...).
  4. Running `screencapture` from inside a spawned child Swift binary failed (`could not create image from display`), whereas running `screencapture -x` directly from the parent shell succeeded.
- **Mandatory Pattern**: Follow the exact live-testing harness pattern in [`docs/WORKFLOW_SOP.md`](docs/WORKFLOW_SOP.md#3-live-macos-desktop-verification-sop): wait `3.5s` warm-up, query `CGDisplayBounds(CGMainDisplayID())`, explicitly set `down.flags = []; up.flags = []` when typing ASCII, and invoke `screencapture -x` from bash.

---

## 10. `rea` CLI Path Convention (When Inspecting macOS `.app` Bundles)

- **Symptom**: Running `rea inspect-plist /Applications/Foo.app/Contents/Info.plist` failed looking for `.../Contents/Info.plist/Contents/Info.plist`.
- **Mandatory Pattern**: Always pass the `.app` bundle root path (`rea inspect-plist /Applications/Foo.app`), never the inner `Contents/Info.plist` path.
