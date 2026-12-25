---
title: Error recovery
description: Stable support codes, failure presentation, guarded recovery actions, and safe reports
order: 35
audience: developers
---

# Error recovery

Failures use a typed presentation snapshot, never display text. `LauncherLifecycleStore` owns the current presentation and rejects stale or duplicate updates. `LauncherViewModel+Recovery` dispatches actions to the owning feature.

> [!IMPORTANT]
> User-facing messages explain the failure. They are never identifiers and never decide the code, recovery action, retry target, or report contents.

```mermaid
flowchart LR
	Op[feature error] -->|support code at boundary| LauncherFailurePresentation
	LauncherFailurePresentation --> LauncherLifecycleStore
	LauncherLifecycleStore -->|current failure ID| Modal[failure modal]
	Modal -->|Retry or Repair| Recovery[LauncherViewModel+Recovery]
	Recovery -->|failure ID, server, idle recheck| Op
```

## Invariants

- Each feature owns one error type and maps it to a support code at its boundary. `SupportCodeStabilityTests` pins each mapping.
- **Retry** repeats the recorded operation only while its failure ID is current, the owning controller is idle, and the server still matches. The model consumes the failure before it starts work, so a duplicate click cannot start a second operation.
- A failed **Stop** is the exception: **Retry** runs while that session is still stopping. No other failure replaces it, because only its **Retry** can end the session.
- **Repair** is offered only for installed-file failures that a full manifest verification can help. The model revalidates the failure ID, server, installation state, and exclusive-operation gate.
- Only user-initiated operations present a failure. The required initial game configuration and a manual update check can present `SV-ERR`. Optional automatic refreshes stay log-only. Cancellation presents no support code.

> [!CAUTION]
> Never place user-facing error text, paths, URLs, response bodies, log excerpts, account data, or tokens in an automatically prepared public report.

## Code catalog

`scripts/config/support-codes.json` is the only hand-written source. `scripts/support_codes.py` generates the help pages, the registry, the issue-form dropdown, and `SupportCode.swift`. Run `uv run --locked scripts/support_codes.py` after a change; `just check scripts` runs it with `--check`.

The first two letters of a code name the domain that owns the recovery path, not the failing API. A filesystem failure while clearing game data stays in `installation`.

To add a code, add its catalog entry, regenerate, and map typed failures in the owning feature without inspecting strings. To retire one, move it into the `legacy` list of its successor.

> [!NOTE]
> A published code is a compatibility contract. Never reuse a retired code; a different meaning needs a new code.
