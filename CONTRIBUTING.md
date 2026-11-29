# Contributing to AirChalk

Welcome! Whether you are a human contributor or an AI coding agent, please start with our engineering context documents:

- **[`AGENTS.md`](AGENTS.md)** — Canonical project overview, directory map, non-negotiable engineering rules, and verification commands.
- **[`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md)** — Subsystem boundaries, macOS window/layer z-order hierarchy, and testable dependency-injection seams.
- **[`docs/PITFALLS.md`](docs/PITFALLS.md)** — **Must-read before AppKit/UI edits**: 10 macOS WindowServer, `NSVisualEffectView`, `UndoManager`, `NSTextView`, and Swift 6 lessons learned.
- **[`docs/WORKFLOW_SOP.md`](docs/WORKFLOW_SOP.md)** — Step-by-step SOPs for adding tools, preferences, bilingual strings, safe live desktop verification, and releases.
- **[`docs/ROADMAP.md`](docs/ROADMAP.md)** — Current milestone status, technical debt ledger, and `v1.1+` roadmap.

## Quick Development Setup

1. Clone the repository on macOS 13.0+ with Xcode 15+ (`swift`, `iconutil`, `codesign`).
2. Run the unit and integration test suite:
   ```bash
   make coverage
   ```
3. Build `build/AirChalk.app` and run the automated bundle, signature, hygiene, and launch smoke check:
   ```bash
   make audit && make smoke
   ```

## Pull Request Checklist

- Keep `AirChalkCore` **zero-dependency** (Apple system frameworks only).
- Maintain **zero compiler warnings** and use `Log.*` (`OSLog`) instead of `print()` in library code.
- Add both English (`en`) and Simplified Chinese (`zh-Hans`) entries in `Localization.swift` for any user-visible text.
- Add unit tests in `Tests/AirChalkTests/AirChalkCoreTests.swift` and ensure `make coverage && make audit && make smoke` all pass.
