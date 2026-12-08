---
title: Launch and process lifecycle
description: Trace runtime startup, Wine process ownership, prefix migrations, and compatibility reconciliation
order: 30
---

# Launch and process lifecycle

[`GameSessionController`](../../../Sources/ArknightsGameRuntime/Runtime/GameSessionController.swift)
owns one Wine-backed session at a time.

- A successful `Process.run()` does not mean the game runs. Launch stays in **Starting** until the
  controller sees a visible game window.
- A stopped session keeps prefix ownership until cleanup completes. A failed or timed-out stop stays
  in **Stopping** with a retry action.

Browser helpers and Wine child processes therefore cannot look like a ready or stopped game.

## Startup path migration

After a launcher update changes the Application Support layout, a path migration runs before normal
readiness. **Play**, installation, and maintenance stay blocked until it completes or shows a blocking
recovery message or the **Data from an old launcher version** notice. It is separate from the
per-prefix Wine and DXMT migration. See
[Data and persistence](data-and-persistence.md#application-support-layout-migration).

## Launch process

> [!IMPORTANT]
> The selected lane is x86_64 or ARM64. The x86_64 lane runs through Rosetta 2. The ARM64 lane runs
> natively on macOS 26.5 or later. The launcher gives Wine an isolated prefix and an allowlisted
> environment, mounts the game directory as `G:`, installs the pinned DXMT libraries, and starts
> `G:\Arknights.exe`. DXMT translates Direct3D to Metal. See [Game runtime](../../help/runtime.md) and
> [Environment isolation](wine-prefix.md#environment-isolation).

Sign-in stays inside the official client:

- Global, Japan, Korea, and China use the Chromium-based Vuplex helper. `VuplexCompatibility`
  installs a wrapper beside it that keeps the game's arguments and adds compatibility flags. See
  [`VuplexShim.c`](../../../RuntimeSupport/Vuplex/VuplexShim.c).
- China (Bilibili) uses Bilibili's own CEF login and payment windows
  (`BLPlatform64/PCGamePlatform.exe`). `BilibiliPlatformCompatibility` adds a launcher-owned window
  controller beside the helper and never replaces it.
- Taiwan uses the macOS default browser.

No sign-in path inspects credentials or bypasses provider challenges.

Notices use a separate Qt WebEngine helper, `PlatformProcess.exe`, as a top-level companion process.
The game process stays unmodified:

- `PlatformProcessCompatibility` starts the untouched helper and follows the game in Wine's
  coordinate system.
- [`PlatformProcessWindowBridge.m`](../../../RuntimeSupport/PlatformProcess/PlatformProcessWindowBridge.m)
  keeps the helper's panel non-activating, preserves Wine's first-click input path, removes the
  separate Dock presence, and applies companion-window presentation while Arknights is active.
- Neither component reads page data.

[`GameIconBridge.m`](../../../RuntimeSupport/GameIcon/GameIconBridge.m) runs inside the main Wine
process. It sets the game icon through AppKit and keeps only the launcher's direct child, the game, in
the Dock. Other windows become accessory windows, so macOS cannot keep "wine" entries among recent
apps after the game exits.

This diagram shows the process boundaries:

```mermaid
flowchart LR
	Launcher[SwiftUI launcher] -->|allowlisted environment| Wine[Wine runtime]
	Wine --> Prefix[Isolated Wine prefix]
	Wine --> Game[Arknights.exe]
	Game -->|Direct3D 11| DXMT
	DXMT --> Metal
	Game -->|starts web helper| VuplexWrapper[Vuplex wrapper]
	VuplexWrapper --> CEF[Official Vuplex / CEF]
	Game -->|opens Notices| PlatformWrapper[PlatformProcess wrapper]
	PlatformWrapper --> Platform[Official PlatformProcess]
	PlatformWrapper -. injects .-> Bridge[PlatformProcessWindowBridge]
```

The hand-off is fixed. The session discovers the selected runtime and checks Rosetta and pending
prefix migrations, then the runtime reconciles compatibility files, prepares the prefix, and starts
`Arknights.exe`. The session waits for a visible game window and publishes **Running**; a direct game
exit starts prefix-wide cleanup, and only a completed `wineserver` stop publishes **Ready**. The direct
process shows whether startup failed or the main process exited. `wineserver -w` waits on the
wineserver lock, which stays held while the prefix is active.

> [!IMPORTANT]
> A process ID is scoped to a launch session. Every asynchronous callback carries the session UUID,
> and the controller ignores it after a newer session takes ownership. Never update lifecycle state
> from an unscoped process callback: a late exit from an old Wine process could stop a new game.

Helper limits under Wine:

- On the tested DXMT path, Vuplex and Chromium cannot coordinate write access to the accelerated
  off-screen surface they share through D3D11. The Vuplex wrapper selects Vuplex's CPU `OnPaint`
  transfer and keeps Chromium's internal GPU compositor enabled.
- The Notices helper stays a separate process. Fast window dragging can show a small delay, and
  switching focus can briefly show the macOS transition. The launcher accepts this to keep
  coordination code out of the game process.

### Compatibility components

Game-directory components implement `GameCompatibilityComponent` and register with
[`GameCompatibilityManager`](../../../Sources/ArknightsGameInstallation/Compatibility/GameCompatibilityManager.swift).

- The manager reconciles active components before every launch. It holds no one-time migration
  state, because the official updater can replace the helpers at any time.
- It restores all active and retired components before install, update, or repair, so the official
  updater receives unmodified helpers.
- To remove a component, move it from `active` to `retired` for one supported upgrade cycle. The
  launcher then cleans up its files even without bundled assets.
- The launcher installs a component only when the official helper carries its expected marker. The
  marker is a bounded byte string in the supported helper, not a code-signing identity. A missing
  official backup is a repair error, an unsupported helper is skipped, and an unmarked conflicting
  file is an actionable runtime-configuration error that the launcher does not overwrite.

### Launch steps

[`GameSessionController+LaunchSteps.swift`](../../../Sources/ArknightsGameRuntime/Runtime/GameSessionController+LaunchSteps.swift)
runs the launch in fixed steps:

1. `launch()` records a pending launch ID while it is idle, which stops a second **Play** click from
   starting another launch.
2. `startLaunch` runs `preflight` off the main actor, then `beginLease` claims the lease without
   suspending, so the idle check and the claim are atomic.
3. `runLaunch` prepares the runtime, spawns the game, requests Game Mode, and waits for the window
   before it publishes **Running**.

Each step checks the session ID and the lease after every `await`. A step stops when a newer session
owns the launch. `WineWindowReadiness` takes an injected `Clock`.

### Cancellation shield

Cancelling the launch must not skip prefix shutdown. `stopAndFinishGameSession` and
`stopAfterCancelledLaunch` run `runtime.stop`, including the `wineserver` wait, in an unstructured
`Task`. An unstructured task does not inherit cancellation. `withTaskCancellationShield` replaces it
on macOS 27.

## Process lifecycle

The launcher monitors the direct Wine process and the prefix-wide `wineserver`. Closing the game
triggers prefix-scoped cleanup, so helpers cannot keep the launcher in **Running**.

```mermaid
stateDiagram-v2
	[*] --> idle
	idle --> preparingGame: pending prefix migration
	idle --> launchingGame: runtime ready
	preparingGame --> launchingGame: migration complete
	preparingGame --> idle: setup failure or cancellation
	launchingGame --> runningGame: visible game window
	launchingGame --> idle: startup failure or timeout
	runningGame --> stoppingGame: Stop or app termination
	runningGame --> idle: main process and wineserver stopped
	stoppingGame --> stoppingGame: cleanup fails; keep ownership and offer Retry
	stoppingGame --> idle: prefix cleanup completes
```

`LauncherLifecycleStore` exposes these states as `LauncherActivity`. `LauncherActivityStatusView`
derives its text from them and has no separate phase type. Refresh, readiness, and presentation
errors are separate branches, so a metadata failure does not reset an active launch or installation.

### Activity leases

`LauncherLifecycleStore` controls launcher activity. Only a lease owner changes it, through
`begin(_:)`, `update(_:to:)`, and `end(_:)`.

- Each call checks the lease token. A stale lease is a no-op and cannot set `Idle`.
- After a game session, `Idle` comes only after prefix-wide shutdown completes. A direct game-process
  exit does not set `Idle`; `finishGameSession` is the only path that publishes it.
- `.maintaining(.updatingGameEnvironments)` is the one activity a launch preempts. The launch cancels
  the pass through `yieldMaintenanceToLaunch` and waits until the pass releases its lease. All other
  activities block a launch, and a pending launch blocks a restart of the pass.
- `ActiveGameSession` holds all state of the current session. The controller replaces it as a whole
  and sets it to `nil` when the session finishes, so a stale session ID cannot finish a newer one.

### Prefix migrations and playtime

The `Arknights` runtime alias and `WINEPRELOADERAPPNAME` name the main macOS process. The runtime's
Command-Q quit patch (`RuntimePatch.menu`) quits the game from the app menu; with it off, Wine's
Command-Option-Q applies.

Prefix changes run through an ordered plan. [`RuntimeMigrationPlan`](../../../Sources/ArknightsGameRuntime/Runtime/RuntimeMigration.swift)
replays every step after a schema or runtime-revision mismatch or a missing system registry. Otherwise
it runs only unfinished or invalidated steps, in order. Registry overrides are migration-controlled;
drive mappings are reconciled on every launch. See
[Wine prefix architecture](wine-prefix.md#preparation-and-migrations).

> [!CAUTION]
> Do not tell users to delete the prefix as the default fix for a migration problem. It holds
> persistent Windows-side state, such as browser data and saves. Use the targeted migration reset
> first. Delete the shared prefix only to rebuild all Wine state.

Playtime rules are in [Data and persistence](data-and-persistence.md). The controller starts the
monotonic measurement when the game window becomes visible. The first terminal path records the
duration, and application termination flushes it before Wine shutdown.

## Launcher music

`BackgroundMusicView` sends each `LauncherActivity` change to
`BackgroundMusicController.gameActivityDidChange(to:)`. The controller changes its `MusicPhase` only
through `transition(_:)`, which applies the pure `MusicPhase.applying(_:)`.

- Music keeps playing while the game loads. It fades out once when the game window appears, and the
  fade cancels a running track change.
- After the game process ends, music fades in unless the user paused it. A launch that stops before
  the window appears changes nothing.
- No music starts while `LauncherActivity.hasGameProcess` is true. Async start steps check it again
  after each suspension.
- Fades use `AppConstants.Music` steps in `fadeSlot`, follow a squared curve, and read
  `effectiveVolume`, so a volume change during a fade is kept. Mute persists through
  `LauncherPreferencesController.launcherMusicMuted`.
- A new playlist starts on a random track with loop and shuffle on. A track change resolves through
  the player event or the `trackStartTimeout` recheck. An unplayable track skips ahead while the
  failure count stays below `maxConsecutivePlayerFailures`; any other failure sets `unavailable`.

## Prefix boundary and process ownership

| Process or helper | Started by | Shutdown owner |
| ----------------- | ---------- | -------------- |
| `Arknights.exe` through `bin/Arknights` | `WineRuntime` | `GameSessionController` via `wineserver` |
| Vuplex / Chromium helper | Official game helper through the Vuplex wrapper | Wine prefix cleanup |
| `PlatformProcess.exe` | Official notice flow through the PlatformProcess wrapper | Wine prefix cleanup |
| Bilibili `PCGamePlatform.exe` | Official Bilibili client with the launcher's controller | Wine prefix cleanup |
| `wineserver` | Wine runtime | `GameSessionController` |

The compatibility components keep the official helper's arguments and content. They are not a proxy
for browser data or credentials. For the `G:` target, see
[Directory and drive contract](wine-prefix.md#directory-and-drive-contract). The prefix is not a macOS
sandbox; see the warning in [Wine prefix architecture](wine-prefix.md#directory-and-drive-contract).

## Failure and shutdown behavior

A launch failure returns to **Ready** (or **Update available**) only after the launcher disables Game
Mode and completes any required prefix cleanup.

- If cleanup fails or times out, the session stays in **Stopping** with a retryable error.
- A visible-window timeout stops the prefix before the error shows.
- If the direct process exits during startup, the controller records the exit status and the Wine
  log. If it exits after **Running**, the controller still waits for prefix cleanup before the final
  state.

User **Stop**:

1. The activity changes to **Stopping**, and the controller closes the process-spawn gate.
2. The prefix stays owned until every `Process` registered with the gate exits.
3. The controller issues `wineserver -k`, then a final `-k` and a bounded `wineserver -w`.
4. One `AppConstants.Timeouts.runtimeShutdown` deadline of 20 seconds covers the full cleanup.

An unresolved child, a timed-out command, or a failed final wait leaves the session in **Stopping**
with a retryable error. **Retry** repeats cleanup for the same session UUID, server, and prefix, and
overlapping cleanup for one session is deduplicated.

Application termination closes the gate, turns Game Mode off with `gamepolicyctl` after a bounded
wait, then runs `wineserver -k` synchronously with the terminate and kill grace periods. This path
does not wait for gated process owners or run a final `wineserver -w`. It cannot confirm prefix-wide
shutdown and never publishes **Idle**.

Cancellation is scoped to the current session. It deletes no game files or prefix and cannot clear
state that a newer launch owns. See [Troubleshooting](../../help/troubleshooting.md) and
[Data and persistence](data-and-persistence.md) for what survives each reset.

## Host checks and compatibility profiles

- **Intel translation probe:** The launcher does not trust Rosetta's files alone. It runs
  `/usr/bin/arch -x86_64 /usr/bin/true`. On macOS 27, when Apple's beta-only `game-test-tool` exists,
  it reads the tool status and reports Legacy Game Test Mode separately (`RT-BLK`). macOS 28 is
  blocked by policy, and Apple's limited Rosetta support for legacy games is unconfirmed.
- **Window wait:** After Wine starts the executable, the launcher waits up to 90 seconds for a
  visible game window, then stops the timed-out runtime and reports `GM-WIN`.
- **Compatibility profiles:** `RuntimePatchEnvironment` sends one `LMISXH_AKMOCL_*` gate per
  [`RuntimePatch`](../../../Sources/ArknightsCore/Shared/Domain/RuntimePatch.swift) as `1` or `0`,
  and only to a lane whose build contains it. There is no master switch. The runtime is built once
  with all patches compiled in, so the gates only choose behavior at launch. Settings → Runtime →
  Runtime patches can turn a default-on gate off. China and China (Bilibili) set the embedded login
  gates; the cursor and fullscreen gates follow runtime capability and settings.
- **Backups:** Game directories and prefixes set `isExcludedFromBackup`.

## Diagnostics

The launch directs Wine, Unity, and Chromium diagnostics to the central macOS log directory. `L:`
maps that directory, Unity receives `-logFile L:\unity.log`, and the Vuplex wrapper adds
`--log-file=L:\chromium.log`.

- Wine writes the publisher's runtime log directly: `arknights-yostar.log`,
  `arknights-gryphline.log`, or `arknights-hypergryph.log`.
- Each launch rotates a non-empty Wine log and `unity.log` through `*.previous.log` and
  `*.previous-2.log`, so diagnostics keep the last three sessions. `launcher.log` rotates to
  `launcher.previous.log` at 4 MiB.
- After a session and on **Show Logs**, the launcher copies the China, China (Bilibili), and Taiwan
  SDK logs to `logs/sdklogs/<publisher>`, keeping the newest copy of each file and its last 2 MiB.
- **Save Diagnostics** also adds recent `CrashSight/` logs, Bilibili's `BLPlatform64/` logs, and
  `.ips` crash reports from the last 7 days whose `procPath` lies inside the app or a game folder. It
  skips symlinks and never includes saves, databases, `mmkv/`, or `HGEventLog*`. Limits live in
  `AppConstants.Diagnostics`.
- `environment.json` (schema 1) holds app, system, runtime, game, and settings facts from local state,
  including the system time zone and the last five presented failures. It makes no network call.
- [Storage](../../help/storage.md#logs) lists the macOS paths.

Launch diagnostics include the session ID, server, lane, display settings, synchronization and battery
options, and whether graphics diagnostics were enabled. An unexpected exit adds the process status,
termination reason, the latest `Arknights-*.ips` report, and a bounded log tail.
[Logging](../logging.md) describes line format, levels, and fields. Keep diagnostics bounded and never
log credentials, page contents, or remote response bodies.
