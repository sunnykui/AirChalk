# Security Policy

## Supported Versions

| Version | Supported |
| --- | --- |
| `1.0.x` | Yes |

## Privacy & Permissions Model

AirChalk is designed to operate locally on your Mac with minimal privileges:

- **Zero Telemetry**: AirChalk collects no analytics, crash reports, or usage metrics.
- **Network Scope**: AirChalk makes **no** background network connections. An HTTPS request to `https://api.github.com/repos/sunnykui/AirChalk/releases/latest` is performed *only* when you explicitly click **Check for Updates…** in the menu or About tab.
- **Screen Recording (`ScreenCaptureKit`)**: Screen capture frames are processed strictly in-memory for live cursor magnification (`LoupeCaptureStream`) or written locally to your user-selected folder / system clipboard when you trigger a screenshot (`ScreenSnapper`).
- **Sandbox-Friendly Bookmarks**: Snapshot target directories use security-scoped `URL` bookmarks stored in `UserDefaults`.

## Reporting a Vulnerability

Please **do not** report security vulnerabilities through public GitHub issues.

Instead, please use [**GitHub Private Vulnerability Reporting**](https://github.com/sunnykui/AirChalk/security/advisories/new) on this repository to submit a confidential report with reproduction steps and affected macOS / AirChalk versions. We aim to acknowledge reports within 72 hours and publish a fix promptly.
