# Acceptance checks — v0.1.1

## Completed in the source-generation environment

- `swift test`: 13 passed, 0 failures (Linux, Swift 6.2.1, portable core only).
- Swift parser: all macOS app source files passed syntax parsing (not native type checking).
- Shell syntax validation: build and packaging scripts passed `bash -n`.
- Info.plist parsed; workflow YAML parsed. The v0.1.1 GitHub Actions workflow has not executed. It includes a native one-use password broker self-test.

## On GitHub Actions

1. Check the Test step, native password helper self-test, both architecture builds, `lipo -verify_arch`, `codesign --verify`, and ZIP/DMG packaging.
2. Download artifacts and verify SHA-256 sums. Confirm both architectures with `lipo -archs` on macOS if available.

## On your Mac (use a non-production test server)

- Launch app, verify original icon and a native gear symbol. Check compact near-black chrome, hover tooltips, terminal contrast and light mode.
- Add and edit test host using an IP, port, username and optional key. Restart app; confirm saved host and folders persist. Duplicate and delete a host; remove a folder and verify hosts move to root.
- Open Settings; verify Import & Export is not present in the main window. Export JSON; re-import and verify skip/replace choices; export and re-import CSV and a simple OpenSSH config. Test malformed CSV and invalid port. Verify no password or key contents in exports.
- Before creating a host, confirm the empty state is centered and plug icons point up.
- Save a direct password-authenticated test host to Keychain. Restart, connect, explicitly verify the host fingerprint, and check that the password is delivered without appearing in a terminal or export. Uncheck saving and verify prompting. Test an incorrect saved password and retry with Enter Password. Test Connection should open a visible tab without saving the host. Verify that editing hostname/port/username cannot reuse an old password, and that duplicate hosts do not copy credentials.
- Open local terminal and run `printf 'hello\n'`, `pwd`, an interactive editor and a full-screen terminal program. Check typing, scrolling, copying and pasting, color, Unicode and resizing.
- Connect to SSH using password and private key on a test server. Verify known host prompts and changed-key refusal. Check SSH agent and jump host where available. Use a router/network appliance test host if applicable; no weakening of crypto algorithms is enabled by default.
- Open 3 sessions. Switch tabs and hide/show the sidebar repeatedly. Confirm processes remain active. Drag the sidebar divider and relaunch; verify width/visibility persist.
- Split into two tab groups in both directions, select a terminal in each, change font size and send a harmless command from the composer to the intended group. Close a tab and verify process exit. Quit the app and confirm no orphan SSH process.
- Open interactive SFTP, transfer a small test file to a permitted directory and download it back. Compare content. This version does not provide a graphical browser.
- Simulate server disconnect and check exit status/reconnect. Confirm GUI is responsive. Report exact reproduction steps, macOS version and architecture, first CI error, and screenshots if necessary (remove sensitive host details).

## Before wider use

Native UI tests, hostile-server/terminal escape security review, dependency update review, storage migration tests, full authentication tests, and Developer ID signing/notarization are still required.
