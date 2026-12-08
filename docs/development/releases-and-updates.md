---
title: Releases and updates
description: Validation, packaging, and publishing for launcher releases and runtime updates
order: 50
---

# Releases and updates

Each release is a complete Apple Silicon DMG with the launcher, its licenses, and an Applications shortcut. It contains no runtime and no game files. On first use, the launcher asks for an architecture and downloads the pinned runtime for that lane from [`runtime.json`](../../scripts/config/runtime.json).

## Creating a release

> [!IMPORTANT]
> Merge the release branch, update local `main`, and run `just release X.Y.Z` from clean, pushed `main`, or start **Draft release** on `main`. The workflow rejects other branches, malformed versions, and existing tags or releases.

| Input                  | Required state                                                                                                                                                                  |
| ---------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `CHANGELOG.md`         | A non-empty `## [X.Y.Z]` section, which becomes the GitHub and Sparkle release notes.                                                                                            |
| `Resources/Info.plist` | `CFBundleShortVersionString` equals `X.Y.Z`; `SUPublicEDKey` stays the tracked release public key.                                                                               |
| `runtime.json`         | Schema 4 with `x86` and `arm` lanes, each carrying a name, version, HTTPS URL, lowercase SHA-256, size, deltas, `minimumMacOS`, `prefixRevision`, interface, components, provenance. |
| Git                    | Clean tree on `main`, equal to upstream. `just release` checks all three.                                                                                                       |

Set **critical** only for an urgent fix that users must install now; `just release` does not pass it. The update window then has no **Later** button, and **Cancel** stays while the update downloads. Launchers from that release onward honor the flag; older builds ignore it.

**Draft release** has a **channel** input, `stable` by default. Choose `canary` for a release candidate: enter `X.Y.Z-rc.N`, or run `just release X.Y.Z-rc.1 0 canary`. The changelog section and `CFBundleShortVersionString` still use `X.Y.Z`, and only a canary release accepts the suffix. A canary release is a draft prerelease on the Sparkle `canary` channel.

The `package` job validates the inputs, runs `just ci`, builds the arm64 app and DMG, and creates the signed `.tar.xz` archive and appcast. It writes `SHA256SUMS` and creates the draft `vX.Y.Z` release. It publishes no runtime binary and never changes the live feed. See [`release.yml`](../../.github/workflows/release.yml).

### Canary releases and promotion

Ship a launcher change in two steps. Draft and publish a canary release, which reaches users who chose **Update channel** → **Canary**. After a 2-3 day soak, promote the same build to stable. If you need another candidate, publish `X.Y.Z-rc.2` and finish with a stable release.

To promote, start **Promote canary release** on `main` and enter the tag, for example `v1.0.3-rc.2`. The workflow fails unless the tag is a published prerelease whose feed item is on the `canary` channel. It removes `sparkle:channel` from that item only and re-signs the feed, attaches the stable-only `appcast.xml`, marks the release **latest**, and redeploys the site. It rebuilds nothing, so the stable build is the build users tested.

Keep one release in flight. Publish or delete a draft before you draft or promote another release. Publishing fails when the feed changed after the draft was built; delete the draft and run **Draft release** again.

`just stats` shows DMG and Sparkle download counts, split into manual packages and in-app updates. GitHub counts downloads, not unique users, so treat the totals as directional.

## Local packaging

Run `just dev` to build the app, or `just dev dmg` to continue to the installable DMG. The bundle contains no runtime, so the build needs no local runtime. To inspect a license list with a prepared runtime, download one lane with `uv run --locked scripts/download_runtime.py --architecture x86` (or `arm`), which verifies the SHA-256 and size, extracts the archive safely, validates the lane interface, and writes `.build/runtime-<lane>`.

Packaging compiles the launcher, the `RuntimeSupport` shims, and its x86-64 Windows libraries, and writes one compact `ThirdPartyNotices.deflate` into the app. Each runtime archive carries its own notices. See [License automation](license-automation.md).

The draft contains:

| Asset                    | Purpose                                         |
| ------------------------ | ----------------------------------------------- |
| DMG                      | Installable arm64 application                   |
| `.tar.xz` update archive | Complete Sparkle update archive (0.6.x: `.zip`) |
| `*.delta`                | Sparkle binary deltas from recent releases      |
| `appcast.xml`            | Signed Sparkle feed with embedded release notes |
| `SHA256SUMS`             | SHA-256 checksums for the published artifacts   |

The workflow attests build provenance for the DMG, the update archive, the deltas, the appcasts, and the checksum file. Do not copy assets from `dist/` into the repository.

To test the release path without publishing, start **Draft release** from any branch with **dry_run** enabled. The run builds, signs, and verifies everything, including the deltas, but skips the website deploy, the attestation, and the draft. It uploads the files as the `dry-run-vX.Y.Z` artifact, which expires after three days.

## Release review

> [!WARNING]
> Keep the release as a draft until every item passes. Published assets and version tags are never replaced; fix a broken release with a higher version.

1. The source tag matches `CFBundleShortVersionString` and the release notes.
2. Each lane in `runtime.json` has a reachable HTTPS URL, a matching SHA-256, a size, a `minimumMacOS`, and an interface. Each archive carries the files its lane declares, and its component commits match the source links in [Third-party notices](../legal/third-party-notices.md).
3. The site publishes current [Third-party notices](../legal/third-party-notices.md) and [License texts](../legal/license-texts.md), and **Settings → About → Third-Party Notices** shows both lists.
4. `scripts/licenses.py --check` passes, and on a machine with a prepared runtime so does `scripts/licenses.py --check --strict --runtime .build/runtime-x86`. See [Strict mode](license-automation.md#strict-mode).
5. Each pinned runtime archive has its own reviewed source and notice package in the runtime repository, which the packaging checks cannot decide. See [Source code](../legal/source-code.md).
6. Install, first-run runtime download, Update, Repair, and Play work from the DMG on a clean Mac. Test both architectures on macOS 26.5 or later.

If an artifact lacks a notice, has another runtime checksum, or points to the wrong tag, keep the release as a draft and open an issue with the version and asset.

## Runtime updates

[`runtime.json`](../../scripts/config/runtime.json) is the single source of truth for the pinned runtimes: schema 4, with the lanes `x86` and `arm`. One launcher release serves both architectures, and the launcher chooses the lane by macOS version, never by a separate app build or Sparkle channel. See [Platform boundary](architecture/README.md#platform-boundary) for the rule, the 26.5 floor, and the **Runtime choice** override.

### Runtime lanes

A lane is one runtime architecture. The x86 lane runs the WineCX and DXMT binaries through Rosetta 2 and needs macOS 15; the arm lane runs native ARM64 Wine with FEX and Mesa and needs macOS 26.5. [Third-party notices](../legal/third-party-notices.md) lists the components and versions, and [Platform boundary](architecture/README.md#platform-boundary) owns the lane rule.

The top-level `architecture` value is the default lane for `just runtime` and local tooling only, and the 26.5 floor is hard while the automatic choice can require newer. The ARM64 runtime is built in [wine-build-new](https://github.com/riverfog7/wine-build-new).

Each runtime release compiles all compatibility patches into one build, and the client sends one `LMISXH_AKMOCL_<NAME>` gate per patch as `1` or `0`. See [Host checks and compatibility profiles](architecture/launch-and-process-lifecycle.md#host-checks-and-compatibility-profiles).

There is no runtime feed, no runtime update check, and no rollback. A runtime change ships with a new client version, and the app update replaces a stale pinned runtime for each lane it uses.

### Runtime deltas

Each archive is a `.tar.xz` with one top-level `Runtime/` directory, the installed runtime root; the runtime repository documents the format in `docs/runtime-format.md`. A lane's `deltas` list names archives that update an older release to the pinned runtime, with `from`, `url`, `sha256`, and `sizeBytes`. The client uses a delta only when the installed version equals `from`, and falls back to the full archive on any failure. A prerelease has no deltas; a release without deltas pins an empty list.

### Update the pin

1. Run `just runtime update TAG`, for example `just runtime update v1.0.0`.
2. Read the changed files with `git diff`.
3. Run `just check scripts` and `just runtime check`. The check runs `scripts/update_runtime.py --check`, and the test suite checks a fixture pin.
4. Download each lane with `uv run --locked scripts/download_runtime.py --architecture LANE`.
5. Test a fresh and an existing prefix through install or update, game start, and clean exit.
6. If you pinned one lane, confirm that the other lane and its prefix are unchanged.

One release tag covers both lanes, each with its own archive and manifest named by architecture. `TAG` is a release tag or `latest`, which skips drafts and prereleases unless you pass `--include-prerelease`. Run `uv run --locked scripts/update_runtime.py --help` for the options.

> [!WARNING]
> `latest` without `--include-prerelease` selects the newest stable release, which can be older than the current pin. Read the tag in the output before you commit.

The script reads the release's `runtime-x86_64.json`, `runtime-arm64.json`, and `SHA256SUMS` over HTTPS and downloads no archive. It copies the archive, deltas, interface, components, and provenance into `runtime.json`, then rewrites the generated `runtime` blocks in [Third-party notices](../legal/third-party-notices.md) and the license documents. It writes nothing when a manifest or checksum disagrees, a field is missing, or the MoltenVK commit changed without `--moltenvk-version`. A second run with the same tag changes nothing, and pinning one lane never rewrites the other.

Change these by hand:

- `prefixRevision` of the lane, increased when a runtime or prefix configuration change must reach existing installations. The archive checksum is part of the effective revision, so a binary-only refresh replays the migrations without an increase.
- The component list in `docs/legal/licenses/index.json`, only when the launcher itself gains a component. The runtime closure is not part of the client.

`just runtime check` fails when a lane's `runtime.version`, `runtime.name`, or `runtime.url` disagrees with the tag, when `sizeBytes` or `sha256` is invalid, when a generated `runtime` block differs from `runtime.json`, or when the file keeps `armInterface`, a top-level `runtime` or `interface`, or `buildRecipe`.

### Add a marker

The generator replaces the lines between `<!-- runtime:begin NAME -->` and `<!-- runtime:end NAME -->`. To add a block, write a render function in `scripts/lib/runtime_update.py` that takes `runtime.json` data and returns Markdown, register it in `render_documents` keyed by document path, add the marker pair with a lowercase hyphenated `NAME`, run `uv run --locked scripts/update_runtime.py --tag TAG`, and add a test to `scripts/tests/test_update_runtime.py`. [License automation](license-automation.md#generated-blocks) owns the marker rules; the `runtime` blocks belong to this script.

## Versioning and changelog

Versions follow Semantic Versioning. Before 1.0, minor versions can contain deliberate compatibility changes and patch versions compatible fixes. User-visible work starts under `Unreleased` and moves to an `X.Y.Z` section before release, under `Added`, `Changed`, `Fixed`, and `Removed`. Use exact UI labels and describe the shipped change; the extractor in `scripts/release.py` requires a non-empty section.

## Signing and Sparkle updates

Releases are ad-hoc signed and not notarized, so users follow the [installation guide](../installation.md) for Apple's **Open Anyway** flow. Sparkle signs updates with Ed25519 and replaces the whole bundle, and the first-launch Gatekeeper confirmation still happens. The launcher checks silently at open (the user can disable this), and Sparkle owns download, verification, and installation. The runtime is not part of the app update: the launcher replaces a stale pinned runtime after the app updates. Game updates never download without a user action.

The workflow sets `CFBundleVersion` one above the newest build in the latest appcast. A yanked release leaves that appcast, so pass its build plus one as `minimum_build` (`just release X.Y.Z 28`) and Sparkle offers those users the replacement.

Launchers 1.0.3 and later read `https://lumisxh.github.io/Arknights-MacOS-Client/appcast.xml`, a Pages copy of the canonical `appcast.xml` asset of the `appcast-feed` release. That release is always a prerelease, so it is never **latest** and the release workflows ignore it.

A draft never touches the canonical feed. **Draft release** reads the feed, adds the new item, and attaches it as `appcast-staged.xml` with `appcast-base.txt`, the SHA-256 of the feed it started from or `none`. **Publish appcast** compares that base with the current feed: on a match it promotes the staged feed and starts **Publish website**, otherwise it fails and leaves the feed unchanged. It needs no signing secret, because the staged feed is already signed. Start **Publish website** from GitHub Actions to redeploy the site without a release; it fails when the canonical feed is missing or empty.

The workflow changes no older item. It signs and verifies only the new item, its archive, deltas, gate, and critical flag, then re-signs the whole file. Before creating the draft it validates the key pair and runs `sign_update --verify` on the appcast, the archive, and every delta. Every stable release also attaches a stable-only `appcast.xml`, which launchers before 1.0.3 read through `releases/latest/download/appcast.xml`; release 1.1.0 is the planned cutoff.

The new item is informational for clients below build 18 (0.6.0), which cannot migrate their data: those users get an information link and must reinstall. `sparkle_deltas.py finalize` inserts the gate before signing, and `validate_sparkle_keys.py` rejects a feed without it. For a release candidate, install the DMG, start a newer signed update, and confirm the themed update UI and the restart flow; repeat during an active game or installation to verify that replacement is deferred.

> [!CAUTION]
>
> - The current Sparkle public key, K0, is tracked in `Resources/Info.plist` as `SUPublicEDKey`. Every package build validates that it decodes to exactly 32 bytes.
> - The private key reaches GitHub Actions only through the `release` environment as `SPARKLE_ED25519_PRIVATE_KEY`. The workflow passes it to `generate_appcast` through standard input, never in arguments.
> - Export a current Sparkle `generate_keys -x` seed of exactly 32 decoded bytes. The workflow rejects legacy 96-byte key-pair exports.
> - Release validation derives the public key from the seed and compares it with K0 before upload.
> - Keep the private key in the macOS login Keychain and one separate encrypted offline recovery copy. Never commit it.
> - The release workflow needs OpenSSL 3 or newer with Ed25519 support to derive the public key. macOS system LibreSSL lacks it. The workflow installs `openssl@3`; unit tests do not need it.

Key rotation is deferred. Sparkle 2.9.6's `generate_appcast` adds no enclosure signature when the signing seed does not match the embedded public key, and each installed client authenticates the feed with its own key ([Sparkle's guide](https://sparkle-project.org/documentation/#rotating-signing-keys)). One replacement `appcast.xml` cannot serve both K0 and a new K1. Keep K0 until all of these are true:

- A bridge release can be signed explicitly with `sign_update`.
- The K0 and K1 generations have separate authenticated feed routes.
- Packaged A→B and B→C paths pass tests, including a lagging A client that still receives B after C is published.

Current clients are ad-hoc signed, so losing K0 requires an independently authenticated recovery path. A new Apple signing identity cannot repair it afterward.

### Delta updates

Sparkle deltas cover changes to the launcher, `Sparkle.framework`, and app resources. The runtime is not in the bundle, so a runtime change does not change the app archive. Before `generate_appcast`, `scripts/sparkle_deltas.py fetch` downloads the full archives of the newest published releases (`SPARKLE_DELTA_SOURCE_COUNT` in `scripts/lib/project_config.py`). `generate_appcast --maximum-versions 1 --maximum-deltas N` builds one delta per source and keeps only the new version in the feed. Clients older than the oldest source, or that reject a delta, use the full archive. Delta generation is best effort: a missing release, failed listing, or failed download logs a warning and skips that source, and the complete archive still ships.

`generate_appcast` names deltas after the app bundle, but GitHub stores the asset with dots, which breaks the URL. `scripts/sparkle_deltas.py finalize` copies the referenced deltas into `dist/` under GitHub-safe names, rewrites their URLs, and re-signs the feed, because the signature covers those URLs. `validate_sparkle_keys.py --delta-directory dist` verifies every delta with `sign_update --verify`, and deltas are in `SHA256SUMS` and the attestation. Sparkle ignores the custom `Icon\r` file that `NSWorkspace.setIcon` writes into the bundle, so icon customization does not invalidate deltas; any other bundle change makes Sparkle use the full archive.

## Onboarding after a release

The setup assistant always does one silent Sparkle check before version-specific onboarding, and a failed check does not block setup. If a newer release exists, setup stays pending and opens Sparkle's updater, then resumes after the newer launcher is reopened. On a new installation, setup also asks for the runtime architecture; see [Game runtime](../help/runtime.md#macos-support).

To make every existing user rerun setup, bump `AppConstants.Onboarding.schemaVersion` and add the new schema to `OnboardingProgressStore.requiredSchemaVersions` with a reason in `OnboardingWelcomeView.requiredSetupReason(schema:)`. Returning players then see why and **Skip Setup** stays hidden until they finish, while first-time users can still skip. A bump resets setup progress only, not preferences. In debug builds, the **Required** toggle next to **Onboarding preview** shows this state.
