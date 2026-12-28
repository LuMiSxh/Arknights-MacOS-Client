# SPDX-License-Identifier: MPL-2.0

from __future__ import annotations

import json
from datetime import UTC, datetime
from typing import TYPE_CHECKING

from lib.common import ScriptError

if TYPE_CHECKING:
    import pytest
from release_statistics import (
    RepositorySummary,
    RuntimeReleaseStats,
    TrafficPath,
    TrafficViewsSummary,
    estimate_active_users,
    fetch_repository_summary,
    fetch_traffic_paths,
    fetch_traffic_referrers,
    fetch_traffic_views,
    release_downloads,
    release_windows,
    runtime_downloads,
)

NAME = "Arknights Client"


def _release(
    tag: str,
    assets: dict[str, int],
    *,
    draft: bool = False,
    prerelease: bool = False,
    published_at: str | None = None,
) -> dict[str, object]:
    payload: dict[str, object] = {
        "tag_name": tag,
        "draft": draft,
        "prerelease": prerelease,
        "assets": [{"name": n, "download_count": c} for n, c in assets.items()],
    }
    if published_at is not None:
        payload["published_at"] = published_at
    return payload


def test_splits_client_assets_and_handles_legacy_versioned_archives() -> None:
    pages = [
        [
            _release(
                "v0.2.0",
                {
                    "Arknights.Client.dmg": 12,
                    "Arknights.Client.zip": 9,
                    "Arknights.Client.tar.xz": 2,
                    "Arknights.Client42-41.delta": 6,
                    "Other42-41.delta": 70,
                    "Other.dmg": 1,
                    "Runtime-Build-Recipe.tar.gz": 4,
                    "SHA256SUMS": 3,
                },
            ),
            _release("v0.1.0", {"Arknights.Client.0.1.0.zip": 5}),
            _release("v0.3.0", {"Arknights.Client.dmg": 99}, draft=True),
        ]
    ]

    assert release_downloads(pages, display_name=NAME) == [
        ("0.2.0", 12, 17, 4),
        ("0.1.0", 0, 5, 0),
    ]


def test_estimates_active_users_from_mature_stable_windows() -> None:
    now = datetime(2026, 12, 16, 12, 0, tzinfo=UTC)
    pages = [
        [
            _release(
                "v1.0.7",
                {"Arknights.Client.dmg": 10, "Arknights.Client.tar.xz": 70},
                published_at="2026-12-15T12:00:00Z",
            ),
            _release(
                "v1.0.6",
                {"Arknights.Client.dmg": 8, "Arknights.Client.tar.xz": 50},
                published_at="2026-12-14T12:00:00Z",
            ),
            _release(
                "v1.0.5",
                {"Arknights.Client.dmg": 55, "Arknights.Client.tar.xz": 145},
                published_at="2026-12-08T12:00:00Z",
            ),
            _release(
                "v1.0.3",
                {"Arknights.Client.dmg": 29, "Arknights.Client.tar.xz": 140},
                published_at="2026-12-01T12:00:00Z",
            ),
            _release(
                "v1.0.3-rc1",
                {"Arknights.Client.dmg": 999, "Arknights.Client.tar.xz": 999},
                prerelease=True,
                published_at="2026-11-28T12:00:00Z",
            ),
        ]
    ]

    estimate = estimate_active_users(release_windows(pages, display_name=NAME, now=now))
    assert estimate is not None
    assert estimate.sample_versions == ("1.0.5", "1.0.3")
    assert estimate.latest_version == "1.0.5"
    assert (estimate.low, estimate.high) == (145, 200)
    assert estimate.dmg_per_day == 6.8


def test_active_user_estimate_tracks_growth_and_caps_long_lived_dmg() -> None:
    now = datetime(2026, 12, 28, 12, 0, tzinfo=UTC)
    growing = [
        [
            _release(
                "v1.0.9",
                {"Arknights.Client.dmg": 96, "Arknights.Client.tar.xz": 229},
                published_at="2026-12-17T12:00:00Z",
            ),
            _release(
                "v1.0.5",
                {"Arknights.Client.dmg": 55, "Arknights.Client.tar.xz": 146},
                published_at="2026-12-11T12:00:00Z",
            ),
            _release(
                "v1.0.4",
                {"Arknights.Client.dmg": 26, "Arknights.Client.tar.xz": 109},
                published_at="2026-12-08T12:00:00Z",
            ),
        ]
    ]
    growth_est = estimate_active_users(
        release_windows(growing, display_name=NAME, now=now)
    )
    assert growth_est is not None
    assert (growth_est.low, growth_est.high) == (229, 325)
    assert growth_est.dmg_per_day == 8.8

    long_lived = [
        [
            _release(
                "v0.7.1",
                {"Arknights.Client.dmg": 388, "Arknights.Client.tar.xz": 221},
                published_at="2026-11-26T12:00:00Z",
            )
        ]
    ]
    long_est = estimate_active_users(
        release_windows(long_lived, display_name=NAME, now=now)
    )
    assert long_est is not None
    assert (long_est.low, long_est.high) == (221, 391)


def test_runtime_downloads_splits_lanes_and_ignores_sources_and_prereleases() -> None:
    pages = [
        [
            _release("v1.1.0-rc1", {"runtime-arm64.tar.xz": 50}, prerelease=True),
            _release(
                "v1.0.7",
                {
                    "runtime-arm64.tar.xz": 16,
                    "runtime-arm64-from-1.0.6.delta.tar.xz": 20,
                    "runtime-arm64-from-1.0.5.delta.tar.xz": 28,
                    "runtime-x86_64.tar.xz": 2,
                    "runtime-x86_64-from-1.0.5.delta.tar.xz": 4,
                    "source-arm64.tar.xz": 99,
                    "runtime-arm64.json": 10,
                },
            ),
        ]
    ]

    assert runtime_downloads(pages) == [RuntimeReleaseStats("1.0.7", 16, 48, 2, 4)]


def test_traffic_endpoints_parse_and_fall_back_when_gh_fails(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    payload = json.dumps(
        {"count": 443, "uniques": 168, "views": [{"uniques": 10}, {"uniques": 24}]}
    )
    monkeypatch.setattr("release_statistics.output", lambda _: payload)
    assert fetch_traffic_views("owner/repo") == TrafficViewsSummary(
        days=2, views=443, uniques=168, avg_daily_uniques=17.0, peak_daily_uniques=24
    )

    def gh_fails(_: list[str]) -> str:
        raise ScriptError("command failed (1): gh api")

    monkeypatch.setattr("release_statistics.output", gh_fails)
    assert fetch_traffic_views("owner/repo") is None
    assert fetch_traffic_referrers("owner/repo") is None
    assert fetch_traffic_paths("owner/repo") is None
    assert fetch_repository_summary("owner/repo") is None


def test_repository_summary_and_popular_paths_parse(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    repo_payload = json.dumps(
        {"stargazers_count": 60, "forks_count": 4, "open_issues_count": 1}
    )
    monkeypatch.setattr("release_statistics.output", lambda _: repo_payload)
    assert fetch_repository_summary("owner/repo") == RepositorySummary(
        stars=60, forks=4, open_issues=1
    )

    paths_payload = json.dumps(
        [
            {
                "path": "/owner/repo/releases/tag/v1.0.9",
                "title": "Release v1.0.9",
                "count": 90,
                "uniques": 63,
            }
        ]
    )
    monkeypatch.setattr("release_statistics.output", lambda _: paths_payload)
    assert fetch_traffic_paths("owner/repo") == [
        TrafficPath(
            path="/owner/repo/releases/tag/v1.0.9",
            title="Release v1.0.9",
            views=90,
            uniques=63,
        )
    ]
