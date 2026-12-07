# Arknights: Endfield lab

## Purpose and status

This lab tests Arknights: Endfield on the app's ARM Wine runtime.

- Status: experiment. The lab is not part of the app, SwiftPM, or CI.
- The lab moves into the client only if the exit criteria pass.
- Files: `lab.py` (CLI), `installer.py` and `zipstream.py` (streaming installer), `updates.py` (version and update check), `gamecrypt.py` (AES-256-CBC), `test_installer.py`, `test_lab.py`, `test_updates.py`, `fixtures/`, and this README.

## Current state

Vulkan is required; forcing D3D11 (DXMT) loses in-game features, and MoltenVK shows the same problems.
On a Mac mini M4 (16 GB, macOS 27.2.1), `vulkan-kk` reaches and sustains gameplay using the `v1.0.5-rc1` (`alpha-5`) ARM runtime and the local KosmicKrisp build from `kk-endfield` (patches `0001`–`0011` on `Arknights-MacOS-Runtime` branch `feat/kosmickrisp-patch-series`).
The `AGX: Channel error 2` GPU hang, FSR3 Frame Generation dark-frame flicker (patch `0009`, `MTL_MATH_MODE_RELAXED`), and flickering black terrain triangles (patch `0010`, aligned non-packed global vector loads and stores) are fixed.
Patch `0011` deduplicates and compresses serialized MSL in `VkPipelineCache`, shrinking `vulkan_pso_cache.bin` from 3.23 GiB (failed `fwrite`) to 935 MiB so warm launches skip the shader warmup screen. Process footprint dropped from 47 GB to 27 GB.

## Safety

- The lab root is separate from the app. The default is `~/Library/Application Support/EndfieldLab`.
- Set `ENDFIELD_LAB_ROOT` to use another root.
- The app's runtime is read-only for the lab. The lab never writes to it.
- The lab writes only under its root.
- Use a throwaway Gryphline account. Do not sign in with your main account.
- Use `--dry-run` before every launch. It prints the environment and command without running them.

## Findings

Each finding lists its source. Verify a finding before you rely on it.

- **Engine.** The game uses Unity IL2CPP on x86_64. Unity documents its player command-line flags ([Unity player arguments](https://docs.unity.com/en-us/engine/6000.0/manual/unity-editor/command-line-arguments/player)).
- **Renderer.** Reports say the Vulkan renderer is selectable. Direct3D 12 under Wine fails with "Cannot load DXIL conversion library" ([Endfield_FineWine PR 21](https://github.com/stoicswe/Endfield_FineWine/pull/21)).
- **Runtime graphics.** The app's ARM runtime and the catalog runtime both ship KosmicKrisp: `lib/libvulkan_kosmickrisp.dylib`, the Khronos loader `lib/libvulkan.1.dylib` (1.4.363), and an ICD file in `share/vulkan/icd.d/`. Wine loads `libvulkan.1.dylib`, so `VK_DRIVER_FILES` selects the driver. The `arm-1.0.2` driver is a newer build than the catalog's (different size and hash, 2026-11-26 against 2026-11-17).
- **KosmicKrisp requirements.** The driver needs macOS 26 or later and Apple silicon ([Mesa KosmicKrisp](https://docs.mesa3d.org/drivers/kosmickrisp.html)).
- **Runtime DXMT payload.** The app's ARM runtime ships `DXMT/x64` with `d3d10core.dll`, `d3d11.dll`, and `dxgi.dll`, plus a builtin `winemetal` (`lib/wine/aarch64-windows/winemetal.dll` and `lib/wine/aarch64-unix/winemetal.so`). The catalog `wine-11-22-arm64-v0-7-2-alpha-2` runtime has neither, so `dxmt-d3d11` cannot start there. DXMT has no D3D12. The `vkd3d-kk` backend uses Wine's builtin `d3d12.dll` (vkd3d) on KosmicKrisp instead. Expect the DXIL error there.
- **UnityPlayer 1114.** A native DXMT `d3d11.dll` loaded against a missing or different `winemetal` fails its DLL initialization. Unity reports that as error 1114, "unityplayer.dll fehlt oder ist beschädigt". Use a runtime that bundles `winemetal`, and refresh the prefix DLLs after a runtime change.
- **Freeze evidence.** `collect` on the 23:01 `vulkan-mvk` run found kernel `IOGPUCommandDescriptor::prepare` faults for `Endfield.exe` from 23:01:26 to 23:15:27, with negative `remainingBytes` and `maxWired` 12,713,115,648. WindowServer froze at 23:16. A process RSS guard alone may not catch GPU-side memory.
- **Vulkan decision.** Vulkan is required. Forcing D3D11 (DXMT) loses in-game features, and MoltenVK shows the same problems. KosmicKrisp work continues.
- **Old freeze: prepare fault.** The kernel `IOGPUCommandDescriptor::prepare` fault showed preparedBytes and requiredBytes differing by exactly one 3008x1692 drawable (20,676,608 bytes). It froze WindowServer.
- **Cause 1: swapchain recreation.** Mesa WSI creates the new swapchain before destroying the old one. Both share the CAMetalLayer residency set, so destroying the old one detached the set the new one needed. Fix: refcount attach and detach per queue and set.
- **Cause 2: layer set mutated in flight.** Core Animation mutates the layer residency set while work is in flight; a fourth drawable appears with three swapchain images. Fix: do not attach the layer set to the queue. Each presented drawable goes into a small set owned by its command buffer. The prepare fault and WindowServer freezes stopped after this.
- **Earlier patches.** Patches 0001-0005 keep the allocation cap on macOS 27, commit only on change, add tracing, add a BO recycle cache, and use per-command-buffer residency sets. The BO cache cut residency commits from about 1300 to 53.
- **First gameplay and drawable pile-up.** The game reached gameplay for 2-3 frames with heavy whole-Mac lag. After a GPU timeout it kept presenting, and CAMetalLayer allocated a new drawable per acquire (+2.9 GB in 5 s). Fix: return `VK_ERROR_DEVICE_LOST` from submit, acquire, and present after loss.
- **Frame latency cap.** A one-frame cap, modeled on DXMT local patch 0005, is set by `LMISXH_AKMOCL_KK_MAX_FRAME_LATENCY` (default 1).
- **Memory pressure rejected.** DXMT runs under equal or worse pressure (about 85 MB free, 4-5 GB compressed, 5.6-7.1 GB GPU alloc) without problems. A queue-attached device residency set (`LMISXH_AKMOCL_KK_RESIDENCY=queue|cmdbuf`) did not change the outcome.
- **Resolved blocker: GPU hang.** Runs logged kernel `AGX: Channel error 2`, then `kIOGPUCommandBufferCallbackErrorTimeout` after about 15.5 s. Cause: KosmicKrisp lowered `nir_scope_device` workgroup barriers as threadgroup-only in Metal, and left global and image atomics unfenced across threadgroups. Fix: patches `0006` (device-scope barriers) and `0010` (atomic device-memory fences).
- **Shader caches and `alpha-5`.** Patch `0011` keeps compiled NIR/MSL shaders in the Mesa disk cache across runs. Patch `0012` isolates named Vulkan apps into per-app Metal shader caches and marks Metal's `libraries.data` and `libraries.list` FDs `FD_CLOEXEC`. Apple Metal opens those files without `FD_CLOEXEC`, so `PlatformProcess.exe` and `CefViewWing.exe` inherited them across `fork`/`exec` and caused Metal to create extra 192 MB cache shards. On `alpha-5`, DXMT's `dxgi.dll` sets `dxmt/Endfield.exe/com.apple.metal` before Vulkan loads, and patch `0012` still marks its active cache FDs `FD_CLOEXEC`. With `alpha-5` (`v1.0.5-rc1`) and patches `0001`–`0012`, warm load dropped from 7–8 minutes to about 1 minute (one 192 MB shard, 100% AIR cache hit; the final 1% is PSO/AGX compilation), footprint fell from 47 GB to 27 GB, and in-world FPS rose from ~40 to ~50 FPS.
- **Resolved visual bugs.** FSR3 Frame Generation dark-frame flicker was fixed by patch `0009` (`MTL_MATH_MODE_RELAXED`), which stops LLVM `ninf` from folding `SrgbToLinear` multiply by `-INFINITY` to `poison`. Flickering black right-triangles on terrain snow were fixed by patch `0010` (aligned non-packed Metal vectors for naturally-aligned `load_global`/`store_global`), which stops Metal from splitting coherent `uint2` work-queue accesses into torn 32-bit operations.
- **Stray `CefViewWing.exe`.** `CefViewWing.exe` can stay alive after the game exits and hold prefix or cache FDs open. Kill it when cleaning up between runs.
- **Lab guard.** The guard ends the prefix on the first `AGX: Channel error` kernel line (GuardKind `gpu-hang`). The `--gpu-limit-gb` brake was used at 7 GB.
- **Surface count.** The real swapchain surface is min=3 max=3 (Player.log `HGSwapchain Adjust: request minImageCount=3 (surface min=3 max=3 ...)`).
- **No upstream report.** Research on 2026-11-29 found no Endfield or KosmicKrisp report of this fault. Apple documents that residency sets may change while the GPU runs; changes apply on commit.
- **Intro video.** The intro plays on DXMT and stays black on Vulkan. The video path is therefore not the bug; the Vulkan present path is.
- **Shader compilation is Vulkan-only.** DXMT starts the game without a shader compile. The Vulkan path compiles shaders before gameplay: several minutes cold, and about 1 minute warm with patches `0011`–`0012`.
- **NVAPI and NGX are alpha-4 and newer.** The catalog release `wine-11-22-arm64-v0-7-2-alpha-4` (2026-11-24) and `alpha-5` (pinned in `v1.0.5-rc1`) ship `nvapi64.dll` and `nvngx.dll`. Alpha-5 also ships builtin DXMT `dxgi.dll` and DXVK 3.2.0 `d3d9.dll`. The catalog is at `https://web.aws.riverfog7.com/files/wine/catalog.json`.
- **DLSS is unsupported in alpha-4's NGX.** The runtime's `nvngx.dll` contains `NVSDK_NGX_D3D11_GetFeatureRequirements: unsupported feature` and the D3D12 equivalent. `patches/dxmt/local/0002-nvngx-Report-unsupported-features-correctly.patch` returns `FEATURE_NOT_SUPPORTED` on purpose. Streamline initializes now, so the missing loader is fixed, but the game hides DLSS because the driver says it cannot run it. Alpha-4's DXVK D3D9 path also needs `VK_DRIVER_FILES`; without it, DXVK fails and the game crashes in `EndfieldBase.dll`.
- **Platform.** Endfield ships only on the ARM runtime. It needs macOS 27 or later.
- **Anti-cheat.** ACE runs as a kernel-level driver. The community project [Endfield_FineWine](https://github.com/stoicswe/Endfield_FineWine) documents its work in `docs/technical.md`. Most of its fixes target Rosetta.
- **ACE lead.** The relevant patches for us are `ARM/stage1-macos` patches 0010 to 0013. They cover `ntoskrnl` and `wdfldr.sys` for ACE's ARM64 drivers. No report yet confirms ACE under FEX. ACE patches belong in the private ARM Wine repository.
- **Distribution API.** The launcher API is `POST https://launcher.gryphline.com/api/proxy/batch_proxy`. Use kind `get_latest_game` and appcode `YDUTE5gscDZ229CW`. Channel is 6. Sub-channel is 6 or 9999, which is unresolved.
- **Full install.** The full install is 59 split ZIP parts on `beyond.hg-cdn.com`. The download is about 62 GB. The installed size is about 68 GB. The manifest's `total_size` (about 131 GB) is the download plus the installed size. Virtual file system resources come from `get_latest_resources`.
- **Reference code.** [AugustLigh/LLauncher](https://github.com/AugustLigh/LLauncher) is an MIT reference for the API. Do not copy code from GPL or AGPL projects.
- **Parent check.** `Endfield.exe` runs only when the official `Games.exe` is its parent process ([reakjra/stepministrator](https://github.com/reakjra/stepministrator)).
- **Launch chain.** A `+process` trace of a working run shows the chain. GRYPHLINK `Launcher.exe` starts `1.6.0\Games.exe`. `Games.exe` starts `"G:\Endfield.exe" -launcher_lang=en-us -launcher_sub_channel=6` with a plain `CreateProcess`. The game gets no renderer flag; the launcher's **Rendering Mode** setting selects Vulkan. The game then starts `PlatformProcess.exe` and ACE starts `ACE-Service64.exe -autorun`.
- **Next parent test.** Start `Games.exe` alone with `--parent launcher --launcher-exe 'C:\Program Files\GRYPHLINK\1.6.0\Games.exe'`. If the game starts, the client needs no helper. Otherwise build stepministrator in the private ARM runtime pipeline with its llvm-mingw toolchain and ship it in the runtime.
- **Runtime to use.** Use the `arm-1.0.5-rc1` (`alpha-5`) runtime under `<lab>/runtimes/arm-1.0.5-rc1/Runtime` with `--vk-driver` pointed at `<lab>/drivers/kk-main/share/vulkan/icd.d/kosmickrisp_mesa_icd.aarch64.json`. Older runs used the app's `Runtimes/arm-1.0.2`. The catalog `wine-11-22-arm64-v0-7-2-alpha-2` runtime remains useful only for comparing Vulkan drivers; a local `bin/wine64 -> wine` symlink was added there.
- **Backend guidance (maintainer report).** The ARM runtime maintainer reports that DXMT works best, Vulkan is slightly slower, D3D12 does not work, there is no D3DMetal, DLSS works, and Endfield reaches 4K with DLSS on his Mac. Only DXMT is confirmed in this lab.
- **Endfield environment.** Yaagl's Endfield defaults are `FEX_MAXINST=5000`, `FEX_MULTIBLOCK=1`, `WINE_DARWIN_SPARSE_READ=1`, `WINE_NGX_SIGNER=1`, and `GST_PLUGIN_FEATURE_RANK=atdec:MAX,avdec_h264:MAX`. Pass them with `--env`.
- **Sidecar.** Projecting the game to an iPad with Sidecar caused GPU lockups and Mac freezes. It also broke the native fullscreen Space. Test on a physical display only.

## Distribution protocol

Facts verified against the live API on 2026-11-22:

- Request: `POST https://launcher.gryphline.com/api/proxy/batch_proxy` with kind `get_latest_game`, appcode `YDUTE5gscDZ229CW`, channel `6`, and an empty `version`. Send a random `device_id` per run.
- Sub-channels `6` and `9999` return the same manifest.
- The response is `proxy_rsps[0].get_latest_game_rsp`. All numbers are strings.
- Version `1.6.4` lists 59 packs in `pkg.packs[]`. Each pack has `url`, `md5`, and `package_size`.
- The packs are one ZIP cut into byte-exact parts named `.zip.001` to `.zip.059`. Parts are 1 GiB each. The last part is about 101 MB.
- `pkg.total_size` is the installed size in bytes (130924997432). `pkg.package_type` is `ALL_PACKAGE`. `patch` is null.
- `pkg.file_path` points to an encrypted `game_files` manifest. Its MD5 is `pkg.game_files_md5`. The installer ignores its contents.
- The ZIP central directory sits at the end of the last parts. Run `install --plan` to confirm that and to list the entries.

Install flow:

1. Read the manifest. Read the ZIP central directory with HTTP Range requests on the last parts. The limit is 64 MiB of ranged bytes.
2. Download one part at a time, in order, to `<lab>/downloads/<name>.part`. Resume with Range. Verify size and MD5. Rename atomically.
3. Extract every entry whose bytes lie in parts that are on disk. Verify CRC32 and size. Write to `<file>.part`, then rename.
4. Delete a part when no unextracted entry overlaps it.
5. Save progress to `<lab>/state/install-<version>.json`. A killed install resumes without redownloading deleted parts.

Peak disk is the installed size plus about two parts. That is about 133 GB for 1.6.4. Fewer parts stay on disk when no entry spans a part boundary. An entry that spans N parts keeps N parts on disk.

Safety rules:

- The installer connects only to `launcher.gryphline.com`, `launcher.hg-cdn.com` (the launcher zip), and `beyond.hg-cdn.com` over https. It rejects other hosts, ports, and redirects.
- It rejects absolute paths, drive letters, `..`, empty components, and symlink entries.
- It never follows a symlink under `<lab>/game`. It writes only under the lab root.
- It supports stored and deflate entries only.

## Game updates

The launcher API reports the latest version and, when it can patch an install, the patch files. These facts come from the live API on 2026-11-27.

Request:

```text
GET https://launcher.gryphline.com/api/game/get_latest
  ?appcode=YDUTE5gscDZ229CW
  &launcher_appcode=TiaytKBUIEdoEwRT
  &channel=6&sub_channel=6&launcher_sub_channel=6
  &disk_type=0&patch_encrypt=true
  [&version=<installed>]
```

- Send no `device_id`.
- The response holds `version`, `action` (1 means update required), `state` (1 means the install is ahead), and `launcher_action`.
- `pkg` holds `packs[]`, `url`, `file_path`, `game_files_md5`, and `total_size`.
- `patch` holds `patches[]` or `url`, `v2_patch_info_url|md5|size`, `v2_verify_files_url|md5|size`, `cd_key`, and `total_size`. It can be null.
- `pre_patch` has the same shape as `patch`.

Read the installed version from the game's `config.ini`. The file is AES-256-CBC encrypted.

- Key, hex: `c0f30e1ce763bbc21cc355a34303ac50399444bff68c4a22af398c0a166ee143`.
- IV, hex: `33467861192750649501937264608400`. This is 16 bytes. The ASCII form is 32 bytes and invalid for AES-CBC.
- The decrypted INI has `[Game]` with `version`, `entry`, and `entry_md5`. Run `lab.py version`.

The `game_files` manifest uses the same AES scheme. `installer.py` checks only `pkg.game_files_md5` and ignores the manifest contents.

Observed live:

- The lab install reports `1.7.2`.
- Requesting `1.7.2` returns `action` 0 and no packs.
- Requesting `1.7.1`, `1.7.0`, `1.6.x`, or `1.4.0` returns `action` 1, 63 packs, and `pkg.total_size` 139623810121. `state` is 0.
- `patch` and `pre_patch` were null for every version probed on sub-channels 6 and 9999, and through `batch_proxy` too. The server offered only the full package.
- The lab therefore could not download `v2_patch_info` or `v2_verify_files`. `lab.py update-check` fetches them into `<lab>/updates/` when a patch appears.

Applying a patch would need:

1. Download `v2_patch_info` (plain JSON) and `v2_verify_files` (AES), verify their MD5 and size, and decrypt the verify list.
2. Download each patch archive. Extract it with the password in `cd_key`.
3. Apply each per-file binary diff with [hpatchz](https://github.com/sisong/HDiffPatch) (MIT). Honor `delete_files.txt`, and copy VFS diffs from `vfs_files/vfs_patch/`.
4. Verify the result against `v2_verify_files`, then write the new `config.ini`.

Patch URLs are not observed yet. If they use a host other than `beyond.hg-cdn.com`, add it to `installer.ALLOWED_HOSTS`.

## stepministrator

`stepministrator` is our own small Windows helper. We wrote it from scratch under MPL-2.0. Its name refers to reakjra/stepministrator (GPL-3.0). We did not copy code from it.

`Endfield.exe` runs only when its parent process is the official `Games.exe`. `Games.exe` alone idles. On 2026-11-22 a trace showed that it loads Qt and WinHTTP and then waits. GRYPHLINK's `Launcher.exe` drives it to start the game.

How the helper works:

1. It starts the official `Games.exe` suspended. It never runs, so it has no window, no Dock tile and no CPU. This is the approach of LLauncher's MIT `gryphlink-start`.
2. It starts `G:\Endfield.exe` with `Games.exe` as its parent process, through `PROC_THREAD_ATTRIBUTE_PARENT_PROCESS`.
3. It waits for the game to exit. Then it terminates `Games.exe`.

Start lab runs from your own terminal. Runs started from an agent's shell hang: x86_64 processes spin at about 60% CPU and show no window. All stepministrator failures logged before 2026-11-22 came from that shell, not from FEX.

Open work:

- **Vulkan shader compile.** Cold compiles take several minutes. Warm compiles take about 1 minute with patches `0011` and `0012`; the last ~1% is AGX PSO compilation after hitting the compiled-variants footprint limit.
- **Intro video.** The intro plays on DXMT. It stays black on both Vulkan drivers, so the remaining work is the Vulkan present path, not the video decoder.
  - Media Foundation DLLs (`mf`, `mfplat`, `mfreadwrite`, `winegstreamer`) load, but `GST_DEBUG=2` shows no pipeline activity.
  - `GST_PLUGIN_FEATURE_RANK=atdec:MAX,avdec_h264:MAX` (Yaagl's setting for Endfield) did not help.
  - Next, trace with `--wine-debug "err+all,+mfplat,+loaddll"`.
  - Killing the game during shader compilation may have left a broken cache. A game repair is being tested.
  - Next, run the [Media Foundation test](#media-foundation-test).

Build the helper with ARM64 llvm-mingw. Unpack llvm-mingw into `<lab>/toolchains/` first:

```sh
uv run --locked python experiments/endfield/lab.py build-helpers
```

The output is `<lab>/prefix/drive_c/stepministrator/stepministrator.exe`. Add `--prefix NAME` to build into another prefix. Add `--dry-run` to print the compiler command only.

### Media Foundation test

[mf-install](https://github.com/Ultimator14/mf-install) copies Microsoft's native Media Foundation DLLs and its H.264 and AAC decoders into a prefix. Yaagl uses this approach. The test uses it in a cloned prefix, in place of Wine's `mf` and `winegstreamer` path.

- This is a diagnostic only. Microsoft's binaries are not licensed for this repository. Never commit or ship them.
- The test pins commit `f8d24e9b600bad038911e8618721c8bfb83872e9`. `lab.py` checks the SHA-256 of each file.
- Downloads go to `<lab>/downloads/mf-install-f8d24e9b/`. Only `raw.githubusercontent.com` is allowed.

Do not run `mf-prefix` while the source prefix runs. The clone copies a live prefix.

`mf-prefix` runs these steps:

1. Checks that the source prefix exists and the target does not. Add `--force` to replace the target.
2. Downloads the pinned files and checks their SHA-256. A failed download leaves the target untouched.
3. Clones the source prefix with `cp -c -R`. APFS copy-on-write keeps the clone small until files change.
4. Points `dosdevices/g:` at `<lab>/game`.
5. Copies the 9 DLLs to `C:\windows\system32`, the x64 set Yaagl copies. Copies `mf.reg` and `wmf.reg` to `C:\mf-install`.
6. Sets a `native` DLL override for each of the 9 DLLs.
7. Imports `mf.reg` and `wmf.reg` with `regedit`.
8. Registers `colorcnv.dll`, `msmpeg2adec.dll`, and `msmpeg2vdec.dll` with `regsvr32`.
9. Waits for `wineserver` to exit.

Each step writes its own log to `<lab>/logs/`. The command stops at the first failing step. Its message names the step and the log.

The runtime has no x86_64 `regsvr32`. Step 8 uses the ARM64 `regsvr32`, which may fail on the x64 DLLs. A failure there is only a warning. `wmf.reg` does not register the decoders, so the test is inconclusive after such a failure. Check that step's log.

Run these commands from your own terminal, not from an agent shell:

```sh
uv run --locked python experiments/endfield/lab.py mf-prefix --runtime "$HOME/Library/Application Support/EndfieldLab/runtimes/wine-11-22-arm64-v0-7-2-alpha-2/wine"
uv run --locked python experiments/endfield/lab.py launch --prefix prefix-mf --backend vulkan-kk --parent stepministrator --runtime "$HOME/Library/Application Support/EndfieldLab/runtimes/wine-11-22-arm64-v0-7-2-alpha-2/wine" --wine-debug "err+all,+mfplat,+loaddll" --env FEX_MAXINST=5000 --env FEX_MULTIBLOCK=1 --env WINE_DARWIN_SPARSE_READ=1 --env WINE_NGX_SIGNER=1
```

The clone copies `drive_c/stepministrator` from `prefix`. Run `build-helpers` first if the helper is missing.

Read the result:

- **Intro plays:** the Wine Media Foundation path (`mf` or `winegstreamer`) is the bug.
- **Still black:** the bug is not in that path. Check rendering, or video that does not use Media Foundation.

## Usage

Run every command from the repository root.

Print the help:

```sh
uv run --locked python experiments/endfield/lab.py --help
uv run --locked python experiments/endfield/lab.py launch --help
```

The game folder comes from, in order: the `ENDFIELD_GAME_DIR` environment variable, the file `<lab>/state/game-dir`, then `<lab>/game`. Every command uses it. `prefix --game-dir PATH` writes the state file.

Create the lab prefix. Add `--force` to recreate an existing prefix. The prefix links `G:` to the game folder. It fails when an external game folder is missing, for example when the volume is not mounted:

```sh
uv run --locked python experiments/endfield/lab.py prefix --dry-run
uv run --locked python experiments/endfield/lab.py prefix \
  --runtime "$HOME/Library/Application Support/com.lumisxh.arknights-client/Runtimes/arm-1.0.2" \
  --game-dir /Volumes/ExtStorage/Games/Endfield
```

Recreate the prefix with these commands, in this order:

1. `prefix`
2. `launcher`
3. `build-helpers`
4. `launch`

The `launcher` command installs the GRYPHLINK launcher into the prefix. It calls `GET https://launcher.gryphline.com/api/launcher/get_latest`, downloads the zip, checks its MD5 and size, and extracts it. It does not run the launcher's UI. The client will do the same:

```sh
uv run --locked python experiments/endfield/lab.py launcher
```

Rerun the command to replace the installed version. The command prints the `Games.exe` path. The zip keeps `Games.exe` next to its Qt DLLs and plugins, so the lab copies the whole zip.

Print the install plan. This reads the manifest and the ZIP central directory only. It downloads no parts:

```sh
uv run --locked python experiments/endfield/lab.py install --plan
```

Install the game into `<lab>/game`. The command stops when free disk is below the estimated peak. Add `--force` to skip that check. Run it again to resume:

```sh
uv run --locked python experiments/endfield/lab.py install
```

Print the installed game version. It decrypts `<lab>/game/config.ini` read-only:

```sh
uv run --locked python experiments/endfield/lab.py version
```

Ask the API for an update, once for the installed version and once for one patch version lower. It downloads only `v2_patch_info` and `v2_verify_files` when a patch exists:

```sh
uv run --locked python experiments/endfield/lab.py update-check
uv run --locked python experiments/endfield/lab.py update-check --version 1.7.1 --no-download
```

Run the lab tests:

```sh
uv run --locked python -m pytest experiments/endfield -q
```

Build the helpers. Add `--dry-run` to print the compiler commands only:

```sh
uv run --locked python experiments/endfield/lab.py build-helpers
```

Clone a prefix with Media Foundation. Add `--dry-run` to print the steps only. See the [Media Foundation test](#media-foundation-test):

```sh
uv run --locked python experiments/endfield/lab.py mf-prefix --dry-run --runtime "$HOME/Library/Application Support/EndfieldLab/runtimes/wine-11-22-arm64-v0-7-2-alpha-2/wine"
```

Print a launch without starting it:

```sh
uv run --locked python experiments/endfield/lab.py launch \
  --backend vulkan-kk --parent direct --dry-run
```

Start the official launcher on the Vulkan backend with the ACE debug channels:

```sh
uv run --locked python experiments/endfield/lab.py launch \
  --backend vulkan-kk --parent launcher --debug ace
```

Start the game on DXMT with the app's ARM runtime. The renderer flag goes after `--`:

```sh
uv run --locked python experiments/endfield/lab.py launch \
  --backend dxmt-d3d11 --parent stepministrator \
  --runtime "$HOME/Library/Application Support/com.lumisxh.arknights-client/Runtimes/arm-1.0.2" \
  -- -force-d3d11
```

Start the game on the alpha-4 builtin D3D11 with NGX, which enables DLSS:

```sh
uv run --locked python experiments/endfield/lab.py launch \
  --backend mullion-d3d11 --parent stepministrator \
  --runtime "$HOME/Library/Application Support/EndfieldLab/runtimes/wine-11-22-arm64-v0-7-2-alpha-4/wine" \
  --retina --env WINE_NGX_SIGNER=1 -- -force-d3d11
```

Start the game on Vulkan with the newer KosmicKrisp:

```sh
uv run --locked python experiments/endfield/lab.py launch \
  --backend vulkan-kk --parent stepministrator \
  --runtime "$HOME/Library/Application Support/EndfieldLab/runtimes/arm-1.0.5-rc1/Runtime" \
  --vk-driver "$HOME/Library/Application Support/EndfieldLab/drivers/kk-main/share/vulkan/icd.d/kosmickrisp_mesa_icd.aarch64.json"
```

Put `--dry-run` before the `--` separator. Everything after `--` goes to the game. Add `--retina` to either command to render at the Retina backing scale.

Options:

- `--backend`: `dxmt-d3d11`, `mullion-d3d11`, `vkd3d-kk`, `vulkan-kk`, or `vulkan-mvk`. `mullion-d3d11` uses the runtime's builtin D3D11, NVAPI, and NGX, and needs alpha-4 or newer. It still points `VK_DRIVER_FILES` at the runtime's KosmicKrisp ICD, because alpha-4's DXVK D3D9 path creates a Vulkan instance. `vulkan-mvk` uses a lab-only MoltenVK from `<lab>/toolchains/moltenvk-*/` (KhronosGroup release, `icd.d/MoltenVK_icd.json` with an absolute library path and without `is_portability_driver`). The ARM Wine does not enumerate portability drivers, so the loader skips MoltenVK while that flag is set. On 2026-11-22 `vulkan-kk` hung the M4 GPU ("firmware-detected lockup") when the game loaded its world.
- `--parent`: `direct`, `launcher`, or `stepministrator`. Only `direct` adds the renderer flag for `--backend`. With `stepministrator`, pass `-force-d3d11` or `-force-vulkan` after `--` to select the renderer.
- `--prefix NAME`: prefix directory under the lab root. Default: `prefix`. Use one directory name; separators and `..` are rejected. Used by `prefix`, `launcher`, `launch`, and `build-helpers`.
- `--runtime PATH`: use a patched runtime, for example `<lab>/runtimes/<name>`. For `dxmt-d3d11`, use a runtime that bundles DXMT. The catalog `wine-11-22-arm64-v0-7-2-alpha-2` runtime has no DXMT or `winemetal`, so that backend cannot start there. The app's arm runtime (`Runtimes/arm-1.0.2`) has both.
- `--debug`: `default`, `ace`, or `vulkan`.
- `--wine-debug RAW`: set a raw `WINEDEBUG` value. It overrides `--debug`.
- `--env K=V`: add an environment entry. Repeat it for more entries.
- `--boot-config K=V`: override a Unity key in `Endfield_Data/boot.config` for this run. Repeat it for more keys. Example: `--boot-config enable-pso-warmup=0`. The lab restores the original file after the run.
- `--launcher-exe` and `--games-exe`: change the Windows paths of the official tools.
- `--memory-limit-gb GB`: end the lab's Wine processes when their summed resident memory exceeds this limit. Default: 12. Use `0` to disable. A run at about 22.8 GB on a 16 GB Mac hung the GPU and froze the display.
- `--gpu-limit-gb GB`: end the run when the IOAccelerator `Alloc system memory` counter exceeds this limit. Default: 10. Use `0` to disable. The healthy DXMT run peaked at 4.9 GB.
- `--vk-diagnostics`: set `VK_LOADER_DEBUG=error,warn`, `MVK_CONFIG_LOG_LEVEL=2`, and add `warn+vulkan` to `WINEDEBUG`. It never adds `+vulkan`, which traces every call and writes gigabytes.
- `--vk-driver ICD_JSON`: use only this Vulkan ICD file for the run, instead of the runtime's. Vulkan backends only. Example: `--vk-driver ~/Library/Application\ Support/EndfieldLab/drivers/kk-main/share/vulkan/icd.d/kosmickrisp_mesa_icd.aarch64.json`. The run record stores the path under `vkDriver`.
- `--retina` / `--no-retina`: set `HKCU\Software\Wine\Mac Driver\RetinaMode` before the launch. Without either flag the lab leaves the value unchanged. Retina renders at the backing scale, so the GPU load and memory grow.
- `kill`: end the game and every process in the lab prefix. Run it over SSH when the display freezes: `uv run --locked python experiments/endfield/lab.py kill --prefix prefix-mf`. It uses the runtime of the running Wine processes, so it works without `--runtime` and when the pinned runtime is not installed.
- `collect RUN`: copy the host crash reports and the system log for a finished run. See [Collect host reports](#collect-host-reports).
- Extra arguments after `--` go to the game.

Each launch writes four files to `<lab>/logs/`:

- A `.log` file with the game output.
- A `.json` file with the exact environment, argument list, runtime path, runtime version, and prefix name.
- A `-record.jsonl` file with one host sample per second. See [Freeze recorder](#freeze-recorder).
- A timestamp in the file name, in UTC.

The `prefix` command logs `wineboot` output the same way.

### Prefix behavior

The `prefix` command:

1. Runs `wineboot.exe -u` in a new prefix.
2. Copies `DXMT/x64/*.dll` from the runtime into `drive_c/windows/system32`.
3. Links `dosdevices/g:` to the game folder.

The prefix environment reuses the launch base environment. This keeps `HOME` inside the prefix.

The `mf-prefix` command clones a prefix with `cp -c -R`. It does not run `wineboot`.

### Launch behavior

- The launcher parent starts the game itself. The lab does not pass game arguments or the renderer flag in this mode.
- The lab stops before a real launch when a required file is missing. A dry run only warns.
- A launch writes `RetinaMode` only when `--retina` or `--no-retina` is given. `RetinaMode` lives in `HKCU\Software\Wine\Mac Driver`.
- A `dxmt-d3d11` launch copies `d3d10core.dll`, `d3d11.dll`, and `dxgi.dll` from the runtime's `DXMT/x64` into the prefix when they differ. A runtime without a DXMT payload fails the launch with a message that names the missing directory. A stale DXMT set fails inside the game as a UnityPlayer load error.

### Freeze recorder

Every launch writes `<lab>/logs/<run>-record.jsonl`. The run name is the log name without its suffix. The recorder samples the host once per second:

- Resident memory of every Wine process from `ps`. Wine names each Unix process after its own binary, so `Endfield.exe` does not reach `ps`. The record and the guard sum the whole prefix instead.
- Free and compressed memory, plus the swap counters, from `vm_stat`.
- Swap usage from `sysctl vm.swapusage`.
- Memory pressure from `memory_pressure -Q`.
- GPU counters from `ioreg -r -c IOAccelerator`: device utilization, in-use memory, allocated memory, and `recoveryCount`.

Each line is one JSON object. It holds a UTC timestamp, the elapsed seconds, the samples, and the guard decision. The first line also holds `processTable`: the five largest processes with their pid, resident bytes, name, and command line. Use it to check how `ps` names the game on a new runtime.

The recorder flushes and fsyncs every line, so a freeze and a hard reboot keep the record up to the last second.

The guard has three triggers. The first one that fires ends the run:

- **Memory.** The summed Wine resident memory from the `ps` sample passes `--memory-limit-gb`.
- **GPU allocation.** A separate loop reads `Alloc system memory` every 250 ms. The record line keeps the latest value. It passes `--gpu-limit-gb`.
- **Kernel fault.** The lab runs `log stream` for the whole run. A kernel line that names `IOGPUCommandDescriptor`, or an IOGPU out-of-memory or "exceeded" message, fires at once. A kernel line that contains `AGX: Channel error` fires at once as `gpu-hang`.

The record gets a `guard-kill` line with the trigger (`kind`, `value`, `limit`) before the lab ends the game. The warning also prints in the terminal. The lab sends SIGKILL to the Endfield, Games, and PlatformProcess Wine processes, then runs `wineserver -k` and waits for the prefix. The lab always stops the `log stream` process at the end of the run.

`launch` fsyncs the Wine log about once per second. The log keeps its tail through a hard reboot.

### Collect host reports

After a freeze and a reboot, gather the host evidence for the run:

```sh
uv run --locked python experiments/endfield/lab.py collect 20261126T220110Z-vulkan-mvk-stepministrator
```

Use the run stamp or the full run name. `collect` writes `<lab>/logs/<run>-collect/`:

- The WindowServer, GPU, Endfield, and Wine reports from `~/Library/Logs/DiagnosticReports` and `/Library/Logs/DiagnosticReports`. It copies only reports newer than the run start.
- `log-show.txt`: the unified log from the run start to two minutes after the last record. It selects kernel GPU, WindowServer, jetsam, and memorystatus messages. `collect` converts the UTC run times to local time, which `log show` expects.
- `log-show.err`: the `log show` error output, when it writes any.

A report that needs root privileges stays in place. `collect` prints the `sudo cp` line and writes `sudo-copy.sh`. Run the line from your terminal, then copy the file into the same directory.

## Background media

The launcher's home screen loops a video. Its web UI gets the URL from the batch API and plays it in a `<video loop>` element. The still image is the fallback.

Request: `POST https://launcher.gryphline.com/api/proxy/web/batch_proxy` with one `proxy_reqs` entry. Its `kind` is `get_main_bg_image`, and its `get_main_bg_image_req` holds `appcode`, `language` (`en-us`), `channel` and `sub_channel` (`6`), `platform` (`Windows`), and `source` (`launcher`).

Response: `proxy_rsps[].get_main_bg_image_rsp` holds `data_version` and `main_bg_image`:

- `url`: a still WebP with `md5`, on `gl-utils-public.hg-cdn.com`.
- `video_url`: an MP4 on the same host. It has no hash or size field.

The UI code is in `1.6.0/res/web/index.f1a2b9.js`, inside the lab prefix's launcher folder (web bundle `version.json` 0.2.15). The UI plays `video_url` only when it is set. It shows `url` when there is no video or the video fails.

Download the files:

```sh
uv run --locked python experiments/endfield/lab.py background
```

The command writes `<lab>/media/main_bg_image.json` with the raw response, then the WebP and the MP4. It downloads each file through a `.part` file and checks the WebP MD5 before the rename. Running it again downloads both files again.

The files from the 2026-11-27 run, read with `ffprobe`:

- Video `1aaccbf685888149b299a1a854d68546.mp4`: 20,817,304 bytes. MP4 (`mp42`), H.264 Main profile at level 5.0, 2324×1392, 30 fps, 450 frames, 15.000 s, 11.1 Mbps, 8-bit `yuv420p`, progressive, no B-frames, no audio track.
- Still `b7c23b1626958a976a6140fe27a3621b.webp`: 4,240,402 bytes, 2324×1392. Its MD5 matches the response.

Loop: the response has one video and no separate loop segment. The first and last frames are close but not identical (35.1 dB PSNR averaged over R, G, B), so a hard loop may show a small step. Check the seam on screen.

For a SwiftUI launcher:

- The video is H.264 in MP4, which AVFoundation plays natively. Do not switch to a VP9 or AV1 WebM for `AVPlayer`.
- Playback in `AVPlayer` is not tested. Test it on Apple Silicon with macOS 15 before shipping. This lab only probed the file.
- `AVPlayerLooper` or a seek on `AVPlayerItemDidPlayToEndTime` loops the item. The file has no audio track, so no audio setup is needed.

`gl-utils-public.hg-cdn.com` is in `installer.ALLOWED_HOSTS`, so the installer accepts URLs on it too.

## Next experiments

In order:

1. **Investigate patch `0008` Metal cache path log.** Patch `0011` resolved warm shader warmup (deduplicating non-VS MSL and compressing serialized MSL with zlib level 1 shrank `vulkan_pso_cache.bin` from 3.23 GiB to 935 MiB so Unity saves it cleanly and skips the warmup screen). Still inspect why patch `0008` logs `kk: failed to set Metal shader cache path to 'kk/<exe>/com.apple.metal' (active: '.../C/dxmt/<exe>/com.apple.metal')` when DXMT initializes Metal before KosmicKrisp overrides it.
2. **Evaluate rebasing `kk-endfield` onto newer Mesa `main`.** Combine any rebase with the visual fixes so the Mesa disk cache rebuilds only once.
3. **Soak test and async pipeline compilation.** Run a 30-minute session for the exit criteria, then test DXMT's skip-unready-draws idea for PSO hitches.

## Test plan

Run the steps in this order:

1. Install the game into `<lab>/game` with the throwaway account.
2. Create the prefix with `prefix`.
3. Get a baseline with the official launcher on `vulkan-kk`.
4. Get a baseline with the official launcher on `dxmt-d3d11`.
5. Record where ACE fails. Use `--debug ace`.
6. Apply the ACE patches in the private ARM Wine repository. Build a patched runtime under `<lab>/runtimes/<name>`.
7. Rerun the baseline with `--runtime`.
8. Test the `stepministrator` parent after running `build-helpers`.
9. Compare the backends on one fixed scene. Record FPS, RAM, visuals, and DLSS.

## Exit criteria

The lab moves into the client only when all of these pass:

- The game gets past ACE.
- The throwaway account signs in.
- A session runs for 30 minutes or more without a crash.
- The backend decision is recorded in the results log.

## Results log

| Date       | Runtime                                                      | Backend                     | Parent                                                        | Outcome                                                        | Notes                                                                                                                                                                                                                                              |
| ---------- | ------------------------------------------------------------ | --------------------------- | ------------------------------------------------------------- | -------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 2026-11-22 | ARM 1.0.1, unpatched                                         | vulkan-kk                   | launcher                                                      | In-game in a native macOS fullscreen Space.                    | `LMISXH_AKMOCL_FULLSCREEN=1`. After the game quits, `PlatformProcess.exe` keeps running and holds the prefix open.                                                                                                                                 |
| 2026-11-22 | ARM 1.0.1, unpatched                                         | vulkan-kk                   | `Games.exe` alone                                             | No game.                                                       | `Games.exe` loads Qt and WinHTTP, then idles.                                                                                                                                                                                                      |
| 2026-11-22 | ARM 1.0.1, unpatched                                         | vulkan-kk                   | stepministrator (ARM64 llvm-mingw, `Games.exe` not suspended) | No game.                                                       | `Games.exe` spins while mapping `hgeventlogsdk.dll`, and `Endfield.exe` spins after `EndfieldBase.dll`, both at about 63% CPU. Invalid: started from an agent shell, which hangs Wine GUI processes.                                               |
| 2026-11-22 | ARM 1.0.1, unpatched                                         | vulkan-kk                   | stepministrator (ARM64 llvm-mingw, `Games.exe` suspended)     | No game.                                                       | `Endfield.exe` spins at about 66% CPU with no loader trace. Invalid: started from an agent shell, which hangs Wine GUI processes.                                                                                                                  |
| 2026-11-22 | ARM 1.0.1, unpatched                                         | vulkan-kk                   | stepministrator (x86_64 MinGW)                                | No game.                                                       | The helper spins at about 66% CPU and loads no DLL. It hangs before the Wine loader under FEX. Invalid: started from an agent shell, which hangs Wine GUI processes.                                                                               |
| 2026-11-22 | ARM 1.0.1, unpatched                                         | vulkan-kk                   | launcher                                                      | Login and in-game. ACE passed.                                 | Game 1.6.4, GRYPHLINK 1.6.0. The launcher defaults to **Vulkan (Recommended)**. The launcher accepted the lab install at `G:\`. No macOS fullscreen Space. FPS not measured yet.                                                                   |
| 2026-11-22 | ARM 1.0.1                                                    | vulkan-kk                   | stepministrator (ARM64, Games.exe running, windows hidden)    | In-game                                                        | Games.exe and its QtWebEngineProcess used about 160% CPU while hidden.                                                                                                                                                                             |
| 2026-11-22 | ARM 1.0.1                                                    | vulkan-mvk (MoltenVK 1.4.2) | stepministrator                                               | Reached the world                                              | Needed the ICD without is_portability_driver; Games.exe crashed in MoltenVK; game footprint about 34 GB on a 16 GB Mac; the Mac froze later (Sidecar active).                                                                                      |
| 2026-11-22 | ARM 1.0.1                                                    | vulkan-kk                   | stepministrator                                               | Mac froze at the world load                                    | gpuEvent "firmware-detected lockup"; Sidecar was active.                                                                                                                                                                                           |
| 2026-11-22 | wine-11-22-arm64-v0-7-2-alpha-2                              | vulkan-kk                   | stepministrator (Games.exe suspended)                         | Game starts; intro video stays black                           | Games.exe 0% CPU, no window, no Dock tile.                                                                                                                                                                                                         |
| 2026-11-26 | wine-11-22-arm64-v0-7-2-alpha-2                              | vulkan-mvk (MoltenVK 1.4.2) | stepministrator                                               | WindowServer froze after about 15 minutes                      | No recorder on that run. `collect` found kernel `IOGPUCommandDescriptor::prepare` faults for `Endfield.exe` from 23:01:26 to 23:15:27, then the freeze at 23:16.                                                                                   |
| 2026-11-26 | wine-11-22-arm64-v0-7-2-alpha-2                              | dxmt-d3d11                  | stepministrator                                               | No game: UnityPlayer 1114                                      | The catalog runtime has no DXMT or `winemetal`, and the prefix held stale DXMT DLLs.                                                                                                                                                               |
| 2026-11-26 | arm-1.0.2                                                    | dxmt-d3d11                  | stepministrator                                               | In-game; the run lasted 116 s                                  | The launch refreshed DXMT from the runtime. Device utilization 20–52%, `recoveryCount` 0, guard saw about 4.4 GB of Wine memory. Intro result not recorded.                                                                                        |
| 2026-11-26 | arm-1.0.2                                                    | vulkan-kk                   | stepministrator                                               | In-game audio; window frozen on the first in-game frame        | `AGX: exceeded compiled variants footprint limit` was the last log line. The render thread stuck in `CAMetalLayer nextDrawable`; GPU allocation 3 → 65 GB while in-use stayed near 1 GB. The guard did not fire because Wine RSS stayed near 3 GB. |
| 2026-11-26 | arm-1.0.2                                                    | dxmt-d3d11                  | stepministrator                                               | In-game; the intro plays                                       | The saved record covers 308 s. Device utilization up to 100%, Wine 7.7 GB peak, GPU allocation 4.9 GB peak, `recoveryCount` 0, guard silent. DXMT does not compile shaders; the game starts immediately.                                           |
| 2026-11-26 | alpha-4 (external)                                           | mullion-d3d11               | stepministrator                                               | Game starts; DLSS hidden                                       | Streamline initializes. `nvngx.dll` reports D3D11/D3D12 features as unsupported, so only FSR3 is offered. Needs `VK_DRIVER_FILES` for alpha-4's DXVK D3D9 path.                                                                                    |
| 2026-11-29 | arm-1.0.2 + local KK (kk-endfield)                           | vulkan-kk                   | stepministrator                                               | Mac froze                                                      | 13:46Z, patch 0005. Kernel prepare fault: prepared 20.6 MB below required.                                                                                                                                                                         |
| 2026-11-29 | arm-1.0.2 + local KK (kk-endfield)                           | vulkan-kk                   | stepministrator                                               | WindowServer died; hard restart                                | 16:39Z, layer tracing. The trace showed the layer set detached after swapchain recreation.                                                                                                                                                         |
| 2026-11-29 | arm-1.0.2 + local KK (kk-endfield)                           | vulkan-kk                   | stepministrator                                               | Guard kill; no freeze                                          | 16:47Z, refcount fix. Kernel prepare fault: prepared 20,545,536 bytes above required.                                                                                                                                                              |
| 2026-11-29 | arm-1.0.2 + local KK (kk-endfield)                           | vulkan-kk                   | stepministrator                                               | Gameplay for 2-3 frames; GPU timeout                           | 16:56Z, drawable residency per command buffer. No prepare fault. Drawable pile-up. Guard GPU-alloc kill at 7 GB.                                                                                                                                   |
| 2026-11-29 | arm-1.0.2 + local KK (kk-endfield)                           | vulkan-kk                   | stepministrator                                               | GPU timeout; heavy lag; Cmd+Q dead                             | 17:26Z, device-lost, latency cap, stall trace. GPU timeout after 15.5 s. Guard GPU-alloc kill. Cmd+Q did not respond.                                                                                                                              |
| 2026-11-29 | arm-1.0.2 + local KK (kk-endfield)                           | vulkan-kk                   | stepministrator                                               | GPU timeout (AGX channel error 2)                              | 17:39Z, queue residency mode. Guard GPU-alloc kill.                                                                                                                                                                                                |
| 2026-12-06 | arm-1.0.5-rc1 (`alpha-5`) + local KK (patches `0001`–`0012`) | vulkan-kk                   | stepministrator                                               | Playable gameplay at ~50 FPS (FG off); ground-texture glitches | Run 1 (cold cache) and Run 2 (warm cache): warm load ~1 min (down from 7–8 min), 1 Metal cache shard (192 MB, 100% AIR hit in `dxmt/Endfield.exe`), `Endfield` footprint 27 GB (down from 47 GB), ~4 GB swap.                                      |
