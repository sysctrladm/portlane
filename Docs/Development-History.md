# Portlane 0.2.41 — Direct SFTP Transfers & Connection Status

Native macOS SSH, serial console and graphical SFTP client. No AI, telemetry, account or local development tools required for end users. macOS 14+, target universal Apple Silicon / Intel. Development preview: native build and runtime acceptance are still required.

## Build and update

The GitHub Actions workflow builds on macOS, runs Swift tests, a virtual serial transport test and the password-helper self-test, builds both architectures, verifies the universal binary, ad-hoc signs it and uploads the verified DMG as the only release asset. The native icon review gallery is a separate CI artifact. Use the existing `sysctrladm/portlane` repository. From its local working tree:

```sh
unzip -o ~/Downloads/Portlane-v0.2.41-update.zip
bash Scripts/remove-retired-assets.sh
git status
git add -A
git commit -m "Portlane v0.2.41 - Direct transfers and connection status"
git push origin main
```

After a successful main build, the separate release job publishes `v<CFBundleShortVersionString>` to [GitHub Releases](https://github.com/sysctrladm/portlane/releases), with `Portlane-Universal.dmg` as the only uploaded asset and generated release notes. The existing `Portlane-macOS` Actions artifact remains available for 14 days. The release job uses the built-in GitHub token; no personal access token is required. It skips already published versions rather than replacing assets. Increment the application version for each new release. If a draft remains after a failed upload, review it in Releases before retrying. Only main builds publish; repository or organization policies must permit release creation. No `gh` CLI, Xcode or Homebrew installation is required on the user's Mac. The application is ad-hoc signed, not notarized. Gatekeeper may prompt for approval. Do not disable Gatekeeper globally. Quit the old app before launching the new one.

### Lucide build assets

The macOS CI workflow and `Scripts/build.sh` run `bash Scripts/prepare-lucide.sh` automatically before compilation. It acquires the pinned official `lucide-static@0.468.0` npm package without running package scripts, verifies its name/version, and converts the mapped SVGs using pinned fontTools. It also retains the original ISC/Feather MIT attribution. The archive and Python environment are cached in `.build/lucide-inputs`. The application uses native Core Graphics paths and has no runtime npm, Python, font, or network dependency for icons. Generated Swift artwork is installed into the target by preparation. For the initial upstream conversion, use Node.js/npm, Python 3 and network access to npm and PyPI; a trusted local vendor export needs only Python 3. Run preparation before direct Swift builds or macOS tests:

```sh
bash Scripts/prepare-lucide.sh
swift test --force-resolved-versions
swift build --force-resolved-versions --product Portlane
```

The Linux core package tests do not require the artwork. No fallback or recreated artwork is used. CI uploads the native icon review gallery and a separate `Portlane-Lucide-Vendor` artifact after the native renderer self-test. To remove future icon downloads, download that artifact from a trusted successful Actions run, extract and commit it:

```sh
mkdir -p Vendor/Lucide
unzip -o ~/Downloads/Portlane-Lucide-Vendor.zip -d Vendor/Lucide
python3 Scripts/lucide-vendor.py install Vendor/Lucide
git add Vendor/Lucide
git commit -m "Vendor verified Lucide 0.468.0 build assets"
git push origin main
```

The vendor manifest checks the two files, mapping and generator digests; it is not an authenticity signature. Only use artifacts from your own trusted CI or from `PORTLANE_LUCIDE_REFRESH=1 bash Scripts/prepare-lucide.sh` followed by `python3 Scripts/lucide-vendor.py export Vendor/Lucide`. The source ZIP does not contain the upstream package or generated files yet because the package could not be retrieved in the preparation environment. A committed vendor export avoids npm/PyPI downloads for icons; other SwiftPM/DMG build dependencies are unchanged. If the mapping changes, regenerate and commit a new export. The normal release continues to contain only the DMG.

## DMG installer (v0.2.14)

Open `Portlane-Universal.dmg` and drag the Portlane app onto the Applications shortcut. The Finder icon view is configured for a 600 × 270 pt window, 96 pt icons, 14 pt labels, light gray background and centered gray arrow, with Retina artwork. The app uses the existing Onyx bundle icon. If the window does not open automatically, open the mounted Portlane volume in Finder. Finder controls the title bar, labels, Applications icon and window-opening behavior. The packaging script writes `.DS_Store` directly using pinned build-only Python libraries in a temporary environment; it does not require a running Finder or install anything on the end user's Mac. The final compressed image is mounted read-only and checked for its layout metadata, Applications link, code signature and universal executable before upload. Native visual appearance still requires manual acceptance testing. The build records the DMG SHA-256 digest and the release job verifies it before publishing. No separate application ZIP or checksum asset is uploaded. GitHub may provide its own source archives and Actions artifact wrapper automatically.

## Serial console (v0.2.0)

Use New Connection → Serial or Quick Connect (Command-K by default) → Serial. Choose a detected macOS callout port (`/dev/cu.*`), configure it and connect, or save it in the workspace. Settings → Serial sets defaults. Defaults are 9600 baud, 8N1, no flow control, CR, no local echo. Standard and custom baud rates 300–921600, parity, data/stop bits, RTS/CTS, XON/XOFF, UTF-8/ASCII, DTR/RTS and line ending are supported by the transport subject to driver support. ASCII mode replaces non-ASCII bytes with `?`. Test Port verifies opening/configuring the local device; it does not authenticate to or test the remote equipment. Opening a port or adjusting DTR/RTS can reset certain attached equipment; check device documentation before testing or sending break. Serial uses a native C/POSIX `termios` transport through the existing SwiftTerm PTY, not an external application. IOKit discovery has a BSD path fallback; adapter drivers may still be required. No extra software is bundled for serial. A device can only be opened once within Portlane; distinct devices can share the workspace and split panes. A new split from a serial tab starts a local shell to avoid reopening the same device. Serial supports Send Break from the tab menu or status row. SFTP is SSH-only. JSON preserves complete profiles, CSV stores serial options as base64-encoded JSON in an optional `serialProfile` column, and OpenSSH omits serial profiles. SSH hosts and UUIDs remain backward compatible.

## Diagnostics (v0.2.6)

Settings → Diagnostics: enable Debug Logging, select a level (Debug recommended), reproduce the problem, and use Export Debug Report to save a ZIP containing every retained structured event, independent of viewer filters. View Logs opens a dark, color-coded console in either interface theme, with search, severity and component filtering, live pause/resume, Auto-Scroll and Copy Logs (filtered preview). The preview is limited to the latest 2,000 events; exports are not. The report contains the app version, OS version and architecture, the full retained event snapshot, and a warning/error subset. Export uses a background worker and private temporary storage. No credentials, endpoints, IPs, usernames, paths, terminal content, commands, raw stderr or arbitrary error strings are collected. No telemetry or automatic uploads.

Logging is off by default. Keep Logs For offers 1, 3, 7, 14 or 30 days (default 7), with a 50 MB cap regardless of retention. Rotation and age pruning operate on log chunks by last modification time; a chunk can contain events from earlier in the same UTC day. Reducing retention may immediately delete older chunks. Pruning runs on startup, retention change, reads/writes and hourly while Portlane is running, even when logging is disabled. Open Logs Folder opens the existing local diagnostic directory in Finder. Clear Logs requires confirmation; recording may continue if enabled. Retained logs remain viewable and exportable while disabled. The viewer refreshes every two seconds when live.

## Folder deletion (v0.2.1)

Right-click a folder → Delete Folder. Choose Delete folder and all contents (default) to remove the subtree, saved SSH and serial profiles, close their SSH/SFTP/serial tabs and remove passwords belonging to deleted profiles. Or choose Delete folder only and keep hosts to remove the subtree but move all contained profiles to its immediate parent (workspace root for a top-level folder). The keep option preserves credentials, IDs and active sessions. Empty folders require only confirmation. Cancel changes nothing; Return does not trigger deletion. Workspace storage is committed before sessions or vault credentials are removed. A vault failure is reported separately, and cleanup of remaining entries is attempted. This does not delete remote files, private key files or system-wide SSH credentials.

## Workspace

- Graphite & Mint by default: mint workspace title and active tabs, muted sage closed folders, accent-colored open folders, gray secondary controls, amber warnings and red errors. Original Lucide outline icons for ordinary interface artwork. Native Touch ID and application branding remain separate.
- Click a host once to select, double-click to connect, or use its context menu. A mint terminal icon indicates a running SSH process, **not proof that SSH authentication has finished**. SFTP mint indicates a completed protocol handshake.
- Sort menu: A–Z, Z–A, added order, recently opened, manual. Folders remain above hosts. In manual mode, drag a host onto a host to insert before it, onto a folder to move it inside, or into the root area. Drag folders onto sibling folders to reorder them. Added order for old workspaces is inferred from pre-update storage order, not original creation timestamps.
- Quick Connect (`Command-K`): accepts `ssh username@address`, `username@address`, bare host and optional `-p port`. Does not run shell commands. Saving a quick connection is optional.
- Settings -> Import & Export remains the only location for host import/export. Existing host UUIDs, local storage path and credential account format are unchanged. JSON carries new optional appearance fields; CSV/OpenSSH interchange omits them.
- App icon: Onyx exclusively in the Dock, Finder, About and authentication prompts. Legacy Dock icon settings are ignored and cleared, including on configuration restore. Six interface accents remain available.
- Terminal settings: 14 built-in palettes, custom 16-color ANSI palette, global font and font size, live sample, per-host theme/font/size override. Terminal theme is independent of the interface. System installed fixed-pitch fonts are listed. The build attempts to bundle checksum-verified JetBrains Mono 2.304 and Fira Code 6.2 with OFL notices; on download or license failure it logs a warning and omits that font. No font installation on the user's machine. Other fonts already installed on macOS may also be selected.

## Form refinement

- All form dropdowns use a plain SwiftUI button rendering the full-width 34 pt bordered field with a trailing chevron, independently of a native AppKit menu anchored below the field. The selected menu item has a checkmark. macOS may reposition menus at screen boundaries. The Folder selector includes No Folder, existing explicit and implicit nested paths, and New Folder…; an explicitly created folder is saved immediately and selected in the host draft, even if the host editor is later cancelled. Existing folder paths are preserved; invalid and duplicate new paths are rejected. SSH identity file and SFTP directory fields retain their integrated browse controls.
- App-owned New Folder, delete/remove, command confirmation and error dialogs now use shared custom sheets rather than system alert buttons. New Script, Quick Connect, host editor, import review, SFTP actions and authentication use matching 34 pt action buttons, with accent primary actions and red destructive confirmation actions. Destructive and command-send confirmations have no default Return action. System file choosers, context menus and OS security dialogs remain native.
- Sidebar folder and host symbols use the original Lucide geometry in a shared 16-point slot with matched indentation. Open folders use the Lucide folder-open icon and selected accent color; closed folders use muted sage.
- Six application-owned toggles share a flat 16 pt checkbox with a selected-accent fill, contrast-adjusted light-mode colors, hover, disabled and keyboard-focus styling. Native Toggle accessibility semantics are represented explicitly; actual VoiceOver and keyboard behavior require macOS acceptance testing. System file choosers and security dialogs retain their own styling.
- Onyx uses the existing near-black neutral background and white prompt. It is the only bundled application icon. The retired branding PNG/SVG files have been removed.

## Connection testing and reconnect

- Save Host requires a nonblank display name, hostname/IP, valid visible port (1–65535), username and valid authentication settings. Explicit SSH Key mode requires an identity path. Passwords remain optional. The optional Password is staged only in memory for the next eligible connection if saving is enabled; it is never persisted by the host editor. Test Connection requires valid connection settings but not a display name; it may prompt interactively. Clearing or editing the port invalidates the old test result. Existing import and Quick Connect validation contracts are unchanged.

- Test Connection stays in the New/Edit SSH Host editor. It uses the draft credentials (or the matching saved vault password if enabled), without saving the host, opening a tab or running a remote command. It starts an isolated SSH master in a private temporary directory, confirms its post-authentication control socket, then closes it. Forwarding is disabled for the test; first-use host-key confirmation remains required. Testing times out after 90 seconds. Cancel closes the editor and cancels the test; editing any field clears the prior result. Hover over Failed to see a short diagnostic. A successful test confirms SSH authentication, not shell access or SFTP support.
- A disconnected terminal has one text-only Reconnect button. It tries saved credentials normally; after an SSH failure using a saved password, the next attempt prompts rather than repeatedly submitting that password. A rejected password does not modify the vault. A successful/manual connection ending normally allows the saved credential again on a later retry. Native askpass dialogs also handle manual passwords and passphrases. Network appliances that immediately close idle authenticated sessions may report Failed; a regular SSH session remains the definitive test.
- Host editor title and actions stay fixed, and form padding is inside the scroll view, allowing the scrollbar to follow the right edge. Other Settings pages already use internal scroll content padding.

## Graphical SFTP

Right-click a saved host -> Open SFTP, or use the folder button on its SSH tab. SFTP opens an independent tab with local and remote file lists, resizable split, paths, parent/refresh controls, hidden files toggle, selection, name/size/date and permission tooltips. A separate SSH subsystem connection authenticates using the same saved host settings. It is not a shared SSH transport. Standard host-key verification is retained. The password helper may show a dialog for unknown fingerprints, passphrases and interactive authentication. Verify fingerprints against a trusted source.

Double-click directories to enter, use Command-click for multiple selection. Drag an item between the panes, use its context menu, or use the SFTP menu and keyboard shortcuts (Command-Shift-U and Command-Shift-J by default). The permanent Upload, Download and Transfers controls are removed. The compact transfer bar appears automatically during transfers, with percent and speed on the upper line and the cancel button aligned with the progress bar below; it disappears when idle. Transfers begin immediately without a confirmation. Existing destination files are not overwritten; delete still requires confirmation. Files use exclusive remote creation or temporary local files linked into the final destination. Folder transfers are recursive and refuse symbolic links or special files. Cancel is cooperative between SFTP requests: the active request drains, the transfer handle closes and the same healthy connection remains available at the current remote directory. A stalled or failed transport may still require reconnection. Completed files in partially transferred folders may remain, and cancelled uploads can leave hidden .portlane-<UUID>.part staging files. Cancelled downloads remove their local staging file. Transfers are not restarted automatically. Progress is byte-based per current file, with an approximate overall fraction for folder jobs. Local deletes move items to Trash. Remote deletes are permanent and limited to files/empty directories. No recursive deletion, overwrite or permission editing is provided in this first file-manager version.

## Security and limitations

- Uses native `/usr/bin/ssh` and SwiftTerm 1.10.1. SFTP uses an SSH binary subsystem protocol v3 implementation, not shell command parsing. Remote paths are protocol strings. Non-UTF-8 remote names are not supported.
- Saved direct passwords live in the encrypted local vault. Passwords are excluded from exports. Unknown host keys require explicit confirmation. No passwords in argv, configuration or exported host files. The one-use password broker is retained.
- Native macOS GUI, full compilation and live SSH/SFTP are not verified in the Linux development environment. The workflow includes an optional native `sftp-server` integration test, plus password-helper self-test. A successful build does not prove a live remote login works.
- System dialogs retain their native sizing. Custom form fields, selectors and buttons use 34 pt height and aligned label columns; compact toolbar buttons use 28 pt, and terminal tabs use 32 pt. Terminal padding defaults to 12 pt horizontally and 10 pt vertically and can be adjusted in Settings -> Terminal. Insets use the selected terminal background and resize the terminal viewport. The native terminal scrollbar is placed independently at the right edge of each pane, with persistent native legacy style and an explicit Aqua or Dark Aqua appearance based on the terminal palette. Its layout reserves the same width as the previous scroller to preserve PTY columns. This is intended to keep the scrollbar visible when scrollback exists rather than fading out. Actual native appearance and scrolling behavior must be verified on macOS. The General sidebar-width slider and the three Terminal sliders share a tick-free native control with whole-point values. The separate SSH askpass helper now shows a themed Portlane dialog with 34 pt action buttons, secure input, optional reveal, keyboard shortcuts and explicit server-key verification. Other native system dialogs retain their system styling. All four bundled app icon PNGs retain a 1024 px canvas, with artwork scaled by 87% relative to v0.1.2. The default ICNS is regenerated from the resized PNG. Folder-first ordering is fixed; persistent SFTP divider widths, independently configurable cursor, all proposed additional bundled fonts, confirmed SSH-authentication status, and a transfer queue are deferred. The visual preview is not a screenshot of the compiled app.

## Local credential vault (v0.2.9)

Settings → Vault creates, unlocks, locks, changes the master password, optionally enables Touch ID, and exports/restores an encrypted vault. There is no credential manager, no Keychain import and no normal Keychain password access. Legacy entries remain untouched. Enter host passwords again on first use. The vault resides in `~/Library/Application Support/Portlane/Vault/credentials.vault` with private directory and file permissions. Never is the default inactivity timeout; optional sleep and screen-lock policies are independent. Quitting discards the unlocked key. Existing SSH sessions are not terminated by locking.

AES-256-GCM protects the encrypted record index and each password, bound to the host UUID and endpoint. A random 256-bit vault key is wrapped using a master-password key derived by CommonCrypto PBKDF2-HMAC-SHA256 (1,000,000 iterations, random 32-byte salt). This native KDF replaces the proposed Argon2id for this release; it is not memory-hard. Choose a strong unique master passphrase of at least 12 characters. Optional Touch ID uses an opaque device-bound Secure Enclave P-256 key protected by the current biometric enrollment, with ECDH/HKDF and an authenticated wrapping operation. There are no SecItem password entries. A master password is required for portable restore and recovery; changing it rotates the vault key and disables Touch ID until re-enabled. Exported backups omit the biometric wrapper. Older exported backups retain the old master password and cannot be remotely erased.

Saved direct Password-mode profiles with standard OpenSSH trust configuration use an isolated password-only transport. On the first prompt a staged editor password takes priority over an existing stored password and is offered at most once; otherwise a stored password is offered at most once; subsequent prompts are manual. A replacement is staged in memory and committed only on OpenSSH's authenticated LocalCommand callback, with no terminal-output parsing. The password-acceptance callback is fixed, has no remote-controlled arguments, and is used only for the isolated direct-password path. Interactive SSH sessions additionally use a fixed post-authentication readiness marker for the footer clock; it does not read or save credentials. Other prompts invalidate ambiguous candidates. Uncheck Save Password In Local Vault for MFA/keyboard-interactive or native configuration-dependent authentication; jump hosts, custom trust configurations, key/agent modes, ephemeral Quick Connect and tests do not persist passwords. Test Connection is read-only with respect to credentials. Normal JSON/CSV host exports contain no passwords. Locked or stale callbacks cannot update a vault; concurrent credential updates are guarded against stale overwrites. When deleting a host/folder with credential removal selected, unlock before committing deletion; cancelling leaves the workspace unchanged. Legacy Keychain entries and independently exported encrypted backups are not deleted.

The macOS crypto tests and native password-helper callback self-test run in CI. Physical Touch ID, full SSH handshake success and retry, native UI and auto-lock system notifications require manual macOS acceptance. Do not deploy to production until these pass. Swift cannot guarantee complete memory zeroization. The local vault protects data at rest, not a compromised unlocked user session.

## Custom keyboard shortcuts (v0.2.5)

Settings → Keyboard Shortcuts lists the Portlane commands, including New Connection and (since v0.2.17) SFTP Show / Hide Hidden Files. Click the key field to record a combination, then Save. Choose Unassign Shortcut to disable its key binding without disabling the menu action. If the combination belongs to another Portlane command, Reassign explicitly unassigns that command. The 34 pt reset icon beside each row restores its individual default, asking before resolving a conflict. Restore All Defaults is a text-only button and requires confirmation. Reset controls are disabled when already at default.

Custom shortcuts require Command (Shift, Option and Control are optional), preserving ordinary terminal input and Control-only, Option-only and unmodified function keys. Supported keys are ASCII letters, digits, common punctuation and F1–F20. Known macOS/editing combinations are rejected. System-level shortcuts and keyboard layouts can affect which combinations AppKit delivers; test custom assignments on your actual layout. Recording uses a temporary local event monitor scoped to the recording sheet and never records credentials or writes key events to diagnostics. Preferences store only saved combinations, not keystroke history. Changes are shared with the menu and workspace hints via UserDefaults. Close Window remains a text menu command without its competing default Command-W binding; Close Terminal Tab owns the configurable binding. Native modal Cancel and Save shortcuts remain unchanged.

## Checkbox consistency (v0.2.7)

All app-owned binary Toggle controls use the shared flat Portlane checkbox (16 × 16 pt, 7 pt label spacing, accent-aware contrast and disabled appearance). Diagnostics uses the same checkbox, with its description aligned under the label. Logging preferences and behavior are unchanged. Native system dialogs, radio buttons and dropdowns retain their existing styles.

## SSH trust management (v0.2.8)

For direct SSH with the standard OpenSSH trust files, Portlane uses KnownHostsCommand to review the exact negotiated key. Accept Once supplies that key only to the current handshake; Accept saves the key to ~/.ssh/known_hosts. Changed keys require independent fingerprint verification. The old file is backed up to known_hosts.portlane-backup before editing. Hashed entries stay hashed. Custom trust files, aliases, jump hosts, certificate/revocation rules and nonstandard trust policies retain OpenSSH behavior; Accept Once is unavailable for those configurations. Settings → Security → Manage Trusted Hosts manages only the standard user file. Removal operates on an entire explicitly selected line.

## Vault dialogs and removal (v0.2.10)

Vault password dialogs use the shared 34 pt action buttons and display validation errors in place. Minimum password length is checked before confirmation matching. Remove Vault requires the current master password even when unlocked via Touch ID, removes the active vault and the two named automatic local backups, and invalidates the unlocked key and pending password candidates. Hosts, active connections, the process lock file, and separately exported backups remain. This is file deletion, not guaranteed forensic erasure. A backup deletion failure leaves the active vault intact but earlier local backups may already have been removed. Multiline paste uses a red explicit confirmation action and still checks that the clipboard has not changed. macOS file choosers and system authentication retain their native appearance.

## v0.2.11 compact dialogs

Main-process vault and paste dialogs use native AppKit target/action controls styled with the shared button geometry. Validation errors occupy space only when present. Vault settings dispatch modal operations after the SwiftUI action returns, and center dialogs on the parent window within the visible screen. Authentication places Touch ID and Change Master Password on one row. No vault format or cryptography changes. Native macOS runtime verification remains required.

## v0.2.12 vault fields and editor passwords

Vault password dialogs use a borderless native secure field inside a 34 pt custom surface, with a single accent focus border and no native blue focus ring. Passwords entered in a saved direct Password-mode host profile with saving enabled are held only in process memory, for up to 30 minutes and one connection attempt. They are bound to the host UUID and endpoint, cleared on vault lock, credential removal, profile identity or saving changes, vault replacement and app exit. The staged value takes priority over the previous vault password; only an authenticated LocalCommand callback can persist it. A repeated password prompt clears the earlier candidate. If it is rejected, the next manually entered password may be saved after authentication. Test Connection stays read-only and does not consume the staged password. Restarting Portlane before the first successful connection requires reentering the password. Custom trust, jump hosts and MFA still use native/manual authentication.

## v0.2.13 Scripts sidebar

The Scripts section starts expanded at one-third of the sidebar height. Click its heading or chevron to collapse it downward to a 34 pt header; the plus button still opens New Script. Drag the horizontal divider to change the expanded fraction from 20% to 50%; double-click to restore one-third. Size and visibility persist locally and resizing the window maintains the fraction. Collapsing does not delete or execute scripts. The divider is adjustable through accessibility actions.

## v0.2.14 bottom headers and installer

Scripts and Command Composer now share a 34 pt header height and aligned bottom baseline. Both collapse independently above the status bar. Scripts retains its one-third default, resize limits and saved preferences. The Finder installer uses a compact 600 × 270 pt layout with 96 pt icons, a centered arrow and Retina background. The source PNG dimensions are checked before packaging. Only the DMG is published.

## v0.2.15 compact vault unlock

The same native AppKit unlock panel is used from Settings and eligible saved password SSH/SFTP connections (and read-only credential tests). Its 400 pt width, compact icon/title, 34 pt secure password field, optional trailing Touch ID icon, and inline errors follow the app's chosen accent. Touch ID runs only when explicitly selected; a failed/cancelled system prompt leaves the password panel open. Empty passwords cannot be submitted. Cancel on an existing locked vault stops the pending connection; cancel on first-time vault creation still allows manual connection without saving. A single unlock dialog is allowed at a time: overlapping connection requests fail closed and can be retried, not silently sent to manual authentication. After successful unlock the original connection continues with its normal host-key checks and password delivery. Quick Connect retains automatic SSH authentication and does not look up credentials by endpoint alone; vault access requires the existing saved direct Password-mode profile eligibility. Native rendering, Touch ID and real SSH/SFTP continuation remain manual acceptance tests.

## v0.2.16 security, stability and performance

- **Vault restore:** replacing an existing vault requires both the current vault master password and the backup master password. A wrong current password or unreadable current vault blocks replacement. Export the current vault separately before restoration if needed. An intentionally absent vault requires only the backup password.
- **Vault storage:** the active file is authoritative. Prepare an encrypted recovery copy before atomically replacing the active file; there is no required backup write after the active commit. Ordinary active-write failures attempt to restore the prior recovery copy. A power loss between file renames or a failed rollback can still leave a newer recovery copy; do not treat the pair as a fully crash-atomic database. Local automatic backups are now latest-state, master-password-only recovery copies (not historical versions). The old before-restore snapshot is removed on a subsequent mutation. Exported backups are unchanged and may retain previous credentials.
- **Vault UI:** expensive password derivation and preparation for creation, unlocking, master-password change, restore and removal run on a worker. The native modal shows Working…; controls remain disabled until completion. Final storage commit, ordinary saves and Touch ID operations still use the main thread. Epoch and mutation checks prevent stale prepared operations from being committed after lock or changes. A timeout can invalidate an operation; retry.
- **Credential lifecycle:** old endpoint/username or disabled-saving records for live host UUIDs are pruned when the vault is accessible; intentionally retained deleted-host credentials remain. Failed cleanup is diagnosed and retried on later eligible operations. Reconnect resolves the latest profile by UUID; deleted profiles are rejected, and explicit reconnect may use the saved password even after exit 255. Existing active sessions remain on their original configuration. Cancelled existing-vault unlocks close pending SSH/SFTP sessions.
- **Workspace:** hosts and scripts have a process-lifetime advisory writer lock. Another v0.2.16 instance cannot commit those files. Older versions do not honor the new lock; quit the old application before opening the new one. Cross-store transactions and external file edits are not covered. Failed script saves keep the editor and text open, with an inline error.
- **SFTP:** recursive local file and directory access uses pinned directory descriptors, relative openat/mkdirat/fstatat/linkat calls, and no-follow descendant checks. An explicitly selected local root can be a symlink. Remote LSTAT/FSTAT checks reject links/nonregular files and obvious attribute changes. SFTP v3 has no portable remote descriptor-relative open or inode identity; same-attribute remote replacements and races in shared writable local destinations cannot be ruled out. Failed uploads may leave partial remote files; automatic pathname cleanup was removed to avoid deleting a replacement. The existing download limit now applies to the entire selected batch (not per file). Progress is monotonic and normally updates at most ten times per second, with an extra update at each completed top-level item; nested folder progress advances on top-level completion.
- **Command Composer:** Send is disabled until a terminal process has launched (serial must be ready). The confirmation uses the shared destructive red action and the target is checked again before sending. Users must still verify that SSH has reached the intended shell prompt.
- **Installer:** keep 600 × 270 pt window and 96 pt icons; move both Finder icon coordinates and the arrow upward by 29 pt. Actual Finder rendering still needs macOS acceptance.
- **Testing:** native localhost OpenSSH key-authentication and strict trust checks are added to macOS CI alongside the existing helper self-test and SFTP subsystem tests. The loopback fixture uses only disposable keys and a temporary localhost sshd; it skips if native binaries are missing. Physical Touch ID and full GUI-driven password/host-key handshakes still require a Mac. The release remains DMG-only.

The three obsolete source/test files named in the update instructions were removed. ZIP extraction alone cannot delete existing files; run the git rm command after extracting the update. No application data is removed by that command.

## v0.2.17 terminal history and settings

Settings → Terminal → Scrollback Lines selects 500, 1,000, 2,500, 5,000 (default) or 10,000 lines of history per new terminal session. The setting applies to SSH, serial and local shells; it is read when each session is created, including reconnects. Existing sessions keep their current limit and history. The normal terminal buffer retains history in memory, not on disk; the alternate screen does not receive scrollback. Higher limits consume more memory, especially in wide terminal windows and with many tabs. Reset Terminal Appearance does not change this separate history setting.

Settings → SFTP no longer has Show Hidden Files. The existing Hidden Files checkbox is available in the file browser and starts off for each new SFTP session. It stays selected for that session when switching tabs. The SFTP menu offers Show / Hide Hidden Files (Command-Shift-period by default, configurable in Keyboard Shortcuts). It applies to the active SFTP pane; existing custom shortcut assignments take precedence during migration. Hiding dotfiles also clears their selections on both sides. The old global `sftpHidden` preference is no longer used.

Local Echo uses the same aligned form row in Serial settings, the serial host editor and Quick Connect. The checkbox still changes the actual serial profile's echo flag; defaults and saved profiles are not modified by the layout change.

## v0.2.18 minimal workspace toolbar

My Workspace is a title-only header. The filter row contains Quick Connect, Sort Folders and Hosts, New Folder and New Connection, in that order. Below 224 pt sidebar width the filter occupies its own row, with the four controls immediately below it. The session tab bar and its SFTP action are unchanged. Settings moves to the global bottom-left bar, followed by a subtle separator and the sidebar toggle; both remain accessible when the sidebar is hidden. Keyboard shortcuts remain functional and are included in tooltips rather than shown as permanent status labels.

New terminal sessions use a 5,000-line default, with a maximum of 10,000. Existing valid saved values are retained, and previous 25,000/50,000 settings are clamped and migrated to 10,000. Existing live history buffers are not resized.

## v0.2.19 compact Add menu and Reset Configuration

The sidebar filter row now has Quick Connect, Sort, and one native + menu with New Connection and New Folder. Below 214 pt the three actions occupy their own row. Existing creation shortcuts and session toolbar actions remain unchanged.

Settings → General → Reset Configuration restores application preferences after explicit confirmation. It first creates a private `preferences-before-reset-<UUID>.plist` in the Portlane Data Folder. A backup failure aborts the reset. The backup contains only resettable preferences, not saved credentials; it can include local directory paths. Saved hosts, folders, scripts, vault files, Touch ID, vault locking and credential-deletion preferences, trusted SSH keys, ordering metadata and active sessions remain intact. The reset does not resize existing terminal scrollback or change an established connection's transport parameters. Default diagnostic retention applies to future maintenance. No automatic backup restore UI is provided; retain the plist for manual recovery if needed.

## v0.2.20 unified creation menu and configuration restore

The sidebar + menu contains New Local Terminal, New Connection and New Folder, in that order, without ellipses. The session tab bar no longer has a local-terminal + button. New Local Terminal opens in the active pane. The File menu, keyboard shortcuts and empty-pane actions remain available with the sidebar hidden. Sort, Quick Connect, Scripts and session actions retain their existing behavior.

Settings → General → Configuration offers Reset Configuration and Restore Configuration. Choose a `preferences-before-reset-*.plist` or `preferences-before-restore-*.plist` backup (the chooser starts in the Portlane data folder). The application validates the version, allowlisted keys, value types and supported ranges before displaying the confirmation. Restoration replaces the resettable preference set; missing keys return to defaults. Current preferences are saved to a new private `preferences-before-restore-<UUID>.plist` first. If that write fails, nothing is restored. To undo a restoration, select that new backup. Backups are capped at 1 MiB; symlinks and non-regular files are rejected. Restoring security preferences may re-enable SSH forwarding or disable multiline paste confirmation, and the confirmation explicitly warns about these changes. Only trusted local backups should be restored. Existing vault settings, credentials, hosts, folders, scripts, private keys, host keys, host ordering metadata, active connection parameters and history are not replaced. The defaults update is not a multi-key crash-atomic transaction; the recovery copy remains available.

Toolbar glyphs use the shared 15 × 14 pt optical bounds in an 18 × 18 pt slot. Authentication dialogs use consistent action button geometry, and SFTP confirmations use descriptive operation names. The app-owned toolbar, action and dialog labels were reviewed; explanatory sentences and external/system messages retain sentence case. Native visual and interaction acceptance is required. Automatic DMG-only GitHub Releases are unchanged.

## v0.2.21 backend recovery and transfer safety

- Vault mutations use a private interruption marker. The active encrypted file is authoritative; recovery regenerates a biometric-free automatic backup from it only after authenticating the active encrypted index, never silently restoring a previous password database. If backup publication fails after the active commit, the marker remains and recovery retries at the next successful unlock or authorized mutation. If the active file is missing with a marker and backup present, stop and preserve the vault directory for manual recovery; do not delete files to force a new vault. Export an encrypted backup before upgrading. This is process-interruption recovery, not a guaranteed multi-file power-loss transaction. Old backup contents can remain until successful recovery.
- Explicit credential removals are recorded after workspace commits in a private bounded queue of account identifiers (no password values). Locked-vault edits and deletions do not prompt for unlock solely for cleanup. The next successful unlock prunes queued and obsolete identities; a live matching identity is protected. The workspace and queue are separate files, so a crash between their writes may leave a retained encrypted credential. A failed workspace load does not authorize cleanup.
- SSH and SFTP configuration lookup and saved-password Test Connection preflight run on worker queues. No persistent trust cache; isolated password connections recheck standard trust before launching. Closing a pending connection or changing the credential epoch/revision discards the pending launch. Native authentication and final vault file commits still use the main thread. Touch ID setting changes derive the master-password key on a worker before native enclave operations.
- Uploads use exclusive random `.portlane-*.part` names in the destination directory and check local source metadata and remote handle attributes before standard SFTP v3 rename. A compliant server refuses to rename over an existing destination. Remote pathname substitution remains possible under v3; servers that omit required file attributes may fail conservatively. Failed staging files are never automatically deleted: enable Hidden Files and inspect the destination before retrying. An interrupted rename can have an uncertain result.
- Automatic DMG-only release workflow and vault encryption format are unchanged. Quick Connect credential lookup by endpoint, remaining synchronous storage operations, hardware Touch ID, and full native GUI integration/stress testing remain follow-up work.

## v0.2.22 performance and quality

- Allocate terminal views only when needed; SFTP tabs no longer allocate a SwiftTerm buffer. Preserve existing scrollback settings and terminal history.
- Coalesce session notifications and exclude SFTP file/progress counters from workspace-wide updates.
- Use explicit opening, process-running, connected and failed states. An SSH process running is not proof of successful authentication. Closed serial sessions retain ownership until the process exit callback.
- Local directory enumeration runs off the main thread; stale results are discarded, and local file actions are disabled while listing.
- Coordinate workspace sheets through one presentation route; queue native notices without timer polling. Settings and separate SSH helper dialogs remain distinct.
- Optional random session IDs correlate structured diagnostic events, including Test Connection; old logs remain readable. No endpoint, host UUID or credential is added.
- Add session/tab accessibility labels and status values. No new dependencies.

## v0.2.23 application appearance

Application Logs and app-owned SwiftUI dialogs use the native window background and follow the selected Portlane interface appearance. Log console surfaces and semantic severity colors adapt to light/dark mode independently of the terminal theme. The empty state is centered; Pause is unavailable while logging is disabled, but retained records remain readable. Auto-Scroll retains the shared checkbox and defaults to enabled. The native SSH loopback build fix 01 is included.

## v0.2.24 creation menu and vault field

The creation menu uses a server rack for New Connection, a terminal for New Local Terminal and a folder for New Folder, in the existing order. Native menu template images share the workspace's 15 × 14 pt optical box and 18 × 18 pt slot. AppKit controls native menu tint and final rendering. The compact vault unlock field separates its optional Touch ID action with a 1 pt × 22 pt decorative divider. Without Touch ID, the password field retains its full width. No authentication behavior or vault storage changes.

## v0.2.25 fixed creation menu glyphs

The three creation actions use explicit outline artwork rather than SF Symbols. New Connection is two stacked server units with left-hand indicators, not a rack/list. Terminal and closed folder outlines use the same artwork in the workspace. All three have 15 × 14 pt painted bounds and a 1.2 pt rounded stroke. Native menus use ordinary 16 × 16 pt template bitmaps with 1x and 2x representations (no extra 18 pt padding); workspace slots remain 18 × 18 pt. AppKit retains native selection tint and menu behavior and may still apply system-level sizing. The native self-test checks the actual rasterized bounds. Visual acceptance on macOS remains required.

## v0.2.26 icon consistency

Compact disclosure arrows share a single 10-point vector canvas and 1.4-point round stroke across Scripts, Command Composer, folder trees, dropdowns and log-folder navigation. Ordinary workspace, SFTP and form action glyphs use the existing 15 × 14 optical envelope and 18-point slot; native system controls, status marks, checkbox ticks and illustrative artwork retain their appropriate sizes. Workspace folders return to the native folder artwork used in v0.2.24, including the expanded-folder fallback and sage/accent colors. The menu folder outline uses softer rounded corners while retaining its fixed geometry; the approved server and terminal artwork is unchanged.

## v0.2.27 unified interface icons

A single typed vector registry supplies all ordinary action, folder, menu and disclosure artwork. Local Lucide/Feather-style outlines are bundled as Swift path data (not a verified import of the upstream icon package); attribution and license notices are included. Actions use a centered 16 pt dominant painted span on an 18 pt canvas, 1.5 pt rounded strokes, and 28 pt toolbar hit targets. Disclosures use a 12 pt canvas with 9 pt painted span. Native menu images use the same normalized geometry at 1x and 2x. The workspace uses the same folder family as the creation menu and SFTP, with an outlined open variant and unchanged sage/accent colors. System Touch ID, checkbox ticks and application branding retain their existing specialized artwork. The macOS self-test checks actual rasterized bounds and writes an optional gallery for visual inspection; AppKit menu rendering and full GUI appearance still require on-device acceptance. No runtime network access or new package dependency is introduced. DMG-only application distribution is unchanged.

### v0.2.27 revised build (39): SFTP connection lifecycle

SFTP starts automatically on first display of a new tab. The toolbar retains Hidden Files, progress/status and Reconnect only after an unsuccessful or ended connection. Closing the tab ends the transport; the standalone Connect, Disconnect and Manual Login actions are removed. A failed connection remains failed even after dismissing unrelated file-operation errors. Connection details are shown inline. Cancel an authentication prompt or close the tab to stop opening; cancelling an existing-vault unlock retains the prior close-tab policy. Reconnect uses the same current-profile lookup and validation as SSH (including rejecting deleted or serial-converted profiles), creates a fresh session only after previous transport and queued work have finished, and preserves the local directory and Hidden Files setting. The remote browser starts again at the server's initial directory with no stale selection. Saved-password delivery, host-key checks and post-authentication password updates are unchanged. Transfer cancellation and interrupted connections do not replay operations; inspect incomplete destination files or folders before manually retrying. Normal connected file-operation failures retain their existing notice behavior. Native macOS GUI and authentication acceptance remain required. Marketing version remains 0.2.27; the internal bundle build is 39. The release workflow will not replace an already published v0.2.27 release.

## v0.2.29 — Lucide outline icons and safe tab closure (build 41)

Replaces v0.2.28's Codicons with a registry of 42 selected original Lucide SVGs. Preserve the 24-unit design grid and original 2-unit rounded stroke, uniformly scale to 16 points, and use the same vector renderer in SwiftUI and AppKit menus. No optical stretching or individual glyph redraws. Existing theme colors, app branding, both visible split controls and the 28-point toolbar targets are retained. The official assets and license are obtained during macOS build preparation rather than being included in this source archive; native artwork acceptance remains pending CI.

Tab selection and closing are separate sibling buttons. The close button uses the shared toolbar hit area, a hover affordance and an accessibility label including the tab name. Decorative borders do not intercept clicks. The X button, Workspace → Close Tab, configured close shortcut and tab context menu all request the same destructive confirmation. Cancel or Escape leaves sessions untouched. The request captures the pane and exact session identity; stale confirmations cannot close a replacement session. Closing the active tab selects its neighbor; closing an inactive tab preserves selection. Closing a split pane also requires confirmation, and will not close newly added tabs that were absent from the request. Existing host deletion and application shutdown flows are separate. Native click responsiveness, sheet presentation, cancellation and keyboard behavior must be checked on macOS.

## v0.2.28 — Microsoft Codicons (build 40)

Replaces the locally drawn Lucide/Feather-style interface glyphs with 42 genuine Microsoft Codicon outlines. The native 16-point grid is preserved; no per-icon painted-span normalization, rounded-stroke overrides, font baselines or mixed ordinary icon packs. `PortlaneIcon` and native AppKit menu templates use the same filled vector commands. Workspace and SFTP folders share the same closed/open family; disclosure arrows occupy the same 16-point slot with naturally smaller artwork. Toolbars retain 28-point targets. Both split directions have visible, separately accessible controls; Close Pane appears only when two panes exist and invokes the existing action. The prior v0.2.27 revised-build SFTP lifecycle, connection handling and all application artwork are retained.

The bundled Swift path data is derived offline from a Codicon font with internal version 1.11; the input SHA-256, attribution and conversion method are recorded in Resources/InterfaceIcons-LICENSE.txt. No font file, runtime network request or new build dependency is required. The optional generator is for maintenance only. The native CI self-test checks 1x/2x raster geometry and menu template representations and uploads a separate review gallery as an Actions artifact, not a Release asset. Final macOS layout, color and interaction acceptance remains required.

## v0.2.30 — Centered fields and simplified About (build 42)

The native vault password field uses its single-line AppKit cell height centered inside the existing 34-point surface, including when Touch ID is available. Shared SwiftUI form fields preserve their natural vertical size. Settings → About uses a centered product card with the app icon, bundle version, short description, developer, clickable website, privacy note and RootPrompt copyright. The previous tagline, preview label and license button are removed from the card; bundled third-party licenses remain unchanged. No authentication, Touch ID, tab-close or icon-library behavior has changed.

## v0.2.31 — Settings window polish (build 43)

About now inherits the Settings window background in both themes, without a contrasting card fill or outline. The existing 780 × 550 point Settings content is hosted in a single non-resizable, non-draggable native child panel, centered on the workspace window rather than the desktop. It stays above its owner, follows workspace geometry changes and remains at normal application window level. The menu, custom Settings shortcut and workspace gear all invoke the same panel. Minimizing the workspace closes Settings; reopening retains the selected section. Near display edges, the panel stays on screen where possible.

## v0.2.32 — Diagnostics buttons and workspace size persistence (build 44)

Diagnostics places View Logs and Open Logs Folder together under Application Logs, using the existing shared button style. Logging, retention, export and folder-opening behavior are unchanged. The main workspace remembers its last normal content size in local defaults and restores it on launch, constrained by the current display and minimum workspace size. Full-screen and Settings dimensions are not saved as workspace sizes. Settings remains a fixed, centered child panel.


## v0.2.33 — Stability & Cleanup (build 45)

Onyx is the sole application icon; the Dock selector, runtime switching and obsolete Codicon files have been removed. Older configuration backups remain readable and their retired Dock preference is discarded without affecting other settings. Use the cleanup script when overlaying the update ZIP, because ZIP extraction cannot delete paths.

Closing the main workspace with active or opening sessions or file operations routes through the same native exit confirmation as Quit Portlane. Cancel is the default; cancel leaves sessions open. With only ended/failed tabs or no sessions, ordinary exit remains immediate. A dialog already in progress prevents a second exit prompt. Tab and pane close confirmation remains unchanged. Exported diagnostics read application version and build from bundle metadata (or report Unknown). The pinned Lucide artwork and native rendering are unchanged; CI exports an optional reusable vendor bundle after verification.

## v0.2.34 — Settings Cleanup (build 46)

Settings no longer includes the informational Connections page. The remaining eleven sections are unchanged; Security retains host-key verification and forwarding guidance, with a reminder to trust only SSH configurations you control. No connection preferences were removed.

Portlane uses `/usr/bin/ssh` for terminal and SFTP subsystem sessions. Existing `~/.ssh/config` and the SSH agent are available to normal OpenSSH connections. The isolated automatic password path uses explicit host settings instead of the user SSH config; eligible direct passwords can be stored in the encrypted vault, while other prompts and key passphrases are entered interactively. Host-key verification and forwarding restrictions remain in effect. See the authentication and host-key sections above for details.


## v0.2.35 — Dialog Polish (build 47)

Quit Portlane now uses the app-owned native AppKit modal rather than the system NSAlert. Quit, Close Tab and Close Pane use a matching 440-point content layout with a title, separators, explanatory text, a neutral Cancel button and the shared red destructive action. Native window/sheet presentation is retained. Return or Escape cancels the destructive confirmation; explicit activation of the red button confirms. Session and transfer risk checks, tab identity validation and shutdown behavior are unchanged. Other shared confirmation dialogs, including Clear Logs, use the same section layout and existing action roles.

Unlock Vault uses the same content width and section geometry, without an in-content app logo. The visible Master Password label sits above the secure field, with the original optional Touch ID action on its right. The selected accent (mint by default) remains the unlock action color. Existing secure field alignment, keyboard navigation, validation, asynchronous vault work, error recovery and biometric authentication are retained. The other multi-field vault forms retain their original content layouts.

## v0.2.36 — Dialog Consistency & Quit Safety (build 48)

Shared confirmation and vault-unlock panels are titleless, with a matching window surface, secure keyboard focus and the existing action colors. Quit now rejects the original termination request before showing the dialog. Only explicit approval issues a fresh one-shot authorized quit request; Cancel, Return, Escape and unsolicited modal responses cannot authorize exit. Native macOS GUI acceptance is required to verify these paths.

## v0.2.37 — Unified Dialog Theme (build 49)

App-owned AppKit panels and SwiftUI sheets share the workspace chrome palette in both themes, including Settings, vault, confirmation, and SSH authentication/host-key content. The panel background matches the existing workspace chrome rather than the independent terminal canvas. Dividers and form/control colors are shared, red destructive actions and the selected accent remain unchanged, and system file pickers and OS Touch ID authorization retain their native appearance. No quit, credential, or transport logic changes. Native macOS visual acceptance remains required.

## v0.2.38 — Targeted UI Fixes (build 50)

Settings separators use the existing subtle dialog border color in both themes. The disabled Unlock Vault button retains its faded accent background but has a readable label, independent of AppKit disabled-cell dimming. Password validation, Touch ID, dialog layout, window behavior, and unrelated colors are unchanged.

## v0.2.39 — SFTP Cancellation Fix (build 51)

Cancelling an upload or download no longer deliberately stops the SFTP connection. The operation has its own cancellation token, closes its remote handle, refreshes the same remote directory and retains the connection when healthy. A failed handle close or transport failure is reported rather than silently ignored. Remote staging files may remain and are not automatically deleted by pathname. Existing layout, authentication and overwrite protection are preserved. Native macOS GUI and live SSH acceptance remain required.

## v0.2.40 — SFTP Interface Polish (build 52)

SFTP uses a compact, non-modal notice row. Cancellation keeps the normal Connected status; the notice can be dismissed, and Details preserves the full partial-file warning. Genuine connection errors retain their status, reconnect control and full diagnostics under Details. The local and remote footer rows share the Scripts header height and top separator. Transfer progress sits above the file browser so both footers stay anchored. No SFTP transport, credential or unrelated UI changes. Native macOS layout and interaction acceptance remain required.


## v0.2.41 — Direct SFTP Transfers & Connection Status (build 53)

Upload and Download begin directly from the context menu, SFTP menu/shortcuts or internal drag-and-drop. Delete still requires confirmation. Existing destinations are refused, not replaced: known destination conflicts are reported without deliberately disconnecting the transport. Existing partial-file and cancellation safety are retained. The existing 28-point workspace footer shows the selected session's configured identity, state and elapsed connected time (HH:MM:SS), with the original session count and UTF-8 indicator on the right. SSH readiness is signaled by an explicit, fixed OpenSSH post-authentication local command writing an empty marker into an owner-only temporary directory; configured LocalCommand values cannot override it, the interactive SSH escape-command shell is disabled to avoid enabling arbitrary local commands, and the existing password-acceptance callback is preserved. SFTP starts its timer at successful subsystem/directory initialization; Serial starts at the device-ready marker. No timer for unverified/disconnected sessions or the local shell. A replacement session has a fresh clock. No remote resource commands, monitoring or wall clock added. Native macOS acceptance remains required.

## v0.2.68 — Keyboard Paste, Native Context Menus and Connection Pulse (build 80)

The native multiline-paste warning now permits Return and keypad Enter to activate the explicitly focused Paste button, on key release. Neutral focus and Cancel remain safe; Escape cancels. Repeated keys and interrupted presses do not confirm. The original terminal and clipboard are revalidated after the warning, and focus is restored when its window is key and the vault is unlocked. Existing multiline warnings, SwiftTerm paste semantics, and Return-to-cancel behavior for other destructive dialogs remain intact. No interface artwork or connection protocol changes. Native macOS acceptance is required.

This combined v0.2.68 update supersedes the earlier uninstalled v0.2.67 ZIPs and can be applied directly over v0.2.66. SFTP local and remote file lists now return native AppKit menus rather than custom popovers, with the original Open/Rename/Delete/Upload/Download actions, single-selection Copy Path, and background New Folder/Refresh/Copy Current Path. Multi-selection and stale directory, selection, vault epoch and disabled-state checks remain in place. The terminal provides its guarded native menu to AppKit while retaining the existing SwiftTerm right/control-click bridge. Ctrl-Return provides a scoped keyboard route in the focused terminal or file table; mouse-reporting terminal applications retain their input. Workspace host/folder/tab menus already use native SwiftUI context menus and are retained. The status indicator is a fixed 8-point dot in a 24-point slot, with a 2.8-second connected pulse, 1.4-second connecting/reconnecting pulse, and static failed/disconnected/unverified states. Host rows use the best current session state, and SSH is not called connected before its existing readiness marker. Reduce Motion and inactive scenes disable animation. No dependencies or network polling were added.

## v0.2.69 — Composer, Snippets, tab navigation and hardening (build 81)

Source release candidate based on v0.2.68. The visible Scripts panel is now Snippets; the existing snippets.json format, backups and preference keys are unchanged. The Composer uses a native plain-text editor with a resizable panel, logical line numbers, bounded lexical highlighting, per-session in-memory drafts, selection, editor undo/redo, Save as Snippet, Copy, Insert and Run All/Selection. Loading a snippet appends to the existing draft instead of silently replacing it. Drafts clear on vault lock; reconnect replaces the session and starts a fresh draft. Insert is deliberately limited to one line without control characters; Run normalizes line endings, previews the exact source and requires explicit confirmation, an authenticated/ready target, the original session and the original vault epoch. A terminal protocol cannot prove the shell is at a clean prompt. Editor shortcuts are Command-Return (Run All), Command-Shift-Return (Run Selection), Command-Option-Return (Insert), and Command-S (Save as Snippet if not assigned elsewhere). Return-based composer actions are scoped to the native editor, not app-global. Tab navigation is customizable via existing shortcut settings: Command-1 through 8, Command-9 (last), Command-Shift-[ / ] and Command-J (Composer). Existing custom assignments take precedence. Control-only shortcuts were not added because terminal keystrokes must remain available to the remote application.

SFTP file-operation sheets capture the directory, connection generation, selection and vault epoch and reject stale approvals. Directory parsing rejects duplicate/excessive names and unknown attribute flags, limits cumulative name data and counts all entries including dot entries. Recursive transfers have a 200,000-item cap. Remote temporary uploads request and verify private permissions (0600; final published file retains the restrictive mode). Downloads check handle metadata again before publication. Destination conflicts on rename no longer trigger a protocol disconnect. Directory sorting runs on the worker; file tables reuse cells and index selection by ID. Clipboard paste rejects unsafe controls and oversized data, rechecks the clipboard content/change counter and vault epoch, and retains SwiftTerm's normal paste path. The paste/Composer bound is 256 KiB; users can split larger inputs or use file transfer. This is not a complete security audit or proof against remote pathname races.

Deferred: SFTP packet pipelining, broader transfer error classification and forced cancellation, background local mutations, workspace tree/session-index caching, animation profiling, snippet variable expansion, autocomplete, search/history, customizable composer Return bindings, native SFTP focus restoration, external dependency advisory review, signing/notarization, native GUI regression tests and measured performance. Existing icons, status animation, native context menus and dependency versions retained. Linux Swift core suite: 315 executed, 3 skipped, 0 failures; macOS application syntax parsed only. Native build and interactive verification remain required.


## v0.2.70 — Translucent terminal cursor (build 82)

Based on v0.2.69. The shared terminal appearance path now requests a foreground-tinted caret at 28% opacity and explicitly supplies the terminal foreground as the block-cursor glyph color. This applies to local, SSH and serial terminals, including live theme updates, host-specific and custom palettes. The existing cursor shape, focus and blink behavior remain controlled by SwiftTerm; the shared caret color also affects bar/underline styles. The terminal preferences preview illustrates the translucent block over a character. No dependencies, security policies, connection behavior or unrelated UI changed. Native SwiftTerm rendering (including syntax-colored glyphs and applications that override cursor colors) still requires macOS acceptance.

## v0.2.7 — Requested UI reversion (build 83; based on v0.2.70)

Restored original host icon status coloring and removed trailing host dots. Restored the static 6-point footer dot with original color mapping and spacing. Removed the Composer identity/line-count/encoding strip; editor, actions and execution confirmation remain unchanged. Version intentionally set to 0.2.7 for manual release management.


## v0.2.8 — Compact DMG layout (build 84)

Installer-only change: initial Finder bounds 640 × 360 points, 100-point icons, 12-point labels and proportionally scaled 1x/2x artwork based on the Mailane screenshot. No app UI, behavior, dependency or release workflow changes. Finder owns resizing and zoom; a conventional DMG cannot enforce a fixed window or disable those controls. Native macOS acceptance remains required.

## v0.2.9 — Paginated session tabs (build 85)

Whole-tab pages with native All Open Tabs menu and conditional navigation arrows, calculated independently for each pane. Long titles shorten only if wider than the available page. Existing close controls, tab shortcuts, tab visuals and toolbar actions retained. At extremely narrow widths, the dropdown remains available even when a full tab or arrows cannot fit. Native macOS acceptance required.

## v0.2.10 — Tab layout corrections (build 86)

Whole-tab pages use remaining width before moving to the next page, with a backfilled final window. Only titles may truncate; the 28-point close and navigation hit areas remain unchanged. The native menu and navigation controls stay together, with duplicate menu titles numbered only when necessary. Session UUIDs anchor browsing; title measurements are cached per pane. Selection changes and width changes preserve or reveal the selected session as appropriate. Horizontal gestures advance once per gesture; discrete wheel events are throttled. SFTP focus restoration prefers the most recently used file table, with selection, window and vault checks. Native macOS acceptance is required. No changes to connection protocols, appearance preferences, Composer or installer.

## v0.3.0 — Release version correction (build 87)

- Republish the v0.2.10 application source without UI or functional changes under a version newer than all previous v0.2.x releases.
- Reject new stable releases that do not exceed the highest published numeric stable version; retain explicit latest-release publishing and existing tag, commit and DMG digest checks. Existing releases and download filenames are preserved.

## v0.3.1 — Tab strip alignment and balanced compression (build 88)

The tab's fixed width now belongs to SessionTab itself, before its background, underline and single trailing separator are applied. Adjacent tabs have zero external spacing. The width allocator preserves natural widths when possible, otherwise uses a shared width cap with whole-point remainder allocation. Longer titles retain a 64-point title budget (140-point total tab target) when multiple tabs are visible; if that cannot fit, tabs move to another page. Extremely narrow panes may show a single more-compressed tab or the native dropdown alone. Existing icon artwork, controls, typography, colors, selection, tooltips and release safeguards are unchanged. Native macOS visual acceptance remains required.

## v0.3.2 — Compact SFTP workspace (build 89)

Removed the redundant SFTP host-name and folder-icon header. Local and Remote panes now start directly below the session tab bar. The existing mini Connecting spinner moves to the Remote toolbar during pending/opening phases; the local loading spinner, footer status, reconnect notices, file operations and transfer controls retain their existing behavior. No changes to other UI, dependencies or release workflows. Native macOS visual acceptance is required.

## v0.3.3 — Lock screen password visibility polish (build 90)

The full-window vault password visibility button uses the same plain, background-free button style as Touch ID. Its eye glyph, reveal accent, hit area, tooltip, accessibility label and field focus restoration remain unchanged. Retains the v0.3.2 SFTP header cleanup. No release workflow or other application changes. Native macOS visual acceptance is required.

## v0.3.4 — Adaptive terminal selection scrolling (build 91)

Replaced fixed 80 ms one-line selection autoscroll with a bounded 25 ms cadence. Speed varies continuously with vertical pointer distance outside the viewport, from nominal 20 lines/s at the edge to 160 lines/s at 175 points or farther. Fractional lines carry between ticks; reversal and stopped drags reset credit. Each tick scrolls at most four lines and extends the existing SwiftTerm selection after scrolling. No catch-up bursts after delayed timers. Existing vault, focus, mouse-reporting, mouse-release and window lifecycle guards remain; inactive apps and modal sheets also stop the timer. Ordinary wheel/trackpad scrolling, cursor rendering, appearance and both release workflows are unchanged. Native macOS compilation and interaction testing remain required.

## v0.3.5 — Balanced terminal margins (build 92)

The shared terminal container centers its whole-row viewport vertically using the renderer's optimal grid height and current row count. Unused height is distributed equally above and below the grid without reducing whole-row capacity. Default horizontal and vertical padding are 10 points; existing explicit padding preferences remain unchanged, and Reset Terminal Appearance restores both defaults. Extremely small panes and invalid metrics retain the existing safe viewport fallback. The full-height native scrollbar, font, cursor, selection autoscroll, SFTP, vault and release workflows are unchanged. Native macOS compilation and visual/interaction acceptance remain required.

## v0.3.6 — Paste focus and duplicate tabs (build 94)

- Initial Cancel focus for multiline paste only; existing explicit consent and clipboard checks retained.
- Duplicate Tab creates an independent session beside the original; serial excluded. SFTP directory restoration and local shell-reported directory are best effort. Default shortcut Command-Option-Shift-D preserves split shortcuts. Future build numbers use even integers.

## v0.3.8 — Bulk tab closing (build 96)

Adds native Close Other Tabs, Close Tabs to the Left and Close Tabs to the Right actions, scoped to the clicked pane across all pages. Empty actions disabled; existing confirmation and cleanup reused. Changed target sets invalidate confirmation. Clicked tab survives and becomes selected. Release patch versions and builds advance by even integers.

Revised v0.3.8: synchronize the native workspace title bar with the existing Light/Dark interface preference and shared panel color, including the locked workspace. Preserve native window geometry, controls and close delegation. No new theme preference.

## v0.3.10 — Unified title bar and confirmation keyboard navigation (build 98)

Keep workspace content backgrounds inside the content safe area and paint the top safe area with the shared panel palette. Native confirmations start on Cancel and allow deliberate focused Return/Enter or Space activation; shared SwiftUI dialog actions gain explicit focus and keyboard handling. Preserve field editing, cancellation and existing consent guards. Native macOS acceptance required.

Revised v0.3.10 (build 98): use the modifier-aware key-set Tab overload for shared dialog actions. All simple confirmations initially focus Cancel, including non-destructive confirmations. Verify Close Tabs, Quit, Paste, Delete, and form keyboard traversal on macOS; native compilation and interactive acceptance remain required.

## v0.3.12 — Native title bar separator (build 100)

Explicitly request the native line separator for the workspace title bar in both themes. Preserve the shared background, two-row layout, window controls and dialog keyboard handling. Native visual acceptance required.

## v0.3.14 — Explicit title bar divider and DMG placement (build 102)

Draw a one-device-pixel, theme-aware divider at the root content boundary without changing layout or hit testing. Disable the redundant native separator. Finder DMG bounds center the existing 640 × 360 window on a reference 1440 × 900 logical-point desktop; actual placement and auto-opening remain Finder-controlled. Native visual acceptance required.

## v0.3.16 — Shared dialog focus and notice progress (build 104)

Shared SwiftUI dialog actions suppress the system focus effect and draw the same accent outline as native modal buttons. Timed SFTP operation notices replace numeric countdowns with a shrinking bottom progress indicator driven by the existing monotonic lifetime; hover pause, dismissal and persistent connection notices remain unchanged. Native macOS visual and keyboard acceptance required.

## v0.3.18 — Dialog arrow navigation and compact floating notices (build 106)

Left and Right arrows move focus between shared confirmation action buttons without activating them. Modified arrows and field editing retain existing behavior; disabled actions are not focused. Floating SFTP status surfaces use a 280-point maximum width; bottom-bar mode, timing, padding and progress remain unchanged. Native macOS acceptance required.

## v0.3.20 — Warning action navigation and separate floating widths (build 108)

Route unmodified horizontal arrows in the shared SwiftUI action row before default focus traversal, scoped to its window and focused actions. SSH host-key and authentication helper warnings now use shared action styling and navigation, including the third trust choice; verification gates remain. Native modal routing remains intact. Restore 320-point floating transfer and persistent connection cards; temporary notices alone use 280 points. Native macOS compilation and interaction acceptance required.

## v0.3.22 — Default ANSI contrast and collapsed Snippets (build 110)

Improve both Portlane ANSI palettes to at least 4.5:1 foreground contrast on their existing default backgrounds. Other named palettes and saved custom colors remain unchanged. Arbitrary ANSI background combinations and truecolor are not covered. Snippets defaults to collapsed when no saved preference exists. Native visual acceptance required.

### v0.3.24 (build 112)

- Added local SSH key references, global default key inheritance and per-host custom key selection for SSH, SFTP and connection tests.

### v0.3.26 (build 114)

- Order authentication choices Automatic, Default Key File, Custom Key File, SSH Agent, Password. New hosts default to Automatic regardless of global key settings; existing selections and legacy identity-file inference remain unchanged.

### v0.3.28 (build 116)

- Select hosts on context click; add Save and Save & Connect to the shared host editor with Return and Command-Return shortcuts. Preserve existing authentication and sessions.

### v0.3.30 (build 118)

- Select workspace folders independently of active sessions; add folder editing and selected-folder host creation.

### v0.3.32 (build 120)

- Share floating notification card styling and reserve a 12-point inset plus native scrollbar width on the trailing edge. Keep existing card width caps and bottom-bar behavior.

### v0.3.34 (build 122)

- Route standard Command editing shortcuts directly to the focused editable native popup field editor, including standalone SSH askpass panels without an Edit menu. Keep secure-field behavior and terminal paste handling unchanged. Native macOS acceptance required for hidden/revealed passwords, passphrases, native vault dialogs and ordinary sheet editing.

### v0.3.36 (build 124)

- Compact floating notice insets: 10 points without scrollbar, 6 points beyond reserved scrollbar space, 10 points bottom. SFTP reserves space only for scrollable content.
- Route SSH authentication and host-key prompts through a private token-authenticated local socket to native workspace sheets. Cancel on vault lock, SSH parent exit or timeout; no standalone helper popup.
- Explicit host-editor password saves replace the encrypted vault record immediately. Interactive password candidates still require successful authentication.
- Native macOS build and interactive acceptance required.

### v0.3.38 (build 126)

- Explicit verified host-key rotation retires ordinary keys for the affected endpoint across algorithms, preserving aliases and unrelated endpoints. Changed keys require Update & Connect; protected and custom trust sources retain native policy.

## 0.3.40 (build 128)

SFTP transfer conflict choices and staged replacement; remote overwrite requires the OpenSSH atomic rename extension.

## 0.3.42 (build 130)

- Separate Automatic password input from identity file references; preserve native negotiation and copy eligible duplicate credentials into independent vault records.
- Hide invalid legacy identity references in the editor; require explicit correction rather than interpreting them as passwords.

## 0.3.44 (build 132)
- Add startup-only automatic and manual stable GitHub release checks, update preferences, release notes, skip and official DMG download links. No automatic installation or periodic timer.

## 0.3.46 (build 134)
- Move update controls into About, restore Settings navigation, and remove the menu ellipsis. Startup-only checking and preferences remain unchanged.

## 0.3.48 (build 136)
- Anchor update notices above the workspace footer using shared floating notice styling and reserve space to avoid other notices. Replace raw release notes with validated GitHub comparison links.

## 0.3.50 (build 138)
- Move Software Update settings into General and restore the informational About card. Preserve startup-only checking, preferences and update notifications.

## 0.3.52 (build 140)
- Float update notices over the pane group without reserving space or modifying Composer layout.
- Match the compact update dialog reference and link to release notes. Remove intra-section Settings dividers while preserving major section boundaries.

## 0.3.54 (build 142)
- Simplify General Software Update settings with a Current Version heading, concise status, startup preference and manual check. Route available updates to the existing details dialog. Hide the last checked date without removing stored metadata.

## 0.3.56 (build 144)
- Route update results by check origin; manual checks suppress floating notices and Settings details use a local sheet. Coalesce concurrent requests with latest manual origin taking precedence.

## 0.3.58 (build 146)

Validate single-line field binding writes, constrain field layout, and reject multiline native dialog submissions. Preserve multiline editors. Native editing acceptance remains required.

## 0.3.60 (build 148)

- Replace automatic vault locking controls with one exclusive policy dropdown. Default to On App Restart; migrate active legacy timed or screen-lock choices.

## 0.3.62 (build 150)

- Use the original Lucide key-square artwork for SSH Keys in Settings; preserve the Vault lock icon and shared icon metrics.

## 0.3.64 (build 152)

- Enlarge the floating update notice to 310 points wide and at least 134 points high; retain the existing overlay anchor and palette. Add Lucide download and dismiss icons, release notes and direct download actions. Keep manual update dialogs unchanged.

## 0.3.66 (build 154)

- Redesign the manual update details sheet to 440 × 180 points with a 10-point corner radius, 16-point padding, version labels, release notes, Close and Download. Retain existing theme colors and floating update notice. Native macOS acceptance remains required.
