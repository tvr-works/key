# Roadmap

Updated December 17, 2026. Stable is [0.4.1](https://github.com/tvr-works/key/releases/tag/v0.4.1). This file owns the current plan; older design and qualification records describe the work at the time they were written.

## Next release: configuration cleanup

Working target: 0.5.0, because this changes deprecated CLI behavior. The configuration and cleanup work below is implemented locally on `codex/maintenance-cleanup` and remains unreleased. This release will announce retirement of normal legacy vault operations at 1.0; legacy reads and writes remain supported throughout 0.5. Keep the implementation, tests, release notes and repository cleanup in one PR.

For a device-enrolled vault, the saved configuration should contain only its folder and vault ID. A local/iCloud Keychain choice does not control that vault's security or file syncing. The [configuration design](config-simplification-design.md#cfg-802-shorter-v3-file-with-a-bounded-legacy-path) specifies how to remove the leftover field without losing the old configuration needed to inspect retained legacy data.

| Change | Result |
|---|---|
| Stop writing `keychain_mode` for device-enrolled vaults | New setup, enrollment, migration and subsequent configuration saves produce the shorter file. Reading a config or installing an update never rewrites it. |
| Preserve an existing config before shortening it | Keep an exact, private local copy, including the original local/iCloud value. An unsuccessful preservation step leaves the active config unchanged. This copy cannot recover later vault contents. |
| Retire `config get keychain-mode` for device-enrolled vaults | Refuse with a short explanation and no stdout. Legacy vaults retain the ordinary setting until 1.0; explicit migration must still interpret their source mode afterward. |
| Remove the deprecated `--totp` alias | `--totp-secret` remains the single spelling on add, edit, get and copy. Explain the change in release notes and the rejected-flag error. |
| Fold in maintenance | Use the verified shared `tvr-works-notary` profile, correct stale release/setup guidance, and record the published 0.4.1 result. |
| Announce legacy retirement | The terminal inspection warning names 1.0 as the cutoff. Migration help explains continued explicit migration, including for users who skip releases. Existing warning channels, command behavior and exit codes remain unchanged. |

Installing this release must not migrate a vault, change a recovery registration, administer a hardware key, or delete retained files. Older vaults remain readable and writable. No new persistent service, sync setting, vault format or recovery ceremony is needed.

Local commits cover configuration preservation, helper/CLI integration, compatibility tests and release documentation. Verification uses temporary homes and synthetic entries. Signed checks, if needed, use a separate disposable Preview installation. Do not use the owner's real vault or physical keys to qualify this change.

The required test matrix is in the configuration design. Release qualification must cover the shorter file, an already-migrated config retaining `icloud`, the old-writer round trip, failures before and after config publication, helper invalidation, and unchanged source entries. Run the usual PR checks and the migration-scale gate because migration selection changes. Choose live checks only for behavior that software tests cannot establish, particularly signed helper restart and reopening the saved selection.

The released-source 0.4.1 probe passed the config round trip: the old writer reintroduced `local`, the new writer removed it, both exact config versions remained archived, and the selected vault ID stayed unchanged. The final 146 focused tests, 300-entry migration case, strict build, unsigned Preview bundle/help/Tab checks, script checks, lint and dependency verification passed.

The broad software run was not clean: 31 tests failed around protected-file writes, and two wording assertions needed updating. The final focused run passed those updated assertions. An unchanged released-source test also reproduced a protected-write failure, but later the same native probe and all 31 tests passed on both versions without changing protection options. The condition is intermittent and its cause remains unresolved. Keep that limit visible; require a clean CI run and the scoped release checks before shipping.

## Run a command with selected secrets

The separate `codex/key-run` branch adds [`key run --env NAME=entry -- command`](../README.md#run-a-command-with-secrets-unreleased) for device-enrolled vaults. It uses the existing authenticated session and needs no new vault format or configuration. Only regular secrets are eligible. Release timing is open.

On December 17, 2026, a development-signed Preview build of `81ee4f1` passed a live test on the Mac mini with a fresh disposable vault. The bundled CLI and helper passed two secrets through a single authenticated request. The command received the exact multiline value, repeated mappings, inherited and overridden variables, literal arguments and working directory. Its child inherited the values and the CLI preserved exit status 37. A second launch reused the session and read standard input. A missing entry, an authenticator and cancelled Mac approval each prevented launch with empty stdout. Cancellation returned exit code 7 and described the vault as locked without mentioning cancellation. The test ended with the vault locked and the helper stopped.

Follow-up software tests distinguish interrupted Mac authentication from a locked session for vaults with and without hardware recovery. The CLI now reports “Mac authentication was cancelled or couldn't finish.” Both cases retain exit code 7 and prevent launch. The signed test above predates the wording change.

## Legacy retirement: 0.5 notice, 1.0 cutoff

0.5 announces the 1.0 cutoff while preserving existing legacy operations. At 1.0, remove legacy vaults from normal operation and ordinary configuration choices, and retain explicit migration. There is no separate read-only release between these stages.

Users who skip 0.5 must still receive actionable migration guidance in 1.0 and be able to migrate directly from an older installation. The importer requirements below are implementation and qualification gates for removing normal legacy operations.

## Repository cleanup audit, November 12

The same branch also covers a wider source/tooling/documentation audit. This removes unreachable shipping code and makes historical test support explicit; it does not retire supported legacy vault operations.

| Finding | Disposition |
|---|---|
| Old alpha migration engine and destination/report branch | Removed. The live factory already uses the device-wrapped installer. Its interruption, source-change and empty-key tests remain; the blocked-preflight publication test was ported onto that installer. Config-selection and helper-serialization tests remain. |
| Unused runtime facade and two single-step catch-up wrappers | Removed. Tests now call the step services used by the live coordinator, which still owns mutation serialization. Cancellation, checkpoint, cache and session-lock coverage is retained. |
| Historical manifest/mutation/publication/recovery generators | Moved out of the shipping library into explicitly named `Legacy…Fixture` test support. Shared contracts, errors, object keys, readers and filesystem code remain in production. Historical compatibility and filesystem crash/corruption tests remain. |
| Provider-name policy with no production callers | Removed with its standalone tests. It was not an enforced product safeguard; actual name validation, legacy filesystem containment and current object-addressing rules remain. |
| Experimental recovery aliases and bundle override | Removed. Shipping and qualification builds use `KeyRecoveryEnabled`; qualification derives it from the explicit isolated-build choice and requires an actual Boolean in both components, rejecting stale flags or inconsistent components before installation. |
| Homebrew token wrapper and root-only config accessor | Removed after confirming no callers. Release targeting still has one canonical resolver; the helper uses the complete runtime selection. |
| Historical plans mixed into current docs | Moved under `docs/history/` with updated links and a historical notice. The documentation index identifies current guides, contracts and release ownership. |
| Secret-scanner false positives after file/type renames | Kept exact-expression exceptions for the renamed synthetic fixture and the historical prose path. The scanner probe verifies both old/new document paths and continues to detect and redact removed synthetic credentials in every affected file. |
| Final notice, migration and recovery review | Implemented the 1.0 terminal notice and migration guidance. Migration's source-key loader no longer exposes key creation; a production-factory test covers refusal with local/iCloud keys and empty/nonempty sources. Corrected stale Preview-only recovery wording in the overview. |

All scripts were checked against repository callers; active build, install, release and qualification tools remain. The remaining one-reference app type is the SwiftUI entry point. The window-close delegate callback remains because AppKit invokes it. Two public library conveniences, `EntryStore.defaultRootURL` and `KeyConfigStore.listValues`, remain valid API; absence of repository callers alone does not prove external clients do not use them. No private helper without a lexical caller was found in the final source scan.

Supported legacy reads/writes, key lookup, migration preflight, device enrollment, authenticated codecs and refusal boundaries remain. This audit does not delete retained local vaults, credentials, build outputs or qualification evidence. CI and the release checks above still apply after the cleanup.

Audit verification passed 127 compatibility, migration, catch-up and unlock tests plus 75 current publication, mutation and ownership tests. The strict Swift test build, unsigned Preview Release build and bundle, CLI help and real Tab-completion checks, formatting, static analysis, 47 CI-script tests, release/install-script checks and dependency verification passed. All 1,913 discovered test declarations belong to a configured CI group; all 321 checked relative Markdown file links resolve. These targeted results do not replace the clean CI run required above. No installed app, real vault or physical key was used.

### Final branch review

The follow-up review compared the full branch with shipped 0.4.1. Beyond the planned notice, recovery guidance and existing-key loader changes, it corrected two inconsistencies: the overview still called recovery Preview-only, and qualification accepted a text recovery flag that the runtime would reject. A fake-build regression reproduced the latter before the fix; qualification now requires Boolean metadata in both components. No further required implementation change was identified.

Final verification selected 417 tests across 30 suites. The combined run reported only three obsolete wording assertions in one parser test; after updating those assertions, all 62 parser tests passed on rerun. The opt-in 300-entry migration case passed separately. Strict compilation, unsigned Preview Release build/bundle, real CLI help/wrapping/Tab checks, formatting, static analysis, 48 CI-script tests, release/install-script checks, dependency verification and the secret-scanner detection/redaction probe passed. All 1,914 discovered test declarations are assigned to CI groups, and all 322 checked relative Markdown file links resolve. This is scoped local verification, not a clean full-suite run; the earlier protected-file limitation and CI/release requirements above remain. Stable, the real vault and both physical keys were untouched.

## 1.0: explicit migration only

Remove legacy vaults from normal operation and normal configuration choices. Keep a narrow, explicit importer that can inspect and migrate an existing legacy config without starting the ordinary legacy runtime. Prove that the importer can load an existing local/iCloud source key without creating or replacing it, preserve source bytes on failure, verify the destination before selecting it, and serve users upgrading directly from older releases. Existing migration code and tests are the starting point; the importer-only entry point still needs implementation and qualification.

Enforce the removal in the helper as well as the CLI. Qualify both legacy key-storage modes, interrupted migration, unavailable hardware and moving the other Macs to the enrolled vault. Keep the source files and keys intact; document a compatible-reader route when migration cannot proceed. Hardware-key purchase must not become a migration requirement.

The config archive is migration/inspection information, not a second authority for the enrolled vault. Losing or changing it must never cause automatic legacy fallback, key creation or trust adoption. Recovery of the current vault continues to require an enrolled Mac or a previously registered recovery key plus retained vault files.

## Other planned improvements

- [Live dashboard status](todo-dashboard-live-status.md), followed by a [small menu bar view](todo-menu-bar-app.md) sharing the same status model. These are proposals, not implemented features.
- Revisit the macOS PIN dialog that can remain open after a timed-out recovery operation. Manual Cancel is the accepted, documented workaround; this is not a new release blocker.
- Profile repeated verification during recovery before choosing a performance change. Successful recovery is qualified; faster recovery remains a separate improvement.
- Full `otpauth://` import is a possible convenience feature, with no release assigned. Base32 setup secrets already work. Password generation remains external and composable through stdin.

Local app cleanup removed the retired Preview/test apps recoverably. Disposable vaults, test credentials, build outputs and qualification records remain. Inventory those separately and agree on retention before deleting them; they are not part of the config cleanup's automatic behavior.
