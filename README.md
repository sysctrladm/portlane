<p align="center">
  <img src="Resources/Onyx.png" alt="Portlane application icon" width="96" height="96">
</p>

<h1 align="center">Portlane</h1>
<p align="center"><strong>Your servers. One workspace.</strong></p>
<p align="center">A native macOS client for SSH, SFTP and serial connections.</p>
<p align="center">
  <a href="https://github.com/sysctrladm/portlane/releases/latest"><img src="https://img.shields.io/github/v/release/sysctrladm/portlane?label=release" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-555555" alt="macOS 14 or later">
  <img src="https://img.shields.io/badge/architecture-Apple%20Silicon%20%7C%20Intel-555555" alt="Apple Silicon and Intel">
</p>
<p align="center">
  <a href="https://github.com/sysctrladm/portlane/releases/latest"><strong>Download for macOS</strong></a> ·
  <a href="https://github.com/sysctrladm/portlane/issues">Report an issue</a> ·
  <a href="https://rootprompt.ir">Website</a>
</p>

---

Portlane brings remote servers, network devices, local terminals and file transfers into a single, lightweight workspace. Organize connections in folders, work across tabs and split panes, and keep frequently used commands close at hand.

Built with SwiftUI, AppKit, [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) and macOS's built-in OpenSSH. No mandatory account, telemetry or AI features.

## Features

| Feature | Description |
| --- | --- |
| SSH terminal | Password, key and agent authentication, Quick Connect, connection testing and reconnect. |
| Graphical SFTP | Dual-pane file browser, drag-and-drop uploads and downloads, folder transfers, progress, cancellation and automatically dismissed operation notices. |
| Serial console | Configurable baud rate, parity, flow control, line endings and device discovery. |
| Workspace | Nested folders, searchable connections, tabs, split terminals and local shells. |
| Scripts | Saved commands and a command composer for sending commands to the selected terminal. |
| Credential vault | Local encrypted password storage, master password and optional Touch ID. |
| Appearance | Light and dark themes, customizable accents, terminal palettes, fonts and keyboard shortcuts. |
| Connection status | Selected connection status, elapsed time and remote CPU, memory and root filesystem usage where supported. |
| Import & export | JSON, CSV and OpenSSH host configuration interchange, with format-specific limitations. |
| Diagnostics | Local troubleshooting logs, configurable retention and exportable debug reports. |

## Download and install

1. Download **`Portlane-Universal.dmg`** from the [latest GitHub release](https://github.com/sysctrladm/portlane/releases/latest).
2. Open the disk image and drag Portlane into Applications.
3. Launch Portlane from Applications.

**Requirements:** macOS 14 Sonoma or later, on Apple Silicon or Intel. No Xcode, Homebrew or additional runtime packages are required for normal use.

> Portlane is currently a development preview. Distributed builds are ad-hoc signed, not notarized. macOS may require approval in Privacy & Security before opening the app. Do not disable Gatekeeper globally. Quit the old version before installing an update.

## Getting started

- **SSH:** Create a connection with a host, port, username and authentication method, or press `⌘ K` for Quick Connect.
- **SFTP:** Right-click a saved SSH connection and choose **Open SFTP**, or use the folder action in its terminal tab. Drag files between the local and remote panes.
- **Serial:** Create a serial connection, choose the device and configure its communication settings. Some adapters require a separate driver.
- **Workspace:** Group connections into folders, split the terminal and save frequently used commands in Scripts.

Default shortcuts include `⌘ K` for Quick Connect, `⌘ W` to close the selected tab, `⌘ ⇧ U` to upload and `⌘ ⇧ J` to download in SFTP. Customize them in Settings → Keyboard Shortcuts.

## Privacy and security

- SSH and SFTP use system OpenSSH and require host-key verification. Verify new fingerprints through a trusted channel.
- Eligible saved passwords are stored in a local AES-256-GCM encrypted vault. The master-password key uses PBKDF2-HMAC-SHA256; optional Touch ID is device-bound. A master password is needed for portable recovery.
- Ordinary host exports do not contain passwords. An encrypted vault backup is a separate operation.
- While a connected SSH or SFTP tab is selected, the status bar samples read-only server statistics through a private channel on that same connection about every five seconds. Linux CPU and memory readings use `/proc`; root filesystem usage uses `df`. Servers that deny command execution or lack the metrics show `—`. No additional login or password prompt is used.
- SSH forwarding is restricted by default and should be enabled only for trusted connections.
- SFTP refuses to overwrite existing files. Local deletes move items to Trash; remote deletes are permanent and require confirmation. Remote recursive deletion is not supported.
- Cancelling a transfer normally retains a healthy connection. Partial remote uploads and completed files in interrupted folders may remain; review the destination before retrying.
- Diagnostic logs are local and optional, and are designed to exclude credentials, endpoints, terminal content and raw server traffic. Review reports before sharing.

The vault protects data at rest, not an already compromised or unlocked user session. Back up important configuration and verify workflows before relying on preview releases in production.

## Build from source

For developers on macOS, install the Xcode command-line tools, Python 3 and Node.js/npm (needed for the initial Lucide artwork preparation unless a trusted vendor export is available).

```bash
git clone https://github.com/sysctrladm/portlane.git
cd portlane
bash Scripts/prepare-lucide.sh
swift test --force-resolved-versions
bash Scripts/build.sh
bash Scripts/package.sh
```

The universal application and installer are written to `dist/Portlane.app` and `dist/Portlane-Universal.dmg`. Build-time dependencies may require network access. The native application does not depend on Node.js or Python at runtime.

[GitHub Actions](https://github.com/sysctrladm/portlane/actions) runs core tests, native helper and transport checks, builds both architectures, verifies the packaged DMG and publishes releases after successful main-branch builds. Native GUI, physical Touch ID and live server behavior still require manual testing.

## Feedback and support

Found a bug or have an idea? [Open an issue](https://github.com/sysctrladm/portlane/issues) with your Portlane version, macOS version, relevant steps and expected behavior. If useful, export a report from **Settings → Diagnostics**. Do not include passwords, private keys or sensitive connection details.

See the [development history](Docs/Development-History.md) for previous implementation notes and [GitHub Releases](https://github.com/sysctrladm/portlane/releases) for version history and downloads.

## Acknowledgments

- [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) — terminal emulation.
- [OpenSSH](https://www.openssh.com/) — SSH and SFTP transport.
- [Lucide](https://lucide.dev/) — interface icons ([attribution](Resources/InterfaceIcons-LICENSE.txt)).

Third-party license notices are included with the application. This does not imply a license for Portlane itself.

---

<p align="center">Developed by <strong>Mohammad Naeim</strong> · <a href="https://rootprompt.ir">RootPrompt</a><br>© 2026 RootPrompt</p>

Release input policy: [Stability and security](Docs/Stability.md).
