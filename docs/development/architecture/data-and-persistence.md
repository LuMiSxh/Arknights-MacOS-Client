---
title: Data and persistence
description: App-owned paths, preferences, caches, and runtime state boundaries
order: 50
---

# Data and persistence

`AppPaths` is the single resolver for locations the launcher writes on macOS. Controllers receive an
`AppPaths` value from `LauncherViewModel` and never build paths from the working directory or a
hard-coded repository path. Tests and the isolated preview inject temporary roots through the same
initializer.

## Location contract

Default paths use the bundle identifier `com.lumisxh.arknights-client`. Settings can override the
selected server's game directory; all other locations stay app-owned. The [Storage](../../help/storage.md)
guide lists the paths; update it in the same change as `AppPaths`.

Classify every persisted item; the class sets its owner and removal behavior:

| Class | Examples | Owner |
| ----- | -------- | ----- |
| User data | Regional game files, custom artwork and video, playtime statistics | `InstallationController`, `CustomizationController`, `PlaytimeStatisticsController` |
| Runtime state | Wine prefixes per publisher family and lane under `Environments/`, runtime migration state, downloaded runtime and `runtime-selection.json` | `GameSessionController`, `RuntimeMigrationStore`, `RuntimeSelectionController` |
| Cache | Official and downloaded artwork, preset gallery, DXMT and browser caches | `CustomizationController`, `PresetCatalogService`, `StorageMaintenanceController` |
| Preference | Small settings and selected paths in `UserDefaults` | `LauncherPreferencesStore` |

- **Uninstall Game** trashes the default game folder, or only the installed files elsewhere.
- Deleting a prefix reruns its migration plan. **Remove Runtime…** deletes only that lane's version
  directories under a per-lane lease; the game environment and selection stay.
- Caches are recreated on demand. **Show in Finder** under Settings → Storage → Logs and data opens
  `applicationSupportRoot`.
- Only a confirmed reset removes playtime statistics.
- `runtime-selection.json` records the user's lane override and each installed version. A lane that
  an older build persisted in `selected` is recorded for diagnostics and never pins the user.

## Application Support layout migration

`layout.json` records the Application Support layout with `schemaVersion`. When the file is missing,
[`LayoutMigrator`](../../../Sources/ArknightsCore/Shared/Persistence/LayoutMigrator.swift) runs once
before normal readiness and blocks installation, maintenance, and game launch. It moves the released
0.6/0.7 layout to the flat by-type layout; the move list lives in
[`LayoutMigrator+LayoutMoves.swift`](../../../Sources/ArknightsCore/Shared/Persistence/LayoutMigrator+LayoutMoves.swift).

Rules:

- The migrator rewrites a persisted regional install path only when it exactly equals an old default
  game path. Custom paths stay untouched.
- It merges no contents and overwrites no destination.
- It moves a source only when the source exists and the destination does not. A destination that
  already exists beside its source, a collision, or a symbolic link is a blocking error.
- Each move is a same-volume rename, not a copy.
- Inside a moved prefix, it rewrites an absolute `dosdevices` link whose target points into a moved
  game directory. The log drive and relative links stay unchanged.
- The migration is idempotent. It skips completed entries, resumes partial progress on the next
  start, and writes `layout.json` last.
- A failed step does not undo earlier moves. `LayoutMigrationResult` returns the completed moves and
  the first failure; the model saves the preferences of the completed moves only.
- It also deletes pre-release 0.8 leftovers and moves the pre-release artwork download cache into
  `Artwork/`, so a runtime downloads again. See
  [`LayoutMigrator+LeftoverCleanup.swift`](../../../Sources/ArknightsCore/Shared/Persistence/LayoutMigrator+LeftoverCleanup.swift).
- The pre-0.6 layout (`Games/Arknights-*` or `Wine/Prefixes/*` directories) is not migrated. Startup
  shows a blocking **Data from an old launcher version** notice with **Delete Data Folder** and
  **Quit**, and nothing else starts. **Delete Data Folder** asks for confirmation, then
  `LegacyDataEraser` removes the contents of the Application Support and Caches roots without
  following symlinks. Startup then writes `layout.json` and continues as a fresh install.
- Leftover legacy `Games/` and `Wine/` trees that hold only `.DS_Store` files and empty directories
  are metadata, not old data. The migration removes them before it creates the new `Games/`.
- A failure releases the startup activity. The launcher shows an `FS-MIG` failure with **Retry**,
  **Troubleshooting**, and **Report a problem**, and blocks game launch. **Retry** runs the migration
  again for the current failure ID only.

## Preferences

`LauncherPreferencesStore` owns every `UserDefaults` read and write. Only the store knows the
serialized key names and defaults; controllers expose typed values. The store holds the selected
server, one install path per server, update and announcement switches, seen announcement IDs, launch
options, display settings, and personalization values. A server switch moves no files. Update checks
never download game data. A chosen image is copied into `Artwork/`.

To add a preference, add it to the store, test it in its owning feature, and reset it in
`resetToDefaults` when appropriate. Never use a preference as a file marker or as filesystem
migration state.

### Add a preferences migration

[`PreferencesMigrator`](../../../Sources/ArknightsCore/Shared/Persistence/PreferencesMigrator.swift)
runs once at launch, before the launcher reads any preference. It stores the last applied version in
one `UserDefaults` key and runs each newer step in order. Use it for a cache wipe, a key rename, or a
key removal. Filesystem moves stay in `LayoutMigrator`; Wine prefix changes stay in
`RuntimeMigration`.

1. Append a `Step` with the next version to `steps`. Never edit a released step.
2. Call `removeKeys(withPrefix:keeping:)` or `remove(_:)` in the step body.
3. Keep the step idempotent. A fresh install runs every step on empty defaults.

Every key name stays in `LauncherPreferencesStore.Key.Name`. Name a retired key as a literal in its
step.

## Runtime state and atomicity

The installer and runtime use small files to make long-running work restartable:

1. The installer downloads a game file to a sibling path with the `.part` suffix.
2. It verifies the size and provider checksum (CRC64 or MD5), then moves the file to its destination.
3. After all manifest entries pass verification, it writes the final manifest state to
   `.arknights-client-state.json` atomically.
4. Prefix setup records each completed migration in `.arknights-runtime-migrations.json` atomically.
   See [Preparation and migrations](wine-prefix.md#preparation-and-migrations).

Playtime uses a separate versioned JSON document:

- All-time regional totals stay exact, and daily aggregates have at most 31 entries.
- The controller writes an active-session marker when a game window first becomes visible. The
  duration uses monotonic uptime, not wall-clock subtraction.
- After an unclean launcher exit, the marker is discarded and no time is guessed.
- Every normal terminal path writes the completed session atomically before the launcher returns to
  idle.

Never treat a `.part` file, an old migration marker, or an executable's presence as proof of a usable
installation. The launcher requires the final manifest state and the executable.

## Rules for new persisted data

1. Classify the data as user data, runtime state, a cache, or a preference. The class sets ownership
   and removal behavior.
2. Add the path to `AppPaths`, or the preference to `LauncherPreferencesStore`. Never build another
   Application Support, Caches, or Logs location.
3. Use atomic writes for state that controls recovery.
4. Never follow symlinks when you validate game destinations or measure caches.
5. Document the location in [Storage](../../help/storage.md). Add a focused test when the change
   affects recovery or safety.
