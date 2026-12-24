#!/usr/bin/env -S uv run --locked --no-dev
# SPDX-License-Identifier: MPL-2.0

"""Find official wallpapers missing from WallpaperTags.json and open one issue and
one pull request that adds empty tag entries for a maintainer to fill in.
"""

from __future__ import annotations

import json
import re
import uuid
from collections.abc import Mapping, Sequence
from datetime import UTC, datetime
from pathlib import Path
from typing import Annotated

import typer
from lib.common import fail, output, require_command, run, run_main
from lib.console import info, make_app, stdout, success
from lib.http import fetch
from lib.project_config import load_project_configuration
from pydantic import BaseModel, ConfigDict
from rich.text import Text

GALLERY_API_URL = "https://www.arknights.global/api/resource/gallery/list"
USER_AGENT = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)"
PAGE_SIZE = 50
MAX_PAGES = 10
MAX_LINE_WIDTH = 120
PREVIEW_WIDTH = 240

RESOURCE_SUBDIRECTORY = Path("Resources")
MANIFEST_NAME = "WallpaperTags.json"
AUTOMATED_LABEL = "automated"
AUTOMATED_LABEL_COLOR = "B60205"
AUTOMATED_LABEL_DESCRIPTION = "Created by repository automation"
TAGGING_LABEL = "wallpaper-tagging"
TAGGING_LABEL_COLOR = "d4c5f9"
TAGGING_LABEL_DESCRIPTION = "Needs curated search tags (see docs/development/architecture/communication-and-boundaries.md)"
WALLPAPER_ID_MARKER = re.compile(r"<!--\s*wallpaper-id:\s*(\S+?)\s*-->")
BASE_BRANCH = "main"
BRANCH_PREFIX = "chore/wallpaper-tags-"


class GalleryWallpaper(BaseModel):
    model_config = ConfigDict(frozen=True)
    id: str
    title: str
    image_url: str


# ---------------------------------------------------------------------------
# Gallery
# ---------------------------------------------------------------------------


def parse_image_field(value: object) -> str | None:
    if isinstance(value, str) and value:
        return value
    if isinstance(value, list) and value and isinstance(value[0], str):
        return value[0]
    if isinstance(value, int):
        return str(value)
    return None


def fetch_gallery_wallpapers() -> list[GalleryWallpaper]:
    wallpapers: list[GalleryWallpaper] = []
    for page in range(1, MAX_PAGES + 1):
        response = fetch(
            f"{GALLERY_API_URL}?index={page}&size={PAGE_SIZE}",
            user_agent=USER_AGENT,
            timeout=30,
            max_bytes=4 * 1024 * 1024,
            headers={"Accept": "application/json"},
        )
        payload = json.loads(response.body)
        rows = (
            (payload.get("data") or {}).get("rows")
            or (payload.get("data") or {}).get("list")
            or []
        )
        if not rows:
            if page == 1:
                fail(f"the gallery returned no wallpapers: {GALLERY_API_URL}")
            break
        for row in rows:
            gallery_id = row.get("id")
            image_url = parse_image_field(row.get("image1")) or parse_image_field(
                row.get("smallImage")
            )
            if gallery_id is None or not image_url:
                continue
            wallpapers.append(
                GalleryWallpaper(
                    id=f"global-{gallery_id}",
                    title=(row.get("title") or "").strip() or f"Wallpaper {gallery_id}",
                    image_url=image_url,
                )
            )
        if len(rows) < PAGE_SIZE:
            break
    return wallpapers


# ---------------------------------------------------------------------------
# Manifest I/O & formatting
# ---------------------------------------------------------------------------


def entry_order(entry_id: str) -> tuple[str, int]:
    prefix, _, number = entry_id.rpartition("-")
    return (prefix, int(number))


def read_manifest(manifest_path: Path) -> dict[str, list[str]]:
    if not manifest_path.is_file():
        return {}
    try:
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as error:
        fail(f"could not read {manifest_path}: {error}")
    tags = manifest.get("tags")
    if not isinstance(tags, dict) or not all(
        isinstance(v, list) and all(isinstance(t, str) for t in v)
        for v in tags.values()
    ):
        fail(f"{manifest_path} must contain a 'tags' map of string lists")
    return tags


def merge_entries(
    tags: Mapping[str, list[str]], additions: Mapping[str, list[str]]
) -> dict[str, list[str]]:
    merged = {**tags, **additions}
    return {key: merged[key] for key in sorted(merged, key=entry_order)}


def render_manifest(tags: Mapping[str, list[str]]) -> str:
    entries = []
    for key, values in tags.items():
        flat = f"    {json.dumps(key)}: [{', '.join(json.dumps(t, ensure_ascii=False) for t in values)}]"
        if len(flat) + 1 <= MAX_LINE_WIDTH:
            entries.append(flat)
        else:
            items = ",\n".join(
                f"      {json.dumps(t, ensure_ascii=False)}" for t in values
            )
            entries.append(f"    {json.dumps(key)}: [\n{items}\n    ]")
    return f'{{\n  "schemaVersion": 1,\n  "tags": {{\n{",\n".join(entries)}\n  }}\n}}\n'


def manifest_location() -> Path:
    return (
        load_project_configuration().resource_target_directory
        / RESOURCE_SUBDIRECTORY
        / MANIFEST_NAME
    )


def find_untagged() -> tuple[Path, dict[str, list[str]], list[GalleryWallpaper]]:
    info("Fetching the official Fankit gallery…")
    wallpapers = fetch_gallery_wallpapers()
    manifest_path = manifest_location()
    manifest = read_manifest(manifest_path)
    untagged = [w for w in wallpapers if w.id not in manifest]
    if untagged:
        info(f"Found {len(untagged)} untagged wallpaper(s) out of {len(wallpapers)}.")
    else:
        success(f"All {len(wallpapers)} wallpapers are tagged.")
    return manifest_path, manifest, untagged


# ---------------------------------------------------------------------------
# GitHub issue / PR workflow
# ---------------------------------------------------------------------------


def _table_text(text: str) -> str:
    return text.replace("|", "\\|")


def pull_request_body(
    issue_reference: str | None, wallpapers: Sequence[GalleryWallpaper]
) -> str:
    rows = [
        f"| `{w.id}` | {_table_text(w.title)} "
        f'| <img src="{w.image_url}" width="{PREVIEW_WIDTH}"> |'
        for w in wallpapers
    ]
    lines = [
        *([f"Closes {issue_reference}", ""] if issue_reference else []),
        (
            f"Adds empty tag entries for {len(wallpapers)} new wallpapers. "
            "Fill in each entry from its preview on this branch before you merge. "
            "A merged entry counts as tagged, so later scans skip it."
        ),
        "",
        "| ID | Title | Preview |",
        "|---|---|---|",
        *rows,
    ]
    return "\n".join(lines) + "\n"


def _already_filed_ids() -> set[str]:
    raw = output(
        [
            "gh",
            "issue",
            "list",
            "--state",
            "open",
            "--label",
            TAGGING_LABEL,
            "--json",
            "body",
            "--limit",
            "500",
        ]
    )
    return {
        match
        for issue in json.loads(raw or "[]")
        for match in WALLPAPER_ID_MARKER.findall(issue.get("body") or "")
    }


def _ensure_labels_exist() -> None:
    existing = json.loads(
        output(["gh", "label", "list", "--json", "name", "--limit", "500"]) or "[]"
    )
    names = {label["name"] for label in existing}
    for name, color, description in (
        (AUTOMATED_LABEL, AUTOMATED_LABEL_COLOR, AUTOMATED_LABEL_DESCRIPTION),
        (TAGGING_LABEL, TAGGING_LABEL_COLOR, TAGGING_LABEL_DESCRIPTION),
    ):
        if name not in names:
            run(
                [
                    "gh",
                    "label",
                    "create",
                    name,
                    "--color",
                    color,
                    "--description",
                    description,
                ]
            )


def _file_issue(wallpapers: Sequence[GalleryWallpaper], today: str) -> int:
    entries = "\n".join(
        f"- <!-- wallpaper-id: {w.id} -->\n  **{w.title}** (`{w.id}`)\n\n  ![{w.title}]({w.image_url})"
        for w in wallpapers
    )
    body = (
        "## Automated wallpaper tagging\n\n"
        f"{len(wallpapers)} new wallpapers in the Global Fankit gallery need tags.\n\n"
        "Merging the linked pull request closes this issue. "
        "See `docs/development/architecture/communication-and-boundaries.md#wallpaper-tag-feed`.\n\n"
        f"{entries}\n"
    )
    url = output(
        [
            "gh",
            "issue",
            "create",
            "--title",
            f"[Wallpaper Tagging] {len(wallpapers)} new wallpapers ({today})",
            "--label",
            AUTOMATED_LABEL,
            "--label",
            TAGGING_LABEL,
            "--body",
            body,
        ]
    )
    match = re.search(r"/issues/(\d+)\s*$", url)
    if match is None:
        fail(f"could not read the issue number from: {url}")
    return int(match.group(1))


def publish() -> None:
    require_command("gh")
    require_command("git")
    manifest_path, manifest, untagged = find_untagged()
    filed = _already_filed_ids()
    untagged = [w for w in untagged if w.id not in filed]
    if not untagged:
        success("All scanned wallpapers are tagged or already filed.")
        return

    today = datetime.now(UTC).date().isoformat()
    _ensure_labels_exist()
    branch = f"{BRANCH_PREFIX}{today}-{uuid.uuid4().hex[:8]}"
    additions: dict[str, list[str]] = {w.id: [] for w in untagged}
    run(["git", "switch", "-c", branch])
    manifest_path.write_text(
        render_manifest(merge_entries(manifest, additions)), encoding="utf-8"
    )
    run(["git", "add", str(manifest_path)])
    run(["git", "commit", "-m", f"chore: add {len(untagged)} new wallpapers to tag"])
    run(["git", "push", "--set-upstream", "origin", branch])
    # File the issue last: an open issue makes later scans skip its wallpapers.
    pull_request = output(
        [
            "gh",
            "pr",
            "create",
            "--base",
            BASE_BRANCH,
            "--head",
            branch,
            "--title",
            f"[Wallpaper Tagging] Tag {len(untagged)} new wallpapers ({today})",
            "--body",
            pull_request_body(None, untagged),
            "--label",
            AUTOMATED_LABEL,
            "--label",
            TAGGING_LABEL,
        ]
    )
    success(f"Opened a pull request for {len(untagged)} wallpapers.")

    issue_number = _file_issue(untagged, today)
    success(f"Filed issue #{issue_number} for {len(untagged)} new wallpapers.")
    body = pull_request_body(f"#{issue_number}", untagged)
    run(["gh", "pr", "edit", pull_request, "--body", body])
    run(["gh", "workflow", "run", "ci.yml", "--ref", branch])


app = make_app(__doc__)


@app.command()
def main(
    publish_results: Annotated[
        bool,
        typer.Option(
            "--publish",
            help="Open the pull request and file the issue.",
        ),
    ] = False,
) -> None:
    if publish_results:
        publish()
        return
    _, _, untagged = find_untagged()
    if untagged:
        stdout.print(Text(pull_request_body("#<issue>", untagged)))


if __name__ == "__main__":
    run_main(app)
