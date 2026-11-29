# AirChalk Development & Release Workflow SOP

Standard Operating Procedures for AI agents and contributors modifying, testing, verifying, and releasing AirChalk.

---

## 1. SOP: Adding a New Drawing Tool or Board Action

Follow all 6 steps in order so UI, shortcuts, localization, and tests stay in lockstep:

1. **Enum & Icon/Tooltip (`Sources/AirChalkCore/Board/StrokeSmoother.swift` & `Hotkeys/HotkeyRegistry.swift`)**:
   - If adding a drawing tool, add the case to `ChalkTool` (`symbolName`, `shortcutHint`, `boardAction`) and add the matching case + `defaultCombo` to `BoardAction` in `HotkeyRegistry.swift`.
   - Verify the new `defaultCombo` does not collide with any existing `BoardAction` or `GlobalAction`.
2. **Bilingual Strings (`Sources/AirChalkCore/Config/Localization.swift`)**:
   - Add keys to **both** `enTable` and `zhTable` (`tool.<name>`, `act.b.<action>`, and any status banner keys).
3. **Storage / Rendering (`CanvasStore.swift` & `ChalkBoardController.swift`)**:
   - Keep layer/view storage, clipboard serialization (`ClipboardSnapshot`), and symmetric Undo/Redo inside `CanvasStore.swift`.
   - Update exhaustive `switch` branches in `ChalkBoardController.perform(_:)`, `mouseDown(with:)`, and `continueStroke(at:)` for input routing and preview rendering.
   - Ensure strokes are added to `strokeHost` (never directly to `view.layer`).
4. **Toolbar & Cheatsheet (`Sources/AirChalkCore/Board/FloatingPaletteView.swift`)**:
   - `FloatingPaletteView` automatically iterates `ChalkTool.allCases` for tool buttons and `BoardAction.allCases` for `KeybindingCheatsheetView`; add custom toggle buttons only if the feature is a modifier/mode rather than a `ChalkTool`.
5. **Unit Tests (`Tests/AirChalkTests/AirChalkCoreTests.swift`)**:
   - Add tests covering drawing/action execution, selection hit-testing, copy/paste round-trip, Undo/Redo, and L10n key completeness (automatic via `L10n` test).
6. **Verification Gate**:
   ```bash
   make coverage && make audit && make smoke
   ```

---

## 2. SOP: Adding a New Preference & Settings UI Control

1. **Model & Persistence (`Sources/AirChalkCore/Config/PreferencesStore.swift`)**:
   - Add a `Key` constant (`"airchalk.v1.<domain>.<name>"`), initialize the `@Published` property in `init(defaults:)` from `defaults` (not `UserDefaults.standard`!), persist in `didSet`, and restore its factory default in `reset()`.
2. **Settings View (`Sources/AirChalkCore/Config/PreferencesScene.swift`)**:
   - Add the control in the appropriate tab (`GeneralTab`, `BoardTab`, `PointerTab`, `HotkeysTab`, or `AboutTab`) using `L10n.text(...)`.
   - Ensure multi-line descriptions use `.fixedSize(horizontal: false, vertical: true)` so neither English nor Chinese truncates in the `580×500` window.
3. **Bilingual Strings (`Localization.swift`)**:
   - Add matching `enTable` and `zhTable` entries.
4. **Unit Test (`AirChalkCoreTests.swift`)**:
   - Assert default value, persistence across a fresh `Prefs(defaults: isolatedSuite)` instance, clamping (if numeric), and `reset()` behavior.

---

## 3. SOP: Safe Live macOS Desktop Verification

When verifying UI/input behavior live on a macOS desktop using synthetic `CGEvent`s and `screencapture`:

1. **Protect User Focus & Privacy**:
   - Never fire single-key `CGEvent`s until `AirChalk` overlay is confirmed active, and launch a clean full-screen backdrop window (below `.screenSaver` level `1000`, e.g. level `26`) before taking screenshots for documentation so **zero personal windows, Dock icons, or menu bar items** appear in captured images.
   - Store temporary driver scripts and raw screenshots outside the repo (or clean them up immediately after inspection).
2. **Mandatory Timing & Event Hygiene**:
   - Build Release bundle first: `./scripts/build-app.sh release`.
   - Wait **`3.5–3.6` seconds** after `open -n build/AirChalk.app` before posting Carbon global hotkeys (`⌃⌥A`, `⌃⌥H`, `⌃⌥S`, `⌃⌥Z`).
   - Use `CGDisplayBounds(CGMainDisplayID())` (not `NSScreen.main` without `NSApp`) in CLI input helpers.
   - Explicitly clear `down.flags = []; up.flags = []` on character events in `CGEventSource(stateID: .hidSystemState)` so prior `⌘`/`⌥`/`⌃` shortcuts never latch onto typed text.
   - Run `screencapture -x` from the shell (not inside an unentitled child binary).
   - Always terminate `AirChalk` and any helper stage process and restore any temporary `defaults write com.airchalk.app ...` keys when finished.
3. **TCC Boundary**:
   - Never click or script macOS system TCC permission dialogs. Verify `ScreenSnapper` and `LoupeCaptureStream` pixel pipelines via unit tests using their dependency-injection hooks.

---

## 4. SOP: Local Deployment & GitHub Release Publication

### Updating Local `/Applications/AirChalk.app`
```bash
make smoke
rm -rf /Applications/AirChalk.app
cp -R build/AirChalk.app /Applications/AirChalk.app
xattr -cr /Applications/AirChalk.app
```

### Cutting a New Version Release (`vX.Y.Z`)
1. Update `CFBundleShortVersionString` and increment `CFBundleVersion` in `Info.plist`.
2. Document changes under `## [X.Y.Z] - YYYY-MM-DD` in `CHANGELOG.md`.
3. Run the full pre-release gate locally:
   ```bash
   make coverage
   make audit
   make smoke
   make package
   ```
4. Commit, tag, push, and verify GitHub Actions:
   ```bash
   git add -A
   git commit -m "release: AirChalk vX.Y.Z"
   git tag vX.Y.Z
   git push origin main --tags
   gh run list --repo sunnykui/AirChalk --limit 3
   ```
5. Watch both `CI` and `Release` workflows to green (`gh run watch <run-id> --exit-status`) and confirm `.dmg`, `.zip`, and `SHA256SUMS.txt` are attached on `https://github.com/sunnykui/AirChalk/releases/tag/vX.Y.Z`.
   - *Optional Apple Notarization*: `.github/workflows/release.yml` automatically imports a Developer ID certificate, signs with `--options runtime --timestamp`, submits to `xcrun notarytool`, and staples the DMG whenever `APPLE_CERTIFICATE_P12`, `APPLE_CERTIFICATE_PASSWORD`, `APPLE_SIGNING_IDENTITY`, `APPLE_ID`, `APPLE_TEAM_ID`, and `APPLE_APP_SPECIFIC_PASSWORD` repository secrets are configured; otherwise it falls back cleanly to ad-hoc signing (`-`).
