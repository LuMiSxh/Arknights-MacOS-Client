---
title: Installation architecture
description: Manifest validation, exclusive installation, and per-region state boundaries
order: 20
---

# Installation architecture

[`InstallationController`](../../../Sources/ArknightsGameInstallation/Installation/InstallationController.swift)
owns region, directory, readiness, progress, and tasks. `GameInstaller` does the filesystem and
transfer work. `LauncherAPI` gets the version, manifest, and CDN URLs for a `GameRegion`. The
controller and `LauncherLifecycleStore`, not the installer, choose the region, update the UI, and judge
a partial install.

Each publisher family has its own API:

| Region | API |
| ------ | --- |
| Global, Japan, Korea | Same Yostar API shape and signature algorithm; base URLs and `game_tag` values differ |
| Taiwan | Gryphline batch metadata and web-metadata endpoints; `game_files` is an encrypted JSON-lines manifest with MD5 checksums |
| China, China (Bilibili) | Hypergryph batch metadata endpoint, one per distribution channel |

The Gryphline adapter accepts only HTTPS responses from its allowlisted hosts and never starts the
vendor launcher. It decrypts the manifest with the shared Hypergryph cipher, then applies the same
path-safety and download checks as every other region.

| Input or state | Owner |
| -------------- | ----- |
| Region, install directory, installed state | `InstallationController` with `LauncherPreferencesStore`; one path per region |
| Game configuration | `LauncherRefreshController` and `LauncherAPI`: version, manifest location, executable name, launch parameters, disk requirement |
| Manifest, CDN configuration, installed state | `GameInstaller`: paths, byte counts, CRC64 or MD5 checksums, download roots |
| Exclusive operation | `LauncherLifecycleStore` plus an installer-root `flock` (`InstallLease`) |
| Compatibility files | `GameCompatibilityManager`, restored before install, update, and repair |

> [!IMPORTANT]
> - A normal update compares the installed and current manifests to reuse unchanged files. **Repair**
>   skips that shortcut: it checks every installed file and downloads missing or damaged files again.
> - Installation is exclusive. Refreshes, Settings actions, and repeated clicks cannot start a second
>   installer.

The controller starts an operation only when the lifecycle is idle and the refresh path has loaded the
region's game configuration. `GameInstaller` then fetches and validates the manifest and CDN
configuration. The operation token stays the authority for progress and completion, so a cancelled
task that finishes late cannot clear a newer operation. Each download streams to disk with bounded
unwritten data, and cancelling stops the stream and task group. Completed files stay valid, and
in-progress files keep the `.part` suffix for a later range request. A successful operation saves state
even when every file already existed, which repairs a missing state file.

## Verification, download order, and progress

File checks run in parallel. `GameInstaller.pendingDownloads` bounds them with
`AppConstants.IO.verificationConcurrency` and keeps manifest order, so the download list does not depend
on which check finishes first. `downloadOrder` sorts resumable files first, then remaining files largest
first, then by path.

`InstallProgressMonitor` reports transfer rate and stalls for the whole install; `install` cancels it
and waits for it before returning. Only the `LauncherHUDProgressSurface` leaf view reads per-tick
progress. The monitor and the shared transfer building blocks live in `ArknightsInfrastructure`, with
limits from `ArknightsCore`. Each installer keeps its own download loop and verification policy.

## Manifest and path safety

`GameInstaller` validates the complete manifest before downloads begin. A path can be relative or have
one leading slash. It cannot contain empty components, `.` or `..`, backslashes, newlines, NUL bytes,
or an escape from the install directory. Further rules:

- Paths compare as case-insensitive, canonical Unicode keys, so no two entries target one file.
- Validation reserves the state filename and every `.part` destination.
- A file cannot shadow another file's parent directory.
- Existing symlinks are rejected at every path component.
- Partial files must be regular files with one hard link, so a resumed write cannot follow a link or
  modify an unrelated inode.

> [!CAUTION]
> Never relax manifest path checks because a current manifest has only simple names. The manifest is
> remote input. Path containment, symlink rejection, duplicate detection, and safe partial-file
> handling are installer invariants, not format preferences.

File promotion:

- The installer holds its advisory root lock from manifest fetch through state commit.
- Before writing, it rejects symlinks with `lstat` at every component and opens files with
  `O_NOFOLLOW`.
- After a download completes, it hashes the `.part` file, then atomically renames the verified file to
  the destination. A failed hash keeps the destination intact.
- It writes and syncs installed-state records in the staging directory, then renames them atomically
  into the install root.

The installer uses paths, not open directory descriptors, and does not re-check file identity after
hashing or renaming. The lock coordinates cooperating installers only. It does not stop uncooperative
writers or another user who can write to the install directory.

## Reuse, repair, and resume

| Mode | Existing file decision | Network behavior |
| ---- | ---------------------- | ---------------- |
| Fresh or incomplete | Same-size file is checked against the manifest; absent or mismatching files are pending | Existing `.part` bytes resume when safe |
| Normal update | Same-size file with the expected hash in the previous manifest is reused | Only changed, missing, or incomplete files download |
| Repair | Every file is checked with its provider checksum, ignoring the previous state | Missing or damaged files download again |

Before downloading a pending file, `GameInstaller+Reuse` tries another region's installation,
including custom locations. A donor must be a different directory from the target (after symlink
resolution), contain `Arknights.exe`, have a decodable installed-state file that lists the file's
manifest path, and have the file at the same size with no sibling `.part`.

Files with resumable `.part` bytes are never replaced. The installer clones a donor file into a
`reuse-*.tmp` file in the target's staging directory and passes it to `finishDownload` instead of a
finished `.part`, so the same size check, checksum, promotion, and failure handling apply. A copy
failure or checksum mismatch discards the copy and tries the next donor, then the normal download; reuse
never fails an installation. Donors open read-only. Reused bytes advance progress and file count but
not the network total, so the ETA reflects real downloads.

Retry and validation:

- Each transfer starts at the primary CDN; failed attempts retry with the configured backoff and use
  the fallback CDN later.
- A response must be HTTP 200 or 206, and a resumed response must match the requested byte offset and
  manifest size. A changed entity restarts from zero, and a 200 answer to a range request truncates the
  partial file.
- An unexpected status, oversized response, size mismatch, or checksum mismatch fails the attempt; a
  checksum failure clears the unverified bytes before the retry.

The installer validates the source URL and every redirect before it accepts bytes. All must use HTTPS
with no embedded credentials and no explicit port. Allowed hosts:

| Region | Allowed hosts |
| ------ | ------------- |
| Global, Japan, Korea | Exactly `yo-star.com` or a hostname ending in `.yo-star.com` |
| China | A hostname ending in `.hycdn.cn` |
| Taiwan | Exactly `launcher.hg-cdn.com`, `ak-tw.hg-cdn.com`, or `gl-utils-public.hg-cdn.com` |

`launcher.gryphline.com` serves the Taiwan metadata adapter, not game-file downloads.

To resume a paused download, keep the regional directory and its `.part` files, then select
**Resume** or **Install/Update**. Deleting the directory is a full reset, not a repair.

## Final state and region boundaries

The installed-state file holds the publisher-reported game version and file basis, the manifest
source, the install timestamp, and the manifest entries of the successful operation. A region counts
as installed only when `Arknights.exe` and this state file both exist and decode. A partial directory
or a `.part` file is not installed.

Each region has an independent install directory, installed-state file, and persisted path, so regions
install and update independently. Regions share a Wine prefix only within their publisher family; see
[Wine prefix](wine-prefix.md#prefix-topology). The app blocks region selection during an exclusive
activity. A selection clears only that region's in-memory readiness and persisted path, never another
region's files. At launch, after readiness checks pass, `WinePrefixConfigurator` re-points the family's
`G:` drive to the selected directory.

## Signposts and profiling

`InstallerSignposts` emits `OSSignposter` intervals under the subsystem `AppPaths.bundleIdentifier`
and the category `Installer`. Replace the path with the app executable to record them:

```bash
xcrun xctrace record --template 'os_signpost' --output installer.trace --time-limit 60s \
	--launch -- /path/to/ArknightsClient
```

Open `installer.trace` in Instruments and filter by the subsystem.

## Uninstall

`GameInstaller.uninstall(from:scope:)` runs under the install lease. The default `Games/<server>`
folder is launcher-owned, so the whole folder goes to the Trash. Any other folder may hold user files.
The uninstaller then validates every path in the installed state with the manifest path rules and skips
links and non-regular files. It moves the listed files into one `Arknights Game Files` folder and
trashes that folder; a failure moves the files back. It then deletes the installed state, the installer
working folder, and `.part` files, and prunes folders that became empty. It removes the install folder
only when it ends up empty.

Without an installed-file list, it removes only the installed state and the installer working folder,
leaves `.part` files, and returns `installedFilesUnknown`. The controller then reports that the folder
stays, without Retry or Repair.

Failures release the operation token before the app publishes the error. Sequence-numbered progress
callbacks stop concurrent downloads from moving the UI backwards, and cancellation shows as a paused
operation. For user recovery, see [Installation](../../installation.md),
[Troubleshooting](../../help/troubleshooting.md), and [Storage](../../help/storage.md). Test rules are
in [Testing architecture](../testing.md).
