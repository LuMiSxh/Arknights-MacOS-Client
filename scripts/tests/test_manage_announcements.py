# SPDX-License-Identifier: MPL-2.0

import json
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


def test_set_refuses_a_21st_announcement_but_replaces_an_existing_one(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    feed = tmp_path / "announcements.json"
    body = tmp_path / "message.md"
    existing = [{"id": f"note-{index}"} for index in range(20)]
    feed.write_text(
        json.dumps({"schemaVersion": 1, "announcements": existing}), encoding="utf-8"
    )
    body.write_text("Body.", encoding="utf-8")
    monkeypatch.setattr(manage_announcements, "FEED_PATH", feed)
    original = feed.read_bytes()

    with pytest.raises(RuntimeError, match="at most 20"):
        manage_announcements.cmd_set("note-20", "One too many", body)
    assert feed.read_bytes() == original

    manage_announcements.cmd_set("note-7", "Replacement", body)
    ids = [item["id"] for item in json.loads(feed.read_bytes())["announcements"]]
    assert len(ids) == 20
    assert ids[0] == "note-7"
