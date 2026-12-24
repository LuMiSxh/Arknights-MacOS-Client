# SPDX-License-Identifier: MPL-2.0

from pathlib import Path

import pytest
import scan_untagged_wallpapers as wp
from lib.common import ScriptError
from lib.http import Response


def test_manifest_merge_and_render_match_repository_layout() -> None:
    merged = wp.merge_entries(
        {"global-10": ["a"], "global-2": ["b"]}, {"global-3": ["c"]}
    )
    assert list(merged) == ["global-2", "global-3", "global-10"]

    tags = {
        "global-1": ["amiya", "closer"],
        "global-463": [
            "silverash",
            "gnosis",
            "degenbrecher",
            "cliffheart",
            "pramanix",
            "kjera",
            "kjerag",
            "karlan trade co., ltd",
        ],
    }
    expected = (
        "{\n"
        '  "schemaVersion": 1,\n'
        '  "tags": {\n'
        '    "global-1": ["amiya", "closer"],\n'
        '    "global-463": [\n'
        '      "silverash",\n'
        '      "gnosis",\n'
        '      "degenbrecher",\n'
        '      "cliffheart",\n'
        '      "pramanix",\n'
        '      "kjera",\n'
        '      "kjerag",\n'
        '      "karlan trade co., ltd"\n'
        "    ]\n"
        "  }\n"
        "}\n"
    )
    assert wp.render_manifest(tags) == expected


def test_an_empty_first_gallery_page_is_an_error(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.setattr(
        wp,
        "fetch",
        lambda url, **_: Response(b'{"code":500,"data":null}', "application/json"),
    )

    with pytest.raises(ScriptError, match="returned no wallpapers"):
        wp.fetch_gallery_wallpapers()


@pytest.mark.parametrize(
    ("failing", "expected"),
    [
        (
            None,
            [
                "git push",
                "gh pr create",
                "gh issue create",
                "gh pr edit",
                "gh workflow run",
            ],
        ),
        ("git push", ["git push"]),
    ],
)
def test_publish_files_the_issue_only_after_the_pull_request_exists(
    tmp_path: Path,
    monkeypatch: pytest.MonkeyPatch,
    failing: str | None,
    expected: list[str],
) -> None:
    wallpaper = wp.GalleryWallpaper(
        id="global-1", title="Amiya", image_url="https://example.com/1.png"
    )
    calls: list[list[str]] = []
    replies = {
        "gh pr create": "https://github.com/o/r/pull/8",
        "gh issue create": "https://github.com/o/r/issues/9",
    }

    def record(command: list[str]) -> str:
        calls.append(command)
        name = " ".join(command[: 2 if command[0] == "git" else 3])
        if name == failing:
            raise ScriptError(f"{name} failed")
        return replies.get(name, "")

    monkeypatch.setattr(wp, "require_command", lambda _: None)
    monkeypatch.setattr(
        wp, "find_untagged", lambda: (tmp_path / "tags.json", {}, [wallpaper])
    )
    monkeypatch.setattr(wp, "_already_filed_ids", set)
    monkeypatch.setattr(wp, "_ensure_labels_exist", lambda: None)
    monkeypatch.setattr(wp, "run", record)
    monkeypatch.setattr(wp, "output", record)

    if failing is None:
        wp.publish()
        assert calls[-2][:4] == ["gh", "pr", "edit", "https://github.com/o/r/pull/8"]
        assert calls[-2][-1].startswith("Closes #9\n")
    else:
        with pytest.raises(ScriptError):
            wp.publish()

    names = [" ".join(c[: 2 if c[0] == "git" else 3]) for c in calls]
    remote = [n for n in names if n.startswith(("git push", "gh "))]
    assert remote == expected
