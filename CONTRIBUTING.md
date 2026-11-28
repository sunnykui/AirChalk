# Contributing to AirChalk

## Development Setup

1. Clone the repository and ensure Xcode Command Line Tools (`swift`, `iconutil`, `codesign`) are installed.
2. Run `make test` to execute the Swift Testing suite.
3. Run `make smoke` to build `AirChalk.app`, verify signing, check hygiene, and run the launch health check.

## Guidelines

- Keep `AirChalkCore` zero-dependency (Apple system frameworks only).
- Follow Swift API Design Guidelines and avoid `print()` in library code (use `Log.*` via `OSLog`).
- Add unit tests in `Tests/AirChalkTests/` for any new drawing geometry, preference, or hotkey behavior.
- Ensure `make test`, `make audit`, and `make smoke` pass before opening a pull request.
