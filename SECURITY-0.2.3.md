# Security and stability release 0.2.3

Onyx is the bundled and fresh-install default icon; existing Dock preferences are preserved. The DMG layout and FinderInfo signing fix are retained.

Changes: strict host/password validation, compensating credential updates and obsolete credential cleanup, opt-in SSH forwarding, authentication-helper lifetime monitoring, multiline clipboard paste confirmation, private atomic storage and validated previous snapshots, explicit backup restoration, SFTP I/O deadlines and isolated cancellation, safer local file opens, per-file download limits, serial reconnect protection, structured SFTP error classification, spreadsheet-safe CSV option, pinned build dependencies and action revisions.

SFTP cancellation disconnects the session; partial remote files or folders may remain. The default per-file download limit is 100 GiB, configurable in Settings. SSH local configuration remains trusted for other options. Backups contain connection metadata, not Keychain passwords. Restoring a backup does not restore passwords or alter active sessions. Credential and workspace updates are compensating operations, not an atomic cross-store transaction.

Still outstanding: dedicated trusted-host/credential management, stable USB identity matching, comprehensive parent-directory race protection, complete transfer rollback, full CSV/OpenSSH metadata parity, diagnostic session correlation and batching, ordinary SSH error classification, sidebar indexing, full SwiftTerm security audit, Developer ID signing/notarization. Ad-hoc signing remains in use.

Local validation: 84 core tests, 82 passed, 2 skipped (OpenSSH environment); virtual serial test passed separately. Native macOS compilation, dependency resolution, Keychain, real USB adapters, clipboard behavior and DMG rendering/signature require the GitHub Actions runner or physical Mac.
