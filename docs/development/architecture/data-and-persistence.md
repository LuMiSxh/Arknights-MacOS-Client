---
title: Data and persistence
description: App-owned paths, preferences, caches, and runtime state boundaries
order: 50
---

# Data and persistence

`AppPaths` is the single resolver for locations the launcher writes. Controllers receive an `AppPaths` value and never build paths from the working directory. `AppPaths.init` does no disk I/O. The composition root calls `AppPaths.load()` once to read `runtime-selection.json`. An unreadable file falls back to the default lane and sets `runtimeLaneDiagnostic`. Tests and the isolated preview inject temporary roots and a `RuntimeSelection` through the initializer. Settings can override only the selected server's game directory.

## Location contract

Classify every persisted item. The class sets its owner and removal behavior.

- **User data** (game files, custom artwork and video, playtime): removed only by an explicit user action. **Uninstall Game…** trashes the default game folder, or only the installed files elsewhere. Only a confirmed reset removes playtime.
- **Runtime state** (Wine prefixes, runtime migration state, downloaded runtime, `runtime-selection.json`): deleting a prefix reruns its migration plan. **Remove Runtime…** deletes only that lane's version directories under a per-lane lease, and keeps the game environment and selection.
- **Cache** (artwork, preset gallery, DXMT and browser caches): recreated on demand.
- **Preference** (`UserDefaults`): owned by `LauncherPreferencesStore`.

Document each location in [Storage](../../help/storage.md) in the same change as `AppPaths`.

## Application Support layout marker

`layout.json` records the layout `schemaVersion`. [`LayoutMarker`](../../../Sources/ArknightsCore/Shared/Persistence/LayoutMarker.swift) runs once before readiness. It creates `Artwork/` and stamps a missing marker. The launcher does not migrate layouts older than 1.0. Invariants:

- A schema version other than `AppConstants.Storage.layoutSchemaVersion` blocks startup and never rewrites the file.
- A symbolic link or non-file node at `layout.json` or `Artwork/` is a blocking error.
- A failure shows an `FS-MIG` failure, and **Retry** runs the check again for the current failure ID only.

## Preferences

`LauncherPreferencesStore` owns every `UserDefaults` read and write, and only it knows key names and defaults. A server switch moves no files. Never use a preference as a file marker or as filesystem migration state.

[`PreferencesMigrator`](../../../Sources/ArknightsCore/Shared/Persistence/PreferencesMigrator.swift) runs once at launch, before any preference is read, for cache wipes, key renames, and key removals. Prefix changes stay in `RuntimeMigration`. Append a step, never edit a released one, and keep it idempotent, because a fresh install runs every step. Name a retired key as a literal in its step.

## Atomicity and installed state

- The installer downloads to a sibling `.part` file, verifies size and checksum, then moves it into place. It writes `.arknights-client-state.json` atomically after every entry passes.
- Prefix setup records each completed migration in `.arknights-runtime-migrations.json` atomically.
- Never treat a `.part` file or an old migration marker as proof of a usable installation. The launcher requires the final manifest state and the executable.
- Playtime measures with monotonic uptime, not wall-clock subtraction. After an unclean launcher exit, the active-session marker is discarded and no time is guessed.

New persisted data follows these rules:

1. Put the path in `AppPaths` or the preference in `LauncherPreferencesStore`. Never build another Application Support, Caches, or Logs location.
2. Use atomic writes for state that controls recovery.
3. Never follow symlinks when you validate game destinations or measure caches.
