---
title: Error recovery
description: Stable support codes, failure presentation, guarded recovery actions, and safe reports
order: 35
audience: developers
---

# Error recovery

Failures use a typed presentation snapshot, never display text: operation ID, message, optional
`SupportCode`, original operation and region, ordered allowed actions, and whether it blocks launch.
Every user-initiated failure opens the shared detail modal once. A launch-blocking snapshot keeps
**Needs attention** and **Show Details** in the HUD and disables launch after dismissal.

## Ownership

`Shared/Support` owns the generated `SupportCode` enum, safe report context, bundled troubleshooting
lookup, and documentation URLs. `LauncherLifecycleStore` owns the current presentation and rejects
stale or duplicate updates. `LauncherViewModel+Recovery` dispatches actions to the owning feature,
and the website build checks the registry against one page per code.

> [!IMPORTANT]
> User-facing messages explain the failure. They are never identifiers and never decide the code, recovery action, retry target, or report contents.

## Errors and recovery

Each feature owns one error type and maps it to a support code at its boundary. `LauncherError` in
`Core/Errors` holds cross-feature failures. `SupportCodeStabilityTests` pins each error's support
code; message text is copy and is not pinned.

**Retry** repeats the recorded operation only while its failure ID is current, the owning
controller is idle, and the region still matches. The model consumes the failure before it starts
work, so duplicate clicks cannot start concurrent operations, and a region change clears the
failure. **Repair** is offered only for installed-file failures that a full manifest verification
can help; the user confirms it, and the model revalidates the failure ID, region, installation
state, and exclusive-operation gate.

The failure modal renders the matching English page from `docs/help/errors`, bundled during
packaging. **Open on Website** opens the current, shareable page. **Report a Problem** sends only
the code, operation, region, opening place, launcher version, and coarse environment, through
fields in the GitHub issue form. **Save Diagnostics** is in the failure sheet and in
**Settings → Help → Diagnostics**; use it only for maintainer-requested follow-up. Logs stay in
**Settings → Storage**.

> [!CAUTION]
> Never place user-facing error text, paths, URLs, response bodies, log excerpts, account data, or tokens in an automatically prepared public report.

## Presentation policy

A user-initiated operation can present its failure. The required initial game configuration and a
manual update check can present `SV-ERR`; optional automatic refreshes for an installed game stay
log-only. Unpresented failures still go to the log. A newer visible status clears the previous
failure unless a caller preserves it, and cancellation presents no support code.

## Code catalog

`scripts/config/support-codes.json` is the only hand-written source. `scripts/support_codes.py`
generates the help pages and registry in `docs/help/errors/`, the `code` dropdown in
`.github/ISSUE_TEMPLATE/problem-report.yml`, and `SupportCode.swift` in `Shared/Support`. Do not
edit the generated files. Run `uv run --locked scripts/support_codes.py` after a catalog change;
`just check scripts` runs the same check with `--check`.

Each code has the form `XX-XXX`. The first two letters name the domain and the last three the
failure: service `SV`, network `NW`, installation `IN`, files `FS`, runtime `RT`, game `GM`,
update `UP`, and customization `UI`. The domain names the recovery owner, not the failing API: a
filesystem failure while clearing game data stays in `installation`.

## Adding or retiring a code

1. Choose a domain, and add it to the generator if no domain owns the recovery path.
2. Add an entry to `scripts/config/support-codes.json` with every field filled.
3. Run `uv run --locked scripts/support_codes.py`.
4. Map typed failures and ordered actions to the code in the owning feature; do not inspect strings.
5. Add fixtures for mapped failures, privacy, stale actions, and each affected server.
6. Update the changelog, then run the Swift, website, and production documentation checks.

To retire a code, move it into the `legacy` list of its successor and delete its entry; the
generator then creates a hidden page that names the successor.

> [!NOTE]
> A published code is a compatibility contract. Never reuse a retired code; a different meaning needs a new code.
