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
from runtime_config import REPOSITORY as RUNTIME_REPOSITORY

if TYPE_CHECKING:
    from lib.github_release import GitHubRelease

MATURE_RELEASE_DAYS = 3.0
MATURE_SAMPLE_LIMIT = 4
DMG_CAP_DAYS = 14.0
RECENT_RUNTIME_LIMIT = 3
NON_UPDATING_BUFFER = 1.35
POPULAR_PATHS_LIMIT = 5


@dataclass(frozen=True)
class ReleaseWindow:
    version: str
    dmg: int
    sparkle: int
    recipe: int
    prerelease: bool
    live_days: float | None

    @property
    def total(self) -> int:
        return self.dmg + self.sparkle

    @property
    def active_total(self) -> int:
        if self.live_days is None or self.live_days <= DMG_CAP_DAYS:
            return self.total
        capped_dmg = round(self.dmg * DMG_CAP_DAYS / self.live_days)
        return self.sparkle + capped_dmg


@dataclass(frozen=True)
class ActiveUserEstimate:
    low: int
    high: int
    latest_version: str
    latest_sparkle: int
    latest_total: int
    latest_live_days: float | None
    median_sparkle: int
    median_total: int
    dmg_per_day: float | None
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


@dataclass(frozen=True)
class TrafficPath:
    path: str
    title: str
    views: int
    uniques: int


@dataclass(frozen=True)
class RepositorySummary:
    stars: int
    forks: int
    open_issues: int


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
        dmg, sparkle, recipe = _count_app_assets(release, stem=stem, version=version)
        is_prerelease = release.get("prerelease") is True
        live_days: float | None = None
        if not is_prerelease and (
            published := _parse_iso_timestamp(release.get("published_at"))
        ):
            end_time = newer_stable or current_time
            live_days = max(0.0, (end_time - published).total_seconds() / 86_400)
            newer_stable = published
        windows.append(
            ReleaseWindow(version, dmg, sparkle, recipe, is_prerelease, live_days)
        )
    return windows


def _format_live_days(live_days: float | None) -> str:
    if live_days is None:
        return "-"
    if live_days < 1.0:
        hours = live_days * 24
        if hours < 1.0:
            return "<1h"
        return f"{hours:.1f}h" if hours < 10.0 else f"{round(hours)}h"
    if live_days < 10.0:
        return f"{live_days:.1f}d"
    return f"{round(live_days)}d"


def estimate_active_users(windows: list[ReleaseWindow]) -> ActiveUserEstimate | None:
    """Estimate active users from recent mature stable release windows."""
    stable = [item for item in windows if not item.prerelease and item.sparkle > 0]
    mature = [
        item
        for item in stable
        if item.live_days is not None and item.live_days >= MATURE_RELEASE_DAYS
    ][:MATURE_SAMPLE_LIMIT]
    sample = mature or stable[:MATURE_SAMPLE_LIMIT]
    if not sample:
        return None
    latest = sample[0]
    median_sparkle = round(median(item.sparkle for item in sample))
    median_total = round(median(item.active_total for item in sample))
    low = max(latest.sparkle, median_sparkle, stable[0].sparkle)
    baseline_total = max(latest.active_total, median_total)
    high = max(baseline_total, round(low * NON_UPDATING_BUFFER))

    oldest_index = stable.index(sample[-1])
    recent_span = [
        item
        for item in stable[: oldest_index + 1]
        if item.live_days is not None and item.live_days > 0
    ]
    total_days = sum(
        item.live_days for item in recent_span if item.live_days is not None
    )
    dmg_per_day = (
        round(sum(item.dmg for item in recent_span) / total_days, 1)
        if total_days > 0
        else None
    )
    return ActiveUserEstimate(
        low=low,
        high=high,
        latest_version=latest.version,
        latest_sparkle=latest.sparkle,
        latest_total=latest.total,
        latest_live_days=latest.live_days,
        median_sparkle=median_sparkle,
        median_total=median_total,
        dmg_per_day=dmg_per_day,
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
    app_windows: list[ReleaseWindow],
    estimate: ActiveUserEstimate | None,
    runtime_rows: list[RuntimeReleaseStats] | None,
    views: TrafficViewsSummary | None,
    repo_summary: RepositorySummary | None = None,
) -> RenderableType | None:
    grid = Table.grid(padding=(0, 2))
    grid.add_column(style="muted")
    grid.add_column()
    if estimate is not None:
        live_part = (
            f" over {_format_live_days(estimate.latest_live_days)}"
            if estimate.latest_live_days is not None
            else ""
        )
        details = [
            f"{estimate.latest_sparkle:,} Sparkle on {estimate.latest_version}{live_part}"
        ]
        if runtime_rows:
            latest_rt = runtime_rows[0]
            details.append(f"{latest_rt.total:,} on runtime {latest_rt.version}")
        grid.add_row(
            "Active users (est.)",
            Text.assemble(
                (f"~{estimate.low:,}-{estimate.high:,}", "ok"),
                "  ",
                (f"({' · '.join(details)})", "muted"),
            ),
        )
    if estimate is not None and estimate.dmg_per_day is not None:
        weekly = round(estimate.dmg_per_day * 7)
        acquisition_notes = [f"~{weekly:,}/week"]
        if views is not None and views.avg_daily_uniques > 0:
            ratio = round(estimate.dmg_per_day * 100 / views.avg_daily_uniques)
            acquisition_notes.append(f"~{ratio}% of daily GitHub uniques")
        grid.add_row(
            "New installs (recent)",
            Text.assemble(
                (f"~{estimate.dmg_per_day:.1f} DMG/day", "bold"),
                "  ",
                (f"({' · '.join(acquisition_notes)})", "muted"),
            ),
        )
    if runtime_rows:
        recent = runtime_rows[:RECENT_RUNTIME_LIMIT]
        arm = sum(r.arm64_total for r in recent)
        x86 = sum(r.x86_total for r in recent)
        delta = sum(r.arm64_delta + r.x86_delta for r in recent)
        if arm + x86 > 0:
            arm_pct = round(arm * 100 / (arm + x86))
            delta_pct = round(delta * 100 / (arm + x86))
            recent_versions = ", ".join(r.version for r in recent)
            grid.add_row(
                "Runtime lane (recent)",
                Text.assemble(
                    (f"ARM64 {arm_pct}%", "bold"),
                    f" ({arm:,}) · x86_64 {100 - arm_pct}% ({x86:,})  ",
                    (f"[{recent_versions} · {delta_pct}% delta]", "muted"),
                ),
            )
    if app_windows:
        dmg = sum(w.dmg for w in app_windows)
        sparkle = sum(w.sparkle for w in app_windows)
        recipe = sum(w.recipe for w in app_windows)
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
    if repo_summary is not None:
        issue_label = "open issue" if repo_summary.open_issues == 1 else "open issues"
        grid.add_row(
            "Repository",
            Text.assemble(
                (f"{repo_summary.stars:,} stars", "bold"),
                f" · {repo_summary.forks:,} forks · {repo_summary.open_issues:,} {issue_label}",
            ),
        )
    return Group(section("Overview"), grid) if grid.row_count else None


def app_releases_renderable(
    windows: list[ReleaseWindow], *, repository: str | None = None
) -> RenderableType:
    if not windows:
        return Text("No published releases found.")
    dmg = sum(w.dmg for w in windows)
    sparkle = sum(w.sparkle for w in windows)
    recipe = sum(w.recipe for w in windows)
    table = make_table(
        ("Version", "left"),
        ("Live", "right"),
        ("DMG/manual", "right"),
        ("Sparkle", "right"),
        ("Total", "right"),
        ("Recipe", "right"),
        show_footer=True,
    )
    for col, footer in zip(
        table.columns,
        ("Total", "", f"{dmg:,}", f"{sparkle:,}", f"{dmg + sparkle:,}", f"{recipe:,}"),
    ):
        col.footer = footer
    for window in windows:
        table.add_row(
            window.version,
            _format_live_days(window.live_days),
            f"{window.dmg:,}",
            f"{window.sparkle:,}",
            f"{window.total:,}",
            f"{window.recipe:,}",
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


def popular_paths_renderable(
    paths: list[TrafficPath] | None, *, repository: str
) -> RenderableType | None:
    if not paths:
        return None
    prefix = f"/{repository}"
    table = make_table(("Path", "left"), ("Views", "right"), ("Uniques", "right"))
    for entry in paths[:POPULAR_PATHS_LIMIT]:
        short_path = entry.path.removeprefix(prefix) or "/"
        table.add_row(short_path, f"{entry.views:,}", f"{entry.uniques:,}")
    return Group(section("Popular paths (last 14 days)"), table)


def fetch_repository_summary(repository: str) -> RepositorySummary | None:
    try:
        data = json.loads(output(["gh", "api", f"repos/{repository}"]))
    except ScriptError, json.JSONDecodeError:
        return None
    return RepositorySummary(
        stars=data.get("stargazers_count", 0),
        forks=data.get("forks_count", 0),
        open_issues=data.get("open_issues_count", 0),
    )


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


def fetch_traffic_paths(repository: str) -> list[TrafficPath] | None:
    try:
        data = json.loads(
            output(["gh", "api", f"repos/{repository}/traffic/popular/paths"])
        )
    except ScriptError, json.JSONDecodeError:
        return None
    return [
        TrafficPath(
            path=str(item.get("path", "?")),
            title=str(item.get("title", "")),
            views=item["count"],
            uniques=item["uniques"],
        )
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
    app_windows = release_windows(pages, display_name=display_name)
    estimate = estimate_active_users(app_windows)
    runtime_rows = fetch_runtime_releases()
    views = fetch_traffic_views(repository)
    referrers = fetch_traffic_referrers(repository)
    popular_paths = fetch_traffic_paths(repository)
    repo_summary = fetch_repository_summary(repository)

    blocks: list[RenderableType] = []
    if overview := overview_renderable(
        app_windows, estimate, runtime_rows, views, repo_summary
    ):
        blocks.append(overview)
    blocks.append(app_releases_renderable(app_windows, repository=repository))
    if runtime_rows is None:
        warning(f"Runtime download data unavailable ({RUNTIME_REPOSITORY}).")
    else:
        blocks.append(runtime_releases_renderable(runtime_rows))
    blocks.append(referrers_renderable(referrers))
    if paths_block := popular_paths_renderable(popular_paths, repository=repository):
        blocks.append(paths_block)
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
