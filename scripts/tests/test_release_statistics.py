# SPDX-License-Identifier: MPL-2.0

import json
from datetime import UTC, datetime

import pytest
from lib.common import ScriptError
from release_statistics import (
    RuntimeReleaseStats,
    TrafficViewsSummary,
    estimate_active_users,
    fetch_traffic_views,
    release_downloads,
    release_windows,
    render_overview,
    render_runtime_statistics,
    render_statistics,
    runtime_downloads,
    traffic_referrers,
)

NAME = "Arknights Client"


def release(
    tag: str,
    assets: dict[str, int],
    *,
    draft: bool = False,
    prerelease: bool = False,
    published_at: str | None = None,
) -> dict:
    payload: dict = {
        "tag_name": tag,
        "draft": draft,
        "prerelease": prerelease,
        "assets": [{"name": n, "download_count": c} for n, c in assets.items()],
    }
    if published_at is not None:
        payload["published_at"] = published_at
    return payload


def test_splits_dmg_sparkle_and_recipe_without_counting_other_assets() -> None:
    pages = [
        [
            release(
                "v0.2.0",
                {
                    "Arknights.Client.dmg": 12,
                    "Arknights.Client.zip": 9,
                    "Arknights.Client.tar.xz": 2,
                    "Arknights.Client42-41.delta": 6,
                    "Other42-41.delta": 70,
                    "Other.dmg": 1,
                    "Other 0.2.0.zip": 400,
                    "Runtime-Build-Recipe.tar.gz": 4,
                    "SHA256SUMS": 3,
                },
            ),
            release("v0.3.0", {"Arknights.Client.dmg": 99}, draft=True),
        ]
    ]

    assert release_downloads(pages, display_name=NAME) == [("0.2.0", 12, 17, 4)]


def test_counts_legacy_versioned_sparkle_asset() -> None:
    pages = [[release("v0.1.0", {"Arknights.Client.0.1.0.zip": 5})]]

    assert release_downloads(pages, display_name=NAME) == [("0.1.0", 0, 5, 0)]


def test_renders_rows_and_totals() -> None:
    rendered = render_statistics([("0.2.0", 10, 20, 1), ("0.1.0", 30, 5, 0)])

    assert "0.2.0" in rendered
    assert "Total" in rendered
    assert "40" in rendered
    assert "25" in rendered
    assert "65" in rendered
    assert render_statistics([]) == "No published releases found."


def test_estimates_active_users_from_mature_stable_windows() -> None:
    now = datetime(2026, 12, 16, 12, 0, tzinfo=UTC)
    pages = [
        [
            release(
                "v1.0.7",
                {"Arknights.Client.dmg": 10, "Arknights.Client.tar.xz": 70},
                published_at="2026-12-15T12:00:00Z",
            ),
            release(
                "v1.0.6",
                {"Arknights.Client.dmg": 8, "Arknights.Client.tar.xz": 50},
                published_at="2026-12-14T12:00:00Z",
            ),
            release(
                "v1.0.5",
                {"Arknights.Client.dmg": 55, "Arknights.Client.tar.xz": 145},
                published_at="2026-12-08T12:00:00Z",
            ),
            release(
                "v1.0.3",
                {"Arknights.Client.dmg": 29, "Arknights.Client.tar.xz": 140},
                published_at="2026-12-01T12:00:00Z",
            ),
            release(
                "v1.0.3-rc1",
                {"Arknights.Client.dmg": 999, "Arknights.Client.tar.xz": 999},
                prerelease=True,
                published_at="2026-11-28T12:00:00Z",
            ),
        ]
    ]

    windows = release_windows(pages, display_name=NAME, now=now)
    estimate = estimate_active_users(windows)

    assert estimate is not None
    assert estimate.sample_versions == ("1.0.5", "1.0.3")
    assert estimate.median_sparkle == 142
    assert estimate.median_total == 184
    assert estimate.low == 142
    assert estimate.high == 248

    overview = render_overview(
        [("1.0.5", 55, 145, 0)],
        estimate,
        [RuntimeReleaseStats("1.0.7", 16, 48, 2, 4)],
        TrafficViewsSummary(
            days=14,
            views=443,
            uniques=168,
            avg_daily_uniques=13.4,
            peak_daily_uniques=21,
        ),
    )
    assert "~142-248" in overview
    assert "ARM64 91% (64)" in overview
    assert "443 views" in overview
    assert "168 uniques" in overview


def test_runtime_downloads_splits_lanes_and_ignores_sources_and_prereleases() -> None:
    pages = [
        [
            release(
                "v1.1.0-rc1",
                {"runtime-arm64.tar.xz": 50},
                prerelease=True,
            ),
            release(
                "v1.0.7",
                {
                    "runtime-arm64.tar.xz": 16,
                    "runtime-arm64-from-1.0.6.delta.tar.xz": 20,
                    "runtime-arm64-from-1.0.5.delta.tar.xz": 28,
                    "runtime-x86_64.tar.xz": 2,
                    "runtime-x86_64-from-1.0.5.delta.tar.xz": 4,
                    "source-arm64.tar.xz": 99,
                    "runtime-arm64.json": 10,
                    "SHA256SUMS": 8,
                },
            ),
        ]
    ]

    rows = runtime_downloads(pages)
    assert rows == [
        RuntimeReleaseStats(
            version="1.0.7",
            arm64_full=16,
            arm64_delta=48,
            x86_full=2,
            x86_delta=4,
        )
    ]
    rendered = render_runtime_statistics(rows)
    assert "Runtime releases" in rendered
    assert "1.0.7" in rendered
    assert "91%" in rendered


def test_fetch_traffic_views_computes_daily_average_and_falls_back(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    payload = json.dumps(
        {
            "count": 443,
            "uniques": 168,
            "views": [{"uniques": 10}, {"uniques": 24}],
        }
    )
    monkeypatch.setattr("release_statistics.output", lambda command: payload)
    assert fetch_traffic_views("owner/repo") == TrafficViewsSummary(
        days=2,
        views=443,
        uniques=168,
        avg_daily_uniques=17.0,
        peak_daily_uniques=24,
    )

    def gh_fails(command: list[str]) -> str:
        raise ScriptError("command failed (1): gh api")

    monkeypatch.setattr("release_statistics.output", gh_fails)
    assert fetch_traffic_views("owner/repo") is None


def test_traffic_falls_back_when_gh_fails(monkeypatch: pytest.MonkeyPatch) -> None:
    def gh_fails(command: list[str]) -> str:
        raise ScriptError("command failed (1): gh api")

    monkeypatch.setattr("release_statistics.output", gh_fails)

    assert traffic_referrers("owner/repo") == (
        "Traffic data unavailable (requires repo owner access)."
    )


def test_traffic_formatting_bug_propagates(monkeypatch: pytest.MonkeyPatch) -> None:
    payload = json.dumps([{"referrer": "github.com", "count": 3, "uniques": None}])
    monkeypatch.setattr("release_statistics.output", lambda command: payload)

    with pytest.raises(TypeError):
        traffic_referrers("owner/repo")
