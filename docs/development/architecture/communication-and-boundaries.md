---
title: Communication and boundaries
description: Document launcher update, announcement, notice, service, and support boundaries
order: 40
---

# Communication and boundaries

The launcher has no project-owned application server. Each remote source has its own owner, validation policy, and failure path, and runs independently at launch. Keep the channels separate when you add a message or update surface.

```mermaid
flowchart LR
	Publishers[Yostar, Gryphline, Hypergryph APIs] --> LauncherAPI
	LauncherAPI --> LauncherRefreshController
	Repo[announcements.json on main] --> LauncherAnnouncementService
	Tags[WallpaperTags.json on main] --> PresetCatalogService
	Feed[Sparkle appcast on Pages] --> LauncherUpdaterController
	LauncherAnnouncementService --> LauncherCommunicationController
	LauncherRefreshController -->|notice| LauncherCommunicationController
```

- `LauncherUpdaterController` rejects checks while the lifecycle is installing, migrating, launching, or running the game, and postpones a pending relaunch until idle. A stale activity lease cannot change this gate.
- Yostar notices show when `noticePopOpen` is true and `noticeContent` differs from the last notice shown. That guard is in memory only, so an active notice reappears each launch.
- `LauncherCommunicationController` drops a duplicate popup ID. A dismissed announcement joins a bounded seen set.
- Wallpaper tags apply from cache before the network answers. See [Wallpaper tag feed](#wallpaper-tag-feed).

## Announcement feed

The launcher fetches [`announcements.json`](../../../announcements.json) from `main` at startup and when the user enables the setting. Use announcements for short, time-sensitive messages. They do not replace the changelog or troubleshooting guides, and the body must stay useful without the action link.

- An entry shows only when it is enabled, unseen, inside its date window, and compatible with the running version. The launcher shows at most one new entry per check.
- An entry counts as seen when the user dismisses it. A text change does not show it again, so use a new `id` for a follow-up.
- Run `just announcement set ID "Title" body.md` to insert an entry at the top, and `just announcement remove ID` to hide one. `scripts/manage_announcements.py --help` lists the other flags.
- To preview, run `just preview`, open **Settings**, choose **Developer**, and set **Announcement popup**. It shows one fixed sample, not your Markdown.
- The action link is an `https` URL or an in-app link. An in-app link closes the popup and opens a place in the launcher. Use exactly `arknights-client://settings/<page>`. The page is one of `game`, `installation`, `runtime`, `storage`, `playtime`, `general`, `appearance`, `integration`, `updates`, `help`, or `about`. Any other form, or an unknown page, hides the entry. The system does not route this scheme to the launcher.
- Review the file, run `just check`, and commit it to `main`. GitHub can briefly cache the response.
- `manage_announcements.py` enforces the field rules, and `LauncherAnnouncement` repeats the safety checks before display. A failed fetch logs and never blocks installation or launch.

The popup uses Foundation's Markdown parser, not the website renderer. A single line break stays a line break, raw HTML appears as plain text, and an image shows only its alternative text.

> [!WARNING]
> Remote Markdown renders as text and formatting only. It cannot execute HTML, JavaScript, shell commands, or native code. A popup or notice is not an authorization boundary. If a feed needs more than text and an HTTPS action, define and review a separate contract.

## Wallpaper tag feed

The Artwork gallery searches official titles and the curated tags in [`WallpaperTags.json`](../../../Sources/ArknightsCore/Resources/WallpaperTags.json). Released launchers fetch this file from `main` at this path, so keep it there. Changing its shape needs a schema-version bump and a matching decoder change.

The **Scan for untagged wallpapers** workflow (`wallpaper-tag-scan.yml`) runs monthly. It compares the Global Fankit gallery with the manifest. For new wallpapers, it opens one issue and one pull request on a `chore/wallpaper-tags-*` branch. The pull request adds an empty `global-<id>` entry for each one.

- Fill in each entry on the branch from the preview in the pull request, then merge. A merged entry counts as tagged, so later scans skip it, even when its list is empty.
- After the merge, launchers download the manifest when the gallery next opens, so no launcher release is needed. The bundled copy is the offline fallback.
- `uv run --locked scripts/scan_untagged_wallpapers.py` lists untagged wallpapers and writes nothing. `--publish` files the issue and pull request.
- Setup: an administrator allows Actions to create pull requests. A pull request from the default `GITHUB_TOKEN` starts no workflows, so the scan dispatches CI on the branch itself.

## Refresh concurrency

`LauncherRefreshController` starts the game configuration and branding requests for the current server independently, each with a UUID generation. It accepts branding only when the refresh ID and active server still match, so a slow response from a previous server cannot replace current artwork, notices, or readiness. A late official image never replaces user-selected artwork.

`OfficialLogoStore` loads the server logo on its own, because its address needs no branding response. It retries a failed request a few times, and drops results for a server that is no longer selected.

> [!IMPORTANT]
> Every asynchronous remote result needs an ownership check before it mutates observable state. Cancellation alone is not enough: a request can complete between cancellation and its callback.

## Boundaries

- Game files come from first-party HTTPS endpoints, and manifest paths cannot escape the game directory. See [Installation architecture](installation.md#manifest-and-path-safety).
- `DownloadHTTPPolicy` owns the allowed download hosts: HTTPS, no credentials, no explicit port. Every redirect passes the same check.
- The launcher never handles credentials or intercepts Vuplex pages. Remote action links must use HTTPS.

## Failure policy

Remote requests fail closed for the feature they serve. A failed branding request keeps cached or custom artwork. A failed game configuration request is actionable only when no game is installed. A failed announcements feed or Sparkle check never blocks launch.

Never make an optional message or metadata source a lifecycle dependency without updating the state model and recovery contract.

## Privacy and support boundary

The launcher collects no project telemetry. The website privacy page lists the hosts it contacts. The compatibility components never inspect login, payment, or page contents.

Route account, payment, and service issues to the publisher's official support (see the [publisher support routing table](../../help/ak/README.md#publisher-support-routing)), and launcher, runtime, and packaging issues to the repository issue form.
