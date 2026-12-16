#!/usr/bin/env -S uv run --locked --no-dev
# SPDX-License-Identifier: MPL-2.0

"""Find official wallpapers missing from WallpaperTags.json, suggest tags via Gemini,
and open one issue and one pull request for the run.
"""

from __future__ import annotations

import base64
import json
import os
import re
import uuid
from collections.abc import Iterable, Mapping, Sequence
from datetime import UTC, datetime
from pathlib import Path
from typing import Annotated, Literal

import typer
from lib.common import fail, output, require_command, run, run_main
from lib.console import (
    info,
    kv_table,
    make_app,
    make_table,
    section,
    stdout,
    success,
    warning,
)
from lib.http import Response, fetch
from lib.project_config import load_project_configuration
from pydantic import BaseModel, ConfigDict, Field, ValidationError
from rich.text import Text

GALLERY_API_URL = "https://www.arknights.global/api/resource/gallery/list"
CHARACTER_TABLE_URL = (
    "https://raw.githubusercontent.com/Kengxxiao/ArknightsGameData_YoStar/"
    "main/en_US/gamedata/excel/character_table.json"
)
GEMINI_MODEL = "gemini-3.5-flash"
GEMINI_ENDPOINT = f"https://generativelanguage.googleapis.com/v1beta/models/{GEMINI_MODEL}:generateContent"
GEMINI_KEY_ENVIRONMENT = "GEMINI_API_KEY"
USER_AGENT = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)"
PAGE_SIZE = 50
MAX_PAGES = 10
MAX_LINE_WIDTH = 120
PREVIEW_WIDTH = 240
SUGGESTION_SCHEMA_VERSION = 1

RESOURCE_SUBDIRECTORY = Path("Resources")
MANIFEST_NAME = "WallpaperTags.json"
AUTOMATED_LABEL = "automated"
AUTOMATED_LABEL_COLOR = "B60205"
AUTOMATED_LABEL_DESCRIPTION = "Created by repository automation"
TAGGING_LABEL = "wallpaper-tagging"
TAGGING_LABEL_COLOR = "d4c5f9"
TAGGING_LABEL_DESCRIPTION = "Needs curated search tags (see docs/development/architecture/communication-and-boundaries.md)"
WALLPAPER_ID_MARKER = re.compile(r"<!--\s*wallpaper-id:\s*(\S+?)\s*-->")
JSON_ARRAY_START = re.compile(r"\[")
BASE_BRANCH = "main"
BRANCH_PREFIX = "chore/wallpaper-tags-"
KNOWN_TAG_LEGEND = (
    "Known tags exist in the manifest or the Global operator list. "
    "Verify new tags before merging."
)


class TaggingError(Exception):
    """One wallpaper could not be tagged. The run continues without it."""


class GalleryWallpaper(BaseModel):
    model_config = ConfigDict(frozen=True)
    id: str
    title: str
    image_url: str
    small_image_url: str | None = None


class SuggestedTag(BaseModel):
    model_config = ConfigDict(frozen=True)
    name: str
    known: bool


class WallpaperSuggestion(BaseModel):
    model_config = ConfigDict(frozen=True)
    tags: tuple[SuggestedTag, ...] = ()
    error: str | None = None


class SuggestionDocument(BaseModel):
    model_config = ConfigDict(frozen=True, populate_by_name=True)
    schema_version: Literal[1] = Field(default=1, alias="schemaVersion")
    wallpapers: list[GalleryWallpaper]
    suggestions: dict[str, WallpaperSuggestion]


# ---------------------------------------------------------------------------
# Gallery & operator catalog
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
                    small_image_url=parse_image_field(row.get("smallImage"))
                    or image_url,
                )
            )
        if len(rows) < PAGE_SIZE:
            break
    return wallpapers


def normalize_tags(values: Iterable[str]) -> list[str]:
    return list(dict.fromkeys(tag for v in values if (tag := v.strip().lower())))


def parse_tag_array(text: str) -> list[str] | None:
    """Return the first JSON array of strings in `text`, skipping citation brackets."""
    decoder = json.JSONDecoder()
    for match in JSON_ARRAY_START.finditer(text):
        try:
            value, _ = decoder.raw_decode(text, match.start())
        except json.JSONDecodeError:
            continue
        if isinstance(value, list) and all(isinstance(item, str) for item in value):
            return normalize_tags(value)
    return None


def operator_names_from_table(raw: bytes) -> set[str]:
    table = json.loads(raw)
    if not isinstance(table, dict):
        raise TypeError("character table must be a JSON object")
    return {
        entry["name"].strip().lower()
        for key, entry in table.items()
        if key.startswith("char_")
        and isinstance(entry, dict)
        and isinstance(entry.get("name"), str)
        and entry["name"].strip()
    }


def download(url: str) -> Response:
    return fetch(
        url,
        user_agent=USER_AGENT,
        timeout=30,
        max_bytes=20 * 1024 * 1024,
    )


def fetch_operator_names() -> frozenset[str]:
    try:
        return frozenset(operator_names_from_table(download(CHARACTER_TABLE_URL).body))
    except (OSError, ValueError, TypeError) as error:
        warning(
            f"Could not load operator names; labelling uses manifest tags only: {error}"
        )
        return frozenset()


def known_tag_names(
    manifest_tags: Iterable[str], operator_names: Iterable[str]
) -> frozenset[str]:
    return frozenset(normalize_tags([*manifest_tags, *operator_names]))


# ---------------------------------------------------------------------------
# Gemini tagger
# ---------------------------------------------------------------------------


def build_prompt(title: str, vocabulary: Sequence[str]) -> str:
    known_tags = ", ".join(vocabulary) if vocabulary else "(none)"
    return (
        "This image is an official wallpaper from the Arknights Global Fankit "
        f'gallery. Its official title is "{title}".\n\n'
        "Identify the Arknights content in the image: operators, factions, events, "
        "collaborations, and occasions such as anniversaries. Use the title and "
        "Google Search to confirm names.\n\n"
        "Write each tag in lowercase English. Use the Global English name for "
        "operators.\n"
        f"Reuse a tag from this list when it names the same thing: {known_tags}\n\n"
        "Omit anything you are not sure about. If you are not sure about anything, "
        "return an empty array.\n\n"
        'Reply with ONLY a JSON array of strings, for example ["amiya", "closer"]. '
        "Do not add any other text."
    )


def build_gemini_payload(image: bytes, mime_type: str, prompt: str) -> bytes:
    body = {
        "contents": [
            {
                "role": "user",
                "parts": [
                    {
                        "inline_data": {
                            "mime_type": mime_type,
                            "data": base64.b64encode(image).decode("ascii"),
                        }
                    },
                    {"text": prompt},
                ],
            }
        ],
        "tools": [{"google_search": {}}],
    }
    return json.dumps(body).encode("utf-8")


def generate_content(api_key: str, payload: bytes) -> object:
    """POST to Gemini with the API key sent only in the `x-goog-api-key` header."""
    response = fetch(
        GEMINI_ENDPOINT,
        user_agent=USER_AGENT,
        timeout=120,
        max_bytes=1024 * 1024,
        headers={
            "Content-Type": "application/json",
            "x-goog-api-key": api_key,
        },
        data=payload,
        method="POST",
    )
    return json.loads(response.body)


def suggest_one(
    wallpaper: GalleryWallpaper,
    *,
    api_key: str,
    vocabulary: Sequence[str],
    known_names: frozenset[str],
) -> WallpaperSuggestion:
    try:
        response = download(wallpaper.image_url)
        mime_type = (
            response.content_type
            if response.content_type.startswith("image/")
            else "image/jpeg"
        )
        payload = build_gemini_payload(
            response.body, mime_type, build_prompt(wallpaper.title, vocabulary)
        )
        result = generate_content(api_key, payload)
        try:
            parts = result["candidates"][0]["content"]["parts"]  # type: ignore[index]
            text = "".join(part.get("text", "") for part in parts)
        except (KeyError, IndexError, TypeError, AttributeError) as error:
            raise TaggingError("response has an unexpected shape") from error
        names = parse_tag_array(text)
        if names is None:
            raise TaggingError("response has no JSON array of tags")
    except (OSError, ValueError, TaggingError) as error:
        warning(f"Could not tag {wallpaper.id}: {error}")
        return WallpaperSuggestion(tags=(), error=str(error))
    return WallpaperSuggestion(
        tags=tuple(SuggestedTag(name=n, known=n in known_names) for n in names)
    )


def suggest_tags(
    wallpapers: Sequence[GalleryWallpaper],
    vocabulary: Sequence[str],
    api_key: str,
) -> dict[str, WallpaperSuggestion]:
    if not api_key:
        return {}
    known = known_tag_names(vocabulary, fetch_operator_names())
    return {
        w.id: suggest_one(w, api_key=api_key, vocabulary=vocabulary, known_names=known)
        for w in wallpapers
    }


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


def manifest_vocabulary(
    manifest: Mapping[str, list[str]], excluded: Iterable[str] = ()
) -> list[str]:
    skipped = set(excluded)
    return sorted(
        {tag for key, tags in manifest.items() if key not in skipped for tag in tags}
    )


# ---------------------------------------------------------------------------
# GitHub issue / PR workflow
# ---------------------------------------------------------------------------


def _table_text(text: str) -> str:
    return text.replace("|", "\\|")


def _tag_cell(names: Sequence[str]) -> str:
    return ", ".join(f"`{_table_text(name)}`" for name in names) if names else "-"


def pull_request_body(
    issue_reference: str,
    wallpapers: Sequence[GalleryWallpaper],
    suggestions: Mapping[str, WallpaperSuggestion],
    manual: Sequence[GalleryWallpaper],
) -> str:
    rows = [
        f"| `{w.id}` | {_table_text(w.title)} "
        f'| <img src="{w.image_url}" width="{PREVIEW_WIDTH}"> '
        f"| {_tag_cell([t.name for t in suggestions[w.id].tags if t.known])} "
        f"| {_tag_cell([t.name for t in suggestions[w.id].tags if not t.known])} |"
        for w in wallpapers
    ]
    lines = [
        f"Closes {issue_reference}",
        "",
        (
            f"Adds suggested search tags for {len(wallpapers)} new wallpapers. "
            "Check each tag against its preview before you merge."
        ),
        "",
        KNOWN_TAG_LEGEND,
        "",
        "| ID | Title | Preview | Known tags | New tags (verify) |",
        "|---|---|---|---|---|",
        *rows,
    ]
    if manual:
        lines += [
            "",
            "## Needs manual tags",
            "",
            "These wallpapers got no suggested tags. They stay out of this pull request.",
            "",
            *(f"- `{w.id}` {_table_text(w.title)}" for w in manual),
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
        "If the run opened a pull request, merging it closes this issue. "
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


def _api_key() -> str:
    return os.environ.get(GEMINI_KEY_ENVIRONMENT, "").strip()


def tag_only(output_path: Path) -> None:
    info("Fetching the official Fankit gallery…")
    wallpapers = fetch_gallery_wallpapers()
    manifest = read_manifest(manifest_location())
    untagged = [w for w in wallpapers if w.id not in manifest]
    suggestions: dict[str, WallpaperSuggestion] = {}
    if not untagged:
        success(f"All {len(wallpapers)} wallpapers are tagged.")
    else:
        info(f"Found {len(untagged)} untagged wallpaper(s) out of {len(wallpapers)}.")
        api_key = _api_key()
        if not api_key:
            warning(f"{GEMINI_KEY_ENVIRONMENT} is not set; no tags are suggested.")
        suggestions = suggest_tags(untagged, manifest_vocabulary(manifest), api_key)
    doc = SuggestionDocument(
        wallpapers=untagged,
        suggestions={
            w.id: suggestions.get(w.id, WallpaperSuggestion()) for w in untagged
        },
    )
    output_path.write_text(
        doc.model_dump_json(by_alias=True, indent=2) + "\n", encoding="utf-8"
    )
    success(f"Wrote tag suggestions to {output_path}.")


def publish(path: Path) -> None:
    require_command("gh")
    require_command("git")
    try:
        doc = SuggestionDocument.model_validate_json(path.read_text(encoding="utf-8"))
    except (OSError, ValidationError) as error:
        fail(f"invalid suggestion document {path}: {error}")
    manifest_path = manifest_location()
    manifest = read_manifest(manifest_path)
    filed = _already_filed_ids()
    untagged = [w for w in doc.wallpapers if w.id not in manifest and w.id not in filed]
    if not untagged:
        success("All scanned wallpapers are tagged or already filed.")
        return

    info(f"Publishing {len(untagged)} new wallpaper(s).")
    tagged = [
        w for w in untagged if doc.suggestions.get(w.id) and doc.suggestions[w.id].tags
    ]
    tagged_ids = {w.id for w in tagged}
    manual = [w for w in untagged if w.id not in tagged_ids]
    today = datetime.now(UTC).date().isoformat()
    _ensure_labels_exist()
    issue_number = _file_issue(untagged, today)
    success(f"Filed issue #{issue_number} for {len(untagged)} new wallpapers.")
    if not tagged:
        warning("No wallpaper got tags; add them by hand. No pull request opened.")
        return

    branch = f"{BRANCH_PREFIX}{today}-{uuid.uuid4().hex[:8]}"
    additions = {w.id: [t.name for t in doc.suggestions[w.id].tags] for w in tagged}
    run(["git", "switch", "-c", branch])
    manifest_path.write_text(
        render_manifest(merge_entries(manifest, additions)), encoding="utf-8"
    )
    run(["git", "add", str(manifest_path)])
    run(["git", "commit", "-m", f"chore: tag {len(tagged)} new wallpapers"])
    run(["git", "push", "--set-upstream", "origin", branch])
    run(
        [
            "gh",
            "pr",
            "create",
            "--base",
            BASE_BRANCH,
            "--head",
            branch,
            "--title",
            f"[Wallpaper Tagging] Tag {len(tagged)} new wallpapers ({today})",
            "--body",
            pull_request_body(f"#{issue_number}", tagged, doc.suggestions, manual),
            "--label",
            AUTOMATED_LABEL,
            "--label",
            TAGGING_LABEL,
        ]
    )
    run(["gh", "workflow", "run", "ci.yml", "--ref", branch])
    success(f"Opened a pull request with tags for {len(tagged)} wallpapers.")


def evaluate(count: int) -> None:
    api_key = _api_key()
    if not api_key:
        fail(f"{GEMINI_KEY_ENVIRONMENT} must be set to evaluate tag suggestions")
    manifest = read_manifest(manifest_location())
    tagged = [w for w in fetch_gallery_wallpapers() if w.id in manifest]
    candidates = sorted(tagged, key=lambda w: entry_order(w.id), reverse=True)[:count]
    if not candidates:
        fail("no gallery wallpaper is both tagged and in the manifest")

    vocabulary = manifest_vocabulary(manifest, excluded=[w.id for w in candidates])
    suggestions = suggest_tags(candidates, vocabulary, api_key)
    table = make_table(
        ("ID", "left"),
        ("Title", "left"),
        ("Expected", "left"),
        ("Suggested", "left"),
    )
    matched = suggested_total = expected_total = 0
    for w in candidates:
        expected = set(manifest[w.id])
        suggestion = suggestions[w.id]
        suggested = {t.name for t in suggestion.tags}
        matched += len(expected & suggested)
        suggested_total += len(suggested)
        expected_total += len(expected)
        suffix = f" (error: {suggestion.error})" if suggestion.error else ""
        table.add_row(
            w.id,
            w.title,
            ", ".join(sorted(expected)) or "-",
            (", ".join(sorted(suggested)) or "-") + suffix,
        )
    precision = matched / suggested_total if suggested_total else 0.0
    recall = matched / expected_total if expected_total else 0.0
    stdout.print(section("Wallpaper tagging evaluation"))
    stdout.print(table)
    stdout.print(
        kv_table(
            [
                ("Precision", f"{precision:.2f}"),
                ("Recall", f"{recall:.2f}"),
                ("Wallpapers", str(len(candidates))),
            ]
        )
    )


app = make_app(__doc__)


@app.command()
def main(
    dry_run: Annotated[
        bool,
        typer.Option(
            "--dry-run",
            help="Suggest tags and print the pull request body without any write.",
        ),
    ] = False,
    evaluate_count: Annotated[
        int | None,
        typer.Option(
            "--evaluate",
            metavar="N",
            help="Score suggestions against N already-tagged wallpapers; writes nothing.",
        ),
    ] = None,
    tag_only_path: Annotated[
        Path | None,
        typer.Option(
            "--tag-only",
            metavar="PATH",
            help="Write tag suggestions for a later --publish run; no repository writes.",
        ),
    ] = None,
    publish_path: Annotated[
        Path | None,
        typer.Option(
            "--publish",
            metavar="PATH",
            help="File the issue and pull request from a --tag-only result.",
        ),
    ] = None,
) -> None:
    chosen = sum(
        bool(mode)
        for mode in (
            dry_run,
            evaluate_count is not None,
            tag_only_path is not None,
            publish_path is not None,
        )
    )
    if chosen != 1:
        fail("choose exactly one of --dry-run, --evaluate, --tag-only, or --publish")
    if evaluate_count is not None:
        if evaluate_count < 1:
            fail("--evaluate needs a positive count")
        evaluate(evaluate_count)
        return
    if tag_only_path is not None:
        tag_only(tag_only_path)
        return
    if publish_path is not None:
        publish(publish_path)
        return

    info("Fetching the official Fankit gallery…")
    wallpapers = fetch_gallery_wallpapers()
    manifest = read_manifest(manifest_location())
    untagged = [w for w in wallpapers if w.id not in manifest]
    if not untagged:
        success(f"All {len(wallpapers)} wallpapers are tagged.")
        return
    info(f"Found {len(untagged)} untagged wallpaper(s) out of {len(wallpapers)}.")
    api_key = _api_key()
    if not api_key:
        warning(f"{GEMINI_KEY_ENVIRONMENT} is not set; no tags are suggested.")
    suggestions = suggest_tags(untagged, manifest_vocabulary(manifest), api_key)
    tagged = [w for w in untagged if suggestions.get(w.id) and suggestions[w.id].tags]
    if not tagged:
        info("No wallpaper got tags; no pull request would be opened.")
        return
    tagged_ids = {w.id for w in tagged}
    manual = [w for w in untagged if w.id not in tagged_ids]
    stdout.print(Text(pull_request_body("#<issue>", tagged, suggestions, manual)))


if __name__ == "__main__":
    run_main(app)
