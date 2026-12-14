---
title: Wine prefix architecture
description: Prefix topology, isolation, migrations, persistent state, and maintenance boundaries
order: 35
audience: developers
toc: true
---

# Wine prefix architecture

A Wine prefix is the mutable Windows environment of the installed runtime: registry, profiles, browser sessions, DXMT libraries, caches, and migration state. The runtime itself is read-only, and prefixes persist across launcher updates. `GameSessionController` and `EndfieldSessionController` own preparation and process lifetime, `WineRuntime` implements setup, and `AppPaths` is the only source of prefix locations.

## Prefix topology

Each publisher family (Yostar, Gryphline, Hypergryph) has its own prefix per runtime lane, and Endfield has its own per lane, always ARM. State, logins, registry, and processes never mix across families, games, or lanes, and a lane switch keeps the other lane's environment.

```mermaid
flowchart LR
	AppPaths --> Prefix[Environments per publisher, game, lane]
	GameSessionController --> WineRuntime
	EndfieldSessionController --> WineRuntime
	GameEnvironmentRefreshController --> WineRuntime
	WineRuntime -->|preparePrefixIfNeeded| Prefix
	WinePrefixConfigurator -->|G: L: C:| Prefix
	RuntimeSelectionController -->|lane| AppPaths
```

Resolve the path with `AppPaths.winePrefix(for:)` and `AppPaths.endfieldWinePrefix(for:lane:)`, never with a directory name chosen elsewhere. The launcher permits one install, maintenance operation, or Wine-backed session at a time. A session keeps its launch-time region and prefix until prefix-wide shutdown.

## Directory and drive contract

`WinePrefixConfigurator` reconciles drive mappings before every launch. `C:` stays inside the prefix, `G:` points at only the selected game directory, and `L:` points at the central log directory. It removes every other mapping, including Wine's default `Z:` to the macOS root. A region switch changes `G:` and moves no game files.

For the current macOS user and `crossover`, the launcher replaces Wine's Desktop, Documents, Downloads, Music, Pictures, and Videos links with real directories inside the prefix. Never redirect them into the user's macOS home.

> [!WARNING]
> The private home and the reduced drive map limit Windows-path access. They are not a macOS sandbox. Wine and native runtime libraries run with the launcher user's permissions.

## Environment isolation

`WineRuntime+Environment.swift` builds the environment from an empty dictionary. It inherits only locale variables, keeps home, XDG, GStreamer, DXMT, and temporary paths below `<prefix>/home`, and restricts `PATH` to the selected runtime, `/usr/bin`, and `/bin`. Launch-scoped options (sync mode, Mac pointer, frame rate limit) change only the next process environment, never migrations. Endfield layers its own variables on top. See [Endfield launch](launch-and-process-lifecycle.md#endfield-launch).

## Preparation and migrations

`WineRuntime.preparePrefixIfNeeded` runs ordered, recorded migrations, and reconciles drive mappings and shell folders on every launch. State lives in `.arknights-runtime-migrations.json`, keyed by the effective revision `<runtime archive SHA-256>-prefix-<prefixRevision>`. Each lane keeps its own state. The plan comes from the selected runtime, not the game version.

- Each step is saved atomically, and an interruption resumes at the first incomplete step.
- A different archive checksum or `prefixRevision` replays the whole plan. Missing or stale DXMT files invalidate `install-dxmt` and every later step. A new migration ID runs only that step.
- Increment `prefixRevision` in `runtime.json` only to replay the plan for unchanged runtime bytes.
- Registry work runs as one generated `.reg` script through one `regedit.exe`, in the prefix's Windows temp directory, because `regedit.exe` accepts only Windows paths.
- `share-runtime-libraries` replaces identical builtin DLLs with APFS clones. A runtime update therefore leaves each prefix holding clones of the previous runtime until it migrates.
- `GameEnvironmentRefreshController` migrates existing prefixes of the selected lane in the background through `refreshPrefixIfPending`, after a runtime install and at app start, only while idle. The pass holds a `.maintaining(.updatingGameEnvironments)` lease, runs one prefix at a time, and never creates a prefix. A launch cancels it, but its prefix shutdown still completes before the lease ends.

DXMT is prefix-owned and follows the migration path, because its DLLs live in `drive_c`. Game-directory compatibility components are separate; see [Compatibility components](launch-and-process-lifecycle.md#compatibility-components).

## Persistent and recreatable state

Registry data, browser profiles, and sessions persist until someone deletes the prefix, which signs users out. DXMT and browser caches are recreatable. Game files, runtime binaries, and logs live outside the prefix. Cache discovery accepts only real directories inside the resolved prefix, never a symlink.

## Maintenance operations

- **Rebuild…** removes only the migration bookkeeping. The next launch reruns initialization, DXMT installation, and registry configuration. Profiles, sessions, and game files stay.
- **Delete Environment…** removes the whole prefix of the active game's selected server.

Both need an idle lifecycle. Route maintenance through the game's session controller, never through UI code, to keep lifecycle ownership and error presentation.

## Change checklist

1. A path contract change needs an explicit migration and a test.
2. Choose one: recorded migration, per-launch reconciliation, or launch-scoped environment option. Never use migration state for volatile configuration.
3. Preserve the migration order, the atomic state write, and the selected prefix and session UUID across every suspension.
4. Preserve the private homes, the `G:` and `L:` mappings, and the removal of `Z:`.
5. Update [Game runtime](../../help/runtime.md) and [Storage](../../help/storage.md) when a user-visible path or reset consequence changes.
