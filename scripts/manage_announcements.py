#!/usr/bin/env -S uv run --locked --no-dev
# SPDX-License-Identifier: MPL-2.0

"""Prepare the repository-hosted launcher announcement feed."""

import json
import re
from datetime import datetime
from pathlib import Path
from typing import Annotated
from urllib.parse import urlparse

import typer
from lib.common import PROJECT_DIR, VERSION_PATTERN, fail, require_file, run_main
from lib.console import make_app, success

FEED_PATH = PROJECT_DIR / "announcements.json"
# Mirrors `LauncherLink.settingsPages` in the launcher; change both together.
SETTINGS_PAGES = frozenset(
    {
        "game",
        "installation",
        "storage",
        "playtime",
        "runtime",
        "general",
        "appearance",
        "integration",
        "updates",
        "help",
        "about",
    }
)
# Mirrors the limit in `LauncherAnnouncementService`; a longer feed is rejected as a whole.
MAXIMUM_ANNOUNCEMENTS = 20
IN_APP_SCHEME = "arknights-client"
ID_PATTERN = re.compile(r"^[a-z0-9][a-z0-9._-]{0,79}$")


def load_feed() -> dict[str, object]:
    try:
        feed = json.loads(require_file(FEED_PATH).read_text(encoding="utf-8"))
    except (json.JSONDecodeError, OSError) as error:
        fail(f"could not read announcements.json: {error}")
    if feed.get("schemaVersion") != 1 or not isinstance(
        feed.get("announcements"), list
    ):
        fail(
            "announcements.json must use schemaVersion 1 and contain an announcements array"
        )
    return feed


def write_feed(feed: dict[str, object]) -> None:
    FEED_PATH.write_text(
        json.dumps(feed, ensure_ascii=False, indent="\t") + "\n", encoding="utf-8"
    )


def _validate_url(value: str) -> str | None:
    if not value:
        return None
    parsed = urlparse(value)
    if parsed.scheme == IN_APP_SCHEME:
        prefix = f"{IN_APP_SCHEME}://settings/"
        if not (
            value.startswith(prefix) and value.removeprefix(prefix) in SETTINGS_PAGES
        ):
            fail(
                f"in-app links must be exactly {prefix}<page> with a page from: "
                + ", ".join(sorted(SETTINGS_PAGES))
            )
        return value
    if parsed.scheme != "https" or not parsed.netloc:
        fail("announcement action URL must use HTTPS or an in-app link")
    return value


def _validate_version(value: str, *, flag: str) -> str | None:
    if not value:
        return None
    if not VERSION_PATTERN.fullmatch(value):
        fail(f"{flag} must use X.Y.Z with numeric components")
    return value


def _validate_timestamp(value: str, *, flag: str) -> tuple[str, datetime] | None:
    if not value:
        return None
    if not value.endswith("Z"):
        fail(f"{flag} must be an ISO-8601 UTC timestamp ending in Z")
    try:
        parsed = datetime.fromisoformat(value)
    except ValueError:
        fail(f"{flag} must be a valid ISO-8601 UTC timestamp")
    return value, parsed


app = make_app(__doc__, no_args_is_help=True)


@app.command("set")
def cmd_set(
    announcement_id: Annotated[str, typer.Argument(metavar="ID")],
    title: Annotated[str, typer.Argument()],
    body_file: Annotated[Path, typer.Argument()],
    action_title: Annotated[str, typer.Option("--action-title")] = "",
    action_url: Annotated[str, typer.Option("--action-url")] = "",
    min_version: Annotated[str, typer.Option("--min-version")] = "",
    max_version: Annotated[str, typer.Option("--max-version")] = "",
    starts_at: Annotated[str, typer.Option("--starts-at")] = "",
    ends_at: Annotated[str, typer.Option("--ends-at")] = "",
) -> None:
    """Add or replace an announcement."""
    if not ID_PATTERN.fullmatch(announcement_id):
        fail(
            "announcement id must use lowercase letters, numbers, dots, dashes, or underscores"
        )
    if not title.strip() or len(title) > 120:
        fail("announcement title must contain 1 to 120 characters")
    body = require_file(body_file.expanduser()).read_text(encoding="utf-8").strip()
    if not body or len(body) > 4_000:
        fail("announcement Markdown must contain 1 to 4000 characters")
    resolved_url = _validate_url(action_url)
    resolved_title = action_title.strip() or None
    if bool(resolved_title) != bool(resolved_url):
        fail("action title and action URL must either both be set or both be empty")
    minimum_version = _validate_version(min_version, flag="--min-version")
    maximum_version = _validate_version(max_version, flag="--max-version")
    start = _validate_timestamp(starts_at, flag="--starts-at")
    end = _validate_timestamp(ends_at, flag="--ends-at")
    if start and end and start[1] >= end[1]:
        fail("--starts-at must be earlier than --ends-at")

    announcement = {
        "id": announcement_id,
        "enabled": True,
        "title": title.strip(),
        "body": body,
        "actionTitle": resolved_title,
        "actionURL": resolved_url,
        "minimumVersion": minimum_version,
        "maximumVersion": maximum_version,
        "startsAt": start[0] if start else None,
        "endsAt": end[0] if end else None,
    }
    feed = load_feed()
    items = feed["announcements"]
    assert isinstance(items, list)
    items[:] = [
        item
        for item in items
        if not isinstance(item, dict) or item.get("id") != announcement_id
    ]
    items.insert(0, announcement)
    if len(items) > MAXIMUM_ANNOUNCEMENTS:
        fail(
            f"the feed holds at most {MAXIMUM_ANNOUNCEMENTS} announcements; remove one first"
        )
    write_feed(feed)
    success(
        f"Prepared announcement {announcement_id}; commit announcements.json to main to publish it"
    )


@app.command("remove")
def cmd_remove(
    announcement_id: Annotated[str, typer.Argument(metavar="ID")],
) -> None:
    """Remove an announcement by id."""
    feed = load_feed()
    items = feed["announcements"]
    assert isinstance(items, list)
    remaining = [
        item
        for item in items
        if not isinstance(item, dict) or item.get("id") != announcement_id
    ]
    if len(remaining) == len(items):
        fail(f"announcement not found: {announcement_id}")
    feed["announcements"] = remaining
    write_feed(feed)
    success(
        f"Removed announcement {announcement_id}; commit announcements.json to main to withdraw it"
    )


if __name__ == "__main__":
    run_main(app)
