---
title: Testing architecture
description: Which tests earn their place, how to prove it, and the isolation rules for each level
order: 40
---

# Testing architecture

> [!IMPORTANT]
> A test earns its place only when it fails for a behavior that users or callers depend on. Test count is not quality.

## Test value

Keep a test only when it fails for the behavior it names and stays green through a refactor that
keeps that behavior. Assert an exact, hard-coded value through the public interface, and use real
collaborators. Mock only I/O, time, randomness, and external systems.

Delete a test that builds its expected value the way the code does, checks only that a double was
called, asserts a constant, getter, or plain `Codable` roundtrip, or repeats a rule that a cheaper
layer covers. One parameterized case list replaces five tests of one rule with different literals.

Prefer a type change over a test when the compiler can reject the bug: a boolean pair becomes an
enum, plus an exhaustive `switch` or a restricted initializer. Add a regression test only when
users would notice the bug and no type, compiler check, or existing test catches it. Never delete
or weaken a failing test to make the suite green.

Do not test constants, strings, mappings, getters, log text, presentation details, framework
behavior, or a double's calls.

## Test levels

- Unit: `just check` runs Swift components, Python scripts, parsing, persistence, and static checks
  without network.
- Integration: `just integration` runs onboarding, API decoding, installs, checksums, and persisted
  state on fixtures without network.
- Live contract: `just live-contracts` checks Yostar configuration, CDN, and manifests, plus
  Gryphline Taiwan metadata and CDN, over the network.

`just ci` runs the unit and script checks, integration tests, and the release Swift build. It never
downloads the runtime or game files, and it never launches the app or Wine. Test processes stay
network-denied. Swift suites use Swift Testing, and each unit test target sits beside its source
target. The gated integration and live-contract targets cannot contact public services through a
plain `swift test`. Python tests use `pytest` from the default group.

## What to test

Write one test per contract, parameterized for equivalent cases, at the cheapest layer that fails.

- Parser, state transition, path rule, persistence value, or controller logic: a focused test in
  the unit target of the owning source target, using local values and fixtures.
- A flow across onboarding, API decoding, installation, or persisted state:
  `ArknightsClientIntegrationTests` with `IntegrationTestEnvironment` and `LocalFixtureNetwork`.
- A Yostar or Gryphline endpoint, response shape, manifest, or signing: a live probe, plus a
  fixture test when the decoder changes.
- `runtime.json` or a new runtime release: `just check`, `just runtime`, and the manual
  compatibility matrix.
- Website Markdown, Svelte UI, routes, or Mermaid: the checks in
  [Development](README.md#documentation-website).

These contracts always keep at least one test: install exclusivity, activity lease, prefix
ownership, launch cancellation, `.part` resume, manifest paths, download hosts, migrations, support
codes, privacy, stale-result checks, and update safety.

## Focused tests

`just test FILTER` runs the unit tests whose identifier matches the case-sensitive regular
expression. A pattern that matches no test fails the recipe. It never runs integration or
live-contract tests, so run `just ci` before you finish.

```bash
just test GameInstaller
just test 'InstallerDirectory|GameInstallerRollback'
```

## Isolation contract

Swift unit and integration tests run in the macOS sandbox with network denied. Python unit tests
use `pytest-socket` to reject socket and DNS access.

> [!WARNING]
> Each Swift test process gets temporary `HOME`, `CFFIXED_USER_HOME`, and `TMPDIR` directories.
> Workflow fixtures also inject temporary `AppPaths` roots and a unique `UserDefaults` suite. Tests
> must never use the user's application support directory, Wine prefix, game directories, runtime
> cache, or `dist/`.

HTTP tests use an ephemeral `URLSession` whose `URLProtocol` accepts only recorded fixture routes,
and an unknown URL fails the test. Fixtures must be small, deterministic, reviewable, and generated
locally. Do not commit downloaded game, runtime, or artwork files. Static handlers need serialized
suites and a cleanup reset.

Helpers used by more than one test target live in `ArknightsTestSupport`; runtime fixtures live in
`ArknightsRuntimeTestSupport`. Use `StubURLProtocol`, `makeIsolatedDefaults()`,
`makeLifecycleStore()`, and `TemporaryDirectory` instead of a local copy.

Timed code takes an injected `Clock` (`any Clock<Duration>`), and tests advance a manual clock
explicitly. Use `ParkedClock` when a deadline must never fire. No test sleeps for real time:
`just check scripts` rejects real sleeps under `Tests/` except the exact counts in
`scripts/config/test-sleep-allowlist.txt`.

Each test creates a temporary directory with a unique UUID name and removes it in `defer`. Acquire
the install lease explicitly and release it before the test returns. Use `.serialized` only when
shared static state cannot be isolated per test.

## Live contracts

> [!NOTE]
> Live contracts send read-only requests and change nothing locally. They stay out of CI so outages and rate limits cannot make unrelated pull requests flaky. The workflow runs every Monday at 04:23 UTC; `workflow_dispatch` and `just live-contracts` run it manually.

Each run checks branding, game configuration, CDN configuration, manifests, and signatures for
Global, Japan, and Korea, and only Gryphline branding, metadata, and CDN hosts for Taiwan. It
requires credential-free HTTPS URLs, bounded response time and size, safe paths, parseable CRC64 or
MD5 values, and nonnegative file sizes. It retries network and HTTP failures three times, not
decoding or validation failures.

A failed scheduled run emails the repository owner and opens one "Live contract failure" issue if
none is open; manual runs never open issues. Nothing rewrites fixtures or code automatically.

## Runtime ownership

The Arknights macOS Runtime repository owns runtime source monitoring and release construction.
This repository validates the selected release through `runtime.json`. See
[Runtime updates](releases-and-updates.md#runtime-updates).

> [!IMPORTANT]
> Unit and integration tests never launch Wine or the game, so they do not establish platform
> compatibility. Record the client commit, runtime revision or archive hash, macOS version, chip,
> prefix history, result, and sanitized logs for each case someone ran. Change a result from
> **Pending** only after you observe that exact case.
