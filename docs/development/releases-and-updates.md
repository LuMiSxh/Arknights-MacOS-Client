---
title: Releases and updates
description: Validation, packaging, and publishing for launcher releases, runtime updates, and development builds
order: 50
---

# Releases and updates

Each release is an Apple Silicon DMG with the launcher and its licenses. It contains no runtime and no game files. The launcher downloads the pinned runtime for the chosen lane from [`runtime.json`](../../scripts/config/runtime.json) on first use.

## Creating a release

Run `just dmg` for a local DMG. The build needs no runtime.

> [!IMPORTANT]
> Merge the release branch, update local `main`, and run `just release X.Y.Z` from clean, pushed `main` and confirm the prompt, or start **Draft release** on `main`. The workflow rejects other branches, malformed versions, and existing tags or releases.

- `CHANGELOG.md` needs a non-empty `## [X.Y.Z]` section. It becomes the GitHub and Sparkle release notes.
- `CFBundleShortVersionString` in `Resources/Info.plist` equals `X.Y.Z`.
- Set **critical** only for an urgent fix that users must install now; `just release` does not pass it. The update window then has no **Later** button, and **Cancel** stays while the update downloads. Launchers from that release onward honor the flag; older builds ignore it.
- Choose the `canary` channel for a release candidate, for example `just release X.Y.Z-rc.1 0 canary`. Only a canary release accepts the suffix.
- To test the release path without publishing, run **Draft release** with **dry_run** from `main`, `release/*`, or `version-*`. It uploads a `dry-run-vX.Y.Z` artifact and skips the deploy, attestation, and draft.

[`release.yml`](../../.github/workflows/release.yml) validates the inputs, runs the [CI workflow](../../.github/workflows/ci.yml) as a gate, builds and signs everything, and creates a draft release. It publishes no runtime binary and never changes the live feed.

`scripts/build_compatibility.py` keeps the compiled compatibility shims in `.build/compatibility`. It compiles them again only when a source, the script, a compiler, the macOS SDK, or the app's minimum macOS version changed. CI and release runs share this folder through the GitHub Actions cache, and a cache miss only adds time.

### Pipeline

```mermaid
flowchart LR
	D[Draft release] -->|signed appcast-staged.xml| Draft[draft GitHub release]
	Draft -->|publish| P[Publish appcast]
	P -->|base matches live feed| Feed[appcast-feed]
	P -->|base differs| X[fails, feed unchanged]
	Feed --> W[Publish website]
	Feed -->|canary soak 2-3 days| M[Promote canary release]
	M -->|drops sparkle:channel, re-signs| Feed
```

Ship a launcher change as a canary first. Promotion rebuilds nothing, so stable is the build users tested. Keep one release in flight. Publishing fails when the feed changed after the draft was built; delete the draft and run **Draft release** again.

## Release review

> [!WARNING]
> Keep the release as a draft until every item passes. Published assets and version tags are never replaced; fix a broken release with a higher version.

1. The source tag matches `CFBundleShortVersionString` and the release notes.
2. Each lane in `runtime.json` has a reachable HTTPS URL, matching SHA-256, and size. Its component commits match the source links in [Third-party notices](../legal/third-party-notices.md).
3. `scripts/licenses.py --check` passes, and with a prepared runtime so does `scripts/licenses.py --check --strict --runtime .build/runtime-x86`. See [Strict mode](license-automation.md#strict-mode).
4. Each pinned runtime archive has a reviewed source and notice package in the runtime repository, which the packaging checks cannot decide. See [Source code](../legal/source-code.md).
5. Install, first-run runtime download, Update, Repair, and Play work from the DMG on a clean Mac, on each lane and a macOS version it supports.

## Runtime updates

`runtime.json` is the single source of truth for the pinned runtimes, with the lanes `x86_64` and `arm64`. The launcher and the local tooling call these lanes `x86` and `arm`. One launcher release serves both. The launcher chooses the lane by macOS version, never by a separate app build or Sparkle channel. [Platform boundary](architecture/README.md#platform-boundary) owns the rule.

- The x86 lane runs WineCX and DXMT through Rosetta 2. The arm lane runs native ARM64 Wine with FEX and Mesa, built in [wine-build-new](https://github.com/riverfog7/wine-build-new).
- `just runtime` and the local tooling use the `x86` lane by default.
- Each runtime release compiles every compatibility patch in. The client sends one `LMISXH_AKMOCL_<NAME>` gate per patch as `1` or `0`. See [Host checks and compatibility profiles](architecture/launch-and-process-lifecycle.md#host-checks-and-compatibility-profiles).
- There is no runtime feed, update check, or rollback. A runtime change ships with a new client version.
- A lane's `deltas` update an older runtime to the pin. The client uses a delta only when the installed version equals `from`, and falls back to the full archive on any failure.

### Update the pin

The file is the `runtime.json` asset of a runtime release, stored byte for byte. Never edit it by hand.

1. Publish the runtime release first. It must contain `runtime.json` and list it in `SHA256SUMS`.
2. Run `just runtime update TAG`. `latest` skips prereleases and can be older than the current pin, so read the tag in the output.
3. Read `git diff`, then run `just check scripts` and `just runtime check`.
4. Download each lane with `uv run --locked scripts/download_runtime.py --architecture LANE`.
5. Test a fresh and an existing prefix through install or update, game start, and clean exit.

The script reads `runtime.json` and `SHA256SUMS` of the release over HTTPS. It then stores `runtime.json` and writes the generated `runtime` and `licenses` blocks. It writes nothing when a check fails. Releases up to `v1.1.0-rc2` have no `runtime.json`, so the script cannot pin them.

Change the component list in `docs/legal/licenses/index.toml` by hand, only when the launcher itself gains a component.

To add a generated `runtime` block, register a render function in `scripts/update_runtime.py` and add a test. [License automation](license-automation.md#generated-blocks) owns the marker rules.

## Versioning and changelog

Versions follow Semantic Versioning. User-visible work starts under `Unreleased`. Use exact UI labels and describe the shipped change. List a runtime update only when the launcher pins a stable runtime, never for a release candidate.

## Signing and Sparkle updates

Releases are ad-hoc signed and not notarized, so users follow the [installation guide](../installation.md) for **Open Anyway**. Sparkle signs updates with Ed25519 and replaces the whole bundle. Game updates never download without a user action.

- `CFBundleVersion` is the highest of three numbers: the newest appcast build plus one, the workflow run number, and `minimum_build`. A yanked release leaves the appcast, so pass its build plus one as `minimum_build` (`just release X.Y.Z 28`).
- Launchers read the Pages copy of the canonical `appcast.xml` asset of the `appcast-feed` release. That release is always a prerelease, so release workflows ignore it.
- A draft never touches the canonical feed. `appcast-base.txt` holds the hash of the feed the draft started from, and **Publish appcast** needs no signing secret because the staged feed is already signed.
- Every stable release also attaches a stable-only `appcast.xml`, which older launchers read through `releases/latest/download/appcast.xml`.
- The new item is informational for clients that cannot migrate their data. `sparkle_deltas.py finalize` inserts that gate, and `validate_sparkle_keys.py` rejects a feed without it.
- For a release candidate, install the DMG, start a newer signed update, and confirm the update UI and restart flow. Repeat during an active game or installation to verify that replacement is deferred.

> [!CAUTION]
>
> - The Sparkle public key, K0, is tracked in `Resources/Info.plist` as `SUPublicEDKey`.
> - The private key reaches GitHub Actions only through the `release` environment as `SPARKLE_ED25519_PRIVATE_KEY`, and the workflow passes it through standard input.
> - Use a `generate_keys -x` seed of exactly 32 decoded bytes. Legacy 96-byte exports fail.
> - Keep the private key in the macOS login Keychain and one encrypted offline copy. Never commit it.
> - Deriving the public key needs OpenSSL 3 with Ed25519; macOS LibreSSL lacks it, so the workflow installs `openssl@3`.

Do not rotate K0. Each installed client authenticates the feed with its own key ([Sparkle's guide](https://sparkle-project.org/documentation/#rotating-signing-keys)), and one `appcast.xml` cannot serve both K0 and a new K1. Losing K0 needs an independently authenticated recovery path.

### Delta updates

Sparkle deltas cover the launcher, `Sparkle.framework`, and app resources. The runtime is not in the bundle. `scripts/sparkle_deltas.py fetch` downloads the newest published archives before `generate_appcast`, and generation is best effort: a failed source is skipped and the full archive still ships.

GitHub stores asset names with dots, which breaks the delta URL. `sparkle_deltas.py finalize` renames the deltas, rewrites their URLs, and re-signs the feed. Sparkle ignores the `Icon\r` file that `NSWorkspace.setIcon` writes, so icon customization does not invalidate deltas. Any other bundle change forces the full archive.

## Onboarding after a release

The setup assistant runs one silent Sparkle check first. If a newer release exists, setup stays pending until the newer launcher opens.

To make every existing user rerun setup, bump `AppConstants.Onboarding.schemaVersion`, add the schema to `OnboardingProgressStore.requiredSchemaVersions`, and give a reason in `OnboardingRegionView.requiredSetupReason(schema:)`. A bump resets setup progress only, not preferences.

## Development builds

`just dev` builds a DMG of **Arknights Client Dev**, a separate app for testers. It has its own bundle ID, settings, and data folder, so you can install it next to the release app. It contains no Sparkle feed and never updates itself.

Only a build stamped as a release uses the release app's data. A missing or unknown stamp, such as with `swift run`, means a development build.

A development build draws a warning-colored dot on its running icon. You see it in the Dock, in **About**, and in the menu bar. The menu bar item also uses the development name. The **DEV** pill on Home appears only in packaged development builds. **About** adds `-dirty` to the commit when the build had uncommitted changes.

At its first start, the app offers to import data from the release app. To import later, open the development build badge and click **Import…**. It copies settings, artwork, playtime, runtimes, and game environments. The copies replace the data of the development build. The runtimes and game environments option is off when the development build has its own game environments. Quit the release app and the game before you import.

> [!WARNING]
> Installed games are linked, not copied. Both apps then use the same game files, so an update or an uninstall in one app also changes the other.

`just dev publish` builds the DMG, uploads it to your own web server over SSH, and tests the download address. Copy [`dev-publish.example.toml`](../../scripts/config/dev-publish.example.toml) to `scripts/config/dev-publish.toml` and enter your server. Git ignores `scripts/config/dev-publish.toml`.

`just dev prune` shows which old builds it would remove from the server. Add `--apply` to delete them.
