---
title: Logging
description: Launcher and runtime log formats, levels, fields, and retention
order: 45
audience: developers
---

# Logging

The launcher writes to `~/Library/Logs/com.lumisxh.arknights-client/`. `launcher.log` records
launcher work: startup, settings changes, installation, runtime selection, launches, prefix setup,
and diagnostics. `arknights-<publisher>.log` records one publisher's game starts, and Wine appends
to it: Global, Japan, and Korea share `arknights-yostar.log`, Taiwan uses
`arknights-gryphline.log`, and China and China (Bilibili) use `arknights-hypergryph.log`.
`LauncherLog` owns the launcher log with a structured API, so every line has the same shape.

## Line format

```text
<ISO8601 UTC> <LEVEL> <category> <event> key=value …
```

- The timestamp is ISO 8601 in UTC, with fractional seconds.
- The level is `DEBUG`, `INFO`, `WARN`, or `ERROR`, padded to five characters.
- The event is a static kebab-case name. Put every variable value in a field.
- Field keys are lowerCamelCase, and their order follows the call site.
- A value is double-quoted when it contains a space, quote, `=`, backslash, or control character.

Errors render as `error=<identifier> detail=…`. The identifier is a support code, `Type.case` for
a Swift error, or `domain#code` for an `NSError`. `logFields(for:)` in
`Sources/ArknightsCore/Core/Errors/LauncherError.swift` owns this mapping.

## Levels and categories

`DEBUG` is step detail and startup milestones, written only with **Debug logging** in
**Settings → Help → Troubleshooting**. That setting also enables Wine, graphics, and MoltenVK
detail. `INFO` marks a milestone, `WARN` an expected or best-effort failure, and `ERROR` a failure
the user sees or that stops a feature.

`LogCategory` in `Sources/ArknightsCore/Shared/Support/LauncherLogFields.swift` owns the category
list; use the category of the feature that emits the line.

Use one key for each kind of value: `path` for a local path, `file` for a name, `url` for a remote
URL, `target` for a destination beside `source` or `path`, `elapsed` for a `Duration` and
`elapsedMs` for startup, `exitStatus` and `httpStatus` for codes, `detail`, `reason`, `result`, and
`failure` for text or an enum-like cause, `attempt` and `maxAttempts` for retries, and `bytes`,
`files`, and `count` for counts.

## Rules

- Keep event names static and kebab-case, and never build a message with `String(describing:)`.
- Pass an error with `error:` so the line carries a stable identifier and a detail.
- Never log credentials, tokens, query strings, or account IDs; a `URL` field drops its query
  string.
- Log private settings, such as identifying paths and URLs, as `<set>`.
- Use `log.attempt(.category, "event") { try … }` for best-effort work; it logs `WARN` on failure.
- Use `try?` only to remove an app-owned temporary file, as `AGENTS.md` describes.

Call the API with `log.debug`, `log.info`, `log.warning`, or `log.error`. Conform a value type to
`LogValue`, and note that sets render sorted.

## Retention

`launcher.log` is capped at 4 MiB and moves to `launcher.previous.log`. Each game start shifts the
last two non-empty sessions of `arknights-<publisher>.log` and `unity.log` through `*.previous.log`
and `*.previous-2.log`, so three sessions stay. **Save Diagnostics** includes every log above and
`environment.json`, which holds app, system, runtime, game, and settings facts and the last five
presented failures.
