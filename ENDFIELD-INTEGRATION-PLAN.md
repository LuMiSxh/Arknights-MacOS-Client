# Arknights: Endfield Client Integration Plan

## 1. Current Baseline

Both `main` (`53e965af`) and `Arknights-MacOS-Runtime` (`v1.1.0-rc1`) already cover much of the groundwork from the old `experiments/endfield/PLAN.md`. Work proceeds in one PR on branch `feat/endfield-client` (`.worktrees/feat-endfield-client`) in six sequential stages.

### Already on `main`
- **Domain & paths:** `Game` (`.arknights`, `.endfield`) and `EndfieldServer` (`.global`) in `Sources/ArknightsCore/Shared/Domain/Game.swift`; isolated `Games/endfield-global` and `Environments/endfield-gryphline-arm` in `Sources/ArknightsCore/Shared/Persistence/AppPaths.swift`.
- **Runtime contract:** `EndfieldRuntimeSupport` discovers `bin/Endfield`, `Arknights Endfield.app`, `lib/wine/aarch64-windows/stepministrator.exe`, and `share/vulkan/icd.d/kosmickrisp_mesa_icd.aarch64.json` on `.arm` only. `RuntimeInstaller+Signature.swift` signs `Arknights Endfield.app`.
- **Crypto & Gryphline API:** `HypergryphManifestCipher` already implements the exact AES-256-CBC key and IV used by Endfield's `config.ini` and `game_files`. `HypergryphLauncherAPI` already speaks `batch_proxy`.
- **Video backgrounds & multi-game shell:** `CustomizationController+Video` plays looping `HeroBackground.video(url:poster:)` backgrounds gated by `ContinuousMotion`. `ArknightsGame`/`ActiveGameContext`, `OnboardingFlow`, and `SettingsSection` separate shell state from per-game state.

### Already in Runtime `v1.1.0-rc1`
- Patched KosmicKrisp (`0001`–`0025`): NVIDIA GPU spoof (`LMISXH_AKMOCL_KK_GPU_*`), MetalFX SR + FG (`MTL4FXFrameInterpolator`), Streamline extensions, present-time drawable fetch with latest-wins pending present, and the game-agnostic GPU online shading estimator.
- Patched DXMT (`0001`–`0007`): NGX Vulkan SR/FG (`nvngx.dll`), NVAPI/DXGI Streamline (`nvapi64.dll`, `dxgi.dll`), and `winemetal` fixes.
- Bundled `stepministrator.exe`, `bin/Endfield`, and `Arknights Endfield.app`.

---

## 2. Disposition of `experiments/endfield/`

| Lab file | Decision | Target / Reason |
| :--- | :--- | :--- |
| `gamecrypt.py` | **Drop** | Already implemented via CommonCrypto in `HypergryphManifestCipher.swift`. |
| `zipstream.py` | **Port** | `ArknightsGameInstallation` — ZIP64 central directory over HTTP Range + streaming `VirtualPartReader` + DEFLATE/STORE extraction (`zlib`), lexical + `O_NOFOLLOW` symlink checks, CRC32 + atomic `.part` rename. |
| `installer.py` | **Port** | `ArknightsGameInstallation` — split-ZIP part orchestration, sliding-window part deletion after extracting ready entries, resumable state JSON, peak-disk estimate (`remainingInstalled + 2 * maxPartSize`). |
| `updates.py` | **Port** | `ArknightsGameInstallation` — `config.ini` decryption + INI parser, `GET /api/game/get_latest`, and full incremental `v2_patch_info` / `v2_verify_files` / `cd_key` / `hpatchz` patching with automatic fallback to split-ZIP when `patch` is absent or cannot apply. |
| `media.py` | **Port** | `ArknightsGameInstallation` + `ArknightsCustomization` — fetch `get_main_bg_image` (`url` WebP + `video_url` MP4) and cache official video + still poster in `ArtworkCache`. |
| `lab.py` (launcher download) | **Port** | `ArknightsGameInstallation` — `GET /api/launcher/get_latest` to fetch, MD5-verify, safely extract, and version-track GRYPHLINK `Games.exe` inside the Endfield prefix. |
| `lab.py` (prefix & launch) | **Port** | `ArknightsGameRuntime` — `G:` dosdevice symlink, DXMT/NGX DLL sync + registry keys, `stepministrator.exe` launch chain, KosmicKrisp + DLSS patch-gate environment, prefix-wide shutdown (`PlatformProcess.exe`, `CefViewWing.exe`). |
| `lab.py` (guards, `mf-prefix`, `collect`, `dxmt-d3d11`, `vulkan-mvk`, `mullion`) | **Drop** | Diagnostic-only lab harnesses and rejected renderers. |
| `stepministrator/stepministrator.c` | **Drop** | Built and shipped inside the ARM runtime (`v1.1.0-rc1`). |

---

## 3. Locked Decisions

1. **DLSS / NVIDIA spoof toggle:** Implemented as a `RuntimePatch` family gate (`.kosmicKrispDLSS`, default on) like all other runtime patches, so users can pick DLSS or FSR3 in game and turn off the gate in Settings if needed.
2. **Custom artwork & official media:** Custom artwork/video is **per game** (Arknights paths unchanged; Endfield under `Artwork/endfield/`). Official Endfield background fetches live-verified `get_main_bg_image` (`url` WebP poster + `video_url` MP4 loop on `gl-utils-public.hg-cdn.com`). Official wordmark fetches `https://web-static.hg-cdn.com/endfield/official-v4/_next/static/media/title.885fec59.png` (`HTTP 200`), with text-wordmark fallback.
3. **Incremental `hpatchz` updates:** Built now via an embedded MIT `CHDiffPatch` C target in SwiftPM (`sisong/HDiffPatch`), passworded ZIP extraction (`cd_key`), `delete_files.txt`, `vfs_files/vfs_patch/`, and `v2_verify_files` verification, with automatic fallback to split-ZIP when `patch` is null or cannot apply.
4. **Release gating:** `1.1.0` ships to Canary first; Endfield is always visible on supported Macs with an optical **Canary** badge and a one-time Canary warning when selected.
5. **Delivery:** One PR on `feat/endfield-client` built in six sequential stages.
6. **Game switcher UI:** Single circular Liquid Glass game-icon button to the left of the main bottom HUD capsule (active game icon + subtle chevron) opening a Liquid Glass popover listing Arknights and Arknights: Endfield (with Endfield's optical **Canary** badge and installed status), paired with `⌘1` / `⌘2` keyboard shortcuts and menu bar items.

---

## 4. Six Stages

1. **Stage 1 — Core preferences, patch gate & paths (`ArknightsCore`)**
   - `RuntimePatch.kosmicKrispDLSS` + `games: Set<Game>`, `EndfieldPreferences`, `LauncherBranding.launcherBackgroundVideo`, per-game custom artwork paths & Endfield download/state/log paths in `AppPaths`, `AppConstants.Endfield`, `LauncherPreferencesStore` Endfield keys.
2. **Stage 2 — Endfield API, ZIP64 streaming installer, incremental `hpatchz` patcher & GRYPHLINK starter (`ArknightsGameInstallation`, `CHDiffPatch`)**
   - `DownloadHTTPPolicy` Endfield hosts, `EndfieldLauncherAPI`, `EndfieldInstalledGame` (`config.ini`), `Zip64StreamReader`, `EndfieldInstaller`, `EndfieldPatcher` + `CHDiffPatch`, `GryphlinkStarterInstaller`, and offline fixture tests.
3. **Stage 3 — Endfield runtime launch & session lifecycle (`ArknightsGameRuntime`)**
   - `WineRuntime+EndfieldPrefix`, `EndfieldLaunchEnvironment` (KosmicKrisp + DLSS patch-gate family), `stepministrator` launch chain, ARM-only eligibility gate, prefix-wide shutdown (`PlatformProcess.exe`, `CefViewWing.exe`), and unit tests.
4. **Stage 4 — Per-game custom artwork, official Endfield video background & wordmark (`ArknightsCustomization`)**
   - Per-game `CustomizationController` custom image/video storage, `ArtworkCache` official MP4 video + WebP poster + Endfield wordmark caching with 256 MiB cap and still fallback, and unit tests.
5. **Stage 5 — UI, Game Switcher, Settings, Onboarding, Presence & Diagnostics (`ArknightsLauncherUI`, `ArknightsOnboarding`)**
   - `EndfieldGame`, Home game switcher (with optical **Canary** badge + first-selection warning), `EndfieldSettingsSection`, Onboarding, Storage, Playtime, Discord Presence, Diagnostics, and `#if DEBUG` simulation.
6. **Stage 6 — Pin runtime `v1.1.0-rc1`, docs, privacy, changelog & full CI**
   - Pin `v1.1.0-rc1`, update `docs/help/`, `docs/development/design.md`, `web/src/routes/privacy/+page.svelte`, `CHANGELOG.md`, remove this temporary plan file and `.worktrees/feat-endfield` if requested, and run `just ci` + production web build.
