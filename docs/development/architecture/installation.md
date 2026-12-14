---
title: Installation architecture
description: Manifest validation, exclusive installation, and per-region state boundaries
order: 20
---

# Installation architecture

`InstallationController` owns region, directory, readiness, progress, and tasks. `GameInstaller` does the filesystem and transfer work, and `LauncherAPI` gets the version, manifest, and CDN URLs. The controller and `LauncherLifecycleStore`, not the installer, choose the region, update the UI, and judge a partial install.

Publisher APIs differ:

- Global, Japan, and Korea share the Yostar API shape and signature algorithm. Base URLs and `game_tag` values differ.
- Taiwan uses Gryphline batch metadata. `game_files` is an encrypted JSON-lines manifest with MD5 checksums. The adapter accepts only allowlisted HTTPS hosts, never starts the vendor launcher, and then applies the same path and download checks as every other region.
- China and China (Bilibili) use one Hypergryph batch metadata endpoint per distribution channel.

> [!IMPORTANT]
> - Installation is exclusive: `LauncherLifecycleStore` plus an installer-root `flock` (`InstallLease`). Refreshes, Settings actions, and repeated clicks cannot start a second installer.
> - The operation token stays the authority for progress and completion, so a cancelled task that finishes late cannot clear a newer operation.
> - **Repair** skips the normal update's manifest-diff shortcut. It checks every installed file with its provider checksum.

```mermaid
flowchart LR
	M[fetch and validate manifest] --> C{file check}
	C -->|valid| K[keep]
	C -->|resumable .part| R[range request]
	C -->|missing or damaged| N[download .part]
	R --> H[hash .part]
	N --> H
	H -->|match| T[rename into place]
	H -->|mismatch| N
	T --> S[write installed state]
```

Cancelling keeps completed files and leaves in-progress files as `.part` for a later range request. A successful operation saves state even when every file already existed, which repairs a missing state file. To resume, keep the regional directory and its `.part` files. Deleting the directory is a full reset, not a repair.

## Manifest and path safety

`GameInstaller` validates the complete manifest before downloads begin. The manifest is remote input.

- A path cannot contain empty components, `.` or `..`, backslashes, newlines, NUL bytes, or an escape from the install directory.
- Paths compare as case-insensitive, canonical Unicode keys, so no two entries target one file. Validation reserves the state filename and every `.part` destination, and a file cannot shadow another file's parent directory.
- Existing symlinks are rejected at every path component. Partial files must be regular files with one hard link, so a resumed write cannot modify an unrelated inode.

> [!CAUTION]
> Never relax these checks because a current manifest has only simple names. They are installer invariants, not format preferences.

File promotion: hold the advisory root lock from manifest fetch through state commit, reject symlinks with `lstat` and open with `O_NOFOLLOW`, hash the `.part` file, then rename atomically. A failed hash keeps the destination intact. The installer uses paths, not directory descriptors, and does not re-check file identity. The lock coordinates cooperating installers only.

## Download behavior

- Downloads resume from `.part` bytes. A response must be HTTP 200 or 206, and a resumed response must match the requested offset and manifest size. A changed entity restarts from zero. A checksum failure clears the unverified bytes before the retry.
- Each transfer starts at the primary CDN and uses the fallback CDN on later attempts.
- `DownloadHTTPPolicy` validates the source URL and every redirect: HTTPS, no credentials, no explicit port, allowlisted host.
- File checks run in parallel but keep manifest order, so the download list does not depend on which check finishes first.
- Only `HUDProgressSurface` reads per-tick progress.

### Cross-region reuse

Before downloading, `GameInstaller+Reuse` tries to clone the file from another region's installation, custom locations included. A donor needs a different directory, `Arknights.exe`, a decodable state file listing the file, and the same size with no sibling `.part`. A copy or checksum failure discards the copy and falls back to the normal download. Reuse never fails an installation. Reused bytes do not count towards the network total, so the ETA reflects real downloads.

### Obsolete files

After a successful operation, `ObsoleteGameFiles` removes files the previous state listed and the new manifest does not, and files under the resource tree that neither the manifest nor the game's resource indexes reference. It never enters paths the game writes (`GameInstallLayout.protectedComponents`), and an unreadable resource index skips the sweep. A failed deletion is logged, not fatal.

## Final state and region boundaries

A region counts as installed only when `Arknights.exe` and its decodable installed-state file both exist. Each region has an independent directory, state file, and persisted path. Regions share a Wine prefix only within their publisher family. See [Wine prefix](wine-prefix.md#prefix-topology). A selection clears only that region's in-memory readiness and persisted path, never another region's files. At launch, `WinePrefixConfigurator` re-points the family's `G:` drive to the selected directory.

## Uninstall

`GameInstaller.uninstall(from:scope:)` runs under the install lease. The default `Games/<server>` folder is launcher-owned, so the whole folder goes to the Trash. Any other folder may hold user files. The uninstaller validates every installed-state path with the manifest rules, moves only the listed files into one trashed folder, and restores them on failure. It removes the install folder only when it ends up empty.

Without an installed-file list, it removes only the state and working folder and returns `installedFilesUnknown`. The controller then reports that the folder stays, without Retry or Repair.

## Endfield installation

`EndfieldInstallationController` runs one operation under the same `.installing` lease. `EndfieldLauncherAPI` fetches version, split-ZIP manifest, and patch metadata for an `EndfieldServer`, and every URL passes `DownloadHTTPPolicy` before use. An operation tries a patch first, then the full install.

```mermaid
flowchart TD
	Start[EndfieldInstallationController] --> Q{installed and patch offered}
	Q -->|yes| P[EndfieldPatcher]
	P -->|MD5 verified| Done[installed]
	P -->|non-cancellation failure| F[EndfieldInstaller]
	Q -->|no| F
	F --> R[Zip64StreamReader: central directory by range request]
	R --> D[download part, verify MD5]
	D --> X[extract entries]
	X -->|no entry overlaps a part| E[delete part]
	E --> D
	X -->|all extracted| Done
```

`EndfieldPatcher` extracts the passworded archive, honors `delete_files.txt`, and applies diffs with the vendored `hpatchz`. `EndfieldInstaller` streams a split ZIP64 archive, so no complete archive sits on disk.

Invariants of the full install:

- A part downloads to `<name>.part` and renames only after its MD5 matches.
- Sliding window: it extracts every entry whose parts are present and deletes a part as soon as no unextracted entry overlaps it, so peak disk use stays near `AppConstants.Endfield.peakPartsOnDisk` parts.
- Resume state (`AppPaths.endfieldInstallStateFile` and `endfieldZipPlanFile`) is keyed by version and saved atomically. The cached plan is reused only while part names, sizes, and MD5 values match the manifest.
- Every entry passes `Zip64StreamReader.checkEntry` before extraction: no symlink, no encryption, only store or deflate, and no absolute, `.`, `..`, empty, or `:` component. The patcher uses the same checks.
- Both installers hold `withInstallLease(at:)`, and the full install checks free disk space first.

The installed version comes from the encrypted `config.ini` (`EndfieldInstalledGame`), not from a state file.
