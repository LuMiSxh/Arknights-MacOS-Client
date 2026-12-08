---
title: Architecture
description: Source layout, ownership, lifecycle, and boundaries for the launcher
order: 10
---

# Architecture

Arknights Client is a native SwiftUI launcher around a downloaded Windows compatibility runtime. The
launcher owns downloads, updates, settings, diagnostics, and process state. It ships no game files or
runtime, and it starts Wine only when the user selects **Play**.

[`LauncherViewModel`](../../../Sources/ArknightsLauncherUI/State/LauncherViewModel.swift) is the
composition root. Read this page first, then the page that matches your change.

## Ownership

Data and side effects flow through feature controllers. Each view receives only the controller or the
values it needs, so the root is not a service locator. An arrow between controllers is ownership or an
explicit callback, never free two-way access. `LauncherViewModel` constructs the controllers and wires
the few transitions that cross feature boundaries. It does no network, filesystem, installation, Wine,
audio, customization, or update work. Controllers never depend on `LauncherViewModel` or on singleton
state. Put new policy in the owning feature.

Each long-lived state and task has one owner. `LauncherLifecycleStore` owns activity, refresh, and
readiness. `InstallationController` owns region, installed state, install, update, repair, and removal.
`GameSessionController` owns runtime discovery, prefix maintenance, Wine processes, and diagnostics.
`RuntimeSelectionController` and `GameEnvironmentRefreshController` own lane selection, runtime
download, and background prefix refresh that yields to launches. The remaining controllers own their
feature state and tasks; `BackgroundMusicController` is created in `ArknightsClientApp`.

Keep activity, refresh and readiness, and presentation separate. Activity is the single gate for
mutually exclusive work: installation, maintenance, and the Wine-backed lifecycle touch the same files,
so they share it (see [Activity leases](launch-and-process-lifecycle.md#activity-leases)). Refresh and
readiness hold metadata and prerequisites, and presentation holds status and failure text. Never use a
presentation message as a lifecycle lock, and never clear an active activity because a refresh failed.

First-run setup is the separate `ArknightsOnboarding` feature. Its `@Observable` coordinator and
`UserDefaults` progress store start no download and persist no launcher setting outside its progress.
Each step calls the same actions as the main interface. A mandatory launcher-update preflight runs
before setup, an interrupted setup resumes at its saved step, and a missing game returns setup to the
Server step.

## Targets

Each folder under `Sources` is one SwiftPM target. `Package.swift` is the source of truth for target
dependencies, linked products, and isolation. A target depends only on targets with a lower number, so
the compiler rejects a cycle.

| No. | Target | Owns | Depends on |
| --- | ------ | ---- | ---------- |
| 1 | `ArknightsInfrastructure` | Feature-independent I/O: filesystem, network, process, hotkeys, notifications, progress, Discord IPC | none |
| 2 | `ArknightsCore` | Cross-feature lifecycle state, shared domain, configuration, persistence, diagnostics, UI contracts, SwiftPM resources | 1 |
| 3 | `ArknightsCustomization` | Artwork, icons, preset gallery | 1, 2 |
| 4 | `ArknightsGameInstallation` | Installation, manifests, game-file compatibility components | 1, 2 |
| 5 | `ArknightsGameRuntime` | Wine runtime, Intel translation, playtime, screenshots, storage | 1, 2, 4 |
| 6 | `ArknightsPresence` | Rich Presence state and local IPC transport | 1, 2 |
| 7 | `ArknightsAudio` | Background playback, Now Playing, settings, HUD controls | 2, 3 |
| 8 | `ArknightsOnboarding` | Resumable flow, progress persistence, step views | 2, 3, 4, 5 |
| 9 | `ArknightsLauncherUI` | Composition, home, Settings, documents, popups, reminders, launcher updates | 1–8 |
| 10 | `ArknightsClient` | App entry point, AppDelegate, menus, scenes | 2, 7, 8, 9 |

Only `ArknightsLauncherUI` links Sparkle, and only `ArknightsAudio` links `YouTubePlayerKit`.
`ArknightsTestSupport` and `ArknightsRuntimeTestSupport` hold shared test helpers and runtime fixtures.
See [Testing architecture](../testing.md).

Direction rules:

- `ArknightsInfrastructure` imports no other target. It takes limits and policy as init arguments and
  decides neither manifest validity nor error presentation.
- `ArknightsCore` names no feature type. `Core` names only `Shared` types, and `Shared` names no
  `Core` type.
- A feature target never imports `ArknightsLauncherUI`. Composition passes values and closures down.
- Give a symbol `package` access only when another production target uses it. Keep the rest `internal`;
  tests use `@testable import`.
- Map transport and storage errors at the feature boundary that owns them.

`Package.swift` sets default actor isolation per target: `MainActor` for `ArknightsAudio`,
`ArknightsOnboarding`, `ArknightsLauncherUI`, and `ArknightsClient`, `nonisolated` elsewhere. Scripts
derive product metadata from `Resources/Info.plist`, target layout from `Package.swift`, and runtime
layout from `scripts/config/runtime.json`, all through `scripts/lib/project_config.py`.

## Bundled resources

`Sources/ArknightsCore/Shared/Resources/BundledResource.swift` is the only place that names a file or
directory in the app bundle. Each entry states its path, kind, and origin: `app` from
`scripts/build_app.py` under `Bundle.main`, or `package` from `Package.swift` under
`AppResourceBundle.bundle`.

- Load a file with `BundledResource.data(in:)` or `text(in:)`, never with `Bundle.url(forResource:)`.
  The loader throws `BundledResourceError`: `missing`, `unreadable`, or `corrupt`.
- A file copied from the repository stays `identity`; a generated document uses `deflate`. Today only
  `ThirdPartyNotices.deflate` does.
- `scripts/lib/bundled_resources.py` lists the same resources, and `just check scripts` fails when the
  lists differ. A new `package` resource also needs a `Package.swift` entry.

## Platform boundary

The native side runs on Apple Silicon and macOS 15 or newer. The runtime ships as two downloadable
lanes: x86_64 runs through Rosetta 2, and native ARM64 needs
`AppConstants.Runtime.armLaneMinimumMacOS` (26.5). `RuntimeAccess` picks ARM64 where the OS allows it,
otherwise x86_64; a persisted override wins only while the OS allows it. Before an x86_64 launch, the
launcher verifies that Rosetta 2 can run an Intel process.

The Wine prefix is not a macOS security sandbox. See
[Directory and drive contract](wine-prefix.md#directory-and-drive-contract) and
[Game runtime](../../help/runtime.md).

## Change guide

| Change | Start here | Also check |
| ------ | ---------- | ---------- |
| Game files, manifests, paths | `ArknightsGameInstallation/Installation` | [Installation architecture](installation.md), installer tests |
| Wine startup, prefix, process, display | `ArknightsGameRuntime/Runtime` | [Launch and process lifecycle](launch-and-process-lifecycle.md), [Game runtime](../../help/runtime.md) |
| Publisher endpoint, refresh | `LauncherAPI`, `LauncherRefreshController` | [Communication and boundaries](communication-and-boundaries.md), live contracts |
| Persisted setting, app-owned path | `LauncherPreferencesStore`, `AppPaths` | [Data and persistence](data-and-persistence.md), storage tests |
| Launcher activity, lifecycle state | `ArknightsCore/Core/Lifecycle` | [Launch and process lifecycle](launch-and-process-lifecycle.md), lease tests |
| Compatibility component, user-facing copy | the owning target or the view | restore/update behavior, English literals |
