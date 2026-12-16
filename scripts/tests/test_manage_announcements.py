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
