---
title: Communication and boundaries
description: Document launcher update, announcement, notice, service, and support boundaries
order: 40
---

# Communication and boundaries

The launcher has no project-owned application server. Each remote source has its own owner,
validation policy, and failure path. Keep the channels separate when you add a message or update
surface.

## Launcher communication

Read-only channels feed the launcher. Each runs independently at launch, on its own precondition, with
no order between them. Announcements and Yostar notices can enqueue a popup; launcher updates use
status state and the themed Sparkle UI.

| Channel | Owner | User-visible result |
| ------- | ----- | ------------------- |
| Yostar game and config API (Global, Japan, Korea) | `LauncherAPI` | Readiness, artwork, region notice, or an actionable launcher error |
| Gryphline (Taiwan) and Hypergryph (China) metadata and payload APIs | `LauncherAPI` | Readiness, artwork, or an actionable launcher error |
| Repository announcements | `LauncherAnnouncementService` | Once-only Markdown popup with an optional HTTPS action |
| Sparkle appcast | `LauncherUpdaterController` | Update status, then Sparkle's themed update UI |
| Repository wallpaper tags | `PresetCatalogService` | Gallery search tags over the bundled manifest |

- **Sparkle appcast:** `SUFeedURL` is served by GitHub Pages. The launcher checks it silently when
  automatic checks are on, and before onboarding. Sparkle validates the feed and handles download,
  signature verification, replacement, and relaunch; `LauncherUpdateUserDriver` supplies the themed
  UI.
- **Update gate:** `LauncherUpdaterController` rejects checks while the lifecycle is installing,
  migrating, launching, or running the game. It postpones a pending relaunch until idle. A stale
  activity lease cannot change this gate. See
  [Activity leases](launch-and-process-lifecycle.md#activity-leases).
- **Announcements:** `checkAnnouncements()` reads the GitHub Contents API in raw form when
  announcements are on. [Announcement feed](#announcement-feed) owns the feed rules.
- **Wallpaper tags:** The Artwork gallery fetches the manifest once per launch and applies cached tags
  before the network answers. [Wallpaper tagging](../wallpaper-tagging.md) owns the manifest rules.
- **Preset sources:** `PresetRemoteSources` names every community mirror and the Fankit gallery API. A
  failed fetch keeps the cached data.
- **Yostar branding response:** It rides on the `api.branding(region:)` call that `refresh()` already
  makes for hero artwork. When `noticePopOpen` is true and `noticeContent` differs from the last
  notice shown, the launcher converts the HTML to native text and queues it. The guard is in memory
  only, so an active notice reappears each launch.

[`LauncherCommunicationController`](../../../Sources/ArknightsLauncherUI/Updates/LauncherCommunicationController.swift)
owns one popup queue for announcements and notices:

- If nothing shows, the popup shows now. Otherwise it joins `pendingPopups`.
- The queue drops a duplicate ID of the shown or a queued popup.
- `dismissPopup` records an announcement as seen and promotes the next popup. Announcements keep a
  bounded set of seen IDs; Yostar notices keep nothing beyond the session, so only the upstream content
  comparison catches a repeat.

## Announcement feed

The launcher fetches [`announcements.json`](../../../announcements.json) from `main` at startup and
when the user enables the setting.

Use announcements for short, time-sensitive messages. They do not replace the changelog or
troubleshooting guides. Keep the body useful without the action link.

An entry is eligible only when it is enabled, unseen, inside its date window, and compatible with the
running version. The launcher shows at most one new entry per check. Run `just announcement set` to
insert or replace an entry at the top, so the message that must win goes first. An entry counts as
seen when the user dismisses it, and a text change does not show it again; use a new `id` for a
follow-up. `just announcement remove ID` hides an entry from installations that have not fetched it.

#### Previewing a popup

1. Run the isolated debug simulator with `just preview`.
2. Open Settings → Developer.
3. Under **HUD and popups**, set **Popup** to **Custom Markdown** and type the message.
4. Press **Show Popup** to see it in the real popup modal.

#### Publishing

Prepare an entry with `just announcement set ID "Title" body.md`, then add the optional action and
version or date flags described by `scripts/manage_announcements.py --help`. The command validates the
entry, writes camel-case JSON, and uses `null` for unused optional values.

Review `announcements.json`, run `just check`, and commit it to `main`. Publishing needs repository
write access. GitHub can briefly cache the response, so changes may not reach every client at once.

#### Feed schema and eligibility

[`manage_announcements.py`](../../../scripts/manage_announcements.py) enforces the field rules, and
[`LauncherAnnouncement`](../../../Sources/ArknightsLauncherUI/Updates/LauncherAnnouncementService.swift)
repeats the safety checks before display. The feed needs `schemaVersion: 1` and at most 20 entries, and
the launcher rejects a feed over 128 KiB. A failed fetch logs and never blocks installation or launch.

#### Popup Markdown

The popup uses the launcher's native Markdown parser, not the website renderer. It supports headings,
paragraphs, bullet items, tables, fenced code, dividers, inline emphasis, and the five GitHub alert
markers, and ignores frontmatter. Advanced Markdown can appear as plain text; verify content in the
real popup.

> [!WARNING]
> Remote Markdown renders as text and formatting only. It cannot execute HTML, JavaScript, shell
> commands, or native code.

## Refresh concurrency

`LauncherRefreshController` starts the game configuration and branding requests for the current server
independently. Each refresh receives a UUID generation.

- Cancelling a refresh invalidates its generation before a later task can publish.
- The controller accepts branding assets only when the refresh ID and active server both still match.
  A slow response from a previous server cannot replace current artwork, notices, or readiness.
- A late official image never replaces user-selected artwork. The controller captures a custom-artwork
  generation at refresh start and checks it again before it applies the asset.

> [!IMPORTANT]
> Every asynchronous remote result needs an ownership check before it mutates observable state.
> Cancellation alone is not enough: a request can complete between cancellation and its callback.

## Boundaries

- Game files come from first-party HTTPS endpoints. No release includes them.
- Manifest paths cannot escape the selected game directory. See
  [Installation architecture](installation.md#manifest-and-path-safety).
- The launcher never handles credentials or intercepts Vuplex pages. Remote action links must use HTTPS.
- [`runtime.json`](../../../scripts/config/runtime.json) pins the runtime lanes, versions, and source revisions.

> [!WARNING]
> A popup or notice is not an authorization boundary. Keep remote content out of process execution,
> filesystem paths, and credentials. If a new feed needs more than text and an HTTPS action, define and
> review a separate contract. Do not expand the existing parser implicitly.

## Failure policy

Remote requests fail closed for the feature they serve:

- Branding request fails: cached or custom artwork and the last known state stay. An installed game
  stays available.
- Game configuration request fails: actionable when no game is installed. Logged and tolerated when an
  installed game has enough state.
- Announcements feed is unavailable: no popup, and launch is not blocked.
- Sparkle check fails: the launcher records the failure. The running launcher and the game continue.

Never make an optional message or metadata source a lifecycle dependency without updating the state
model and recovery contract.

## Privacy and support boundary

The launcher collects no project telemetry. The website privacy page lists the hosts it contacts. The
embedded browser stays an official game helper, and the compatibility components never inspect login,
payment, or page contents.

Route account, payment, and service issues to the publisher's official support. See the
[publisher support routing table](../../help/ak/README.md#publisher-support-routing). Route launcher,
runtime, and packaging issues to the repository issue form. Before you share a log, remove account
identifiers and local paths.
