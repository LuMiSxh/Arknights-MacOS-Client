---
title: Architecture
description: Source layout, ownership, lifecycle, and boundaries for the launcher
order: 10
---

# Architecture

Arknights Client is a native SwiftUI launcher around a downloaded Windows compatibility runtime. It ships no game files or runtime, and it starts Wine only when the user selects **Play**. [`LauncherViewModel`](../../../Sources/ArknightsLauncherUI/State/LauncherViewModel.swift) is the composition root. Read this page first, then the page that matches your change.

## Ownership

Data and side effects flow through feature controllers. An arrow between controllers is ownership or an explicit callback, never free two-way access. `LauncherViewModel` constructs the controllers and wires the few transitions that cross features. It does no network, filesystem, installation, Wine, audio, customization, or update work, and controllers never depend on it.

Each long-lived state and task has one owner. Keep three things separate:

- Activity, owned by `LauncherLifecycleStore`, is the single gate for mutually exclusive work. Installation, maintenance, and the Wine-backed lifecycle touch the same files, so they share it. See [Activity leases](launch-and-process-lifecycle.md#activity-leases).
- Refresh and readiness hold metadata and prerequisites.
- Presentation holds status and failure text.

Never use a presentation message as a lifecycle lock, and never clear an active activity because a refresh failed.

First-run setup (`ArknightsOnboarding`) starts no download of its own and persists nothing outside its progress. Each step calls the same actions as the main interface.

## Targets

Each folder under `Sources` is one SwiftPM target. `Package.swift` is the source of truth for dependencies, linked products, and isolation. A target depends only on targets with a lower number, so the compiler rejects a cycle. Every target except `ArknightsInfrastructure` also depends on `ArknightsCore`.

```mermaid
flowchart BT
	ArknightsCore --> ArknightsInfrastructure
	ArknightsDesignSystem --> ArknightsCore
	ArknightsCustomization --> ArknightsCore
	ArknightsCustomizationUI --> ArknightsCustomization
	ArknightsCustomizationUI --> ArknightsDesignSystem
	ArknightsGameInstallation --> ArknightsCore
	ArknightsGameRuntime --> ArknightsGameInstallation
	ArknightsLauncherServices --> ArknightsGameRuntime
	ArknightsPresence --> ArknightsCore
	ArknightsAudio --> ArknightsCustomization
	ArknightsAudio --> ArknightsDesignSystem
	ArknightsOnboarding --> ArknightsCustomizationUI
	ArknightsOnboarding --> ArknightsGameInstallation
	ArknightsOnboarding --> ArknightsGameRuntime
	ArknightsLauncherUI --> ArknightsOnboarding
	ArknightsLauncherUI --> ArknightsAudio
	ArknightsLauncherUI --> ArknightsLauncherServices
	ArknightsLauncherUI --> ArknightsPresence
	ArknightsClient --> ArknightsLauncherUI
```

`ArknightsLauncherUI` depends on every feature target above it, and `ArknightsClient` also on `ArknightsAudio` and `ArknightsOnboarding`. Only `ArknightsLauncherUI` links Sparkle, and only `ArknightsAudio` links `YouTubePlayerKit`.

| No. | Target | Owns |
| --- | ------ | ---- |
| 1 | `ArknightsInfrastructure` | Feature-independent I/O: filesystem, network, process, hotkeys, notifications, Discord IPC |
| 2 | `ArknightsCore` | Cross-feature lifecycle state, shared domain, configuration, persistence |
| 3 | `ArknightsDesignSystem` | Theme, tokens, motion, and shared SwiftUI controls (main-actor default isolation) |
| 4 | `ArknightsCustomization` | Artwork, icons, preset catalog, and customization state, with no SwiftUI |
| 5 | `ArknightsCustomizationUI` | Preset gallery, operator icon preview, and the accent and tone mapping to SwiftUI colors |
| 6 | `ArknightsGameInstallation` | Installation, manifests, game-file compatibility components |
| 7 | `ArknightsGameRuntime` | Wine runtime, Intel translation, game session lifecycle |
| 8 | `ArknightsLauncherServices` | Screenshots, playtime statistics, storage measurement and maintenance (nonisolated) |
| 9 | `ArknightsPresence` | Rich Presence state and transport |
| 10 | `ArknightsAudio` | Background playback and HUD controls |
| 11 | `ArknightsOnboarding` | Resumable setup flow |
| 12 | `ArknightsLauncherUI` | Composition, home, Settings, popups, reminders, launcher updates |
| 13 | `ArknightsClient` | App entry point, AppDelegate, menus, scenes |

`ArknightsTestSupport` and `ArknightsRuntimeTestSupport` hold shared test helpers. See [Testing](../testing.md).

Direction rules:

- `ArknightsInfrastructure` imports no other target. It takes limits and policy as init arguments and decides neither manifest validity nor error presentation.
- `ArknightsCore` names no feature type.
- Only the main-actor targets (`ArknightsDesignSystem`, `ArknightsCustomizationUI`, `ArknightsAudio`, `ArknightsOnboarding`, `ArknightsLauncherUI`, `ArknightsClient`) import SwiftUI. The nonisolated targets stay free of it.
- `ArknightsGameRuntime` never imports `ArknightsLauncherServices`. It defines narrow protocols such as `PlaytimeRecording`, and `LauncherViewModel` injects the service.
- A feature target never imports `ArknightsLauncherUI`. Composition passes values and closures down.
- Map transport and storage errors at the feature boundary that owns them.

## Bundled resources

`BundledResource.swift` is the only place that names a file or directory in the app bundle. `scripts/lib/bundled_resources.py` lists the same resources, and `just check scripts` fails when the two differ. The build subsets `GlowSansSC-Condensed-Bold.otf` to the Chinese characters of the zh-Hans strings (`scripts/lib/title_font.py`), and it stages the subset only when such strings exist.

## Platform boundary

The native side runs on Apple Silicon and macOS 15 or newer. The runtime ships as two lanes. The x86_64 lane runs through Rosetta 2 and needs macOS 27 or earlier (`AppConstants.Runtime.x86LaneLastSupportedMacOSMajorVersion`). The native ARM64 lane needs `AppConstants.Runtime.armLaneMinimumMacOS`. `RuntimeAccess` picks ARM64 where the OS allows it, and a persisted override wins only while the OS allows it. Before an x86_64 launch, the launcher verifies that Rosetta 2 can run an Intel process.

The Wine prefix is not a macOS security sandbox. See [Directory and drive contract](wine-prefix.md#directory-and-drive-contract).

## Change guide

| Change | Start here | Also check |
| ------ | ---------- | ---------- |
| Game files, manifests, paths | `ArknightsGameInstallation/Installation` | [Installation architecture](installation.md), installer tests |
| Wine startup, prefix, process, display | `ArknightsGameRuntime/Runtime` | [Launch and process lifecycle](launch-and-process-lifecycle.md), [Game runtime](../../help/runtime.md) |
| Publisher endpoint, refresh | `LauncherAPI`, `LauncherRefreshController` | [Communication and boundaries](communication-and-boundaries.md), live contracts |
| Persisted setting, app-owned path | `LauncherPreferencesStore`, `AppPaths` | [Data and persistence](data-and-persistence.md), storage tests |
| Launcher activity, lifecycle state | `ArknightsCore/Core/Lifecycle` | [Launch and process lifecycle](launch-and-process-lifecycle.md), lease tests |
| Compatibility component, user-facing copy | the owning target or the view | restore/update behavior, English literals |
