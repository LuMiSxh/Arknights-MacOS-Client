# SPDX-License-Identifier: MPL-2.0

from pathlib import Path

import manage_announcements
import pytest


def test_rejects_starts_at_after_ends_at(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    feed = tmp_path / "announcements.json"
    body = tmp_path / "message.md"
    feed.write_text('{"schemaVersion":1,"announcements":[]}\n', encoding="utf-8")
    body.write_text("Body.", encoding="utf-8")
    monkeypatch.setattr(manage_announcements, "FEED_PATH", feed)

    with pytest.raises(RuntimeError):
        manage_announcements.cmd_set(
            "bad-window",
            "Bad window",
            body,
            starts_at="2026-08-20T08:00:00Z",
            ends_at="2026-08-18T00:00:00Z",
        )


@pytest.mark.parametrize(
    ("url", "accepted"),
    [
        ("https://example.com/post", True),
        ("arknights-client://settings/general", True),
        ("arknights-client://settings", False),
        ("arknights-client://settings/general/", False),
        ("arknights-client://settings:80/general", False),
        ("arknights-client://settings/general?", False),
        ("arknights-client://settings/nowhere", False),
        ("arknights-client://settings/general/extra", False),
        ("http://example.com", False),
        ("file:///etc/passwd", False),
    ],
)
def test_action_url_accepts_https_and_known_in_app_links(
    url: str, accepted: bool
) -> None:
    if accepted:
        assert manage_announcements._validate_url(url) == url
    else:
        with pytest.raises(RuntimeError):
            manage_announcements._validate_url(url)
