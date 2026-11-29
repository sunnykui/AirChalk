# CLAUDE.md — AirChalk Context for Claude Code

Please read and follow **[`AGENTS.md`](AGENTS.md)** in the repository root as the single source of truth for project architecture, non-negotiable rules, verification gates, and deep-dive documentation links:

- **[`AGENTS.md`](AGENTS.md)** — Core project identity, directory map, red-line engineering rules, and build/test commands (`make coverage && make audit && make smoke`).
- **[`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md)** — Subsystem topology, macOS window/layer z-order hierarchy, state dataflow, and dependency-injection test seams.
- **[`docs/PITFALLS.md`](docs/PITFALLS.md)** — Critical AppKit, WindowServer, `NSVisualEffectView`, `UndoManager`, `NSTextView`, Swift 6 `@MainActor`, and TCC lessons learned. Read before modifying windowing, canvas, or note editing code.
- **[`docs/WORKFLOW_SOP.md`](docs/WORKFLOW_SOP.md)** — Standard operating procedures for adding tools/preferences/localized strings, safe live macOS verification, local `/Applications/AirChalk.app` updates, and GitHub Releases.
- **[`docs/ROADMAP.md`](docs/ROADMAP.md)** — Project goals, `main` / `v1.0.1+` milestone status, technical debt ledger, and upcoming `v1.1` / `v1.2` roadmap.
