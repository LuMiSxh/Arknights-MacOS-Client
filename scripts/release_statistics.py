#!/usr/bin/env -S uv run --locked --no-dev
# SPDX-License-Identifier: MPL-2.0

"""Show app-delivery, runtime-lane, and GitHub traffic statistics."""

import json
from dataclasses import dataclass
from datetime import UTC, datetime
from statistics import median
from typing import TYPE_CHECKING

from lib.common import ScriptError, fail, output, require_command, run_main
from lib.console import make_app, make_table, section, stdout, warning
from lib.project_config import (
    APPCAST_FEED_TAG,
    github_asset_stem,
    load_project_configuration,
    sparkle_archive_names,
)
from rich.console import Group, RenderableType
from rich.table import Table
from rich.text import Text
from update_runtime import REPOSITORY as RUNTIME_REPOSITORY

if TYPE_CHECKING:
    from lib.github_release import GitHubRelease

MATURE_RELEASE_DAYS = 3.0
MATURE_SAMPLE_LIMIT = 4
RECENT_RUNTIME_LIMIT = 3
NON_UPDATING_BUFFER = 1.35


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


def _parse_iso_timestamp(value: str | None) -> datetime | None:
    if not value:
        return None
    try:
        parsed = datetime.fromisoformat(value)
    except ValueError:
        return None
    return parsed if parsed.tzinfo is not None else parsed.replace(tzinfo=UTC)


def _count_app_assets(
    release: GitHubRelease, *, stem: str, version: str
) -> tuple[int, int, int]:
    sparkle_names = sparkle_archive_names(stem, version)
    dmg = sparkle = recipe = 0
    for asset in release["assets"]:
        name, count = asset["name"].lower(), asset["download_count"]
        if name == f"{stem}.dmg":
            dmg += count
        elif name in sparkle_names or (
            name.startswith(stem) and name.endswith(".delta")
        ):
            sparkle += count
        elif "recipe" in name and name.endswith(".tar.gz"):
            recipe += count
    return dmg, sparkle, recipe


def _published_releases(pages: list[list[GitHubRelease]]) -> list[GitHubRelease]:
    return [
        item
        for page in pages
        for item in page
        if item.get("draft") is not True and item["tag_name"] != APPCAST_FEED_TAG
    ]


def release_downloads(
    pages: list[list[GitHubRelease]], *, display_name: str
) -> list[tuple[str, int, int, int]]:
    """Return (version, DMG, Sparkle, recipe) downloads per published release."""
    stem = github_asset_stem(display_name).lower()
    rows = []
    for release in _published_releases(pages):
        version = release["tag_name"].removeprefix("v")
        rows.append((version, *_count_app_assets(release, stem=stem, version=version)))
    return rows


def release_windows(
    pages: list[list[GitHubRelease]],
    *,
    display_name: str,
    now: datetime | None = None,
) -> list[ReleaseWindow]:
    """Return published releases paired with how many days each stayed latest."""
    stem = github_asset_stem(display_name).lower()
    current_time = now or datetime.now(UTC)
    windows: list[ReleaseWindow] = []
    newer_stable: datetime | None = None
    for release in _published_releases(pages):
        version = release["tag_name"].removeprefix("v")
        dmg, sparkle, _ = _count_app_assets(release, stem=stem, version=version)
        is_prerelease = release.get("prerelease") is True
        live_days: float | None = None
        if not is_prerelease and (
            published := _parse_iso_timestamp(release.get("published_at"))
        ):
            end_time = newer_stable or current_time
            live_days = max(0.0, (end_time - published).total_seconds() / 86_400)
            newer_stable = published
        windows.append(ReleaseWindow(version, dmg, sparkle, is_prerelease, live_days))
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
    low = max(median_sparkle, min(stable[0].total, median_total))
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
        arm_full = arm_delta = x86_full = x86_delta = 0
        for asset in release["assets"]:
            name, count = asset["name"].lower(), asset["download_count"]
            if "source" in name or name.endswith((".sha256", ".json", ".tsv", ".txt")):
                continue
            if name == "runtime-arm64.tar.xz" or (
                "arm64" in name and name.endswith(".tar.gz")
            ):
                arm_full += count
            elif name.startswith("runtime-arm64-from-") and name.endswith(
                ".delta.tar.xz"
            ):
                arm_delta += count
            elif name == "runtime-x86_64.tar.xz" or (
                "x86_64" in name and name.endswith(".tar.gz")
            ):
                x86_full += count
            elif name.startswith("runtime-x86_64-from-") and name.endswith(
                ".delta.tar.xz"
            ):
                x86_delta += count
        if arm_full + arm_delta + x86_full + x86_delta > 0:
            rows.append(
                RuntimeReleaseStats(version, arm_full, arm_delta, x86_full, x86_delta)
            )
    return rows


def overview_renderable(
    app_rows: list[tuple[str, int, int, int]],
    estimate: ActiveUserEstimate | None,
    runtime_rows: list[RuntimeReleaseStats] | None,
    views: TrafficViewsSummary | None,
) -> RenderableType | None:
    grid = Table.grid(padding=(0, 2))
    grid.add_column(style="muted")
    grid.add_column()
    if estimate is not None:
        versions = ", ".join(estimate.sample_versions)
        grid.add_row(
            "Active users (est.)",
            Text.assemble(
                (f"~{estimate.low:,}-{estimate.high:,}", "ok"),
                "  ",
                (
                    f"(median {estimate.median_sparkle:,} Sparkle, {estimate.median_total:,} total across {versions})",
                    "muted",
                ),
            ),
        )
    if runtime_rows:
        recent = runtime_rows[:RECENT_RUNTIME_LIMIT]
        arm = sum(r.arm64_total for r in recent)
        x86 = sum(r.x86_total for r in recent)
        if arm + x86 > 0:
            arm_pct = round(arm * 100 / (arm + x86))
            recent_versions = ", ".join(r.version for r in recent)
            grid.add_row(
                "Runtime lane (recent)",
                Text.assemble(
                    (f"ARM64 {arm_pct}%", "bold"),
                    f" ({arm:,}) · x86_64 {100 - arm_pct}% ({x86:,})  ",
                    (f"[{recent_versions}]", "muted"),
                ),
            )
    if app_rows:
        dmg, sparkle, recipe = (sum(r[i] for r in app_rows) for i in (1, 2, 3))
        grid.add_row(
            "Total app deliveries",
            Text.assemble(
                (f"{dmg + sparkle:,}", "bold"),
                "  ",
                (f"({dmg:,} DMG · {sparkle:,} Sparkle · {recipe:,} recipe)", "muted"),
            ),
        )
    if views is not None:
        grid.add_row(
            f"GitHub views ({views.days}d)",
            Text.assemble(
                f"{views.views:,} views · ",
                (f"{views.uniques:,} uniques", "bold"),
                "  ",
                (
                    f"(avg {views.avg_daily_uniques}/day · peak {views.peak_daily_uniques:,}/day)",
                    "muted",
                ),
            ),
        )
    return Group(section("Overview"), grid) if grid.row_count else None


def app_releases_renderable(
    rows: list[tuple[str, int, int, int]], *, repository: str | None = None
) -> RenderableType:
    if not rows:
        return Text("No published releases found.")
    dmg, sparkle, recipe = (sum(r[i] for r in rows) for i in (1, 2, 3))
    table = make_table(
        ("Version", "left"),
        ("DMG/manual", "right"),
        ("Sparkle", "right"),
        ("Total", "right"),
        ("Recipe", "right"),
        show_footer=True,
    )
    for col, footer in zip(
        table.columns,
        ("Total", f"{dmg:,}", f"{sparkle:,}", f"{dmg + sparkle:,}", f"{recipe:,}"),
    ):
        col.footer = footer
    for version, row_dmg, row_sparkle, row_recipe in rows:
        table.add_row(
            version,
            f"{row_dmg:,}",
            f"{row_sparkle:,}",
            f"{row_dmg + row_sparkle:,}",
            f"{row_recipe:,}",
        )
    title = f"App releases ({repository})" if repository else "App releases"
    return Group(section(title), table)


def runtime_releases_renderable(
    rows: list[RuntimeReleaseStats], *, repository: str = RUNTIME_REPOSITORY
) -> RenderableType:
    if not rows:
        return Text("No published runtime releases found.")
    arm_f = sum(r.arm64_full for r in rows)
    arm_d = sum(r.arm64_delta for r in rows)
    x86_f = sum(r.x86_full for r in rows)
    x86_d = sum(r.x86_delta for r in rows)
    arm_t, x86_t = arm_f + arm_d, x86_f + x86_d
    total_share = f"{round(arm_t * 100 / (arm_t + x86_t))}%" if arm_t + x86_t else "-"
    table = make_table(
        ("Runtime", "left"),
        ("ARM64", "right"),
        ("Full", "right"),
        ("Delta", "right"),
        ("x86_64", "right"),
        ("Full", "right"),
        ("Delta", "right"),
        ("ARM64 %", "right"),
        show_footer=True,
    )
    for col, footer in zip(
        table.columns,
        (
            "Total",
            f"{arm_t:,}",
            f"{arm_f:,}",
            f"{arm_d:,}",
            f"{x86_t:,}",
            f"{x86_f:,}",
            f"{x86_d:,}",
            total_share,
        ),
    ):
        col.footer = footer
    for r in rows:
        share = f"{round(r.arm64_total * 100 / r.total)}%" if r.total else "-"
        table.add_row(
            r.version,
            f"{r.arm64_total:,}",
            f"{r.arm64_full:,}",
            f"{r.arm64_delta:,}",
            f"{r.x86_total:,}",
            f"{r.x86_full:,}",
            f"{r.x86_delta:,}",
            share,
        )
    return Group(section(f"Runtime releases ({repository})"), table)


def referrers_renderable(referrers: list[TrafficReferrer] | None) -> RenderableType:
    if referrers is None:
        return Text(
            "Traffic data unavailable (requires repo owner access).", style="warn"
        )
    if not referrers:
        return Group(
            section("Traffic referrers (last 14 days)"),
            Text("No referrer data in the last 14 days.", style="muted"),
        )
    table = make_table(("Referrer", "left"), ("Views", "right"), ("Uniques", "right"))
    for entry in referrers:
        table.add_row(entry.name, f"{entry.views:,}", f"{entry.uniques:,}")
    return Group(section("Traffic referrers (last 14 days)"), table)


def fetch_traffic_views(repository: str) -> TrafficViewsSummary | None:
    try:
        data = json.loads(output(["gh", "api", f"repos/{repository}/traffic/views"]))
    except ScriptError, json.JSONDecodeError:
        return None
    daily = data.get("views") or []
    days = len(daily)
    daily_uniques = [entry.get("uniques", 0) for entry in daily]
    avg_uniques = round(sum(daily_uniques) / days, 1) if days else 0.0
    return TrafficViewsSummary(
        days=days or 14,
        views=data.get("count", 0),
        uniques=data.get("uniques", 0),
        avg_daily_uniques=avg_uniques,
        peak_daily_uniques=max(daily_uniques, default=0),
    )


def fetch_traffic_referrers(repository: str) -> list[TrafficReferrer] | None:
    try:
        data = json.loads(
            output(["gh", "api", f"repos/{repository}/traffic/popular/referrers"])
        )
    except ScriptError, json.JSONDecodeError:
        return None
    return [
        TrafficReferrer(str(item.get("referrer", "?")), item["count"], item["uniques"])
        for item in data
    ]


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


app = make_app(__doc__)


@app.command()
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

    blocks: list[RenderableType] = []
    if overview := overview_renderable(app_rows, estimate, runtime_rows, views):
        blocks.append(overview)
    blocks.append(app_releases_renderable(app_rows, repository=repository))
    if runtime_rows is None:
        warning(f"Runtime download data unavailable ({RUNTIME_REPOSITORY}).")
    else:
        blocks.append(runtime_releases_renderable(runtime_rows))
    blocks.append(referrers_renderable(referrers))
    blocks.append(
        Text(
            "Note: GitHub counts asset downloads, not unique users or installations.",
            style="muted",
        )
    )
    for index, block in enumerate(blocks):
        if index > 0:
            stdout.print()
        stdout.print(block)


if __name__ == "__main__":
    run_main(app)
