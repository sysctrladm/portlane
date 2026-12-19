# Portlane v0.3.10 acceptance (build 98)

- Verify uniform title bar color across sidebar and workspace in Light and Dark, sidebar shown/hidden, locked/unlocked, resize and fullscreen. No toolbar geometry changes.
- Quit, paste, notices, close/bulk close, delete host/folder/snippet, trusted hosts, SFTP delete and Composer Run: verify safe initial focus, Tab/Shift-Tab, Return/Enter and Space, Escape, held keys, disabled actions, cancellation and restored terminal focus. Check password fields, reveal controls, Touch ID, text editing and form shortcuts remain usable. Native GUI acceptance required.

---

# Portlane v0.3.8 acceptance (build 96)

- Native title bar: switch Light/Dark in Settings while macOS uses the opposite appearance; verify title contrast, matching panel background, active/inactive traffic lights, drag, resize, fullscreen and restored size. Repeat after relaunch and vault lock/unlock. Confirm no change to toolbar or tab geometry, settings panels or close confirmation.

- Check bulk close actions on first, middle, last and inactive tabs, pagination and split panes. Verify exact targets, disabled empty actions, confirmation cancellation, changed targets, running commands, SFTP transfers, vault lock and confirmation preference disabled. Native macOS acceptance required.

---

# Portlane v0.3.6 acceptance (build 94)

- Multiline paste: Cancel initially focused; one Tab selects Paste; Shift-Tab reverses; Return on Cancel or Escape cancels; Return on Paste confirms once on release. Check held keys, clipboard changes, vault lock, and focus restoration. Other destructive dialogs retain previous behavior.
- Duplicate Tab: right-click or Tabs menu, Command-Option-Shift-D by default (Command-Shift-D remains vertical split). Check adjacent insertion, pagination, independent SSH/SFTP/local sessions, SFTP directories and fallback to home, local shell-reported directory when available, serial disabled, locked vault and custom shortcuts. Native macOS acceptance required.

---

# Portlane v0.3.5 acceptance (build 92)

- In SSH, Serial and Local Terminal, select a full screen of numbered lines. Check the top and bottom margins are equal (allow a backing-pixel rounding difference). Default padding is 10 points on both axes; explicit stored settings are retained, and Reset Terminal Appearance restores 10/10. Check custom padding, both themes, several fonts and sizes, Retina and non-Retina displays, resizing, both split orientations and Composer opening/closing.
- Compare `stty size` at the same vertical pane size and font against v0.3.4; the row count must remain unchanged. Column count may differ with the new horizontal default. Confirm the scrollbar spans the entire pane, caret and mouse hit-testing align with text, selection extends correctly at both edges and v0.3.4 adaptive scrolling still works. Test full-screen applications, startup and live font changes, including extremely narrow/short panes. Native SwiftTerm compilation and GUI verification required.

---

# Portlane v0.3.4 acceptance (build 91)

- In SSH, serial and local terminals with long scrollback, drag a selection just beyond either vertical edge and hold still. Verify gentle scrolling, then increase distance to about 25, 75 and 175 logical points where feasible; nominal speeds are 20, 40, 80 and 160 lines/s. Verify responsive deceleration and reversal, selection anchors, wrapped lines, scrollback bounds and copying. Narrow and asymmetric split panes must not scroll another terminal.
- Verify scrolling stops on returning inside, releasing the mouse, changing focus or tabs, closing the pane, locking the vault, deactivating the app and opening a modal/sheet. Confirm ordinary wheel/trackpad scrolling and mouse-aware remote applications are unaffected. Test both themes without cursor or UI changes. Native macOS compilation and interaction testing required; Linux core tests validate only timing/geometry policy.

---

# Portlane v0.3.3 acceptance (build 90)

- Lock the workspace vault in both themes, with Touch ID enabled and disabled. Hover the Show Password eye and compare with Touch ID: neither should draw a gray background. Toggle reveal twice and verify the original accent/muted eye colors, unchanged icon and hit area, Show/Hide Password tooltip and VoiceOver label, restored text-field focus, Return submission and disabled state while busy. Repeat on both fields of a new vault on a disposable account; other toolbar hover effects and native modal controls must remain unchanged.
- Confirm v0.3.2 SFTP header removal remains intact.
- Native macOS build and visual acceptance required.

---

# Portlane v0.3.2 acceptance (build 89)

- Open an SFTP tab in both themes and split orientations. Local and Remote toolbars start directly below the tab strip, without an intervening host-name/folder-icon header. Verify the active tab still identifies the host, and file-list space increases by the old header height. No changes to toolbar dimensions, icons, path fields or file-list alignment.
- Connect to an SFTP host with delayed authentication. Verify the mini Connecting spinner appears next to Remote during pending/opening only, and disappears on connected, failed or disconnected. The local directory loading indicator remains independent. Verify connection failure details, Reconnect, footer status, transfers, cancellation, keyboard focus and file operations are unchanged. Test minimum supported pane width and VoiceOver.
- Native macOS build and visual acceptance required; Linux syntax and core checks do not validate SwiftUI rendering.

---

# Portlane v0.2.64 acceptance (build 76)

- On a fresh installation, create and unlock the vault. In Settings → Credential Vault, verify the section is titled Auto Lock and Enable Auto Lock is unchecked. Both dependent controls must be disabled, with their saved values visible. Relaunch and confirm the master checkbox stays unchecked. Manual lock and authentication at launch still work.
- Upgrade from v0.2.63 with each previous combination of Mac lock and inactivity timeout. Confirm the effective protection is preserved and the master switch reflects whether either trigger was previously active. An existing vault with no stored Mac-lock choice retains its former default. Toggle the master off, verify neither automatic trigger locks the vault, then enable it and verify both saved choices are restored. Check Never, manual locking, settings reset, backup/restore, and application identity migration. Do not change the vault files or encryption.
- In a connected SSH terminal with ordinary shell mouse mode, verify right-click, Control-click and trackpad secondary-click show a native Copy / Paste / Select All menu. Copy must be disabled without selection; Paste must be disabled when disconnected or when there is no text on the clipboard. Test single-line and multiline paste with confirmation on and off; no paste may bypass the existing vault/clipboard checks. Test Copy and Select All and keyboard shortcuts independently.
- With several screens of terminal output, begin a selection and drag beyond the top and bottom of the viewport. Hold the pointer stationary outside the edge: the viewport should continue moving and selection should extend. Move back inside, release the button, switch tabs, close the pane, lock the vault, and deactivate the app: scrolling must stop. Check scrollback limits, narrow split panes, padding, wrapped lines, normal trackpad scrolling and text copying. Test both local shells and SSH/serial terminals.
- Run a full-screen mouse-aware remote application (e.g. vim with mouse enabled) and verify mouse events still go to the program instead of a Portlane context menu or selection timer. Confirm normal local selection and the menu resume after leaving the program. This change does not alter SwiftTerm's reporting rules.
- Native macOS build, menu routing and actual selection behavior remain pending. The exact pinned SwiftTerm source could not be fetched in the Linux authoring environment; current public documentation was used as a reference, not proof of the pinned API. Native CI must compile before packaging, and manual GUI acceptance is required.

Linux verification: 294 core tests executed (291 passed, 3 skipped, 0 failures); 18 stability and 10 Lucide fixture tests passed. Swift application syntax parsing passed. The Linux package does not compile the AppKit application target. Dependency and installer inputs are unchanged.

---

# Portlane 0.2.51 testing

## Current release acceptance (build 63)

- On a disposable account, check the Create Credential Vault and Unlock Credential Vault cards in Light and Dark with all six supported accent colors. Confirm the full-width primary action follows the shared Portlane button style, the fields use the shared form surface, focus and eye color follow the saved accent, and the card remains centered and 350 points wide. Verify enabled, disabled, pressed, busy and error states, independent password visibility, Return, and Touch ID fallback. No change to vault password policy, creation, unlock or locking behavior.
- In Settings → Credential Vault, enable Touch ID. Confirm the titleless centered native card has the same width, padding, colors and typography as the unlock page; a fingerprint header instead of Onyx; a single secure field and eye; equal-width neutral Cancel and accent Confirm. Check empty password disables Confirm, a wrong password shows an error without closing, visibility toggle retains input and focus, Escape/Cancel leaves biometric settings unchanged, correct password invokes the existing system biometric flow, and cancellation/failure of that flow retains existing behavior. Lock during the modal and verify the existing modal cancellation gate. Disable Touch ID and other vault dialogs retain the previous presentation and behavior.
- Verify normal Settings form fields, shared buttons, other native dialogs, startup authentication, lock shortcut and auto-lock still work. Run the v0.2.50 acceptance below for regression coverage.

Linux verification: 271 core tests executed (268 passed, 3 skipped, 0 failures); 10 Lucide fixture tests passed. Application Swift syntax parsing passed. Native SwiftUI/AppKit type checking, rendering, actual modal interactions and Touch ID remain pending on macOS.

## Previous release acceptance (build 61)

- Verify app-owned button and action labels have no trailing ellipsis (including Choose File, vault actions, workspace menus and SFTP Rename/Delete). Loading/status text, text-field placeholders and system-owned controls remain unchanged.
- With multiple scripts, verify each row has the existing Open In Composer icon and a red trash icon using the shared toolbar hit area. Click Open In Composer to populate the editor; right-click the script row and confirm no custom menu appears. Click each trash icon in turn, cancel once and then confirm deletion of the intended script only. Verify at both sidebar width limits and in both themes; script deletion retains its confirmation.
- Open Command Composer with a selected host, a different host and no selected session. The left footer label is absent; Clear, Copy, Send To Terminal, its disabled state and the explicit send confirmation remain unchanged.

- In both Local and Remote lists, verify immediate selection on mouse-down, right-click/control-click selecting an unselected row before the menu opens, right-click preserving a multi-selection, Command-click toggle, Shift-click range, and double-click directory navigation. Test visible/hidden rows, scrolling, both transfer modes (floating card controls must not select underlying rows), split SFTP tabs, drag-and-drop, and menu actions on the highlighted items. Verify no file I/O is triggered by selecting a row.
- Settings → General → Confirmations: both new checkboxes use the shared checkbox style and default to checked. Toggle each independently and test Cmd-Q, main window close, tab close and split pane close (including active transfers); confirm disabled options skip only their own prompt. With quit confirmation enabled, idle exit remains unprompted. Check preference persistence, reset, backup/restore and old backups; delete/overwrite protections and modal guards remain unchanged.

- Open Settings → SFTP → Transfer Display. A clean or upgraded preference defaults to Floating Card. Select Bottom Bar and relaunch; the choice must persist. Reset configuration or restore a legacy backup without this key to recover the default; restore a current backup to recover its saved mode. Verify the selector matches the existing theme-switch geometry.
- In both themes and with each accent, start an upload/download, change display mode while it runs, and verify progress, speed, percentage, cancellation and connection state continue without restarting the transfer. Floating Card sits at the bottom right above the fixed file-count footers, is opaque, and does not resize the list; its controls must be clickable and clicks outside must reach the file browser. Bottom Bar spans both panes directly above the same footers, shrinking only the lists. Verify minimum window width, asymmetric split widths, split sessions, tab switching and collapse of Scripts. The temporary area disappears entirely when idle.
- In both modes verify success/cancellation notice timer pills, hover pause, detail popover, close button and automatic disappearance. Switching modes during a notice closes the old popover and resumes its existing remaining timeout rather than starting a new countdown. Reopen details in the new mode and verify partial-file warning remains selectable. Persistent connection failures and Reconnect remain in the header; operation-error dialogs stay unchanged. Do not introduce ETA estimates or transfer history.

- Verify the Quit Portlane, Close Tab and Close Pane titles have no question marks; messages, button labels and cancellation behavior are unchanged. The vault title is Unlock Credential Vault; its action remains Unlock Vault.

- At normal sidebar widths, verify the Filter Connections bottom separator aligns with the SFTP connection header (32 points), including connection failure and both transfer display modes. Narrow sidebar retains its existing two-row layout.
- Connect to a disposable Linux host via saved password, interactive password, key, agent and jump host. Verify CPU from two `/proc/stat` samples, memory from MemAvailable, disk from `df -P /`. Refresh approximately every five seconds, show dashes for unavailable readings, and do not write to the terminal or start another authentication prompt. Test SFTP-only accounts and MaxSessions=1 (unavailable, no disconnect), switch tabs rapidly, close and reconnect while sampling, and cancel a large SFTP transfer while the monitor is active. Verify private socket cleanup, no reusable cross-tab master, and no new login if the socket disappears. Serial/local terminals must not run remote commands. Test light/dark themes and minimum width. The native loopback test exercises the private control socket with a separate command channel.

- Use disposable local/remote data. From context menus, SFTP menu/shortcuts and internal drag-and-drop, verify upload/download starts with no confirmation. Delete still shows the existing confirmation; mkdir/rename still collect names. Try a destination collision in each direction and verify the original file is untouched and the healthy SFTP session remains usable. A conflicting directory is not merged or overwritten. Repeat cancellation and verify the compact notice and partial-file warning.
- Connect via password, key, agent, jump host and custom SSH config. The selected footer must not show Connected or start the timer until OpenSSH's explicit post-authentication marker arrives; reject credentials/host keys and verify no timer. Test the saved-password acceptance hook still saves only after authentication. Confirm the marker is removed after readiness, stop or exit. A failed marker setup should show Process Running without claiming authentication. Verify the timer itself sends no remote commands or telemetry. Confirm user-configured LocalCommand cannot replace the fixed marker command.
- Select different SSH, SFTP and Serial tabs and split panes; each timer starts at its own readiness event, updates once a second, stays running during transfer/cancellation, hides on failure/disconnect, and starts fresh after reconnect. Local terminal has no connection timer. Check very long host names, both themes, minimum window width and alignment: same 28-point single footer, original left controls, no hostname, host counter, UTF-8 or wall clock. Right group is CPU · Mem · Disk, divider, timer, status dot.

- In light and dark modes, verify the SFTP header shows the folder icon and host name, without duplicate connection status text or a Hidden Files checkbox. Preserve the existing connection spinner, Reconnect action and footer status. Both file toolbars have the same 16-point eye glyph with a standard 28-point hit target and a subtle separator before Parent Folder. Each toggle affects only its own pane: neutral when hidden, accent when visible. Switching one off removes only its own hidden selections. Test independent state across reconnect/tab switching, source-pane filtering for drag/drop, and the existing global keyboard shortcut (shows both if either is hidden; hides both if both are visible). Check narrow split widths, keyboard and accessibility labels, and light/dark or custom accent colors.
- Cancel an upload and download: verify the compact 34-point Bottom Bar notification row or the bottom-right Floating Card notification with a subtle accent-tinted inset surface, leading information icon, small separator, and standard 16-point close glyph with 28-point hit target. A small seconds pill (8s or 5s initially) precedes a subtle separator and the close icon. Verify whole-second countdown, pause/resume, no ring or progress line, and no pill on persistent connection failures. The leading icon opens the full selectable partial-file warning when details exist, without a separate Details button. Cancellation notices automatically disappear after eight seconds; success notices after five. Hover and Details pause the existing timer without resetting it. Dismiss manually, switch tabs, or begin another operation; confirm existing behavior is retained. Genuine connection failures retain diagnostic details and Reconnect, without a dismiss action or automatic timeout. Verify the existing progress values, cancellation, remote session, file selections and errors are preserved in both display modes.
- Collapse Scripts while an SFTP tab is selected. Local and remote footer top edges, text/control centers and bottom edges should align with the Scripts header at normal and Retina scaling. Repeat during transfer progress, cancellation, window resize, split panes and tab switching; Bottom Bar reserves space above the footers; Floating Card overlays the file list and leaves its dimensions unchanged. Verify the existing Scripts/Command Composer layout is unchanged.

- On a disposable SSH host, navigate to a non-home remote directory. Cancel a large upload, download, and recursive folder transfer after progress begins. The status should change to Cancelling, then Connected with a compact Transfer Cancelled notice; the transfer bar disappears only after the current request and handle cleanup finish. The remote directory stays selected, both lists refresh, and no Reconnect button appears on a healthy transport. Start another transfer immediately after cleanup, and repeat cancellation. Test cancellation near the end of a transfer, preserving files already published. Confirm cancelled downloads leave no local staging file and cancelled uploads may retain a hidden .portlane-<UUID>.part file, without overwriting existing files or restarting the transfer. If the server stops responding or the connection is lost, verify a genuine failure is reported and reconnect is offered. Verify manual tab close still terminates the underlying connection.

- Compare Settings horizontal and sidebar separators against Unlock Vault dividers in both themes. They should be subtle and neutral. Verify the empty-password Unlock Vault action remains disabled but its label is readable with each accent; enter and erase a password, test valid/invalid submissions and Touch ID. Confirm no change to other button styles or dialog geometry.

- In light and dark modes, compare the flat content background of Quit, Close Tab/Pane, Unlock Vault, Clear Logs, delete/import dialogs, Settings/About, SSH authentication and host-key verification against the workspace toolbar/sidebar panel. Check header/body/footer, dividers, text and secure-field colors, with no system-colored sheet margins. Toggle the application theme (including when different from macOS) and reopen every dialog. Verify red destructive buttons and selected accent are unchanged, titleless close/unlock panels stay titleless, Cancel/Return/Escape preserve the app and sessions, and Touch ID and native file pickers retain OS behavior. Custom terminal palettes must not affect dialogs.

- In both themes, trigger Quit using Cmd-Q and the main close button with active sessions or file transfers. Verify a Portlane-styled native modal instead of NSAlert: title, two separators, explanatory text, neutral Cancel, red Quit Portlane. Repeat with a non-mint accent: the destructive action must remain red. Return/Enter and Escape cancel; deliberate activation of Quit closes the application once. Verify no prompt when no active work exists, and no stacked prompt over an open dialog. Test centered placement, fullscreen, and a Settings child window open.
- Close an active and inactive tab using its close button, Cmd-W, and context menu; close a pane using its toolbar action. Confirm matching header/body/footer layout, red Close Tab/Close Pane, neutral Cancel, keyboard cancellation and exact-target behavior. Cancel preserves sessions and pane structure. Clear Logs and other shared confirmation sheets should retain their existing action roles while matching the new spacing and separators.
- Lock the vault and initiate a saved-password connection or unlock from Settings. Check title Unlock Credential Vault, no logo in the content, helper text, visible Master Password label, blank secure field (no duplicate placeholder), vertically centered typing, optional Touch ID inside the right edge, footer separator and neutral Cancel / accent Unlock Vault. Test empty input, valid and invalid password, Return, Escape, Touch ID success/cancellation/fallback, progress and errors, light/dark mode and keyboard/VoiceOver navigation. Check the existing create/change/restore vault dialogs for regressions.

- Open Settings in light and dark modes. Verify eleven sections, no Connections navigation item, and no blank content when switching among the remaining sections. Security retains its existing toggles and trusted-host management plus concise SSH configuration guidance. Verify Settings still opens centered and fixed-size. Test SSH password/key/agent authentication, SFTP, and forwarding restrictions; no transport logic should change.

- Run `bash Scripts/remove-retired-assets.sh --check` and confirm only Onyx branding source assets remain. Build from the original release baseline plus the update and cleanup script. Inspect the built bundle: AppIcon.icns is generated from Onyx and Onyx.png is the only application-icon PNG. No old icon selector in Appearance. Check Dock, Finder, app switcher, About, vault unlock and SSH/host-key prompts after replacing the old app. Old icon preferences must not reappear after restore/reset; other settings and existing credentials remain untouched.
- With Confirm Before Quitting Portlane checked, open two split panes with local, SSH, serial and SFTP sessions. With an active transfer (use disposable files), click the main red close button, use File → Close Window, then Cmd-Q separately. Each action should show one native confirmation; Cancel/Return keeps the same workspace and sessions, and confirming Quit exits once. Test with only disconnected/failed tabs and with no tabs: no unnecessary exit dialog. Attempt exit during an existing sheet; it must not stack another prompt. Confirm native window delegate callbacks, Settings child panel ordering and stored window size remain intact.
- With Confirm Before Closing Connections checked, re-run the v0.2.29 tab/pane close acceptance: the first click must target the correct tab, Cancel must preserve it, and confirmation must not close newly added tabs. Verify shortcuts, reconnection, serial, vault/Touch ID, SFTP operations, diagnostics and the v0.2.31–0.2.32 window behavior.
- Export a diagnostic report and inspect `system-info.json`: version 0.2.49, build 61, macOS and architecture. No stale hardcoded version or additional private data.
- CI: prepare pinned Lucide 0.468.0 and run the native renderer self-test. Download `Portlane-Lucide-Vendor` from that trusted run, extract into Vendor/Lucide and exercise `bash Scripts/prepare-lucide.sh` without npm/PyPI access. Check that the generated source and license match the artifact and that tampered/stale manifest files fail before compilation. The original source ZIP does not contain the artifact yet. Verify universal binary, signature, DMG and release. 
- Native macOS type checking and GUI acceptance are required before calling this release stable. The Linux tests cannot exercise AppKit or SwiftUI.

## Archived test history (previous versions)

The following entries document prior release acceptance. Historical icon selectors, counts and version numbers are not current requirements; the checklist above supersedes them.

### Portlane 0.1.6 testing

## Local verification

Swift 6.2.1 Linux core package: 41 XCTest cases registered, 39 passed, 2 skipped, 0 failures. The skipped cases require installed OpenSSH `ssh` and `sftp-server` binaries. All previous tests were retained, with an additional Onyx selection/resource test and updated icon-list expectations. All application Swift files were syntax-parsed; shell scripts were syntax-checked. All four icon PNGs are 1024 × 1024 RGBA; Onyx has a pixel-identical alpha channel to Graphite, and the original three icon PNGs are unchanged. The new Onyx image is entirely monochrome. Native SwiftUI/AppKit type checking, layout, keyboard and VoiceOver behavior are not verified locally.

## macOS acceptance checklist

1. Build on GitHub Actions. Verify tests, password-helper self-test, both CPU slices, ad-hoc signing and artifact creation. Record whether the SFTP integration test ran or skipped and whether both fonts bundled.
2. Launch on the MacBook Air M2; verify Keystone icon, sage folders, mint title/tab accent, all controls aligned. Change alternate Dock icons and accents, restart, verify preferences persist. Toggle sidebar with Command-B.
3. Existing hosts and saved passwords survive upgrade. JSON export/import in Settings, old JSON imports, duplicates and per-host theme overrides. Check that exports contain no passwords.
4. Single-click host selects, double-click opens SSH. Test valid saved password, unsaved password, key/passphrase, unreachable server, host-key prompt and cancel. Check terminal rendering, tab switching and both split directions. A mint SSH icon means process running, not confirmed authentication.
5. Sort both folders and hosts, drag to reorder and move hosts between folders, restart. Verify Quick Connect with custom port, no-save and save options, rejected command flags and invalid input.
6. Settings -> Terminal: verify all palettes, ANSI output using `printf`, font/size change, custom palette and per-host override. Verify bundled fonts appear if packaged.
7. On a disposable test server/account, open graphical SFTP from saved host. Verify local and remote lists, editable paths, folder navigation, hidden items, name/size/date and permission tooltips. Test password/key auth. Check unknown fingerprint before accepting. Verify upload/download on files with spaces and non-ASCII names, recursive directory transfer, selection, drag/drop, speed/progress/cancel, rename, mkdir, empty-dir removal and local Trash. Confirm an existing destination is not overwritten. Test disconnect during a transfer and switch back to SSH.
8. Confirm all actions work at actual 13-inch screen size. Capture screenshots and error messages for layout, login or file-operation bugs. Avoid posting real passwords or keys.


## v0.1.3 visual regression checklist

- In Appearance, compare the visible edges of the Dark/Light selector, accent dropdown and icon dropdown; all share the 34 pt row height and right-column boundaries. Verify the accent swatch displays the actual color in both themes. Open a selector, choose an option, dismiss it, and repeat with keyboard navigation.
- Edit an existing host, verify aligned input and secure fields, folder selector, saved password, and form buttons. Check Quick Connect, new script, import review and SFTP operation sheets.
- Choose Nord with a light interface and Portlane Light with a dark interface. Verify the margin matches the terminal background on all sides. Change horizontal/vertical padding, resize the window, switch tabs and split panes. Verify local and remote prompts stay visible, full-screen terminal programs fit, and normal SSH sessions no longer show the permanent help banner.
- Compare the default and all alternate icons against native Dock icons and the application switcher. Quit the old app and replace the app bundle before checking; macOS may cache icon images.
- Open SFTP and check that no transfer toolbar/bar is visible when idle. Start upload/download by dragging, right-clicking, or the SFTP menu/shortcuts. The compact progress bar appears only while transferring; cancel it, check the cancellation status and no permanent bar. Check failure alert and no-overwrite behavior. Verify the SFTP shortcuts target only the selected session, including when two panes are open.

## v0.1.4 visual regression checklist

- Start a transfer in light and dark mode, verify the cancel icon is centered on the lower progress-bar row. Confirm it cancels a live transfer and the bar disappears when idle. Test both upload and download.
- Generate enough scrollback to require scrolling. Check the native scrollbar is at the pane's right edge, spans the pane height, and has no opaque white slot in a dark terminal. Test dark terminal/light interface and the reverse. Drag the thumb, click the track, use the trackpad, switch tabs repeatedly, resize, and test horizontal and vertical split panes. Check that changing padding does not move the scrollbar and that fullscreen TUI apps still use the correct PTY dimensions. Overlay scrollbar visibility and exact appearance require native verification.
- In Appearance, verify only Graphite, Titanium and Keystone are selectable; Finder remains Keystone. Upgrade with each legacy icon setting and confirm the retained options migrate, removed choices fall back to Keystone, and the choices persist across relaunch. The three retained PNG resources are byte-for-byte unchanged. Check the bundle contains only those three icon PNGs and the default ICNS.
- When using the update archive, explicitly remove the two retired PNGs from the working tree using the README command. ZIP extraction cannot delete existing files.

## v0.1.5 visual regression checklist

- In a local shell run `for i in {1..200}; do echo "line $i"; done` (zsh/bash). Confirm the scrollbar is visible even after waiting, aligned with the pane edge, and thumb movement changes the scrollback. Repeat over SSH, with a dark terminal/light interface and vice versa; switch tabs, resize and split panes. Test trackpad scrolling, dragging the thumb, and clicking its track. Verify padding remains unchanged and full-screen terminal programs receive correct dimensions. An empty or non-scrollback alternate buffer may show a disabled control rather than a movable thumb.
- Compare General -> Sidebar width with Terminal -> Font size, Horizontal padding and Vertical padding. Track/thumb/fill, row height and value-label alignment should match; no tick marks. Verify keyboard adjustment, endpoint values and preference persistence.
- On a disposable SSH/SFTP test account exercise the password dialog when askpass is invoked: compare its 34 pt controls with the host editor, dark/light appearance and alternate accent. Verify autofocus, masked input, reveal/hide, Enter, Escape and Cancel. Verify the original server prompt is displayed, and first-use host-key verification still requires an explicit response. Confirm an incorrect password cannot silently succeed; test saved-password broker and key passphrase flows. Terminal-native password prompts are unaffected. The custom modal's native rendering and actual keyboard behavior are unverified locally.
- For this update no resource deletion is necessary when upgrading from v0.1.4. Retained icons and SFTP transfer layout must remain unchanged.

## v0.1.6 acceptance checklist

- In New/Edit SSH Host, test a valid direct password, wrong password, unreachable host, saved password, SSH key/passphrase and unknown fingerprint. Confirm Success/Failed appears in the editor, no tab is opened, no draft is persisted and no password changes are made. Hover Failed for the reason. Change a field to clear the result; test again. Cancel during a prompt and verify the temporary process/socket and popup are cleaned up. Verify timeout and retry. Test a network appliance without a Unix shell.
- Disconnect an SSH session: only the text Reconnect button remains. Check normal saved-password use and retry after an incorrect stored password; verify the fallback prompts and does not update the Keychain. Test key authentication, unknown host keys and cancellation.
- Scroll New/Edit SSH Host in both themes. The scrollbar should sit at the right edge of the scrolling form with header/footer fixed and existing control alignment intact. Check the result and footer at 13-inch screen size.
- All native UI and actual SSH integration tests are pending on macOS.


## v0.1.7 acceptance checklist

- In the New/Edit Host form, compare left and right borders of Folder, Username and other 34 pt fields. Type a nested folder path, choose Root and an existing folder from the embedded icon menu, and save/reopen. Verify keyboard navigation and disabled state during Test Connection. In Key/Automatic authentication, enter a key path and choose a file via the embedded icon; cancel the picker and verify the draft is unchanged.
- Settings -> SFTP: verify the default directory field lines up with other form controls; choose a directory and confirm the setting persists.
- Verify the six application checkboxes (Keychain saving, General sidebar visibility, Quick Connect save, import replacement, SFTP settings hidden files, and SFTP toolbar hidden files). Check unchecked/checked, hover, disabled state, keyboard focus/Space, VoiceOver announcements, and label clicks in light/dark mode and with each accent. Confirm toggling still changes the original setting or draft. System-supplied controls are intentionally unchanged.
- Select Onyx in Appearance; compare with Graphite at Dock and application-switcher sizes. Confirm near-black and white recoloring, same silhouette, persistence across relaunch, and authentication popup artwork. Check all three prior icons and fallback from retired icon names. Finder remains Keystone. Check the built bundle includes Onyx.png.
- Recheck v0.1.6 inline connection testing, text-only Reconnect, saved credentials, terminal scrollbar and graphical SFTP. No SSH/SFTP engine changes in this version.

## v0.1.8 acceptance checklist

- New Folder from sidebar and from New/Edit Host: verify matching 34 pt input/action controls, equal minimum button widths, mint/selected-accent Create, focus, Return/Escape, disabled empty Create, invalid and duplicate path feedback. Test nested paths, cancellation, and explicit folder persistence even if the host editor is later cancelled. Confirm storage failures are shown without dismissing the folder form.
- Open all form choices in General, Appearance, Terminal, Import & Export and host editor. Confirm native compact menus replace the arrowed popovers; choices and checked selections work with mouse and keyboard, in both themes. Check that closed control height and width still match text fields and that all font names can be reached. Native menu highlight colors may follow macOS rather than the Portlane accent.
- Folder selector: choose No Folder, existing nested folders, and New Folder…; verify a newly created folder is immediately selected, no host is saved until Save Host, and existing host IDs/passwords remain untouched. Import a nested host path and verify implicit parents are listed. Test cancellation and invalid/duplicate paths.
- Compare folder and terminal icons at the same sidebar depth; check alignment, visual size, open/closed symbol and accent state, nested indentation, sorting and drag-and-drop. Verify host session colors are unchanged. Check Settings sidebar labels fit.
- Review New Script, host editor, Quick Connect, import review, SFTP mkdir/rename/delete/upload/download, error notices, delete host/folder/script and command-send confirmation; verify shared button geometry, cancellation, disabled states, and that destructive/command actions require explicit activation. Confirm native SSH askpass still masks credentials and host-key verification works. Native file/save/security panels are intentionally unchanged.
- Recheck live SSH, SFTP and terminal scrolling. All application UI tests and macOS compilation remain pending; the Linux test suite does not type-check SwiftUI/AppKit.

## v0.1.9 acceptance checklist

- Expand and collapse each folder in dark and light themes. The expanded symbol must remain visible: open folder if the SDK provides it, otherwise filled native folder in the selected accent. Verify nested indentation, host icons, sorting and drag-and-drop.
- Check every FormChoice in Settings and host editor: 34 pt bordered full-width closed field, trailing chevron, full-field click target, selected text/swatches and native menu anchored below, selected checkmark, mouse/keyboard selection, Escape and disabled state during connection tests. Check long font lists and near screen edges. Verify Folder -> New Folder opens the editor and automatically selects the saved folder.
- New Host: Save disabled initially. Test blank/whitespace names, address, username; blank, nonnumeric, fractional and out-of-range port; then valid inputs. Test Connection can run without display name but must reject invalid connection fields. Change port after successful test to reset indicator. Confirm Enter cannot save invalid draft.
- Test Password mode with empty interactive password, save-to-vault enabled without password, existing matching credential, changed endpoint/port, and key mode without/with identity path. Verify saved passwords are not changed by tests. Existing imports and Quick Connect may still omit username.
- Linux tests do not validate AppKit rendering or compile the SwiftUI application. Native acceptance remains required.

## v0.2.0 acceptance checklist

- Enable Debug logging in Settings → Diagnostics. Open SSH, use a wrong password and a valid password, run Test Connection, initiate/cancel SFTP, resize a terminal (Trace), import/export hosts, and open a serial connection. Confirm event categories and numeric codes, no actual credentials, endpoints, paths, file names, terminal bytes or commands. View, filter, copy, export ZIP, unzip and inspect the five report files. Clear logs, disable logging, and confirm no new events.
- Connect a supported USB console adapter; verify live detection, 9600 8N1, custom baud, flow control, parity, encoding, local echo and line ending. On equipment where safe, exercise modem lines and Send Break; test port busy, unplug and reconnect. Test Port only verifies local device configuration.
- Verify serial save/reopen, Quick Connect without saving, nested folders, mixed SSH/serial split panes, port exclusivity, independent terminal theme overrides, and serial-only context actions. Compare console icon and terminal icon at the same sidebar depth and tab size in light and dark modes.
- Verify JSON and CSV serial profile roundtrip and existing SSH host/Keychain compatibility; OpenSSH export omits serial profiles.
- Linux: `swift test` and `python3 Scripts/test-serial.py`. The serial integration test compiles the real C transport and uses virtual PTY pairs for configuration, bidirectional transfer, CRLF, local echo and peer closure. GitHub Actions runs the same checks on macOS before packaging. Physical hardware, macOS SDK compilation, IOKit device discovery and UI behavior remain unverified in this environment.

## v0.2.1 acceptance checklist

- Create a nested folder with SSH and serial profiles, empty subfolders and a similarly named sibling. Cancel the deletion dialog and verify nothing changes. Delete with all contents and confirm only the selected subtree disappears, associated SSH/SFTP/serial tabs close across panes, unrelated tabs remain, and saved passwords for removed profiles are deleted. Verify no remote data or identity files are affected.
- Choose keep hosts on a nested folder and a root-level folder: all descendant profiles move to the immediate parent or root, UUIDs, credentials and active sessions remain, and empty descendants disappear. Verify an implicit parent remains when its last child is deleted. Delete an empty folder. Reopen Portlane and verify persistence.
- Check dialog counts including implicit nested folders, correct radio selection, explicit red Delete and Cancel actions, and no Return-triggered deletion. In a test workspace with a simulated storage error, verify no sessions or passwords are removed; with a simulated Keychain failure, verify the workspace stays deleted and a warning is displayed. Native Keychain and session teardown require macOS acceptance testing.

## v0.2.2 DMG acceptance checklist

- Download the Actions artifact and verify SHA-256 sums.
- Double-click the DMG; if Finder does not auto-open, open the Portlane volume.
- Confirm icon view, 600 × 320 pt content area, two aligned 128 pt icons, gray arrow, no sidebar or toolbar, and no extra visible items (with normal Finder hidden-file preferences).
- Confirm the Keystone icon and native Applications folder, with readable labels in light and dark macOS appearance. Check Retina sharpness and no clipping on a 13-inch screen.
- Drag Portlane to Applications, eject the volume and launch the copied app. Confirm version 0.2.2 and retained workspace data. Gatekeeper behavior is unchanged.
- The build must fail if the final compressed image's layout metadata, app signature, architecture or Applications link fails verification.

## v0.2.3 manual acceptance (macOS)

- Build both architectures with locked dependencies; verify final mounted DMG signature and layout.
- Fresh install: Onyx in Finder and Dock; existing explicitly selected icons remain selected.
- Save/edit/delete SSH profiles, convert to serial where supported, and test denied Keychain access and failed workspace saves.
- Verify forwarding is disabled by default; test opt-in forwarding and host-key rejection.
- Stall an SFTP server, cancel, reconnect, and verify partial-file warnings and download limits.
- Disconnect/reconnect a physical serial adapter and verify Test Port warning.
- Test multiline clipboard paste confirmation and restore a validated workspace backup.

## v0.2.4 manual acceptance (macOS)

- Save an SSH password in v0.2.3, upgrade, connect, and verify the new Keychain service and label. If authorization is denied, ensure the original item remains. Verify the new entry is used on subsequent connections.
- Delete an SSH host with the credential checkbox on, then with it off. Check Keychain Access for both service names. Repeat for a nested folder; keeping hosts must never delete credentials. Serial-only folders must not offer credential removal.
- Open Security > Manage Saved Credentials. Verify search, refresh, current and legacy entries, in-use/unused classification, cancellation, individual deletion, and bulk unused deletion. Ensure no unrelated Keychain entries are affected and no passwords are displayed. If workspace loading fails, removal must be disabled.
- Verify that a retained credential is shown as unused. Re-creating a host with a new UUID does not automatically reuse that credential; restoring the original profile may reuse it.
- Review Title Case labels in light and dark mode, verify existing sorting preferences, and confirm Onyx remains the default bundle and Dock icon.
- Linux tests exercise migration with injected stores, not actual macOS Security framework calls. Native SwiftUI compilation and Keychain integration require the macOS runner and manual acceptance.

## v0.2.5 keyboard shortcuts — manual acceptance (macOS)

- Verify all ten default assignments in Settings and corresponding menu items, including New Connection and Settings. Change Quick Connect to Command-Option-K and verify the menu, tooltip and physical key behavior without restarting. Restart and verify persistence.
- Change, unassign and restore Settings and Close Terminal Tab. Verify the old combinations no longer invoke the old actions, menus remain clickable, Close Window remains available by menu/mouse, and reassigning Command-W never closes the entire workspace. Verify menu changes when Settings is frontmost.
- Assign one action another action's shortcut, then Cancel; verify neither changes. Repeat with Reassign; verify the old owner becomes unassigned. Restore an individual default that is now owned by another action; verify explicit confirmation. Restore All Defaults must be text-only and cancelable.
- In local, SSH and serial sessions, verify Ctrl-C, Ctrl-D, Ctrl-Z, Ctrl-R, Ctrl-L, Ctrl-A/E, Option-only input and unmodified function keys still go to the terminal. Verify standard copy/paste, Quit, Hide and system shortcuts. Test function keys and punctuation on available keyboard layouts.
- Record while a terminal has focus before opening Settings; verify no recorded key reaches an underlying session, no bound action runs during recording, Escape cancels, Tab navigates, and the local event monitor stops after dismissing the recording sheet. Check light and dark mode, 34 pt reset controls, accessible labels and dynamic workspace hints.
- Linux model tests cover defaults, serialization, reassignment, reset conflicts, invalid/reserved keys and recovery from corrupt preferences. Native AppKit event routing and SwiftUI menu/scene rendering still require macOS verification.

## v0.2.6 diagnostics — manual acceptance (macOS)

- Confirm the Diagnostics page matches the approved layout in light/dark mode, 34 pt fields/buttons, shared accent-aware checkbox (as of v0.2.7), and disabled Log Level when logging is off. Verify 1/3/7/14/30-day selection persists; shortening retention prunes old chunks even with logging off. Check size indicator, Open Logs Folder and Clear Logs confirmation.
- Generate SSH, SFTP, serial and Keychain events; inspect color-coded Application Logs, search and all six severity tabs, component filtering, pause/resume, auto-scroll toggle, text selection and filtered Copy Logs. Verify logged messages do not imply an SSH process start proves authentication.
- With more than 2,000 retained events, verify the viewer limit and direct export of all retained events, regardless of filters. Inspect ZIP entries and parse both JSON arrays, including an empty log export. Check retention and 50 MB limit, no credentials or terminal contents, and restrictive report permissions. Verify export failures are reported and the UI remains responsive.
- Native SwiftUI layout, Finder opening and ditto export require macOS acceptance. Core tests cover retention policy, full record traversal, storage usage and event vocabulary.

## v0.2.7 checkbox consistency — manual acceptance (macOS)

- In both themes, compare Enable Debug Logging with Show Sidebar, Save Password, Local Echo, Security options, import/export options, SFTP Hidden Files, Quick Connect, credential deletion and log-viewer Auto-Scroll. Confirm the common 16 × 16 pt mark, 7 pt spacing, focus ring, accent contrast and disabled appearance. The Diagnostics description aligns with its label.
- Verify clicking the checkbox or title toggles logging, keyboard activation and VoiceOver announce its state and hint, and Log Level is disabled only when logging is off. Confirm retention, log viewing, clearing, exports and existing preferences are unaffected.
- Radio buttons, dropdowns, native system dialogs and accessibility representations retain their existing behavior. Native SwiftUI visual and keyboard acceptance remains required.

## v0.2.8 SSH verification — manual macOS acceptance
- Direct standard SSH, SFTP and Test Connection: unknown key offers Reject / Accept Once / Accept. Verify all acceptance buttons require the independent verification checkbox; Escape rejects and Enter never accepts implicitly.
- Accept Once then reconnect: confirm known_hosts is unchanged and dialog reappears. Accept then reconnect: verify saved key is used. Reject: confirm no change.
- Rotate a test server key; verify both fingerprints, Accept Once retains old key, permanent acceptance replaces only old same-type matching host entries. Confirm unrelated aliases, hashed entries and other key algorithms survive. Test nonstandard ports.
- Test global, revoked, CA, wildcard and custom known_hosts policies, jump host, CheckHostIP and custom alias: never bypass native trust. Verify custom configuration fallback explicitly disables Accept Once.
- Check known_hosts.portlane-backup before any edits and manager removal confirmation. Check decoded exit 255 for SSH failure.
- Native compilation, real OpenSSH KnownHostsCommand behavior and UI not tested on Linux (no OpenSSH executables).
- The existing native --portlane-self-test now also validates the real OpenSSH effective configuration, hashed-host lookup and SHA-256 fingerprint against a generated disposable test key.

## v0.2.9 local vault acceptance (supersedes legacy Keychain tests)

- Create a new vault, reject a short/mismatched master password, unlock with the correct one and reject the wrong one. Confirm previous Keychain entries remain untouched. Test on a throwaway workspace first.
- Connect to a test SSH server with password mode and saving enabled. Enter a wrong password, then the correct password; only the accepted password should persist. Repeat with a changed server password, opt-out, Cancel, timeout, host-key rejection, MFA and password-expiry challenges. Check SFTP too. Confirm Test Connection never changes the vault.
- Test Never, timed locking, manual lock, quit/reopen, optional sleep and screen-lock policies, and in-flight authentication during lock. Active SSH/SFTP sessions should remain open.
- Enable Touch ID, lock/unlock, cancel biometric authorization and fall back to the master password. Test a changed enrollment and master-password rotation. Confirm exported backups require the master password on another Mac.
- Export and restore using the correct master password. Tamper with a copy and verify restore fails without modifying current credentials. Test deleting hosts and nested folders with both credential options and cancellation while locked. Verify `0700` directory and `0600` file permissions.
- Native crypto tests and callback helper self-test must pass in CI; Linux runs only platform-independent acceptance-state tests. No claim is made of completed hardware testing or live SSH authentication testing.

## v0.2.10 dialog and vault removal checks

- Create Vault: enter matching and mismatched passwords shorter than 12 characters; both show the length error in the same dialog. Enter 12+ characters with a mismatched confirmation; only the mismatch is reported. Correct without reopening and create.
- Unlock, Change Master Password, Touch ID enable/disable and Restore: invalid input stays in the popup; Cancel/Escape leaves the operation uncommitted. Confirm native Touch ID remains system-owned.
- Remove Vault while locked and unlocked: wrong password or Cancel must not delete files. Correct master password removes credentials.vault, credentials.previous.vault and credentials.before-restore.vault, clears the unlocked/Touch ID state and rejects pending credential callbacks. Verify hosts, folders, active sessions, exported backups and .lock remain. Recreate and authenticate again. Verify Return never triggers Remove Vault.
- Paste multiple lines: Cancel/Escape/Return do not paste; explicit red Paste works only with an unchanged clipboard and running terminal. Verify all new dialogs in light/dark and each accent color, including focus and VoiceOver.
- System Open/Save panels and Touch ID prompts retain native styling.


## Automatic GitHub Releases (v0.2.10 workflow update)

- Confirm that tests, native helper self-test, universal build, packaging and artifact upload all pass before the release job runs. The build token remains read-only; only the release job gets contents write and actions read.
- Check that Releases contains `v0.2.10` (or the current plist version), the correct commit, generated notes and only the uploaded DMG asset (plus GitHub-generated source archives). Confirm the release job validates the DMG digest from the build output.
- Re-run the workflow for an already released version: the release is left unchanged. A failed build or manual dispatch from a non-main branch must not publish. A conflicting pre-existing tag must fail rather than publish mismatched assets. If main has advanced, publication is skipped. A leftover draft requires manual review before retrying.
- Actual publishing requires a GitHub runner and repository permissions; it has not been exercised locally.

## v0.2.11 compact dialog acceptance

- From Settings and from a locked SSH connection, open Unlock Vault. Confirm Cancel and Unlock respond, Return submits and Escape cancels. Verify the newest typed character is read. Incorrect password expands the popup only enough for the error; correct password closes it. Try multiple retries.
- Repeat create, change password, Touch ID enable/disable, restore, remove, paste and notice. Confirm no destructive operation runs on Return, secure fields clear on dismissal, and all controls are visible on the MacBook Air display. Check light/dark and accent styles.
- Confirm Touch ID checkbox and Change Master Password are aligned on one row, and the explanatory text is below.
- Check that Actions artifact contents and uploaded Release assets contain only Portlane-Universal.dmg, and that a digest mismatch prevents publication. GitHub-generated wrappers/source archives are independent of this workflow.

## v0.2.12 first-connection acceptance

- Create a direct Password-mode host, enter a password, leave saving checked and Save Host. Connect within 30 minutes without restarting Portlane. Unlock/create the vault if needed; the SSH password should be delivered automatically on the matching prompt. Reconnect after successful authentication and verify the password is stored.
- Edit the host with a new password while an existing one is saved. Verify the new value is tried first and only stored after success. Enter an incorrect replacement, then retry with the correct value; reject/cancel/timeout must not modify the previous password.
- Save without remembering, change the endpoint or delete the host, lock the vault, or restart before connecting. No stale draft may be sent. Test Connection alone must not persist a password. Check both SSH and SFTP.
- Verify the vault create/unlock/change/remove/restore dialogs in both themes and with non-default accents. Fields should be 34 pt with a single thin border, no native blue ring, correct keyboard focus, secure masking and inline errors. Confirm Enter and Escape still work, and destructive actions require a click.
- Native helper self-test covers automatic first-attempt candidate delivery and clearing a rejected staged candidate on retry.

## v0.2.13 Scripts panel acceptance

- With fresh preferences, verify Scripts occupies one-third of the sidebar height including its header and divider. Resize the main window; check that the fraction stays constant.
- Click the Scripts heading and the down chevron: the header stays at the bottom at 34 pt and the hosts list expands. Click again or use the up chevron to restore the previous fraction. The plus button opens New Script without toggling the panel.
- Drag the horizontal divider up and down; it should track the pointer, respect the 20–50% range and save the final fraction. Double-click the divider to restore one-third. Test at minimum window size and both sidebar width limits.
- Quit and reopen in both expanded and minimized states, and hide/show the full sidebar. Verify the fraction and minimized state persist. Test with multiple scripts and scroll both lists. Verify New Script, Open In Composer, and Delete retain their original behavior. No script executes by collapsing or resizing.
- Check keyboard navigation, VoiceOver divider adjustment/reset and light/dark appearance. Native gesture routing and animation require macOS acceptance testing.

## v0.2.14 bottom alignment and DMG acceptance

- Collapse both Scripts and Command Composer. Their 34 pt headers and top/bottom borders should form one continuous bottom row above the status bar; verify at minimum window size, normal window size, both sidebar width limits and light/dark themes.
- Expand either section independently, confirm the other stays minimized at the bottom; verify the Scripts plus button, divider, script insertion into the composer, and explicit command confirmation. Switch to SFTP and back and hide/show the sidebar; no extra empty footer should appear.
- Open the newly built DMG. Confirm 600 × 270 pt Finder layout, 96 pt icons, 14 pt labels, centered gray arrow, Onyx app and native Applications shortcut. Test both Retina and non-Retina if available. Finder owns its title bar and exact rendered positions. Verify the final mounted image and DMG-only release as before.

## v0.2.15 vault unlock acceptance (macOS)

- With an existing locked vault and Touch ID enabled, open an eligible saved Password-mode SSH host; verify one compact panel appears before network authentication, with no automatic biometric prompt. Unlock with password, then repeat with the fingerprint icon; the original session should continue without clicking the host again. Repeat for SFTP, reconnect and Settings.
- Cancel the panel: no SSH process should launch for the pending request. Cancel the native Touch ID prompt: the password panel remains open and password fallback works. Disable Touch ID and repeat; the icon should be absent.
- Check empty password disables Unlock Vault, valid nonempty input enables it, Return submits, Escape cancels, wrong password shows an inline error, and fields/controls are keyboard accessible in both appearances. Test with the selected accent, narrow visible screen, and Retina.
- Verify serial/key/agent/Automatic Quick Connect modes do not prompt for vault access; first-time vault creation cancellation allows manual login without saving. Overlapping unlock requests must not create another dialog or launch unauthenticated connections. Retry the overlapping request after the first completes.
- Trigger a screen/sleep lock event while biometric authentication is pending; the stale biometric result must not unlock the vault. Verify host-key changes are still checked, and wrong SSH passwords never overwrite vault credentials.

## v0.2.16 stability acceptance (macOS)

- Restore into an existing vault with the wrong current password, correct backup password: no active-file replacement. Repeat with both correct passwords, and restore into an empty vault. Export any historical backup before the test.
- Test lock or sleep during a Working… operation; a stale result must not unlock or overwrite the vault. Test unlock/creation/change/removal/restore responsiveness, Enter/Escape and focus. Test Touch ID fallback and native dialogs separately.
- Inject ordinary backup and active write failures with Stability216Tests; review recovery copies after a real interrupted write. The active file is authoritative; full multi-file crash atomicity is not claimed.
- Open two app instances (e.g. open -n); the second must not write hosts or scripts. Quit the first and restart the second.
- Edit an active host's endpoint and reconnect. Delete a host or restore a workspace without it; an old saved tab must not reconnect to that removed profile. Verify saved-password retries, stale callback protection, and old-endpoint credential cleanup.
- Cancel an existing-vault unlock from SSH and SFTP; no pending tab should remain. Verify Command Composer cannot send before process launch; the red Send confirmation must recheck the target.
- Make script storage unwritable and save a new script; confirm the editor retains name/text and shows the error. Restore access and retry.
- Transfer nested directories and multi-file batches. Verify progress never decreases, configured total download cap is respected, exclusive publication never overwrites, and symbolic-link replacements fail. A failed upload may leave partial remote content; do not automatically delete it.
- Run `python3 Scripts/test-ssh-loopback.py` on macOS CI for real loopback strict host-key and key authentication checks; run the native password-helper self-test and SFTP subsystem tests. These do not replace live GUI/Touch ID/password authentication acceptance.
- Mount the DMG and check vertical and horizontal optical centering of icons, arrow and labels. Confirm GitHub publishes only the DMG asset.

## v0.2.17 settings and scrollback acceptance (macOS)

- On a clean preference domain, Settings → Terminal shows 5,000 Lines. Check all five choices (500, 1,000, 2,500, 5,000 and 10,000). Restart and verify persistence. Reset Terminal Appearance must not change the history setting.
- Select 1,000 Lines, open a new local shell or SSH tab, and run `for i in $(seq 1 1200); do echo "line $i"; done`. Check the oldest history rolls off after approximately 1,000 off-screen lines plus the visible screen. Select 5,000 Lines without closing the tab: its previous history must remain. Open a fresh tab and repeat with 1,200 lines; the full output should be available. Repeat with a serial device generating known numbered lines. Verify scrolling, window resizing, split panes and alternate screen behavior. Reconnect should adopt the current setting.
- Check that the SFTP settings page has no Show Hidden Files checkbox. Open a new SFTP session: both panes hide dotfiles. Toggle the browser checkbox and Command-Shift-period, then select a hidden entry and hide it again; it must not remain selected or be included in subsequent transfers. Switch between two SFTP tabs and verify each keeps its own visibility state. Check the shortcut in a split pane with an active SSH terminal, Settings and a modal dialog: no hidden-files action should run outside the active SFTP workspace. Verify existing custom shortcut conflicts remain assigned to the previous command.
- In Settings → Serial, host editor and serial Quick Connect, check Local Echo label alignment and that the checkbox is in the form's control column. Verify the saved flag, default off behavior on fresh preferences, and echo over a virtual or physical serial connection.

## v0.2.18 workspace toolbar and history migration (macOS)

- Check the My Workspace title has no buttons beside it. At default 230 pt sidebar width, verify the filter and Quick Connect, Sort, New Folder, New Connection actions share a row. Drag the sidebar down to 175 pt and back up to 420 pt; below 224 pt the actions move below the filter without clipping. Verify filter text, focus, sorting, creation and Quick Connect.
- Check Settings, separator and Sidebar toggle in the bottom-left global status bar, including with the sidebar hidden and in split panes. Confirm hover, keyboard navigation, VoiceOver, tooltips and custom shortcuts. The shortcut is not permanently displayed. Check the SFTP action and new-tab action remain in the session toolbar.
- Upgrade preferences containing 25,000 or 50,000 lines: both must become 10,000 when opening settings or a new terminal. Existing 10,000 and 1,000 preferences remain unchanged. Check that editing the setting does not shrink the history of an already-open tab.

## v0.2.19 Add menu and configuration reset (macOS)

- At 230 pt sidebar width verify only Quick Connect, Sort and + are visible. Open + with mouse and keyboard, cancel the menu, and create a folder and a connection. Check the existing New Connection shortcut and narrow layout below 214 pt.
- Customize theme, accent, Dock icon, serial defaults, shortcuts, SFTP directory, scrollback, sorting, diagnostics and panel sizes. With a vault and saved hosts/scripts present, cancel Reset Configuration and confirm nothing changes. Confirm reset and verify default values, Onyx Dock icon, collapsed composer, and preserved unsent command text, active sessions, saved data and vault settings. Open the Data Folder and inspect the unique preference backup; check permissions 0600. Repeat with a second backup and verify the first remains. Verify a backup write failure leaves preferences unchanged.
- Verify existing scrollback and connected transport parameters are unaffected; new sessions use reset defaults. Confirm no macOS restart is needed.

## v0.2.20 unified creation and configuration restoration (macOS)

- Verify the sidebar + menu shows exactly New Local Terminal, New Connection, New Folder. No ellipses or separators. Check the local terminal opens in the active split; the session bar has no + button. Hide the sidebar and verify File menu and keyboard shortcuts remain usable. Check narrow sidebar, toolbar hover/spacing, keyboard navigation, VoiceOver, and aligned glyphs in both themes.
- Reset a customized configuration, then select its backup in General → Restore Configuration. Cancel once; verify no change. Confirm and verify original appearance, sorting, scrollback, serial defaults and shortcuts are restored. Missing preferences return to defaults. Existing active sessions, vault policy, passwords, hosts, scripts, and manual ordering data remain intact.
- Verify the confirmation warns for enabled forwarding or disabled multiline paste confirmation. Select the new before-restore backup to undo. Verify the old backup remains byte-identical and the new one has permissions 0600.
- Check wrong-version, malformed, oversized, symlink, invalid setting and protected-key backups are rejected without changes. Simulate a recovery backup write failure.
- Verify the SSH host-key buttons and SFTP Create/Rename/Delete/Upload/Download confirmations use standard geometry, correct operation labels and red destructive confirmation. Run the native SSH loopback and helper tests in CI. Verify release assets remain DMG-only.

## v0.2.21 backend recovery (macOS acceptance)

Use a disposable workspace and exported encrypted backup. Verify an interruption before/after the active commit recovers the correct backup without automatically rolling back the vault. Test queued host deletion while locked, restart, unlock, and check that live matching identities are not removed. Cancel SSH/SFTP while configuration inspection is pending and verify no process launches. Change a host password while a launch is pending and verify stale brokers are discarded. Exercise Touch ID enable/disable, and a server with nonstandard SSH trust settings. With a disposable SFTP directory, test upload success, existing target, interruption, local source modification, and incomplete hidden staging files. Do not test crash or transfer failure on production credentials/files. Native CI and hardware acceptance still required.

## v0.2.22 native acceptance

1. Open a slow SSH connection; opening remains amber, and a pending spinner stays visible until process launch. Cancel unlock and ensure the tab disappears. Reconnect and verify new session ID.
2. Close an active serial tab and immediately try opening the same device: the previous process must exit before reuse. Check close-pane and reconnect too.
3. Open SFTP with a large local directory; navigate and refresh, check that only the latest listing appears, and attempt transfer during a listing. Test local and remote selection, hidden files, and shortcut enablement.
4. Open a host editor and trigger an asynchronous workspace notice; the editor should remain until dismissed, then show the notice. Test all nine workspace sheet routes and Escape.
5. Enable diagnostic logging, open SSH, serial, SFTP and Test Connection sessions, then search/copy/export by random session ID. Verify old logs are still readable and no endpoint or credentials are recorded.
6. Compare memory and UI responsiveness with many tabs and a large SFTP transfer. Verify scrollback remains intact when switching tabs and VoiceOver reads session status.

Native GUI, hardware, and performance tests require macOS; core unit tests do not establish GUI behavior or measured speedups.

### v0.2.22 CI build fix 01

- Run `python3 Scripts/test-ssh-loopback.py --self-test` to exercise the SFTP negotiation transport without OpenSSH. The peer must receive INIT while stdin stays open, and the reader must accept fragmented packets and reject truncated, invalid, oversized or timed-out replies.
- The full native loopback test now keeps stdin open until the complete SFTP VERSION 3 packet arrives, then closes it and checks the process exit status. Failures report the stage, exit status and stderr. All existing SSH trust and authentication assertions remain mandatory.

## v0.2.23 appearance acceptance (macOS)

- In Light and Dark Mode, compare Application Logs against Settings, Trusted Hosts, host editor, folder/script dialogs, SSH authentication, host-key verification, shortcut editor, and SFTP operation dialogs. Check the selected appearance also when the macOS system appearance differs. Native file pickers and Touch ID retain their system styling.
- With logging disabled, verify Pause is disabled and retained logs remain searchable and copyable. Enable logging, pause/resume, then disable logging while paused and check the status returns to Logging Disabled.
- Verify both empty states are centered; search, severity/component filters, Auto-Scroll checkbox (default enabled), copying, retention and export still function. Check severity and metadata contrast in each mode. Change the terminal theme independently and verify the log palette is unchanged.
- Core tests verify the text palette against a minimum 4.5:1 sRGB contrast ratio; actual native window color, GUI rendering and accessibility require macOS acceptance.

## v0.2.24 menu and vault field acceptance (macOS)

- Open the workspace + menu in both appearances. Confirm three existing actions and order, no ellipses, server rack symbol, aligned icons comparable to toolbar glyphs, and native selection tint. Test all actions and keyboard access.
- Enable Touch ID, lock the vault and open the compact unlock dialog. Check the inset divider is 1 × 22 pt, password text and fingerprint hit area do not overlap, and keyboard navigation and native biometric prompt remain functional. Cancel Touch ID and unlock using the password. Disable Touch ID and verify no divider or reserved accessory space. Check both appearances and validation errors.
- Core tests cover aspect-fit geometry and the secure-field accessory layout; actual native symbol rendering, focus and biometric authentication require macOS.

## v0.2.25 creation menu icon acceptance

- Core tests check the shared optical geometry and the two separate server units with left-hand indicators. The existing native app self-test now checks actual 1x and 2x raster bounds, centering and template representations for each glyph.
- Open + in light and dark appearance, compare the terminal and folder outlines with their workspace equivalents, and verify that the server is two separated horizontal units with a dot on the left of each. Verify native highlighted selection, all three actions and keyboard access. Test on Retina and non-Retina displays if available. AppKit's final onscreen image-column scaling is not covered by the raster self-test.
- The menu's order and labels, sidebar slot sizes, expanded-folder fallback, Touch ID divider and release workflow are unchanged.

## v0.2.26 icon consistency acceptance

- Compare collapsed and expanded Scripts and Command Composer chevrons side by side; both use the same path and stroke. Verify folder and dropdown arrows use the same compact geometry and that hit targets are unchanged.
- Check SFTP file rows, settings, password visibility, diagnostics and shortcut reset icons in light and dark mode. Check closed and expanded workspace folders against v0.2.24 (native SF Symbols, sage/accent colors); check the softened menu folder outline and unchanged terminal/server shapes. Check the biometric separator remains unchanged.
- Run InterfaceIconMetricsTests for centered disclosure path bounds and rotation symmetry; native visual verification is still necessary.

## v0.2.27 unified icon system acceptance

- Compare the Quick Connect, Sort, Add, Scripts Add, Settings and Sidebar buttons: common 18 pt canvas, 1.5 pt stroke, 28 pt targets. The Sort menu now uses the same native menu anchor as Add; check all sort choices and current-choice checkmarks.
- Expand and collapse a workspace folder, and compare with the New Folder menu and SFTP folders. All are outlines from the same registry, with matching scale and sage/accent state colors. Check host and nested-folder indentation, both panel headers and all keyboard shortcuts.
- Check the creation menu in light/dark mode: Terminal, two-unit Server, Folder. Actual AppKit image-column scaling and native appearance remain manual acceptance items.
- Native self-test accepts a gallery output path after `--portlane-self-test`. It checks all glyphs at 1x/2x and native creation-menu template representations. The gallery is a renderer review sheet, not a screenshot of the app. The CI workflow generates it in runner temporary storage; only the DMG is published as the application artifact.
- Check password visibility, serial, settings, SFTP and diagnostics icons; Touch ID and its separator remain unchanged. Core tests validate registry commands, dimensions, server structure and arrow rotation.

### v0.2.27 build 39 SFTP lifecycle acceptance

- Open SFTP: verify it connects once on first display, shows an opening spinner, and exposes no Connect, Disconnect or Manual Login buttons. Switch tabs during opening and after success; verify no duplicate launches. Close a pending tab and verify no later process launch.
- Test an unreachable host, rejected trust, a closed connection and a dropped transport. Verify inline details, stable failed/disconnected status and Reconnect only when ended (temporarily disabled while the old process/worker drains). Dismissing a local file-operation notice must not change the transport phase.
- Edit a saved host's endpoint or username before Reconnect. Verify the latest profile is used; a removed or converted serial profile must not launch SFTP. Verify vault lock/unlock, cancellation, rejected saved password prompting and confirmed replacement saving, and unchanged host-key verification.
- Reconnect with Hidden Files enabled and a non-default local directory: verify both persist, remote directory is freshly enumerated, and selections do not carry over. Disconnect during an upload/download, including via Cancel Transfer; inspect the interruption warning, confirm the previous worker retires, and verify no file operation resumes automatically. Test only with disposable data. Verify remote actions and transfers stay disabled until connection initialization succeeds.
- Core tests cover one-shot startup, failure, cancellation before startup and readiness transitions; native GUI, actual SSH authentication and interruption scenarios require macOS.

## v0.2.28 Codicon acceptance

- Run `swift test` for closed paths, 16-point grid, matching folder family, native compact disclosure proportions and both split directions.
- Run `swift build --force-resolved-versions --product Portlane` on macOS, then `$(swift build --force-resolved-versions --show-bin-path)/Portlane --portlane-self-test /tmp/Portlane-Icon-Gallery.png`. Inspect the native 1x/2x light/dark gallery, also available as the Portlane-Icon-Gallery Actions artifact.
- In the actual app, compare all sidebar, creation-menu, SFTP, settings and toolbar glyphs at actual display size, in light/dark appearance and on Retina/non-Retina displays. Verify native menus, hover, keyboard and VoiceOver labels; arrows should remain naturally smaller in equal 16-point slots. Check narrow split panes for toolbar fit and scrolling tabs.
- Exercise both directly visible split controls and Close Pane. With two panes, a split-direction click changes orientation rather than creating a third pane, as before. Verify SFTP auto-connect/reconnect, no Manual Login/Connect/Disconnect actions, SSH and serial behavior, vault/Touch ID and preferences are unchanged.
- Verify build 40/version 0.2.28, universal macOS executable, signed DMG and DMG-only Release asset. The native build is not verified until CI completes.

### Local v0.2.28 verification record

Swift 6.2.1 Linux core package: 196 tests executed, 194 passed, 2 skipped (OpenSSH client/SFTP subsystem unavailable), 0 failures. Application Swift sources passed syntax parsing, not macOS type checking. All shell build scripts passed `bash -n`. The pinned Codicon input reproduced the generated Swift file byte for byte. Offline Cairo raster checks of the same original outlines at 1x/2x passed for all 42 glyphs (84 checks); this does not replace the native Core Graphics self-test. Original macOS Package.resolved was restored after the Linux-only package test. Native macOS universal build, packaging and GUI acceptance remain pending.

## v0.2.29 Lucide and tab-close acceptance

1. Run `bash Scripts/prepare-lucide.sh` on macOS (requires npm and Python 3 during the build). Verify the pinned package is 0.468.0, all 42 selected SVGs generate Swift paths, and its complete license is copied into the app. No generated Codicon fallback is permitted. The converter fixture suite checks open/closed SVG paths, shapes, arcs, source coordinates, mapping completeness and fail-closed handling of unsupported artwork.
2. Run `swift test --force-resolved-versions` for semantic mappings, design grid, hit-target metrics, captured close identities, pane membership and selection behavior. Run the existing native self-test and inspect the separate 1x/2x icon gallery in Actions. Check both split directions, closed/open folders, disclosure arrows, settings, SFTP and menus in dark and light mode.
3. In the actual app, click the center and each corner of the X button on active and inactive tabs, including scrolled tabs and split panes, at normal and Retina scales. Each first click in the active app must open one dialog for the correct tab; it must not select or terminate the tab. Click Cancel or press Escape and confirm the session stays open. Confirm Close Tab and verify only that tab closes, the next/previous selection is correct, and closing the last tab shows the empty state. Test local terminal, SSH, serial, SFTP, failed/disconnected sessions, and a disposable transfer. Repeat with Workspace → Close Tab, the configured shortcut (Cmd-W by default), and the tab context menu.
4. Open two panes and request Close Pane. Cancel and confirm; test both orientations. Make sure a stale request cannot close newly added or replaced tabs. Verify the dialog cannot cause duplicate termination or close a different tab when the active pane changes. Check that the ordinary settings/editor/notice sheet flows still work.
5. Confirm version 0.2.29/build 41, universal app, complete upstream license, DMG signature and GitHub release. Native compilation, actual upstream SVG conversion and GUI behavior require CI/macOS verification.

### Local v0.2.29 verification record

Linux Swift core suite: 203 tests executed, 201 passed, 2 skipped because OpenSSH is unavailable, 0 failures. Five Python conversion-fixture tests passed. The converter CLI was exercised with a synthetic tarball in a temporary directory, not the actual Lucide archive. All app Swift files passed syntax parsing and shell scripts passed `bash -n`; the native AppKit/SwiftUI code has not been type-checked or built here. The npm registry could not be reached in this environment, so actual upstream icon generation and verification are pending macOS CI. The synthetic fixture and all generated test artwork are excluded from the delivered archives. The prior macOS Package.resolved was restored.

## v0.2.30 field and About acceptance

- In light and dark mode, unlock the credential vault with and without Touch ID enabled. Compare placeholder, focused insertion caret, masked characters while typing and selected text. They should remain vertically centered in the unchanged 34-point surface, with no clipping or overlapping the biometric button. Repeat on Retina and non-Retina displays.
- Exercise create/change/restore/remove vault password dialogs, keyboard traversal, Escape, Return, invalid-password error relayout and Touch ID fallback. Verify native secure entry, confirmation and authentication remain unchanged.
- Check plain and secure SwiftUI forms, quick connect, browse accessory fields and SFTP directory fields for consistent alignment and normal focus/typing.
- Settings → About: confirm one centered card with the current bundled version, developer Mohammad Naeim, rootprompt.ir (opens in the browser), short description, privacy note and © 2026 RootPrompt. No duplicate About heading, development-preview label, old tagline or SwiftTerm button. Verify both themes, text wrapping and keyboard access. Confirm the packaged SwiftTerm and Lucide license files remain present.
- Verify v0.2.30/build 42 via Info.plist and the new release tag; actual AppKit text baseline and SwiftUI rendering require native macOS acceptance.

### Local v0.2.30 verification record

Linux Swift core suite: 205 tests executed, 203 passed, 2 skipped, zero failures. Five Lucide generator fixture tests passed. App Swift syntax parsing, shell syntax and Info.plist validation passed. Native macOS type checking, rendering and click/keyboard behavior remain pending CI and GUI acceptance.


## v0.2.31 Settings window acceptance

- Open Settings using the status-bar gear, Portlane → Settings and the configured keyboard shortcut (Command-comma by default). Confirm there is only one window, centered on the *workspace* frame (including title bar), not the display. Reopen after closing: it centers again and preserves the last section.
- Click the workspace outside Settings: the Settings panel remains above the workspace. Activate another application: Portlane must not force its panel above that application. Return to Portlane and check that Settings is still attached above the workspace.
- Attempt to drag the Settings title bar and background, resize from each edge/corner, double-click the title bar and zoom. Settings must remain fixed at 780 × 550 content points. Close remains available. Move and resize the workspace, including between monitors and across full-screen transitions; Settings should recenter without resizing. Near screen edges, ensure the panel remains reachable. Minimize or close the workspace; no orphan Settings panel should remain. Reopen after restoring the workspace.
- Switch the interface theme from inside Settings. About should share the content area's exact background in both themes, with no contrasting card or border. Verify title bar appearance, the retained internal dividers, text layout, current version, developer and clickable website.
- Exercise configuration reset/cancel, vault password and Touch ID dialogs, trusted hosts, shortcut recording, import preview, file open/save panels and diagnostic sheets from Settings. Check modal focus and keyboard navigation. Test workspace dialogs while Settings is visible. Verify no changes to SSH, SFTP, serial, tab closing or icon rendering. Native AppKit window lifecycle and SwiftUI modal behavior require manual acceptance.

### Local v0.2.31 verification record

Linux Swift core suite: 211 tests executed, 209 passed, 2 environment-dependent OpenSSH skips, 0 failures. Six new geometry tests cover centering, resizing, multiple monitors, screen edges and the fixed size. Five Lucide generator fixture tests passed. Application Swift syntax parsing, shell syntax and plist validation passed. macOS type checking, native window ordering, presentation of nested sheets and GUI acceptance are pending CI and testing on macOS.

## v0.2.32 Diagnostics and workspace size acceptance

- Settings → Diagnostics: confirm Application Logs has two equal-height text buttons on the next line, View Logs and Open Logs Folder. No leading file/folder icons or trailing chevron. Both use the shared button style. Confirm the log viewer and Finder directory open as before, including when debug logging is disabled. Check light/dark mode and keyboard navigation. Log settings, Clear Logs and Export Debug Report are unchanged.
- Resize the main workspace to a distinctive non-default size. Quit with Command-Q and reopen; the content width and height should be restored. Repeat with the close button, minimum-size window, and a different size. Test with Settings open and with a sheet; they must never replace the saved workspace dimensions. The Settings panel remains fixed and centered.
- Resize, enter full screen, exit full screen, quit and relaunch. Repeat quitting while full screen; the stored normal workspace size must not become the full-screen dimensions. When macOS itself restores full screen, verify leaving full screen restores the normal size. On a smaller monitor, ensure the restored frame fits the visible area where the minimum content size permits; otherwise the title bar must remain accessible. Check external displays with negative coordinates and normal window zoom.
- Confirm version 0.2.32/build 44 and the universal build/DMG release. The native window lifecycle, appearance and actual quit/relaunch behavior must be verified on macOS.

### Local v0.2.32 verification record

Linux Swift core suite: 218 tests executed, 216 passed, 2 environment-dependent OpenSSH skips, zero failures. Seven new tests cover defaults persistence, invalid values, minimum size, restoration geometry and display constraints. Application Swift syntax parsing, five Lucide converter fixture tests, shell syntax and plist checks passed. Native macOS type checking and GUI/quit-relaunch acceptance remain pending. The original macOS Package.resolved was preserved.

### Local v0.2.33 verification record

Linux Swift core suite: 222 tests executed, 220 passed, two OpenSSH-dependent skips, zero failures. The old four-choice icon tests were replaced with a single migration test; three configuration compatibility tests and four exit-risk tests were added. Five Lucide generator and five vendor-manifest fixture tests passed. App Swift syntax, shell syntax, workflow YAML and Info.plist were checked. The original macOS Package.resolved was restored. Native AppKit delegate forwarding, actual quit/cancel behavior, universal compilation, GUI/Touch ID/serial/SSH acceptance and DMG verification require macOS. The upstream archive could not be fetched in this environment; the vendor export/install test uses fixtures only, and the first CI run must still generate real assets.

### Local v0.2.34 verification record

Linux Swift core suite: 222 tests executed, 220 passed, two OpenSSH-dependent skips, zero failures. Five Lucide generator and five vendor-manifest fixture tests passed. All application Swift files passed syntax parsing; shell syntax, retired asset check and Info.plist validation passed. Static navigation verification confirms eleven sidebar entries match the eleven content cases. macOS Package.resolved is preserved. Native macOS type checking, GUI and universal DMG verification remain pending.


### Local v0.2.35 verification record

Linux Swift core suite: 222 tests executed, 220 passed, two OpenSSH-dependent skips, zero failures. This covers existing workspace close identity/selection, exit risk and vault logic, not the native dialog rendering or keyboard event dispatch. The macOS application target must be compiled and the above native acceptance scenarios exercised on macOS.

### v0.2.36 native acceptance

- Start a local or SSH session, press Cmd-Q, click Cancel. Confirm the app and session remain open and usable. Repeat via Return, Escape and the main window close control. Reopen quit and click the red Quit Portlane button; confirm only that action quits. Repeat with an active SFTP transfer.
- Confirm Unlock Vault, Close Tab, Close Pane and Quit Portlane have no separate Portlane title bar in both themes. Confirm the password field accepts keyboard input and Touch ID still works; Tab navigation reveals keyboard focus and Return/Escape cancel destructive prompts.
- Confirm a quit request while another modal is visible cannot terminate the app or open another confirmation.

## v0.2.48 native regression gate (macOS, not covered by Linux core tests)

- In both file panes click the first, middle and last visible rows after scrolling; verify the clicked name and selected count, including after switching tabs and resizing the split. Right-click and Control-click unselected rows and selected multi-row groups; confirm menu targets match. Test Command/Shift selection, double-click navigation, keyboard selection, drag between panes, and cancel transfers. Use disposable files to verify rename/delete targets.
- With Floating Card visible, click its controls and verify no underlying row selection changes. Verify both themes, header alignment and 27-point rows.
- Connect two SSH hosts and an SFTP tab; wait for initial samples, switch tabs repeatedly and confirm metrics appear immediately and refresh on inactive tabs. Disconnect/close and verify sampling stops.
- In Floating Card and Bottom Bar modes interrupt SSH/SFTP/serial connections. Verify the same notice styling, no timer or dismiss action, disabled reconnect during an attempt, retained notice on failure, and disappearance after success. Verify transfer cancellation countdown remains unchanged.
- Verify Light | Dark and Floating Card | Bottom Bar ordering and that stored preferences are not reset; an unset theme preference uses Light.

- The existing macOS `--portlane-self-test` also exercises native row coordinate mapping, contextual selection and scroll-coordinate conversion. It does not replace live mouse and drag testing.

## v0.2.50 — Mandatory vault access and lock regression gate

Native macOS acceptance (use a disposable macOS account and test vault; do not test bulk trust deletion on production data):

- Fresh install: only Create Credential Vault appears; no workspace/settings/menu access. Both eye buttons independently reveal their fields, reset on submission, and use neutral/accent state. Empty, short, mismatched and incorrect passwords cannot unlock. Verify the 12-character existing policy and byte-exact confirmation. Create and relaunch in both themes; existing vault upgrades must retain the original password and records. Invalid/unreadable existing vault and orphaned backup/marker must never be treated as a fresh vault.
- Existing vault: password and configured Touch ID unlock the same encrypted vault. Cancel/fail biometric and verify the password fallback; change the master password, enable/disable Touch ID, export and restore backups; each password prompt has an independent eye icon. Check keyboard focus, Return, error text and sensitive field clearing. Verify the same centered card width in both modes and existing icon dimensions.
- Lock from footer and default Cmd-Shift-L (also reassign through Shortcuts). Verify Settings cannot open while locked and workspace menu commands, SFTP shortcuts and terminal paste are blocked. Lock with Settings, a Settings sheet, native password prompt, file chooser, workspace confirmation, minimized window and background app. Confirm no sensitive window/sheet remains exposed and no pending password mutation commits after lock. Verify no delayed focus is transferred to a terminal while locked. Verify shortcut recorder still works. Test any separate OpenSSH askpass/host-key prompt during a lock; these helper processes are not covered by the main-window gate.
- Select existing finite timeout and wait with Settings open, without interacting. Incoming terminal data, metrics, and transfer activity must not postpone locking. Keyboard/mouse interactions in the app restart inactivity tracking. Test Never, Mac screen lock, sleep followed by screen lock, display sleep without lock, and old preference migration. Confirm the single checkbox controls screen-lock events, not inactivity. Verify new install default and preserved explicit opt-out.
- Lock with active authenticated SSH, SFTP transfer, local terminal and serial connections. Verify the UI is removed but session models and processes survive; reconnect on unlock only if the underlying connection independently ended. Check file lists, terminal scrollback, metrics and transfer progress. Verify pending new connections cannot launch behind the lock. Test quit confirmation while locked.
- Trusted Hosts: use disposable ordinary, hashed, wildcard, CA and revoked entries and a search filter. Cancel Remove All; then approve and verify ordinary/hashed entries are removed regardless of filter, protected entries and comments remain, other trust files are unchanged, concurrent changes are rejected, and original file is backed up by existing save path. Verify future connection host-key checking still works.

Linux verification: 271 core tests executed (268 passed, 3 skipped, 0 failures); 10 Lucide fixture tests passed. Application Swift syntax parsing passed. The native app target, Touch ID, settings/alert teardown, timer delivery during native modal loops and helper process interactions have not been compiled or exercised on macOS. Mandatory authentication protects the application interface and existing encrypted credential vault; it does not encrypt unrelated workspace metadata or terminal history at rest.

## v0.2.52 — Unified titleless popup design (macOS acceptance)

- In both interface themes, exercise SSH password/passphrase/keyboard-interactive prompts, first-seen and changed host-key verification, quit, close connection, multiline paste, native vault password changes, enable/disable Touch ID, vault restore/removal, new/edit host and serial connection, quick connect, new folder/script, SFTP rename/delete/failure, import review, configuration confirmations, shortcut editor, Trusted Hosts, diagnostics and ordinary notices. The in-content Onyx heading and footer separator should match the existing host-key design. Independent modal panels should have no visible title bar, a rounded surface and a native shadow; attached sheets remain native and titleless. Settings is a separate window, not a popup, and remains unchanged.
- Verify original dark Onyx in the light theme, light Onyx in the dark theme, identical icon silhouette and 48-point image slot; switch theme and reopen dialogs. The installed Dock/Finder icon must remain the original Onyx. Full-window Create/Unlock Credential Vault pages remain as in v0.2.51.
- Drag a standalone modal using its header; verify clicks in fields/buttons and text selection do not drag the window. Verify key-window focus, Tab, Return, Escape, password reveal, native Touch ID prompt, parent-watch cancellation, disabled Accept/Accept Once until fingerprint is verified, changed-key warning, safe default cancellation for destructive decisions, and locking during a modal. Attached sheets move with their parent; system-owned file pickers remain untouched.
- Verify both packaged Onyx PNG resources exist, and the original Onyx alone is used to generate AppIcon.icns. Test all action paths using disposable data and a test SSH endpoint. Check long text and smaller screens for clipping, particularly the import/log/Trusted Hosts sheets and multi-field native vault dialogs.

Local verification: Linux core suite executed 271 tests (268 passed, 3 skipped, 0 failures). All app Swift files passed syntax parsing; 5 Lucide generator and 5 vendor tests passed. Native AppKit/SwiftUI type checking, rendering, drag/focus, modal/security interaction and DMG packaging remain pending on macOS.

## v0.2.53 — Titleless Settings and icon-free popup headers (macOS acceptance)

- Open Settings in both themes and with non-default accent colors. Verify the fixed 780 × 550-point titleless panel, left-aligned Settings heading, full-width separators and footer, and 34-point accent Done button. All eleven existing categories, navigation icons, controls and saved preferences must remain intact. Verify scrolling reaches the last control on each page without moving the header/footer.
- Click Done and reopen Settings; the selected section and current preferences must persist. Use File > Close Window while Settings is key; only Settings should close. Drag the Settings header, check centering on reopen and parent resize/move, full-screen and multi-monitor placement. Click sidebar/form controls without dragging. Verify keyboard focus and that attached sheets block ordinary closure and dragging until dismissed. Lock the vault while Settings and a Settings sheet are open; verify existing lock teardown remains effective.
- Exercise standalone native dialogs, SSH authentication/host-key helper panels, and attached SwiftUI sheets in both themes. Decorative Onyx artwork and its empty layout slot must be absent; headings remain left aligned and titleless. Check header-only dragging, focus, keyboard navigation, safe destructive defaults and disabled host-key acceptance until verification. Changed-key warning symbols, functional icons, About branding, startup/locked-screen icons, Dock/Finder artwork and system-owned prompts remain unchanged.

Local verification: Linux Swift core suite executed 272 tests (269 passed, 3 skipped, 0 failures), including the new Settings layout capacity test. All application Swift files passed syntax parsing; 5 Lucide generator and 5 vendor tests passed. Native macOS type checking, rendering, focus, dragging, sheet/lock interaction and DMG packaging remain pending.

## v0.2.54 — Diagnostic coverage, disabled contrast and empty panes

### Automated core verification
- New tests cover default-on basic diagnostics with explicit opt-outs, invalid settings, old JSONL record compatibility, new numeric context, malformed record counting and export redaction, timing aggregation, lifecycle markers, monitoring failure/recovery transitions, empty-pane cleanup and disabled dark button contrast across the supported accents.
- Existing diagnostic export and structured-record tests cover the extended nine-file report and millisecond timestamp. No external dependencies added.

### Native macOS acceptance (not executed in Linux)
- Build the app on macOS 14/15 or later. Run the existing native self-test and verify the new MetricKit subscriber and OSLog/OSSignposter compile with the target SDK.
- Verify dark mode disabled primary, secondary, destructive and icon buttons remain visibly inactive but readable, including verification dialogs, vault prompts and toolbar controls. Confirm light mode and enabled states remain unchanged. Test all accents and keyboard focus.
- Split vertically and horizontally. Close an unselected tab, the last tab of the active split, and the last tab of the inactive split. Confirm the empty split collapses, surviving tabs remain open, one empty root pane remains when the last connection closes, and confirmation preferences/Close Pane shortcut still work. Cancel close confirmation and confirm no change.
- Open Settings > Diagnostics. On fresh defaults, verify basic diagnostics enabled, level Info, performance and termination detection enabled, and 7-day/50 MB application log policy. Upgrade with explicit logging disabled and verify opt-out is retained. Toggle detection and verify marker/subscriber changes; check reset, backup/restore and retained log reading while disabled.
- Connect SSH, SFTP and Serial sessions; reconnect, cancel transfers, trigger a protocol/status failure, and simulate missing monitoring samples. Verify numeric context and recovery transitions. Verify right-click row diagnostics, debug click/selection events, settings validation, vault unlock/lock and Touch ID success/failure, including timer and Mac lock triggers. Never use real credentials in a shareable test fixture.
- Force quit a disposable test instance, relaunch, and verify an unexpected-exit warning. A normal quit must clear the marker. A marker is not a confirmed crash. Verify MetricKit crash/hang counts when delivered; reports depend on macOS collection and may not arrive immediately or at all. Test a controlled main-queue delay and recovery in a disposable development build; modal run loops and scheduling can also delay a main-queue callback. Verify no watchdog warning storm and no remote work from manual diagnostics.
- Run Diagnostics and confirm local workspace, settings, shortcut and vault envelope checks accurately identify known failures. Vault envelope validity is not proof of cryptographic integrity; no credential prompt or remote command is performed. SFTP availability checks only the local transport; session lifecycle checks local invariants. Test invalid configurations using throwaway data only.
- Export a report and inspect all nine files. Confirm no secrets, endpoints, usernames, filenames, file paths, terminal commands/output, raw SSH error strings, raw keyboard events, raw crash reports or unfiltered preference values. Confirm report summary counts omitted malformed records; test retention, clear, failed writes and queue overload in a disposable account. OS-managed unified logging has its own retention policy.
- UI geometry, native runtime behavior, actual hang/crash delivery, and authentication integration require installed-app testing. Do not treat syntax parsing or Linux core tests as a substitute.

## v0.2.55 — Shared layout alignment (macOS)
- Compare root folder/host/script icon slots, My Workspace, Filter Connections and Scripts headings against the 12-point content inset. At each nesting level verify another 16 points of indentation. All folder disclosure arrows use the rightmost toolbar slot (8-point outer inset, 28-point slot); expand/collapse from the row, including keyboard and VoiceOver. Verify root/nested host selection, double-click, context menus, filtering, sorting, and host/folder drag/drop remain unchanged.
- At 175, 229, 230 and 420-point sidebar widths, verify actions remain visible, the filter is usable, and the 230-point default uses one row. Below 230 points the two-row fallback aligns the actions to the right. Check long host/folder names, deeply nested paths, and both expanded/collapsed Scripts.
- Compare tab icons, terminal content, SFTP header, path field, column headers, native file rows, per-pane footers and global footer against shared content/toolbar insets. Check minimum widths, multiple split panes, horizontal and vertical scrollbars, long names, and both notice layouts. Verify SFTP native selection self-test, drag/drop, hover, and context menus. Keep 27-point file rows, 28-point workspace rows/footer, 32-point tab/connection headers and 34-point Scripts/Composer/SFTP bottom headers. Existing user-configurable terminal padding overrides remain authoritative.
- Verify Settings navigation remains fully visible in its fixed window, the header and navigation icon slots align, and host editor/modal edges use their existing 22-point padding. Check native dialogs, lock pages and system panels for regressions. Confirm appearance in light/dark mode and different display scales; visual glyph bounds may differ within the identical 16-point slots.
- Native macOS build and visual acceptance are required; Linux core layout tests validate constants and narrow-sidebar threshold, not actual SwiftUI or AppKit rendering.

## v0.2.56 — Shared icon control geometry (macOS)
- Verify all 42 Lucide glyphs retain the original 24-unit artwork, two-unit source stroke and 16-point canvas. Run the existing native glyph self-test and review its 1x/2x gallery; the native Touch ID template now also uses a 16-point square. Do not stretch different glyph outlines to identical ink bounds.
- Check the footer at both window edges: the Settings, Lock and Sidebar actions and the passive connection indicator all occupy centered 28-by-28-point slots with an 8-point outside inset. The status dot uses a 14-point diameter within its 16-point canvas (one-point optical inset). Verify 28-point footer height, metric readability, tooltips, and all connection phases. The diagnostic live indicator uses the same slot and dot geometry.
- Check folder disclosures, tab actions, SFTP browser/notice actions, Settings navigation, form browse icons and SSH password visibility controls. Verify 16-point artwork, 28-point action slots where independent buttons are present, and no clipped or overlapping targets at narrow widths. Text-label and row icons use the 16-point canvas without adding unnecessary button-sized padding.
- Test native and SwiftUI vault password fields with and without Touch ID: both accessories occupy 28-point squares; verify 4-point gaps, centered 20-point separator, 3-point trailing inset, text editing, hover, keyboard focus, password visibility and biometric authentication. Check all themes and accent colors. Keep existing checkbox inset marks, large standalone lock/empty-state illustrations, color swatches, app branding and OS-owned controls at their purpose-specific dimensions.
- Verify the changed-host warning retains its red indicator at the standard icon size. Confirm no change to authentication, session, SFTP selection, connection state or diagnostic logging behavior. Linux core geometry tests and syntax checks do not substitute for native compilation or visual/interaction acceptance.

## v0.2.57 — Restore original connection status dot
- Verify the footer connection dot has its original 6-point diameter in every connection state and both themes. It is vertically centered and aligned to the trailing edge of the shared 16-point canvas inside the existing 28-point slot, retaining the 8-point toolbar inset and 28-point footer height. Verify no change to diagnostic live indicator, toolbar icon geometry, metrics, timer, colors or tooltips. Native macOS visual verification remains required.

## v0.2.58 — Footer spacing
- Verify Settings, Lock and Sidebar action centers are 32 points apart, with the divider centered inside the existing 4-point gap and no extra separator padding. Keep 16-point icons, 28-point hit targets and 28-point footer height.
- Verify CPU, memory, disk, separators, timer and 6-point passive status dot use 8-point gaps between their layout bounds. Metric text uses intrinsic width; the timer keeps monospaced digits. Check 0%, 100%, unavailable samples, serial sessions, disconnected/reconnecting sessions, tab switching and both themes.
- Verify the 8-point outer toolbar padding plus 6-point optical inset at the right matches the left icon canvas edge. The dot has no button-sized frame; its tooltip and accessibility label remain. The diagnostic indicator remains unchanged. Check the minimum window width and long session durations. Actual glyph ink margins and native interaction require macOS verification.

## v0.2.60 — Styled drag-to-Applications installer (macOS)
- Run `python3 Scripts/dmg-layout.py check-assets Resources/DMG` and `bash Scripts/package.sh` on macOS after the existing universal build. Verify the 740 × 400 pt layout, 128 pt icons, 14 pt Finder labels, 1x/2x TIFF, centered heading, instructions, arrow, divider and footer. The background contains no simulated Finder icons, labels or window chrome.
- Mount the final DMG in Finder. Check that the real Portlane.app (original Onyx artwork) and Applications alias are aligned, labels readable, arrow centered, and no content overlaps or clips on Retina/non-Retina screens and in both macOS appearances. Finder controls the native title bar and final icon rendering. If it does not auto-open, open the mounted volume manually.
- Confirm footer says macOS 14+ · Apple Silicon & Intel, consistent with the unchanged minimum OS and universal architectures. Drag the app into Applications, eject and launch the installed copy. Existing signature verification, Gatekeeper behavior, pinned packaging dependencies and DMG-only publication remain unchanged.
- Local Linux verification covers background dimensions, symmetric layout geometry, script syntax, version metadata and ZIP contents. Native Finder rendering, TIFF assembly, mounted alias/DS_Store verification, universal compilation and signing require macOS CI or manual testing.

## v0.2.61 — Installer footer clipping correction (macOS)
- Verify Finder window bounds are 740 × 432 pt; standard and Retina backgrounds are 740 × 432 and 1480 × 864 pixels. The original 400 pt artwork region, icons, label positions and typography are unchanged. Only blank background space was added below it.
- Run `python3 Scripts/dmg-layout.py check-assets Resources/DMG`. The geometry reserves 32 pt for Finder chrome and at least 12 pt below the original footer artwork. This is a layout allowance, not a measurement of every macOS configuration.
- Mount the final DMG in Finder and confirm both footer lines, including “Designed for your Mac.”, are fully visible with bottom padding on Retina/non-Retina screens. Native Finder rendering and DMG packaging remain pending on macOS.

## v0.2.62 — Release stability policy
- Run `python3 Scripts/check-stability.py` and `python3 Scripts/test-stability.py`. Verify accepted pins and rejection of prereleases, branch dependencies, changed revisions, missing hashes, changed runner/action references, unreviewed workflows, experimental flags and native compiler mismatch (mocked locally).
- On macOS CI select Xcode 16.4 (16F6), verify Apple Swift 6.1.2 and final Python, and run `python3 Scripts/check-stability.py --toolchain`. Verify both architecture builds and existing native/SSH/serial tests. A missing or mismatched Xcode must stop the release rather than select another compiler.
- Check the pure-Python FontTools wheel downloads from the pinned PyPI URL, hash verification succeeds, and a tampered wheel is rejected. Test both original Lucide download and trusted vendor mode. Check DMG metadata, signature, mount verification, zipped artifact upload and gh run download on Ubuntu 24.04, then confirm the existing release digest validation works.
- See Docs/Stability.md for the retained screen-lock notification and SwiftTerm upstream-support exceptions. Do not claim the preflight is a comprehensive vulnerability scan. Review applicable advisories and native compatibility before publishing.
- No UI, vault, terminal or transfer source changes in this release. Native build and actual dependency downloads must be verified by GitHub Actions.

## v0.2.63 — Bundle identifier migration

- Quit the old application before installing the replacement. Verify the app and mounted DMG bundle identifier is `ir.rootprompt.portlane` (version 0.2.63, build 75).
- On a macOS test account with v0.2.62 preferences, configure non-default theme, shortcuts, confirmations, diagnostics opt-out, vault timeout, Mac-lock opt-out, workspace ordering and window size. Launch v0.2.63 and verify these settings before and after unlocking.
- Verify the original workspace, scripts, trusted hosts and encrypted vault still open with the existing master password. Do not delete the old preferences domain or any application support files.
- Test Touch ID on the upgraded app with existing biometric enrollment; if macOS refuses the existing key or authorization, authenticate using the existing master password and re-enable Touch ID in Vault settings. Verify no vault is recreated or removed.
- Relaunch after changing or resetting settings; verify old preferences do not reappear. Verify existing destination preferences take precedence, and a fresh account starts with existing defaults.
- Verify the old app and new app are not run together. Existing workspace/vault storage locks remain unchanged.
- Verify local SSH askpass and host-key helper behavior, SFTP commands and the new diagnostic subsystem on the installed build.
- Native macOS upgrade/Touch ID/Launch Services behavior requires an installed application test; core tests exercise the preference-domain merge only.

## v0.2.65 — SFTP contextual actions, drag/drop and v0.2.64 compiler correction

- Rebuild using the unchanged SwiftTerm 1.10.1 pin. CI log 132316866518 reported three non-open overrides in SecureTerminalView (left mouse down, drag, up); these are now inherited. The local AppKit event monitor is scoped to the exact terminal hit, window and active drag, and removed on view detachment. It is not a global event monitor. Native compilation remains required.
- Verify right click, Control-click, trackpad secondary-click, copy, guarded multiline paste and Select All in SSH and local shell sessions; check remote mouse-reporting applications, split panes, tab switching, drag past both selection edges and release/focus/lock cancellation. Native interaction tests are essential; core edge geometry tests do not cover event routing.
- Verify SFTP contextual popover in both themes and custom accents. Check 16pt Lucide artwork, red Delete, disabled actions, hover, Escape and outside dismissal. Right click after scrolling and within/outside a multi-selection. Rename only for one selection; Delete and transfer retain the selection. Confirm actions are blocked after directory changes, busy state or vault lock. Native popover chrome is AppKit-owned.
- Drag individual and multiple regular files/folders from Local to Remote and Remote to Local, and Finder to Remote (including a batch from multiple local directories). Drop on a visible directory row and empty file list space, including an empty directory. Verify target row feedback uses the Portlane accent; whole-table feedback uses the native drop indicator. Confirm destination directory is correct and both original files and existing destination files are preserved. Test duplicate basenames, stale source path, same pane, other session, symbolic links, unsupported file types, disconnected/locked/busy and cancellation. Remote-to-Finder file promises are not included.
- Verify nested folder transfers and the existing exclusive destination creation, no-follow local descriptor traversal, progress notices, download limits and cancellation. Remote SFTP v3 path checks do not eliminate server-side path races. Core payload tests cover session/direction/source directory/name validation, uniqueness and encoding; native drag events and transfer integration remain pending on macOS.

## v0.2.66 — Native popup keyboard navigation

- Paste Multiple Lines, Quit, Close Tab/Pane and other shared `PortlaneModal` confirmations: test with macOS Keyboard navigation off and on, in both themes and with custom accents. Initial destructive confirmation has neutral focus; Tab first focuses Cancel, then the action, wrapping; Shift-Tab reverses. Focus is visible but never executes the action. Space activates the explicitly focused enabled button on release only; repeated keyDown does not trigger repeated activation; focus changes and mouse clicks cancel pending activation. Bare Return, keypad Enter and Escape still cancel a destructive fieldless prompt, even with the destructive action focused. Verify clipboard change checks, explicit modal consent and terminal input isolation.
- Vault password dialogs: Tab and Shift-Tab through fields, password reveal buttons, optional Touch ID, Cancel and enabled primary action. Skip disabled or hidden controls, including while work is running. Verify ordinary password entry (including spaces), native text selection and keyboard shortcuts, password reveal replacement, error recovery, Touch ID, and lock dismissal. Existing field Return actions and vault logic remain unchanged.
- The fix is scoped to the shared native AppKit modal. SwiftUI-hosted sheets and SSH helper views keep native SwiftUI keyboard focus and system keyboard navigation preferences; separately verify these before claiming app-wide keyboard compatibility. No global event monitor or OS preference changes. Core tests cover focus candidate ordering only; native compilation and actual key event routing require macOS acceptance.

## v0.2.68 — Keyboard paste confirmation

- In a disposable local shell, copy harmless multiline text, including a version with a trailing newline. Trigger paste via Command-V and the terminal context menu. With keyboard navigation off and on, Tab to the highlighted Paste button and press Return or keypad Enter; paste must occur exactly once after release. Repeat with Shift-Tab, Space and mouse click. Multiline clipboard content can itself execute commands; test only harmless input.
- Bare Return from neutral focus, Return on Cancel, and Escape must dismiss without pasting. Hold Return while Paste is focused, then release: no extra Return should reach the terminal. Change focus with Tab, click elsewhere, or deactivate the panel before releasing: the old press must not confirm.
- Repeat in SSH, serial, both themes, split panes and with keyboard navigation on/off. Check the original terminal receives the paste and regains focus, not a different session. Change the clipboard, disconnect, or lock the vault while the prompt is open; no paste should occur. Single-line paste and the existing opt-out setting retain their normal behavior.
- Quit, Delete, Close Tab/Pane and other destructive dialogs retain the previous Return-to-cancel policy. Space and mouse activation remain unchanged. The core tests exercise the press/release state, not actual AppKit event dispatch; native acceptance remains necessary.

## v0.2.68 — Combined native contextual menus and status pulse

- In local and remote SFTP lists, use right-click, Control-click, two-finger click and Ctrl-Return after focusing the file table. Check single selection, multi-selection, empty directories, below the last row, scrolled rows, and split panes. Up/Down should navigate enabled actions; Return should invoke the highlighted action and Escape should dismiss. Verify right-click selects an unselected row but preserves existing multi-selection. Keyboard menus must use the selected row rather than a random pointer location. Open/Rename/Copy Path require a single appropriate selection. Verify Delete confirmation, Upload/Download, New Folder, Refresh, and Copy Current Path in both panes. Verify stale directory, changed selection, changed rows, busy/disconnect and lock/unlock cannot trigger stale actions. Drag/drop and exclusive-destination transfer policy remain unchanged.
- For terminals check the native context menu, Ctrl-Return, Copy, Paste and Select All in both themes, local/SSH/serial, multiple panes, selection and clipboard disabled states. Ctrl-Return must not intercept remote mouse-reporting programs; ordinary terminal input, selection-scroll and multiline-paste guards must remain intact. Verify the previously implemented Tab-to-Paste confirmation fix and safe cancellation of other destructive prompts. Check native host/folder/tab context menus and pane action menu regressions.
- Observe host dots and selected footer for connecting, reconnecting, confirmed connected, disconnected, failed, and SSH process-only/unverified state. Multiple sessions prioritize an actual connected session. Check 8-point dot, 24-point slot, consistent row height, light/dark/custom accents, VoiceOver status, Reduce Motion, background/inactive scenes, and a crowded sidebar. No layout shifts or additional connection probes.
- Linux validation: 310 core tests executed (307 passed, 3 skipped, 0 failures), 18 stability policy tests and 10 Lucide fixture tests passed; all AppKit/SwiftUI source files parsed. The macOS application target, native menus, GUI animation and universal DMG remain unverified until macOS CI and manual acceptance.

## v0.2.69 — Composer, Snippets, tab shortcuts and hardening

Linux core suite: 315 tests, 3 skipped, 0 failures. Swift source syntax parse, static stability policy and 18 stability policy tests passed. Restore the pinned Package.resolved after Linux tests (the Linux manifest has no SwiftTerm dependency). The app target requires macOS and is not typechecked by the Linux test run.

Native acceptance checklist before release:
- Build and test on pinned macOS/Xcode workflow; confirm DMG installation.
- Open SSH, local, serial and SFTP tabs in both split panes. Verify direct/last/next/previous selection, wrapping, disabled absent tabs, scroll-to-selected, correct terminal focus, and no shortcut forwarding to remote shell. Check existing conflicting customized shortcuts and settings scrolling. SFTP focus restoration still requires follow-up.
- Resize Composer, edit a wrapped multiline command, verify logical line numbers and highlighting, undo/redo while the editor is active, and verify switching tabs preserves independent drafts. Reconnect must start a fresh draft. Test Snippets migration, append, Save as Snippet and backups.
- Confirm Run All/Selection previews the original text and host, cancel by default, never sends to a changed/disconnected/unauthenticated target or after vault lock, and only runs from a clean shell prompt. Verify single-line Insert never adds Return; multiline insertion is disabled. Check keyboard shortcuts only activate inside the editor (except Composer visibility toggle), and a custom Command-S is preserved.
- Lock the vault with an open Composer, a pending Run, a pending SFTP rename/delete, and an open paste confirmation. Verify cancellation and draft clearing. Verify keyboard Paste and native context menus remain functional.
- Test SFTP duplicate/malformed listings, 0600 staging and final file permissions, download mutation detection, existing destination rename conflicts, and large directory scrolling/selection/cell reuse. Verify no incomplete file published after a failed transfer. Measure CPU/memory and throughput on real macOS before making performance claims.


## v0.2.70 — Translucent terminal cursor

Native acceptance checklist:
- In local, SSH and serial terminals, place the block cursor over letters, digits, punctuation and syntax-colored text in Vim/Nano in Portlane Light and Portlane Dark. Verify the cursor is visible and the covered glyph remains legible. Check colored and inverse-video cells, wide characters, focus loss, blinking and remote cursor-style/color changes.
- Switch interface theme while a Follow Interface terminal is open; verify explicit light/dark/custom and host-specific terminal palettes retain their own cursor tint. Compare the Settings preview.
- Verify cursor bar and underline modes remain visible at the shared alpha; confirm no input, focus, selection or paste regression.
- Native macOS compilation, visual verification and DMG generation are required before release.

## v0.2.7 — UI reversion (build 83)

Native acceptance: compare host icon colors and footer dot geometry to v0.2.66 in both interface themes. Verify no host dots, no footer pulse or extra slot, and no Composer information strip. Confirm Composer actions and target confirmation are unchanged.


## v0.2.8 — Compact DMG layout

- Run `python3 Scripts/dmg-layout.py check-assets Resources/DMG`. Verify 640 × 360 and 1280 × 720 pixel artwork and 100-point icons with 12-point labels.
- On macOS run the existing packaging workflow, open the compressed image in Finder and compare to Mailane: confirm both icons and the footer are visible, aligned with the arrow, and the heading is centered. Check Retina/non-Retina. Finder resize/zoom controls remain OS-owned.

## v0.2.9 — Tab overflow acceptance

- Open many local, SSH, serial and SFTP tabs; verify whole tabs and complete close buttons on every page.
- Resize the window and both split panes. Check the conditional arrows and All Open Tabs menu, including very narrow panes.
- Page using arrows and horizontal trackpad gestures; verify terminal/SFTP scrolling outside the strip is unchanged.
- Select each hidden tab through the native menu and existing keyboard shortcuts (including reselecting the active tab); verify its page is shown and session focus is preserved.
- Close tabs, reconnect, switch panes and lock the vault while the menu is open. Verify no stale action selects an unintended session.
- Check light and dark appearances, existing 32-point tab height, and unchanged 16-point icons and 28-point close targets.

## v0.2.10 — Tab layout regression acceptance

- Repeat the v0.2.9 acceptance checks with three uneven tabs in a split pane. The last page must backfill earlier whole tabs when possible, and navigation controls must sit directly beside visible tabs.
- Check 2–100 open tabs, very long names, widths near control thresholds, both split orientations, resizing while browsing, and switching SSH/SFTP. Verify close targets remain intact.
- Open duplicate session names, including names that already end in a number. Verify the menu identifies duplicates, selects the exact session UUID and keeps native checkmarks and icons.
- Close visible/hidden tabs, reconnect, reselect through shortcuts, and switch split panes. Confirm manual browsing is preserved when practical and the selected tab is revealed on explicit selection.
- Check SFTP tab selection restores the last-used enabled file table when available; test slow loading, rapid switching, dialogs, and vault locking. Native focus behavior is not covered by the Linux core suite.
- In both themes verify arrows are conditional, trackpad momentum does not cause multiple page jumps, and icons, tab height and toolbar actions remain unchanged.

## v0.3.0 — Release numbering acceptance

- Verify Info.plist reports 0.3.0 / build 87. Confirm the GitHub release tag is v0.3.0, the release is marked Latest, and the unchanged Portlane-Universal.dmg asset passes the existing digest check.
- With published stable releases v0.2.70 and v0.2.10, verify the release gate accepts 0.3.0 and rejects a new 0.2.11. Ignore drafts, prereleases and nonnumeric tags in the comparison. Existing releases must remain unchanged.
- Native macOS CI and actual GitHub publishing remain required.

## v0.3.1 — Tab strip alignment and balanced compression acceptance

- Open adjacent SSH tabs, select and hover either tab, then repeat with an SFTP tab. Inspect at Retina scale in both themes: exactly one 1-point separator, no exposed strip between neighboring backgrounds, and the selected underline spans the full tab width.
- Open two equal SSH names and a longer SFTP name in a split pane. With sufficient room all titles remain full; when compressed, long titles share a width cap, short titles stay natural, and no multi-tab page shows a long title below the readable floor. Resize just below the floor and confirm a page change instead of a nearly unreadable trailing label.
- Confirm 16-point artwork, 28-point hit targets, 32-point header height, native dropdown, full-title tooltips and navigation are unchanged. Repeat keyboard selection, trackpad paging, closing tabs and switching between split panes.
- Native macOS rendering must be checked; core allocation tests cannot verify SwiftUI painting.
