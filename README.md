# Portlane

**Your servers. One workspace.**

Version 0.1.1 — native macOS development preview. Portlane is an independently implemented, Termio-inspired SSH workspace with its own graphite-and-mint app icon. No AI agent, cloud service, analytics, subscription or account is built into the app.

## Build on GitHub, not on your Mac

The repository uses a Swift Package Manager project (open `Package.swift` in Xcode if you later choose to develop locally). It does not require an Xcode project generator, Homebrew, or third-party SSH executables. GitHub Actions provides Xcode and the macOS SDK automatically. The app targets macOS 14 or newer. SwiftTerm is pinned to 1.10.1; the build includes the upstream license notice.

1. Extract `Portlane-v0.1.1-source.zip` and enter the `Portlane` directory.
2. Create an empty private repository named `portlane` on GitHub. Do not initialize it with a README.
3. If Git and GitHub CLI are already available, authenticate if required and push:

```sh
gh auth status
# If not authenticated: gh auth login
git init -b main
git add .
git commit -m "Portlane v0.1.1"
git remote add origin https://github.com/YOUR_USERNAME/portlane.git
git push -u origin main
```

Alternatively create the empty repo and push in a single step (instead of adding the remote above):

```sh
gh repo create portlane --private --source=. --remote=origin --push
```

4. Open the repository's **Actions** tab, select **Build Portlane**, and open the run triggered by your push. You can also trigger a build manually. With GitHub CLI:

```sh
gh run list --workflow build.yml
gh run watch RUN_ID --exit-status
gh run download RUN_ID -n Portlane-macOS -D dist-download
```

Replace `RUN_ID` with the run ID from `gh run list`. The artifact contains `Portlane-Universal.zip`, `Portlane-Universal.dmg` and `SHA256SUMS.txt`. On the website, download the `Portlane-macOS` artifact from the completed run. The workflow builds arm64 and x86_64 binaries separately, joins them with `lipo`, validates both architectures, ad-hoc signs the bundle, and packages it.

The workflow consumes GitHub Actions minutes. Review your account's quota. If any build step fails, open its log and capture the first error and surrounding lines. The build is not guaranteed until it passes on GitHub's macOS environment.

## Open Portlane

After a successful build, extract the application ZIP or open the DMG and copy Portlane to a location you control (Applications is optional). Verify downloaded checksums against the artifact. No compiler or additional runtime is needed. This preview is ad-hoc signed, not Developer ID signed or Apple-notarized. macOS may block it; only open a build that you trust from your own repository. Consult Apple's normal Privacy & Security approval flow if available. Do not disable Gatekeeper globally. For wider distribution, configure Developer ID signing and notarization separately.

## Using the workspace

- Click the plus button near the connection filter to add a host. The folder-plus button creates a folder; use `Production/API` for a nested folder. Control-click a host to edit, duplicate, delete or open SFTP. Removing a folder moves its hosts to the root instead of deleting them.
- Click a saved host to open a real SSH session. System OpenSSH handles password/passphrase prompts, private keys, SSH agent and host-key verification. Use the host editor to select Password, SSH Key, SSH Agent or Automatic. Verify the fingerprint with your administrator before accepting a new host key. A green session tab denotes a running terminal process, not confirmed SSH authentication.
- The terminal uses SwiftTerm and a PTY. Terminal sessions are retained by the app when switching tabs or hiding the sidebar. Close tabs to terminate their process. Split views support two independent tab groups; click a pane or select its tab to make it active. Split Left/Right and Split Top/Bottom create a second session or change the split orientation. They do not share one SSH connection.
- Add reusable scripts in the bottom sidebar; open a script in Command Composer, review it, and explicitly send it to the selected terminal. Scripts do not run automatically. Only send commands when the target is at the expected shell prompt, never at a password prompt or a full-screen program.
- Right-click a saved host and choose **Open SFTP** for an interactive SFTP session. Use normal SFTP commands such as `ls`, `lcd`, `get`, `put`, and `bye`.
- Open Settings with the native gear icon or Cmd+, for theme, terminal font, sidebar size, and host import/export. There are no import/export buttons in the main window.

| Shortcut | Action |
|---|---|
| Cmd+B | Toggle sidebar |
| Cmd+T | New local terminal |
| Cmd+Shift+N | New SSH host |
| Cmd+W | Close selected terminal tab (verify menu behavior on first native build) |
| Cmd+D | Split left/right |
| Cmd+Shift+D | Split top/bottom |
| Cmd+, | Settings |

## Passwords and connection testing (v0.1.1)

- Edit an existing host, or create a new host, and select Password. Supply a username, hostname, and password; opt in to Keychain storage if desired. Existing saved passwords are not shown in the editor. Enter a replacement or uncheck saving to remove the credential. Changing the endpoint removes the previous credential after saving. Duplicate hosts do not copy passwords.
- Direct password authentication can retrieve the stored credential and hand it to the local OpenSSH askpass helper over a private, one-use Unix socket. The password is not placed in process arguments, environment variables, host files or exports. The helper only autofills the expected target password prompt; host-key confirmation and unknown prompts require user input. Automatic delivery is limited to two minutes; otherwise authenticate manually. The system Keychain may ask for approval again after an ad-hoc-signed rebuild.
- For direct automatic password delivery, Portlane uses explicit host options and `/dev/null` as the SSH config file, so a ProxyCommand/ProxyJump/HostName rewrite cannot redirect the credential. Host-key verification is still enabled. Keyboard-interactive/MFA and jump-host connections use interactive authentication; saved-password delivery is not supported with them. After a failure choose Enter Password to retry without the saved password. Key passphrases are interactive.
- Test Connection closes the editor without saving and opens a test tab. It uses the entered password temporarily for eligible direct connections, or prompts interactively. The test runs the remote command `true` and reports the exit result. On network appliances that do not support this Unix command, use a normal interactive SSH connection instead.
- Right-click a host or use the folder button on the terminal tab strip to start interactive SFTP. It opens a separate authenticated session. Graphical SFTP and connection sharing are not implemented yet.
- Portlane's session feedback indicates process state, not confirmed SSH login; authentication outcomes are shown in OpenSSH terminal output. No silent claim of a successful login is made.

## Host transfers

Settings → Import & Export. Choose format, choose file, review the host list, choose whether to replace duplicates, and confirm. Duplicates match username, hostname/address (case-insensitive), and port. Import is a merge, never wholesale replacement. Export all hosts or one folder with its descendants. Passwords, passphrases, private key contents and known_hosts are not exported. An identity **path** can be exported; that path may need changing on another Mac. Treat exported host lists as sensitive infrastructure metadata.

- **Portlane JSON**: lossless schema v1 for hosts and folder names, including empty folders. Recommended for backups. The file includes a version, `hosts` and `folders`.
- **CSV**: UTF-8, `name,address,port,username,folder,identityFile,jumpHost,authentication` (the last field is optional). `name` and `address` are required; blank port defaults to 22. Quoted commas and quotes are supported. Only use trusted CSVs, and import cells as text if opening them in a spreadsheet (a name may look like a formula).
- **OpenSSH config**: basic literal `Host` blocks, `HostName`, `Port`, `User`, `IdentityFile`, `ProxyJump`. No evaluation of `Include`, `Match`, wildcard defaults, shell commands or token expansion. Multiple literal aliases on one Host line are supported. Complex quoted/escaped values and multiple identities/jumps are not fully supported; check preview. Export creates safe unique aliases and does not preserve folder hierarchy or other arbitrary SSH options. Never replace an existing SSH config without reviewing it.

Host files and scripts are saved under `~/Library/Application Support/Portlane/`. Standard defaults store appearance and sidebar preferences. The app does not intentionally record terminal logs. Passwords are stored only when explicitly opted in, in macOS Keychain; the workspace and standard exports contain no passwords. It uses system SSH files (`~/.ssh/config`, `known_hosts`, keys) as configured by you; OpenSSH can run directives from your own existing configuration. Review your configuration and trust the remote host. The app is not sandboxed because it needs real PTY/local-shell and SSH access. Use a trusted build and avoid storing secrets in snippets. If the saved host JSON cannot be loaded, writes to that file are blocked to prevent accidental data loss.

## v0.1.1 scope and limitations

This is a source-first development preview, not a verified release build. The 13 core tests have been run on Linux, and all app Swift files passed a syntax parse. The previous v0.1.0 build compiled for both architectures; this new version must be compiled and tested on macOS. Native rendering, Keychain access and real SSH/SFTP connections are not yet verified. No claim of complete Termio feature parity or security audit is made.

Implemented source: native workspace chrome, SF Symbols, resizable remembered sidebar, nested folders, host CRUD, settings-only JSON/CSV/basic OpenSSH transfer, local/SSH/SFTP PTY sessions, independent tab groups with one split, scripts and command composer, dark/light themes, font sizing, direct jump-host and identity-file configuration, password authentication selection, opt-in Keychain storage, a connection-test terminal and session feedback.

Not yet implemented: graphical SFTP browser/drag-and-drop transfers, dedicated key-generation and tunnel management screens, per-host scripts, multiple independent workspaces, arbitrary multi-pane layouts, terminal theme editor, full OpenSSH config parser, automated native UI/connection tests or notarization. Existing OpenSSH configuration supports advanced forwarding and authentication; the app has no dedicated control for those settings in this version. SwiftTerm is pinned to a known API version, not claimed to be the newest; review its updates before a production release.

## Testing

`swift test` runs the host model tests. On Linux the manifest builds only the portable core; the macOS app and terminal dependency are deliberately excluded there. See `TESTING.md` for the native acceptance checks.

## Dependency

SwiftTerm: https://github.com/migueldeicaza/SwiftTerm (MIT; upstream notice copied to the app bundle by the build script). OpenSSH is provided by macOS. Portlane does not copy or distribute Termio source code or assets. The app icon is an original design. No distribution license for Portlane's original source has been selected; choose one if you plan to publish your repository.
