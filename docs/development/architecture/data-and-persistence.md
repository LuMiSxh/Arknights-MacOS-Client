---
title: Data and persistence
description: App-owned paths, preferences, caches, and runtime state boundaries
order: 50
---

# Data and persistence

`AppPaths` is the single resolver for locations the launcher writes. Controllers receive an `AppPaths` value and never build paths from the working directory. Tests and the isolated preview inject temporary roots through the same initializer. Settings can override only the selected server's game directory.

## Location contract

Classify every persisted item. The class sets its owner and removal behavior.

- **User data** (game files, custom artwork and video, playtime): removed only by an explicit user action. **Uninstall Game…** trashes the default game folder, or only the installed files elsewhere. Only a confirmed reset removes playtime.
- **Runtime state** (Wine prefixes, runtime migration state, downloaded runtime, `runtime-selection.json`): deleting a prefix reruns its migration plan. **Remove Runtime…** deletes only that lane's version directories under a per-lane lease, and keeps the game environment and selection.
- **Cache** (artwork, preset gallery, DXMT and browser caches): recreated on demand.
- **Preference** (`UserDefaults`): owned by `LauncherPreferencesStore`.

Document each location in [Storage](../../help/storage.md) in the same change as `AppPaths`.

## Application Support layout migration

`layout.json` records the layout `schemaVersion`. When it is missing, [`LayoutMigrator`](../../../Sources/ArknightsCore/Shared/Persistence/LayoutMigrator.swift) runs once before readiness and blocks installation, maintenance, and launch. Invariants:

- It rewrites a persisted install path only when it exactly equals an old default path. Custom paths stay untouched.
- It merges nothing and overwrites nothing. A collision or symbolic link is a blocking error. Each move is a same-volume rename.
- It is idempotent: it skips completed entries, resumes partial progress, and writes `layout.json` last. A failed step does not undo earlier moves.
- The pre-0.6 layout is not migrated. Startup shows a blocking notice, and **Delete Data Folder** lets `LegacyDataEraser` clear the roots without following symlinks.
- A failure shows an `FS-MIG` failure, and **Retry** runs the migration again for the current failure ID only.

## Preferences

`LauncherPreferencesStore` owns every `UserDefaults` read and write, and only it knows key names and defaults. A server switch moves no files. Never use a preference as a file marker or as filesystem migration state.

[`PreferencesMigrator`](../../../Sources/ArknightsCore/Shared/Persistence/PreferencesMigrator.swift) runs once at launch, before any preference is read, for cache wipes, key renames, and key removals. Filesystem moves stay in `LayoutMigrator`, and prefix changes stay in `RuntimeMigration`. Append a step, never edit a released one, and keep it idempotent, because a fresh install runs every step. Name a retired key as a literal in its step.

## Atomicity and installed state

- The installer downloads to a sibling `.part` file, verifies size and checksum, then moves it into place. It writes `.arknights-client-state.json` atomically after every entry passes.
- Prefix setup records each completed migration in `.arknights-runtime-migrations.json` atomically.
- Never treat a `.part` file or an old migration marker as proof of a usable installation. Arknights requires the final manifest state and the executable. Endfield requires `Endfield.exe`, and its version comes from `config.ini`.
- Playtime measures with monotonic uptime, not wall-clock subtraction. After an unclean launcher exit, the active-session marker is discarded and no time is guessed.

New persisted data follows these rules:

1. Put the path in `AppPaths` or the preference in `LauncherPreferencesStore`. Never build another Application Support, Caches, or Logs location.
2. Use atomic writes for state that controls recovery.
3. Never follow symlinks when you validate game destinations or measure caches.
