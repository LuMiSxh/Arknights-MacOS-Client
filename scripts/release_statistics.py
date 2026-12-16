#!/usr/bin/env -S uv run --locked --no-dev
# SPDX-License-Identifier: MPL-2.0

"""Show app-delivery, runtime-lane, and GitHub traffic statistics."""

import json
import os
import sys
from dataclasses import dataclass
from datetime import UTC, datetime
from statistics import median
from typing import TYPE_CHECKING

from lib.common import ScriptError, fail, output, require_command, run_main
from lib.console import styled
from lib.project_config import (
    APPCAST_FEED_TAG,
    github_asset_stem,
    load_project_configuration,
    sparkle_archive_names,
)
from lib.runtime_update import REPOSITORY as RUNTIME_REPOSITORY

if TYPE_CHECKING:
    from lib.github_release import GitHubRelease

COLUMNS = ("Version", "DMG/manual", "Sparkle", "Total", "Recipe")
RUNTIME_COLUMNS = (
    "Runtime",
    "ARM64",
    "Full",
    "Delta",
    "x86_64",
    "Full",
    "Delta",
    "ARM64 %",
)
REFERRER_COLUMNS = ("Referrer", "Views", "Uniques")
MATURE_RELEASE_DAYS = 3.0
MATURE_SAMPLE_LIMIT = 4
RECENT_RUNTIME_LIMIT = 3
NON_UPDATING_BUFFER = 1.35

_ACCENT = "36;1"
_BOLD = "1"
_SUCCESS = "32;1"
_DIM = "90"
_WARNING = "33;1"


@dataclass(frozen=True)
class ReleaseWindow:
    version: str
    dmg: int
    sparkle: int
    prerelease: bool
    live_days: float | None

    @property
    def total(self) -> int:
        return self.dmg + self.sparkle


@dataclass(frozen=True)
class ActiveUserEstimate:
    low: int
    high: int
    median_sparkle: int
    median_total: int
    sample_versions: tuple[str, ...]


@dataclass(frozen=True)
class RuntimeReleaseStats:
    version: str
    arm64_full: int
    arm64_delta: int
    x86_full: int
    x86_delta: int

    @property
    def arm64_total(self) -> int:
        return self.arm64_full + self.arm64_delta

    @property
    def x86_total(self) -> int:
        return self.x86_full + self.x86_delta

    @property
    def total(self) -> int:
        return self.arm64_total + self.x86_total


@dataclass(frozen=True)
class TrafficViewsSummary:
    days: int
    views: int
    uniques: int
    avg_daily_uniques: float
    peak_daily_uniques: int


@dataclass(frozen=True)
class TrafficReferrer:
    name: str
    views: int
    uniques: int


def _stdout_color() -> bool:
    return sys.stdout.isatty() and os.environ.get("NO_COLOR") is None


def _stdout_unicode() -> bool:
    return "UTF" in (sys.stdout.encoding or "").upper()


def _section(title: str, *, color: bool, unicode: bool) -> str:
    arrow = "→" if unicode else "->"
    return (
        f"{styled(arrow, _ACCENT, enabled=color)} {styled(title, _BOLD, enabled=color)}"
    )


def _table(
    headers: tuple[str, ...],
    rows: list[tuple[str, ...]],
    *,
    right_align: set[int],
    footer: tuple[str, ...] | None = None,
    color: bool = False,
    unicode: bool = True,
    indent: str = "  ",
) -> list[str]:
    all_rows = [headers, *rows] + ([footer] if footer is not None else [])
    widths = [max(len(row[i]) for row in all_rows) for i in range(len(headers))]

    def format_row(row: tuple[str, ...], *, code: str | None = None) -> str:
        cells = [
            cell.rjust(widths[i]) if i in right_align else cell.ljust(widths[i])
            for i, cell in enumerate(row)
        ]
        line = "  ".join(cells)
        return indent + (styled(line, code, enabled=color) if code else line)

    rule_char = "─" if unicode else "-"
    rule = indent + styled(
        "  ".join(rule_char * width for width in widths), _DIM, enabled=color
    )
    lines = [format_row(headers, code=_DIM), rule]
    lines.extend(format_row(row) for row in rows)
    if footer is not None:
        lines.append(rule)
        lines.append(format_row(footer, code=_BOLD))
    return lines


def _parse_iso_timestamp(value: str | None) -> datetime | None:
    if not value:
        return None
    try:
        parsed = datetime.fromisoformat(value)
    except ValueError:
        return None
    return parsed if parsed.tzinfo is not None else parsed.replace(tzinfo=UTC)


def release_downloads(
    pages: list[list[GitHubRelease]], *, display_name: str
) -> list[tuple[str, int, int, int]]:
    """Return (version, DMG, Sparkle, recipe) downloads per published release."""
    stem = github_asset_stem(display_name).lower()
    rows = []
    for release in (item for page in pages for item in page):
        if release.get("draft") is True or release["tag_name"] == APPCAST_FEED_TAG:
            continue
        version = release["tag_name"].removeprefix("v")
        sparkle_names = sparkle_archive_names(stem, version)
        totals = [0, 0, 0]
        for asset in release["assets"]:
            name, count = asset["name"].lower(), asset["download_count"]
            if name == f"{stem}.dmg":
                totals[0] += count
            elif name in sparkle_names or (
                name.startswith(stem) and name.endswith(".delta")
            ):
                totals[1] += count
            elif "recipe" in name and name.endswith(".tar.gz"):
                totals[2] += count
        rows.append((version, *totals))
    return rows


def release_windows(
    pages: list[list[GitHubRelease]],
    *,
    display_name: str,
    now: datetime | None = None,
) -> list[ReleaseWindow]:
    """Return published releases paired with how many days each stayed latest."""
    stem = github_asset_stem(display_name).lower()
    published = [
        item
        for page in pages
        for item in page
        if item.get("draft") is not True and item["tag_name"] != APPCAST_FEED_TAG
    ]
    current_time = now or datetime.now(UTC)
    stable_dates: dict[int, datetime] = {}
    for index, release in enumerate(published):
        if release.get("prerelease") is True:
            continue
        timestamp = _parse_iso_timestamp(release.get("published_at"))
        if timestamp is not None:
            stable_dates[index] = timestamp

    windows: list[ReleaseWindow] = []
    newer_stable_timestamp: datetime | None = None
    for index, release in enumerate(published):
        version = release["tag_name"].removeprefix("v")
        sparkle_names = sparkle_archive_names(stem, version)
        dmg = 0
        sparkle = 0
        for asset in release["assets"]:
            name, count = asset["name"].lower(), asset["download_count"]
            if name == f"{stem}.dmg":
                dmg += count
            elif name in sparkle_names or (
                name.startswith(stem) and name.endswith(".delta")
            ):
                sparkle += count

        is_prerelease = release.get("prerelease") is True
        live_days: float | None = None
        if not is_prerelease and index in stable_dates:
            end_time = newer_stable_timestamp or current_time
            elapsed = (end_time - stable_dates[index]).total_seconds()
            live_days = max(0.0, elapsed / 86_400)
            newer_stable_timestamp = stable_dates[index]

        windows.append(
            ReleaseWindow(
                version=version,
                dmg=dmg,
                sparkle=sparkle,
                prerelease=is_prerelease,
                live_days=live_days,
            )
        )
    return windows


def estimate_active_users(windows: list[ReleaseWindow]) -> ActiveUserEstimate | None:
    """Estimate active updating users from recent mature stable release windows."""
    stable = [item for item in windows if not item.prerelease and item.sparkle > 0]
    mature = [
        item
        for item in stable
        if item.live_days is not None and item.live_days >= MATURE_RELEASE_DAYS
    ][:MATURE_SAMPLE_LIMIT]
    sample = mature or stable[:MATURE_SAMPLE_LIMIT]
    if not sample:
        return None
    median_sparkle = round(median(item.sparkle for item in sample))
    median_total = round(median(item.total for item in sample))
    latest_total = stable[0].total if stable else 0
    low = max(median_sparkle, min(latest_total, median_total))
    high = max(low, round(median_total * NON_UPDATING_BUFFER))
    return ActiveUserEstimate(
        low=low,
        high=high,
        median_sparkle=median_sparkle,
        median_total=median_total,
        sample_versions=tuple(item.version for item in sample),
    )


def runtime_downloads(pages: list[list[GitHubRelease]]) -> list[RuntimeReleaseStats]:
    """Return ARM64 and x86_64 full/delta downloads per published stable runtime."""
    rows: list[RuntimeReleaseStats] = []
    for release in (item for page in pages for item in page):
        if release.get("draft") is True or release.get("prerelease") is True:
            continue
        version = release["tag_name"].removeprefix("v")
        arm64_full = arm64_delta = x86_full = x86_delta = 0
        for asset in release["assets"]:
            name = asset["name"].lower()
            count = asset["download_count"]
            if "source" in name or name.endswith((".sha256", ".json", ".tsv", ".txt")):
                continue
            if name == "runtime-arm64.tar.xz" or (
                "arm64" in name and name.endswith(".tar.gz")
            ):
                arm64_full += count
            elif name.startswith("runtime-arm64-from-") and name.endswith(
                ".delta.tar.xz"
            ):
                arm64_delta += count
            elif name == "runtime-x86_64.tar.xz" or (
                "x86_64" in name and name.endswith(".tar.gz")
            ):
                x86_full += count
            elif name.startswith("runtime-x86_64-from-") and name.endswith(
                ".delta.tar.xz"
            ):
                x86_delta += count
        if arm64_full + arm64_delta + x86_full + x86_delta > 0:
            rows.append(
                RuntimeReleaseStats(
                    version=version,
                    arm64_full=arm64_full,
                    arm64_delta=arm64_delta,
                    x86_full=x86_full,
                    x86_delta=x86_delta,
                )
            )
    return rows


def render_overview(
    app_rows: list[tuple[str, int, int, int]],
    estimate: ActiveUserEstimate | None,
    runtime_rows: list[RuntimeReleaseStats] | None,
    views: TrafficViewsSummary | None,
    *,
    color: bool = False,
    unicode: bool = True,
) -> str:
    dot = " · " if unicode else " | "
    entries: list[tuple[str, str]] = []

    if estimate is not None:
        versions = ", ".join(estimate.sample_versions)
        headline = styled(
            f"~{estimate.low:,}-{estimate.high:,}", _SUCCESS, enabled=color
        )
        detail = styled(
            f"(median {estimate.median_sparkle:,} Sparkle, {estimate.median_total:,} total across {versions})",
            _DIM,
            enabled=color,
        )
        entries.append(("Active users (est.)", f"{headline}  {detail}"))

    if runtime_rows:
        recent = runtime_rows[:RECENT_RUNTIME_LIMIT]
        arm_total = sum(row.arm64_total for row in recent)
        x86_total = sum(row.x86_total for row in recent)
        total = arm_total + x86_total
        if total > 0:
            arm_pct = round(arm_total * 100 / total)
            x86_pct = 100 - arm_pct
            recent_versions = ", ".join(row.version for row in recent)
            lane_value = styled(f"ARM64 {arm_pct}%", _BOLD, enabled=color)
            detail = styled(f"[{recent_versions}]", _DIM, enabled=color)
            entries.append(
                (
                    "Runtime lane (recent)",
                    f"{lane_value} ({arm_total:,}){dot}x86_64 {x86_pct}% ({x86_total:,})  {detail}",
                )
            )

    if app_rows:
        dmg, sparkle, recipe = (sum(row[i] for row in app_rows) for i in (1, 2, 3))
        total_value = styled(f"{dmg + sparkle:,}", _BOLD, enabled=color)
        breakdown = styled(
            f"({dmg:,} DMG{dot}{sparkle:,} Sparkle{dot}{recipe:,} recipe)",
            _DIM,
            enabled=color,
        )
        entries.append(("Total app deliveries", f"{total_value}  {breakdown}"))

    if views is not None:
        uniques_value = styled(f"{views.uniques:,} uniques", _BOLD, enabled=color)
        detail = styled(
            f"(avg {views.avg_daily_uniques}/day{dot}peak {views.peak_daily_uniques:,}/day)",
            _DIM,
            enabled=color,
        )
        entries.append(
            (
                f"GitHub views ({views.days}d)",
                f"{views.views:,} views{dot}{uniques_value}  {detail}",
            )
        )

    if not entries:
        return ""

    label_width = max(len(label) for label, _ in entries)
    lines = [_section("Overview", color=color, unicode=unicode)]
    for label, value in entries:
        padded = styled(label.ljust(label_width), _DIM, enabled=color)
        lines.append(f"  {padded}  {value}")
    return "\n".join(lines)


def render_statistics(
    rows: list[tuple[str, int, int, int]],
    *,
    repository: str | None = None,
    color: bool = False,
    unicode: bool = True,
) -> str:
    if not rows:
        return "No published releases found."
    title = f"App releases ({repository})" if repository else "App releases"
    table_rows = [
        (version, f"{dmg:,}", f"{sparkle:,}", f"{dmg + sparkle:,}", f"{recipe:,}")
        for version, dmg, sparkle, recipe in rows
    ]
    dmg, sparkle, recipe = (sum(row[i] for row in rows) for i in (1, 2, 3))
    footer = ("Total", f"{dmg:,}", f"{sparkle:,}", f"{dmg + sparkle:,}", f"{recipe:,}")
    lines = [
        _section(title, color=color, unicode=unicode),
        *_table(
            COLUMNS,
            table_rows,
            right_align={1, 2, 3, 4},
            footer=footer,
            color=color,
            unicode=unicode,
        ),
    ]
    return "\n".join(lines)


def render_runtime_statistics(
    rows: list[RuntimeReleaseStats],
    *,
    repository: str = RUNTIME_REPOSITORY,
    color: bool = False,
    unicode: bool = True,
) -> str:
    if not rows:
        return "No published runtime releases found."
    table_rows: list[tuple[str, ...]] = []
    for row in rows:
        share = f"{round(row.arm64_total * 100 / row.total)}%" if row.total else "-"
        table_rows.append(
            (
                row.version,
                f"{row.arm64_total:,}",
                f"{row.arm64_full:,}",
                f"{row.arm64_delta:,}",
                f"{row.x86_total:,}",
                f"{row.x86_full:,}",
                f"{row.x86_delta:,}",
                share,
            )
        )
    arm_full = sum(row.arm64_full for row in rows)
    arm_delta = sum(row.arm64_delta for row in rows)
    x86_full = sum(row.x86_full for row in rows)
    x86_delta = sum(row.x86_delta for row in rows)
    arm_total = arm_full + arm_delta
    x86_total = x86_full + x86_delta
    grand = arm_total + x86_total
    total_share = f"{round(arm_total * 100 / grand)}%" if grand else "-"
    footer = (
        "Total",
        f"{arm_total:,}",
        f"{arm_full:,}",
        f"{arm_delta:,}",
        f"{x86_total:,}",
        f"{x86_full:,}",
        f"{x86_delta:,}",
        total_share,
    )
    lines = [
        _section(f"Runtime releases ({repository})", color=color, unicode=unicode),
        *_table(
            RUNTIME_COLUMNS,
            table_rows,
            right_align={1, 2, 3, 4, 5, 6, 7},
            footer=footer,
            color=color,
            unicode=unicode,
        ),
    ]
    return "\n".join(lines)


def fetch_traffic_views(repository: str) -> TrafficViewsSummary | None:
    try:
        data = json.loads(output(["gh", "api", f"repos/{repository}/traffic/views"]))
    except ScriptError, json.JSONDecodeError:
        return None
    daily = data.get("views") or []
    days = len(daily)
    daily_uniques = [entry.get("uniques", 0) for entry in daily]
    avg_uniques = round(sum(daily_uniques) / days, 1) if days else 0.0
    peak = max(daily_uniques, default=0)
    return TrafficViewsSummary(
        days=days or 14,
        views=data.get("count", 0),
        uniques=data.get("uniques", 0),
        avg_daily_uniques=avg_uniques,
        peak_daily_uniques=peak,
    )


def fetch_traffic_referrers(repository: str) -> list[TrafficReferrer] | None:
    try:
        data = json.loads(
            output(["gh", "api", f"repos/{repository}/traffic/popular/referrers"])
        )
    except ScriptError, json.JSONDecodeError:
        return None
    return [
        TrafficReferrer(
            name=str(item.get("referrer", "?")),
            views=item["count"],
            uniques=item["uniques"],
        )
        for item in data
    ]


def render_traffic_referrers(
    referrers: list[TrafficReferrer] | None,
    *,
    color: bool = False,
    unicode: bool = True,
) -> str:
    if referrers is None:
        return styled(
            "Traffic data unavailable (requires repo owner access).",
            _WARNING,
            enabled=color,
        )
    if not referrers:
        return "\n".join(
            (
                _section(
                    "Traffic referrers (last 14 days)", color=color, unicode=unicode
                ),
                styled("  No referrer data in the last 14 days.", _DIM, enabled=color),
            )
        )
    table_rows = [
        (entry.name, f"{entry.views:,}", f"{entry.uniques:,}") for entry in referrers
    ]
    lines = [
        _section("Traffic referrers (last 14 days)", color=color, unicode=unicode),
        *_table(
            REFERRER_COLUMNS,
            table_rows,
            right_align={1, 2},
            color=color,
            unicode=unicode,
        ),
    ]
    return "\n".join(lines)


def traffic_referrers(repository: str) -> str:
    return render_traffic_referrers(fetch_traffic_referrers(repository))


def fetch_runtime_releases(
    repository: str = RUNTIME_REPOSITORY,
) -> list[RuntimeReleaseStats] | None:
    try:
        pages = json.loads(
            output(
                [
                    "gh",
                    "api",
                    "--paginate",
                    "--slurp",
                    f"repos/{repository}/releases?per_page=100",
                ]
            )
        )
    except ScriptError, json.JSONDecodeError:
        return None
    return runtime_downloads(pages)


def main() -> None:
    require_command("gh")
    repository = output(
        ["gh", "repo", "view", "--json", "nameWithOwner", "--jq", ".nameWithOwner"]
    )
    if not repository:
        fail("could not determine the GitHub repository")
    pages = json.loads(
        output(
            [
                "gh",
                "api",
                "--paginate",
                "--slurp",
                f"repos/{repository}/releases?per_page=100",
            ]
        )
    )
    display_name = load_project_configuration().product.display_name
    app_rows = release_downloads(pages, display_name=display_name)
    estimate = estimate_active_users(release_windows(pages, display_name=display_name))
    runtime_rows = fetch_runtime_releases()
    views = fetch_traffic_views(repository)
    referrers = fetch_traffic_referrers(repository)

    color = _stdout_color()
    unicode = _stdout_unicode()

    sections: list[str] = []
    overview = render_overview(
        app_rows, estimate, runtime_rows, views, color=color, unicode=unicode
    )
    if overview:
        sections.append(overview)
    sections.append(
        render_statistics(app_rows, repository=repository, color=color, unicode=unicode)
    )
    if runtime_rows is None:
        sections.append(
            styled(
                f"Runtime download data unavailable ({RUNTIME_REPOSITORY}).",
                _WARNING,
                enabled=color,
            )
        )
    else:
        sections.append(
            render_runtime_statistics(runtime_rows, color=color, unicode=unicode)
        )
    sections.append(render_traffic_referrers(referrers, color=color, unicode=unicode))
    sections.append(
        styled(
            "Note: GitHub counts asset downloads, not unique users or installations.",
            _DIM,
            enabled=color,
        )
    )
    print("\n\n".join(sections))


if __name__ == "__main__":
    run_main(main)
