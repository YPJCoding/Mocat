# Mocat

A minimalist, native macOS menu bar controller for [mihomo](https://github.com/MetaCubeX/mihomo) and your own Web UI.

## Philosophy

- **Native menu bar, zero background polling**: Pure AppKit `NSStatusItem` + `NSMenu` with no WebSocket traffic meters, no polling timers, and no Electron/Tauri overhead.
- **On-demand native Settings**: Native `NSPanel` (`NSTabViewController` with `.preference` toolbar) whose SwiftUI views are torn down on close so zero UI memory stays resident.
- **Subscription-first & Web UI driven**: Manage multiple subscription URLs directly in Mocat (validated via `mihomo -t` before atomic replacement), and jump straight into your configured Web UI (`zashboard`, `metacubexd`, etc.) with one click.
- **Strict app lifecycle**: `mihomo` always starts and stops strictly with Mocat — no persistent background `LaunchDaemon`.
- **Zero third-party dependencies**: Pure Swift 6 + Foundation + AppKit + SwiftUI (Settings only).

## Features

- **Multi-subscription management**: Add, remove, update, and switch between cached YAML subscriptions with automatic short naming and immutable raw profiles (runtime overrides applied to `active-config.yaml`).
- **One-click `mihomo` installation, updates & uninstall**: Detects Homebrew → `PATH` → Mocat-managed binaries; installs/upgrades via Homebrew first and falls back to official `MetaCubeX/mihomo` GitHub Releases with SHA-256 checksum verification.
- **Fast System Proxy & hardened TUN**:
  - Reads active network service and proxy state directly via `SCDynamicStore`, and writes only the primary active service via `networksetup`.
  - Optional one-time local TUN authorization installs a minimal pipe-EOF lifecycle wrapper (`mocat-tun-runner`) and a root-owned `mihomo` copy into `/Library/Application Support/Mocat/core/` (no persistent daemon).
- **Global shortcuts**: Native Carbon `RegisterEventHotKey` bindings for toggling System Proxy and TUN Mode — no Accessibility permission required.

## Requirements

- macOS 14.0+ (Apple Silicon)

## Build & Install

```bash
# Run unit tests
make test

# Build signed release app bundle (build/Mocat.app)
make build

# Run tests and build release bundle
make verify

# Install to ~/Applications/Mocat.app
make install
```

## License

[MIT](LICENSE)
