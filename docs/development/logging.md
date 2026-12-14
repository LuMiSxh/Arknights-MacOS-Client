---
title: Logging
description: Launcher and runtime log formats, levels, fields, and retention
order: 45
audience: developers
---

# Logging

Logs live in `~/Library/Logs/com.lumisxh.arknights-client/`. `LauncherLog` owns `launcher.log` with a structured API, so every line has the same shape. Each publisher family has its own game log, and Wine appends to it. Endfield writes Wine output to `endfield-runtime.log`.

## Line format

```text
<ISO8601 UTC> <LEVEL> <category> <event> key=value …
```

- The event is a static kebab-case name. Put every variable value in a field.
- Pass an error with `error:` so the line carries a stable identifier and a detail. `logFields(for:)` in `Sources/ArknightsCore/Core/Errors/LauncherError.swift` owns the mapping.
- `LogCategory` owns the category list. Use the category of the feature that emits the line.
- Use one field key for each kind of value. Reuse an existing key before you add one.

## Rules

- `DEBUG` is written only with **Debug logging** in **Settings → Help → Troubleshooting**. That setting also enables Wine, graphics, and MoltenVK detail.
- Never log credentials, tokens, query strings, or account IDs. A `URL` field drops its query string. Log identifying paths and URLs as `<set>`.
- Use `log.attempt(.category, "event") { try … }` for best-effort work.

## Retention

- `launcher.log` is capped at `AppConstants.Logging.maximumFileSize` and rolls to `launcher.previous.log`.
- Each Arknights start keeps the last three sessions of the game log and `unity.log` through `*.previous.log` and `*.previous-2.log`.
- Each Endfield start truncates `endfield-runtime.log`, and **Save Diagnostics** does not include it.
