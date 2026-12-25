---
title: Launch and process lifecycle
description: Trace runtime startup, Wine process ownership, prefix migrations, and compatibility reconciliation
order: 30
---

# Launch and process lifecycle

`GameSessionController` owns the Wine-backed game session and takes the activity lease, so only one session runs.

- A successful `Process.run()` does not mean the game runs. Launch stays in **Starting…** until the controller sees a visible game window.
- A stopped session keeps prefix ownership until cleanup completes. A failed or timed-out stop stays in **Stopping…** with a retry action. Browser helpers and Wine child processes therefore cannot look like a ready or stopped game.

## Launch process

> [!IMPORTANT]
> The launcher gives Wine an isolated prefix and an allowlisted environment, mounts the game directory as `G:`, installs the pinned DXMT libraries, and starts `G:\Arknights.exe`. DXMT translates Direct3D to Metal. See [Platform boundary](README.md#platform-boundary) and [Environment isolation](wine-prefix.md#environment-isolation).

Sign-in stays inside the official client, and no path inspects credentials or bypasses provider challenges:

- Global, Japan, Korea, and China use the Chromium-based Vuplex helper. `VuplexCompatibility` installs a wrapper beside it that keeps the game's arguments and adds compatibility flags (`RuntimeSupport/Vuplex/VuplexShim.c`).
- China (Bilibili) uses Bilibili's own CEF windows (`BLPlatform64/PCGamePlatform.exe`). `BilibiliPlatformCompatibility` adds a window controller beside the helper and never replaces it. `PublisherRuntimeProfile.profile(for:)` is the one place that maps a server to its extra registry entries, environment, helper process, and compatibility gates; `WineRuntime` runs those steps generically.
- Taiwan uses the macOS default browser.

Notices use a separate Qt WebEngine helper, `PlatformProcess.exe`, as a top-level companion process, and the game process stays unmodified. `PlatformProcessWindowBridge.m` makes its panel non-activating and removes its Dock presence. Neither component reads page data.

`GameIconBridge.m` runs inside the main Wine process. It sets the game icon through AppKit and keeps only the game in the Dock. Other windows become accessory windows, so macOS cannot keep "wine" entries among recent apps after the game exits.

Helper limits under Wine:

- Vuplex and Chromium cannot coordinate write access to the accelerated off-screen surface they share through D3D11 on DXMT. The wrapper selects Vuplex's CPU `OnPaint` transfer and keeps Chromium's GPU compositor enabled.
- The Notices helper stays a separate process to keep coordination code out of the game process. Fast window dragging can lag.

A direct game exit starts prefix-wide cleanup, and only a completed `wineserver` stop publishes **Ready**. `wineserver -w` waits on a lock that stays held while the prefix is active.

> [!IMPORTANT]
> A process ID is scoped to a launch session. Every asynchronous callback carries the session UUID, and the controller ignores it after a newer session takes ownership. A late exit from an old Wine process must never stop a new game.

### Compatibility components

Game-directory components implement `GameCompatibilityComponent` and register with `GameCompatibilityManager`.

- The manager reconciles active components before every launch, because the official updater can replace the helpers at any time. It restores all active and retired components before install, update, or repair, so the official updater receives unmodified helpers.
- To remove a component, move it from `active` to `retired` for one supported upgrade cycle.
- The launcher installs a component only when the official helper carries its expected marker, a bounded byte string, not a code-signing identity. A missing official backup is a repair error, an unsupported helper is skipped, and an unmarked conflicting file is an actionable error that the launcher does not overwrite.

### Launch and shutdown

```mermaid
sequenceDiagram
	participant UI as Play or Stop
	participant S as GameSessionController
	participant L as LauncherLifecycleStore
	participant W as WineRuntime
	UI->>S: launch()
	S->>S: preflight
	S->>L: begin(preparingGame)
	S->>W: preparePrefixIfNeeded
	S->>L: update(launchingGame)
	S->>W: spawn game
	W-->>S: visible window
	S->>L: update(runningGame)
	UI->>S: stop
	S->>L: update(stoppingGame)
	S->>W: stop (wineserver -k, -w)
	S->>L: end(lease), idle
```

`beginLease` claims the lease without suspending, so the idle check and the claim are atomic. Every step rechecks the session ID and lease after each `await`. `stopAndFinishGameSession` and `stopAfterCancelledLaunch` run `runtime.stop` in an unstructured `Task`, so cancelling a launch never skips prefix shutdown.

## Process lifecycle

The launcher monitors the direct Wine process and the prefix-wide `wineserver`. Closing the game triggers prefix-scoped cleanup, so helpers cannot keep the launcher in **Running**.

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

Refresh, readiness, and presentation errors are separate from `LauncherActivity`, so a metadata failure does not reset an active launch or installation.

### Activity leases

Only a lease owner changes launcher activity, through `LauncherLifecycleStore` `begin`, `update`, and `end`.

- A stale lease is a no-op and cannot set `.idle`.
- After a game session, `.idle` comes only after prefix-wide shutdown completes. A direct process exit does not set it; `finishGameSession` is the only path that does.
- `.maintaining(.updatingGameEnvironments)` is the one activity a launch preempts, through `yieldMaintenanceToLaunch`. All other activities block a launch.
- `ActiveGameSession` holds all state of the current session and is replaced as a whole, so a stale session ID cannot finish a newer one.

### Prefix migrations

The `Arknights` runtime alias and `WINEPRELOADERAPPNAME` name the main macOS process. The runtime's Command-Q patch (`RuntimePatch.menu`) quits from the app menu; with it off, Wine's Command-Option-Q applies. Replay rules are in [Wine prefix architecture](wine-prefix.md#preparation-and-migrations).

> [!CAUTION]
> Do not tell users to delete the prefix as the default fix for a migration problem. It holds browser data and saves. Use the targeted migration reset first.

## Failure and shutdown behavior

A launch failure returns to **Ready** (or **Update available**) only after Game Mode is off and any required prefix cleanup completes. A visible-window timeout stops the prefix before the error shows.

User **Stop** keeps the prefix owned until every `Process` registered with the spawn gate exits, under one `AppConstants.Timeouts.runtimeShutdown` deadline. An unresolved child, a timed-out command, or a failed final wait leaves **Stopping…** with a retryable error. **Retry** repeats cleanup for the same session UUID, server, and prefix.

Application termination closes the gate, turns Game Mode off, and runs `wineserver -k` synchronously. It cannot confirm prefix-wide shutdown and never publishes `.idle`.

A background prefix refresh is different. If its prefix shutdown fails, it releases its lease, and `UnstoppedPrefixes` remembers the prefix and its runtime in memory. The next launch, **Delete Environment…**, **Clear Caches**, or refresh of that prefix retries the shutdown first. Cancellation does not interrupt that retry.

If the retry fails, the launch ends with an error and starts no game. A deletion keeps the prefix, a refresh skips it, and **Clear Caches** ends with a failure and deletes nothing in it. The launcher forgets a remembered prefix when its runtime can no longer stop it, or when a later session stop succeeds. Application termination also runs `wineserver -k` for each remembered prefix and the prefix that a refresh holds. It runs them at the same time and waits for all of them.

Cancellation is scoped to the current session. It deletes no game files or prefix and cannot clear state that a newer launch owns.

### Window hiding and headless startup

`LauncherWindowController` coordinates main-window visibility, Dock activation policy, and the macOS menu bar extra across **After launching** and **Skip launcher on startup**.

- With **After launching** set to **Hide** or **Hide and quit**, the controller waits until `WineWindowReadiness` publishes `.runningGame`, closes the main window, switches `NSApp` to `.accessory`, and shows the menu bar extra. Closing the window manually while a game is active enters the same headless state instead of terminating the game.
- With **Skip launcher on startup** on, the main window launches suppressed unless Option is held, setup is required, or startup finds a blocker (game update, launcher update, unseen announcement, missing runtime/Rosetta, ACE warning, or failure).
- Clean session exit runs `onGameSessionEnded` after prefix shutdown, SDK log collection, and Game Mode teardown finish. A crash or failure always restores `.regular` and reopens the launcher window.

## Host checks and compatibility profiles

- **Intel translation probe:** The launcher does not trust Rosetta's files alone. It runs `/usr/bin/arch -x86_64 /usr/bin/true`. On macOS 27, when Apple's beta-only `game-test-tool` exists, it reports Legacy Game Test Mode separately (`RT-BLK`). It blocks macOS 28 and later by policy (`RosettaAvailability`).
- **Window wait:** After Wine starts the executable, the launcher waits up to `AppConstants.Timeouts.windowReadiness` for a visible window, then stops the runtime and reports `GM-WIN`.
- **Compatibility profiles:** `RuntimePatchEnvironment` sends one `LMISXH_AKMOCL_*` gate per `RuntimePatch` as `1` or `0`, and only to a lane whose build contains it. The runtime is built once with every patch compiled in, so the gates only choose behavior at launch. There is no master switch.
- Game directories and prefixes set `isExcludedFromBackup`.

## Diagnostics

Wine, Unity, and Chromium diagnostics go to the central macOS log directory through the `L:` drive. [Logging](../logging.md#retention) owns file names and rotation. **Save Diagnostics** adds only bounded, allowlisted files and never includes saves, databases, `mmkv/`, or `HGEventLog*`. Never log credentials, page contents, or remote response bodies.
