# Agent Instructions

Native macOS launcher for the official Arknights PC client: Swift with SwiftPM, Python tooling in `scripts/`, and an Astro website in `web/`. It targets Apple Silicon and macOS 15 or newer. All six servers in `GameRegion` are stable.

Read `web/AGENTS.md` before you change `web/` or write text that users see. Some tools do not load it on their own.

## Ask first

- Do not install, launch, download, uninstall, or alter the user's game/runtime unless explicitly requested.
- Run anything that opens the app or a preview only with user approval: `just preview`, `just app run`, `just dev run`, `just dmg run`, and Xcode/SwiftUI previews. The same applies to `just runtime`, which downloads a full runtime by default.
- Commit, push, release, or publish only with explicit consent. That includes `just release`, `just dev publish`, and `just dev prune --apply`.
- Never commit secrets, game/runtime binaries, downloaded artwork, or `dist/`. The commissioned artwork is the only artwork exception: `web/public/artwork/`, `Sources/ArknightsCore/Resources/FallbackArtwork.jpg`, and `Resources/AppIcon.icon`. Commit downscaled exports, never the originals. Regenerate shipping icons only with `just icon`.

## Checks

| When | Run |
| ---- | --- |
| While you iterate | `just test FILTER` (case-sensitive regex over unit test names) |
| Swift changed | `just check swift` and `just check scripts` |
| Python or workflows changed | `just check scripts` |
| C or Objective-C shims changed | `just check shim` |
| `web/`, `docs/`, or `CHANGELOG.md` changed | `just check web`, then `cd web && BASE_PATH=/Arknights-MacOS-Client pnpm build` |
| Support codes or license entries changed | `just generate` |
| Before handoff | `just ci` (scripts, shims, Swift, integration tests, release build; not the website) |

`just check scripts` also lints the Swift sources for design literals, `Task.detached`, silent `try?`, and real sleeps in tests. `just format TARGET` applies the formatters, and `just --list` shows all other tasks.

## Architecture

- Follow the target table and direction rules in `docs/development/architecture/README.md#targets`. `LauncherViewModel` is the composition root; inject narrow dependencies from it. Add a presentation or policy type only when it holds real branching.
- SwiftPM is the source of truth. Do not add an Xcode project.
- Use `package` only for symbols that another production target needs, with an explicit `package init` when that target constructs them. Keep the rest `internal`, and do not add `public`. Do not widen access for tests; they use `@testable import`.
- Application-owned keys, limits, retries, and timeouts go in `Sources/ArknightsCore/Shared/Configuration/AppConstants.swift`. Upstream literals stay beside their protocol.
- Persisted locations go through `AppPaths`. Preserve paths, keys, and formats unless a migration is explicit.
- Each feature maps infrastructure errors to its own error type at its boundary. Read `docs/development/error-recovery.md` before you change errors or support codes.
- Log through `LauncherLog` (`docs/development/logging.md`), never `NSLog` or `print`. Never log credentials, tokens, or account IDs.
- Do not use `try?` for filesystem, process, or network work. Use `log.attempt(.category, "event") { try … }` for best-effort work. The one exception is removing an app-owned temporary file, with `// best effort:` on that line or the line above.
- Developer simulation stays in `SimulatedLauncherActions` (`#if DEBUG`). Production action bodies never branch on developer mode.
- Keep production Swift files under 800 lines and test files under 450. Split by responsibility (`Type+Download.swift`), never by line count.
- Start handwritten Swift, C, Objective-C, and Python files with the MPL-2.0 SPDX header.
- Comment only a non-obvious why, a workaround, or a security or concurrency invariant. Add DocC only to `package` APIs whose name does not state the behavior.

## Installation, launch, and prefix ownership

Read `installation.md` or `launch-and-process-lifecycle.md` in `docs/development/architecture/` before you change this code.

- Installation is exclusive and keeps resumable `.part` files. Validate every manifest path before writing: check it lexically, reject symlinks per component, write `.part`, hash, then rename atomically. Do not add inode-identity rechecks.
- Change launcher activity only through `LauncherLifecycleStore` lease `begin`, `update`, and `end`. A stale lease must not set idle. Launch work rechecks the session ID and lease after every suspension. Keep the shared Wine prefix owned until prefix-wide shutdown completes; direct game-process exit alone never means Idle. A background refresh is the exception: it releases its lease after a failed shutdown, and the next launch, deletion, cache clearing, or refresh of that prefix must stop it first.
- Cleanup that must outlive cancellation (rollback, prefix shutdown, wineserver wait) runs in an unstructured `Task { … }` whose `.value` is awaited. An `await` inside `defer` does not shield it. Never skip prefix shutdown on cancel. Pattern: `Sources/ArknightsGameRuntime/Runtime/GameSessionController+Monitoring.swift`.

## Concurrency and performance

- Only UI and composition targets default to the main actor (`Package.swift`). Infrastructure, installation, hashing, and runtime stay nonisolated. Mark offloads `@concurrent`.
- Use `Mutex` for small synchronous leaf state and an actor for multi-step state machines.
- Capture an identity (session ID, lease, token) before `await` and compare it after. Cancellation alone is not ownership. On the main actor, use `TaskSlot` instead of a new hand-written counter; an actor keeps its own token. Call `invalidate()` or end the lease before you clear or replace state.
- Cancellation ends an `AsyncStream` or `AsyncThrowingStream` loop without an error. Call `try Task.checkCancellation()` after the loop before you treat the data as complete.
- Give every stream an explicit buffering policy: `.bufferingNewest(1)` for progress and state, a stated bound for lossless streams. Set `onTermination` when the producer owns a task, socket, or observer.
- Bound parallel work with a windowed task group and an `AppConstants` limit. Pattern: `withWindowedTaskGroup`.
- Prefer event sources to polling. Timed logic takes an injected `Clock`, and repeating timers sleep with at least 10% tolerance.
- Hot loops (MD5, CRC64, extraction) stay inside one target. Hash from the read buffer with raw buffer pointers, without per-block `Data` copies.
- Only a small leaf view reads per-tick progress. Throttle high-frequency values to about 10 Hz.

## UI, copy, and localization

- Follow `docs/development/design.md`. Put shared controls and tokens in `ArknightsDesignSystem`, and reuse a control only when semantics, spacing, accessibility, and state match.
- Take colors from `LauncherTheme` roles (`\.launcherTheme`), spacing, radius, sizes, and type from `LauncherTokens`, and animation from `LauncherMotion`. Never write a fixed cyan: `LauncherVisuals.cyan` is only the fallback when no artwork accent exists.
- Keep the accent on the primary operation, progress, selection, and interaction highlights. The primary action shows at most one ambient effect: a static halo with one arrival pulse.
- Guard macOS 26 Liquid Glass APIs with the `AdaptiveGlass.swift` fallbacks. Run continuous animation only through `ContinuousMotion`, which pauses while the window is hidden or covered, while the game runs, and in Low Power Mode.
- Write copy as literals at the view. Do not add `*Strings` files. Extract a constant only when two or more sites share it.
- Existing English copy in `Sources/` and `scripts/config/support-codes.json` is localization-frozen: never reword, re-punctuate, or recapitalize it during refactors or unrelated changes. Every edit changes the `.xcstrings` key and invalidates all translations. Change it only when behavior, a UI label, or a real clarity or glossary issue requires it, and run `just l10n extract` and `just l10n check` in the same change.
- UI text that passes through a property or parameter must be a `LocalizedStringResource` or `String(localized:)`. A plain `String` literal never reaches the catalogs in `Resources/Localization/`, and `just l10n check` does not notice.
- Wrap terminal commands, brand and author names, and layout separators in `Text(verbatim:)` or `verbatimTitle:` so they stay out of the catalogs. Never translate text that only development builds show: use the same calls, or `.developmentOnly("…")` where a component takes only a `LocalizedStringResource`.
- New copy follows `web/AGENTS.md#copy`.

## Tests

- Follow `docs/development/testing.md`: one test per contract, at the cheapest layer that fails, offline and fixture-backed. Every critical contract it lists keeps at least one test.
- Do not repeat a contract in view-model or composition tests. Do not test constants, mappings, getters, presentation, log text, user-facing strings, framework behavior, or a double's calls.
- Live contracts run only through `just live-contracts`.
- Give each test its own UUID temp directory, cleaned in `defer`. Use `.serialized` only as a last resort.

## Scripts and CI

- Run Python through the root project with `uv run --locked`. Reuse `scripts/lib`, and test changed behavior.
- Define each repository path once: in the module that owns it, or in `scripts/lib/project_config.py` when two or more scripts or workflows share it. Derive product and package metadata only through `project_config`, and runtime layout through `scripts/config/runtime.json`.
- Pin actions to version tags, and give each job only the permissions it needs. Pass `${{ }}` event data through `env:`, never inside `run:`.
- Follow `docs/development/releases-and-updates.md` for releases. Release secrets live only in the `release` environment, limited to `main`, `release/*`, and `version-*`.

## Docs, changelog, and commits

- Write source, docs, tests, UI copy, and commits in English. Docs use plain technical English: one idea per sentence, about 25 words or fewer, active voice, imperative steps, UI labels in **bold** exactly as shown, and the terms in `docs/development/README.md#terms`. `docs/help/**` and `docs/installation.md` are strict; architecture pages may use precise technical terms.
- When a UI label, setting, menu item, or network host changes, update `docs/help`, `docs/privacy.md`, and `CHANGELOG.md` in the same change. Update `docs/development/design.md` only when one of its rules changes. When a doc contradicts the code, the code wins; fix the doc.
- Record user-visible changes under `Unreleased` in `CHANGELOG.md` with exact UI labels. Describe the shipped change, not intermediate builds.
- Name branches `<type>/<outcome>`, for example `fix/stale-update-badge`. Write commit subjects and pull request titles as `<type>: <summary>`, with a short imperative summary. The type is feat, fix, perf, refactor, test, docs, chore, or release.
- Never mention agent or model vendors, and add no AI co-author lines.
