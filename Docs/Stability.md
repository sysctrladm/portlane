# Portlane release stability and security policy

Effective with v0.2.62 (build 74). Security first, stability second, performance third, new features fourth.

## Release rules

- Use officially released, supported, production-ready versions. Prefer LTS versions when appropriate; do not choose a new version simply because it is newer. Do not use alphas, betas, RCs, nightly/snapshot builds, development-branch dependencies or experimental compiler options in releases.
- Prefer documented public Apple APIs. Audit existing undocumented behavior before replacement; never weaken authentication or locking to remove an exception.
- Pin dependencies to exact versions and immutable revisions/checksums when available. Review official release notes, security advisories, compatibility, license and provenance before changing an approved pin. Prioritize security fixes and supported versions. Do not publish with known unpatched applicable vulnerabilities. This requires human review of upstream advisories; a version number alone cannot certify security.
- Run regression tests and native macOS build/interaction checks for dependency upgrades. Publish only after required CI checks pass. Use the existing protected release flow, artifact digest and signature checks.
- Never silently fall back to a prerelease or a different Xcode installation when the selected toolchain is unavailable. Reassess the pinned toolchain and runner support when the runner image changes.

## Current approved build inputs

| Input | Approved release / configuration |
| --- | --- |
| macOS build runner | `macos-15` (OS family, updated by GitHub) |
| Xcode | 16.4 (16F6), explicitly selected |
| Apple Swift | 6.1.2, verified against Xcode and PATH |
| Publishing runner | `ubuntu-24.04` LTS |
| Checkout | v6.1.0, `d23441a48e516b6c34aea4fa41551a30e30af803` (Node 24) |
| Upload Artifact | v7.0.2, `cf430e030ddbb5b0abf93d22962f4752f3646cd9` (Node 24; `archive: true` preserves existing download semantics) |
| SwiftTerm | 1.10.1 (existing compatibility pin; see exception below) |
| Swift Argument Parser | 1.8.2 (existing transitive pin) |
| Lucide | 0.468.0 (existing public release; exact npm package or trusted vendor export) |
| FontTools | 4.63.0 (official universal pure-Python wheel, SHA-256 locked) |
| ds_store / mac_alias | 1.3.4 / 2.2.4 (SHA-256 locked wheels) |
| JetBrains Mono / Fira Code | 2.304 / 6.2 (existing archive checksum verification) |

Python must be a final Python 3 release, at least 3.11 for this release. Runner-provided Python, npm, Git, gh, system OpenSSH and OS frameworks remain OS/toolchain managed; the CI OS labels are not immutable runner snapshots. Review runtime support annually or when GitHub changes its images. The FontTools environment is recreated and its wheel verified on every non-vendored icon preparation. npm retains its existing registry integrity checks; the downloaded Lucide archive is version-validated and its digest recorded. A trusted local vendor export uses its existing mapping and file-checksum validation. No new runtime application dependency is introduced.

## Automated enforcement

`python3 Scripts/check-stability.py` checks the current repository's explicitly reviewed dependency pins, requirements, build workflow and selected flags. `--toolchain` additionally checks the actual native compiler and Python release. CI explicitly selects Xcode then runs the preflight and its regression suite before Swift tests, native build or packaging. Direct `Scripts/build.sh` and `Scripts/package.sh` run the same preflight; local developers must select the approved Xcode first (for example `sudo xcode-select --switch /Applications/Xcode_16.4.app/Contents/Developer`).

`python3 Scripts/test-stability.py` checks both accepted and deliberately rejected configurations. The checker uses only the Python standard library. The workflow check is deliberately scoped to the existing line-oriented workflow format and allowlist, not a general YAML parser or security sandbox. Update the reviewed allowlist, this document, and tests together for a deliberate dependency or workflow migration. This does not detect all possible private APIs, all prerelease system software, or vulnerabilities automatically. A trusted, reviewed checkout and CI configuration remain necessary.

### Historical release publishing (0.2.71–0.2.74)

The reviewed `publish-historical.yml` is permitted only with its exact normalized-text SHA-256 in the stability checker. The main build workflow, dependency pins and downgrade guard remain unchanged. The historical publisher uses the pinned checkout action and macOS 15, verifies the original source parent and permitted metadata-only changes, and verifies retained artifact checksums, DMG integrity, bundle version, code signature and universal binary. It can recover a missing historical branch or dispatch a missing build using Actions write and contents write permissions; it never changes `main`, overwrites a branch or release, or marks historical versions Latest. It requires an existing stable Latest of at least v0.3.0. After completion, any removal or change to this workflow requires a coordinated policy update.

## Existing exceptions and follow-up review

- **Mac lock notification:** `LocalVault` currently observes the undocumented `com.apple.screenIsLocked` distributed notification. Apple's documented `NSWorkspace.sessionDidResignActiveNotification` describes loss of session activity, not an exact guarantee of a screen-lock event; sleep or screen-sleep notifications also have different semantics. Keep the existing behavior unchanged until a documented replacement is shown to cover screen locking, fast user switching and sleep/wake on supported macOS versions. Test with Settings and modal dialogs open, with the preference enabled and disabled, and with inactivity set to Never. No API replacement is included in this release.
- **SwiftTerm support:** upstream SECURITY.md says only the latest release is supported. The existing stable 1.10.1 pin is therefore a compatibility exception, not a guarantee of upstream security maintenance. A separate approved upgrade and macOS compatibility/security test are required before claiming full compliance. Review the terminal engine's release/API changes, dependencies, security advisories and Xcode support first. No engine upgrade is included in this build-policy-only release.
- **Stable is not vulnerability-free:** review advisories for the exact versions and their transitive dependencies before publication. This policy gate is not a comprehensive vulnerability scan. GitHub-hosted runner images still receive updates within their pinned OS families.

## Official verification references (reviewed 2026-12-11)

- https://github.com/actions/runner-images/blob/main/images/macos/macos-15-arm64-Readme.md
- https://github.com/actions/checkout/releases/tag/v6.1.0
- https://github.com/actions/checkout/commit/d23441a48e516b6c34aea4fa41551a30e30af803
- https://github.com/actions/upload-artifact/releases/tag/v7.0.2
- https://github.com/actions/upload-artifact/commit/cf430e030ddbb5b0abf93d22962f4752f3646cd9
- https://pypi.org/project/fonttools/4.63.0/#files
- https://github.com/migueldeicaza/SwiftTerm/blob/main/SECURITY.md
- https://developer.apple.com/documentation/appkit/nsworkspace/sessiondidresignactivenotification

### Application identity (v0.2.63)

The release bundle identifier is `ir.rootprompt.portlane`. Build preflight and final mounted-DMG verification enforce it. The former `com.portlane.client` defaults domain is read once on GUI startup to copy missing known Portlane preferences; it is not deleted or used as a continuing fallback. Quit the old application before upgrading. The application support directory, vault format, encryption associated data, host credential IDs, SSH trust files and existing Secure Enclave key representation are unchanged. Existing biometric authorization must be verified on macOS; master-password unlock remains the fallback if re-enrollment is necessary. Native macOS saved window restoration and app-specific OS permissions may be treated as new by the operating system.
