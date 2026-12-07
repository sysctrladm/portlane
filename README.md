# Portlane 0.1.7 — Graphite & Mint

Native macOS SSH and graphical SFTP client. No AI, telemetry, account or local development tools required for end users. macOS 14+, target universal Apple Silicon / Intel. Development preview: native build and runtime acceptance are still required.

## Build and update

The GitHub Actions workflow builds on macOS, runs Swift tests and the password-helper self-test, builds both architectures, verifies the universal binary, ad-hoc signs it and uploads ZIP and DMG artifacts. Use the existing `sysctrladm/portlane` repository. From its local working tree:

```sh
unzip -o ~/Downloads/Portlane-v0.1.7-update.zip
git status
git add .
git commit -m "Portlane v0.1.7 - aligned selector fields, checkboxes and Onyx"
git push origin main
```

Open the Actions tab and download the `Portlane-macOS` artifact after the build passes. No `gh` CLI, Xcode or Homebrew installation is required on the user's Mac. The application is ad-hoc signed, not notarized. Gatekeeper may prompt for approval. Do not disable Gatekeeper globally. Quit the old app before launching the new one.

## Workspace

- Graphite & Mint by default: mint workspace title and active tabs, muted sage folders, gray secondary controls, amber warnings and red errors. Native SF Symbols. No plug icons.
- Click a host once to select, double-click to connect, or use its context menu. A mint terminal icon indicates a running SSH process, **not proof that SSH authentication has finished**. SFTP mint indicates a completed protocol handshake.
- Sort menu: A–Z, Z–A, added order, recently opened, manual. Folders remain above hosts. In manual mode, drag a host onto a host to insert before it, onto a folder to move it inside, or into the root area. Drag folders onto sibling folders to reorder them. Added order for old workspaces is inferred from pre-update storage order, not original creation timestamps.
- Quick Connect (`Command-K`): accepts `ssh username@address`, `username@address`, bare host and optional `-p port`. Does not run shell commands. Saving a quick connection is optional.
- Settings -> Import & Export remains the only location for host import/export. Existing host UUIDs, local storage path and credential account format are unchanged. JSON carries new optional appearance fields; CSV/OpenSSH interchange omits them.
- App icon: Keystone (formerly Command Key) by default, with Graphite (formerly Graphite Pro) Titanium (formerly Silver & Mint), and Onyx (monochrome Graphite) alternatives in Settings -> Appearance. Alternate icons apply to the Dock only. Finder uses the bundled default. Existing retained icon preferences migrate automatically; the retired Original/Prompt and Workspace preferences fall back to Keystone. Six interface accents available.
- Terminal settings: 14 built-in palettes, custom 16-color ANSI palette, global font and font size, live sample, per-host theme/font/size override. Terminal theme is independent of the interface. System installed fixed-pitch fonts are listed. The build attempts to bundle checksum-verified JetBrains Mono 2.304 and Fira Code 6.2 with OFL notices; on download or license failure it logs a warning and omits that font. No font installation on the user's machine. Other fonts already installed on macOS may also be selected.

## Form refinement

- Folder, SSH identity file and SFTP default local directory use a single 34 pt bordered field with the browse/menu icon inside its trailing edge. Typing and browsing remain available. The existing field labels and column widths are unchanged.
- Six application-owned toggles share a flat 16 pt checkbox with a selected-accent fill, contrast-adjusted light-mode colors, hover, disabled and keyboard-focus styling. Native Toggle accessibility semantics are represented explicitly; actual VoiceOver and keyboard behavior require macOS acceptance testing. System alerts and file choosers retain their own styling.
- Onyx uses the refined Graphite vector paths and 87% canvas scale with a near-black neutral background and white prompt. Keystone stays the default Finder icon. All existing icon resources and migration mappings are preserved.

## Connection testing and reconnect

- Test Connection stays in the New/Edit SSH Host editor. It uses the draft credentials (or the matching saved Keychain password if enabled), without saving the host, opening a tab or running a remote command. It starts an isolated SSH master in a private temporary directory, confirms its post-authentication control socket, then closes it. Forwarding is disabled for the test; first-use host-key confirmation remains required. Testing times out after 90 seconds. Cancel closes the editor and cancels the test; editing any field clears the prior result. Hover over Failed to see a short diagnostic. A successful test confirms SSH authentication, not shell access or SFTP support.
- A disconnected terminal has one text-only Reconnect button. It tries saved credentials normally; after an SSH failure using a saved password, the next attempt prompts rather than repeatedly submitting that password. The Keychain entry is not modified. A successful/manual connection ending normally allows the saved credential again on a later retry. Native askpass dialogs also handle manual passwords and passphrases. Network appliances that immediately close idle authenticated sessions may report Failed; a regular SSH session remains the definitive test.
- Host editor title and actions stay fixed, and form padding is inside the scroll view, allowing the scrollbar to follow the right edge. Other Settings pages already use internal scroll content padding.

## Graphical SFTP

Right-click a saved host -> Open SFTP, or use the folder button on its SSH tab. SFTP opens an independent tab with local and remote file lists, resizable split, paths, parent/refresh controls, hidden files toggle, selection, name/size/date and permission tooltips. A separate SSH subsystem connection authenticates using the same saved host settings. It is not a shared SSH transport. Standard host-key verification is retained. The password helper may show a dialog for unknown fingerprints, passphrases and interactive authentication. Verify fingerprints against a trusted source.

Double-click directories to enter, use Command-click for multiple selection. Drag an item between the panes, use its context menu, or use the SFTP menu and keyboard shortcuts (Command-Shift-U and Command-Shift-J). The permanent Upload, Download and Transfers controls are removed. The compact transfer bar appears automatically during transfers, with percent and speed on the upper line and the cancel button aligned with the progress bar below; it disappears when idle. The transfer confirmation refuses overwrites. Files use exclusive remote creation or temporary local files linked into the final destination. Folder transfers are recursive and refuse symbolic links or special files. Cancel is cooperative between SFTP requests; disconnect can interrupt a stuck connection. Completed files in partially transferred folders may remain. Progress is byte-based per current file, with an approximate overall fraction for folder jobs. Local deletes move items to Trash. Remote deletes are permanent and limited to files/empty directories. No recursive deletion, overwrite or permission editing is provided in this first file-manager version.

## Security and limitations

- Uses native `/usr/bin/ssh` and SwiftTerm 1.10.1. SFTP uses an SSH binary subsystem protocol v3 implementation, not shell command parsing. Remote paths are protocol strings. Non-UTF-8 remote names are not supported.
- Saved direct passwords stay in the existing Keychain service. Passwords are excluded from exports. Unknown host keys require explicit confirmation. No passwords in argv, configuration or exported host files. The one-use password broker is retained.
- Native macOS GUI, full compilation and live SSH/SFTP are not verified in the Linux development environment. The workflow includes an optional native `sftp-server` integration test, plus password-helper self-test. A successful build does not prove a live remote login works.
- System dialogs retain their native sizing. Custom form fields, selectors and buttons use 34 pt height and aligned label columns; compact toolbar buttons use 28 pt, and terminal tabs use 32 pt. Terminal padding defaults to 12 pt horizontally and 10 pt vertically and can be adjusted in Settings -> Terminal. Insets use the selected terminal background and resize the terminal viewport. The native terminal scrollbar is placed independently at the right edge of each pane, with persistent native legacy style and an explicit Aqua or Dark Aqua appearance based on the terminal palette. Its layout reserves the same width as the previous scroller to preserve PTY columns. This is intended to keep the scrollbar visible when scrollback exists rather than fading out. Actual native appearance and scrolling behavior must be verified on macOS. The General sidebar-width slider and the three Terminal sliders share a tick-free native control with whole-point values. The separate SSH askpass helper now shows a themed Portlane dialog with 34 pt action buttons, secure input, optional reveal, keyboard shortcuts and explicit server-key verification. Other native system dialogs retain their system styling. All four bundled app icon PNGs retain a 1024 px canvas, with artwork scaled by 87% relative to v0.1.2. The default ICNS is regenerated from the resized PNG. Folder-first ordering is fixed; persistent SFTP divider widths, independently configurable cursor/scrollback, all proposed additional bundled fonts, confirmed SSH-authentication status, and a transfer queue are deferred. The visual preview is not a screenshot of the compiled app.
