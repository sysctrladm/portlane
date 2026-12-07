# Portlane 0.1.2 testing

## Local verification

Swift 6.2.1 Linux core package: 23 XCTest cases registered, 22 passed, 1 skipped, 0 failures. The skipped case requires an installed OpenSSH `sftp-server`. The 13 existing host/credential/format tests are retained. The nine new passing tests cover Quick Connect parsing and rejecting arbitrary commands, 14 complete palettes, host metadata and credential identity compatibility, bounded binary packet decoding and unsafe names, synthetic directory protocol, malformed packets, upload/cancellation and download without overwriting existing files. The tenth new test drives a real OpenSSH subsystem using local pipes, when available. It is not an authenticated SSH integration test. Swift syntax parser checked all application files. Bash syntax checked all build scripts. Native SwiftUI/AppKit type checking is not possible here.

## macOS acceptance checklist

1. Build on GitHub Actions. Verify tests, password-helper self-test, both CPU slices, ad-hoc signing and artifact creation. Record whether the SFTP integration test ran or skipped and whether both fonts bundled.
2. Launch on the MacBook Air M2; verify Command Key icon, sage folders, mint title/tab accent, all controls aligned. Change alternate Dock icons and accents, restart, verify preferences persist. Toggle sidebar with Command-B.
3. Existing hosts and saved passwords survive upgrade. JSON export/import in Settings, old JSON imports, duplicates and per-host theme overrides. Check that exports contain no passwords.
4. Single-click host selects, double-click opens SSH. Test valid saved password, unsaved password, key/passphrase, unreachable server, host-key prompt and cancel. Check terminal rendering, tab switching and both split directions. A mint SSH icon means process running, not confirmed authentication.
5. Sort both folders and hosts, drag to reorder and move hosts between folders, restart. Verify Quick Connect with custom port, no-save and save options, rejected command flags and invalid input.
6. Settings -> Terminal: verify all palettes, ANSI output using `printf`, font/size change, custom palette and per-host override. Verify bundled fonts appear if packaged.
7. On a disposable test server/account, open graphical SFTP from saved host. Verify local and remote lists, editable paths, folder navigation, hidden items, name/size/date and permission tooltips. Test password/key auth. Check unknown fingerprint before accepting. Verify upload/download on files with spaces and non-ASCII names, recursive directory transfer, selection, drag/drop, speed/progress/cancel, rename, mkdir, empty-dir removal and local Trash. Confirm an existing destination is not overwritten. Test disconnect during a transfer and switch back to SSH.
8. Confirm all actions work at actual 13-inch screen size. Capture screenshots and error messages for layout, login or file-operation bugs. Avoid posting real passwords or keys.
