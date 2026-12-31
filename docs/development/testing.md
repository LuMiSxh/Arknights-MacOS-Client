---
title: Testing architecture
description: Which tests earn their place, how to prove it, and the isolation rules for each level
order: 40
---

# Testing architecture

> [!IMPORTANT]
> A test earns its place only when it fails for a behavior that users or callers depend on. Test count is not quality.

Assert an exact, hard-coded value through the public interface, with real collaborators. Mock only I/O, time, randomness, and external systems. Prefer a type change over a test when the compiler can reject the bug. Never delete or weaken a failing test to make the suite green.

## Levels

- Unit: `just check` runs Swift components, Python scripts, parsing, persistence, and static checks without network. It also compiles the compatibility shims when an input changed.
- Integration: `just integration` runs onboarding, API decoding, installs, checksums, and persisted state on fixtures, through `IntegrationTestEnvironment` and `LocalFixtureNetwork`.
- Live contract: `just live-contracts` checks the Yostar and Gryphline launcher APIs over the network. For Yostar, it also checks the manifests.

`just ci` never downloads the runtime or game files, and never launches the app or Wine. `just test FILTER` runs unit tests whose identifier matches a case-sensitive regular expression; it skips integration and live contracts, so still run `just ci` before you finish.

Write one test per contract, parameterized for equivalent cases, at the cheapest layer that fails. A contract that always keeps a test: install exclusivity, activity lease, prefix ownership, launch cancellation, `.part` resume, manifest paths, download hosts, migrations, support codes, privacy, stale-result checks, and update safety.

## Isolation

> [!WARNING]
> Tests must never touch the user's application support directory, Wine prefix, game directories, runtime cache, or `dist/`. Each Swift test process gets temporary `HOME` and `TMPDIR`, and workflow fixtures inject temporary `AppPaths` roots and a unique `UserDefaults` suite.

- Swift tests run network-denied. Python tests use `pytest-socket`. HTTP tests use a `URLProtocol` that accepts only recorded fixture routes.
- Fixtures are small, deterministic, and generated locally. Never commit downloaded game, runtime, or artwork files.
- Shared helpers live in `ArknightsTestSupport` and `ArknightsRuntimeTestSupport`. Reuse them instead of a local copy.
- Timed code takes an injected `Clock`, and tests advance a manual clock. `just check scripts` rejects real sleeps except the counts in `scripts/config/lint-allowlist.toml`.
- Acquire the install lease explicitly and release it before the test returns.

## Live contracts

Live contracts are read-only and stay out of CI so outages and rate limits cannot make unrelated pull requests flaky. The scheduled workflow opens one "Live contract failure" issue when a run fails and none is open. Manual runs never open issues. Nothing rewrites fixtures or code automatically.

## Platform compatibility

> [!IMPORTANT]
> Unit and integration tests never launch Wine or the game, so they do not establish platform compatibility. The Arknights macOS Runtime repository owns runtime construction. Record the client commit, runtime revision, macOS version, chip, prefix history, result, and sanitized logs for each manual case, and change a result from **Pending** only after you observe that exact case.
