# SPDX-License-Identifier: MPL-2.0

import json
from unittest import mock

import scan_untagged_wallpapers as wp
from lib.http import HttpError, Response

WALLPAPER = wp.GalleryWallpaper(
    id="global-4431", title="Crossing", image_url="https://example.com/a.png"
)


def _gemini_payload(text: str) -> dict[str, object]:
    return {"candidates": [{"content": {"parts": [{"text": text}]}}]}


def test_parse_tag_array_extracts_first_string_array() -> None:
    text = (
        "The image shows Amiya [1] at an anniversary event.\n"
        '```json\n["Amiya", " CLOSER ", "amiya", ""]\n```'
    )
    assert wp.parse_tag_array(text) == ["amiya", "closer"]
    assert wp.parse_tag_array("No tags found. Citations [1, 2].") is None


def test_suggest_one_labels_known_vs_new_and_handles_http_errors() -> None:
    known = wp.known_tag_names(["amiya"], ["closer"])
    payload = _gemini_payload('["amiya", "closer", "made up event"]')
    with (
        mock.patch.object(wp, "download", return_value=Response(b"png", "image/png")),
        mock.patch.object(wp, "generate_content", return_value=payload),
    ):
        suggestion = wp.suggest_one(
            WALLPAPER, api_key="key", vocabulary=["amiya"], known_names=known
        )
    assert suggestion.error is None
    assert [(tag.name, tag.known) for tag in suggestion.tags] == [
        ("amiya", True),
        ("closer", True),
        ("made up event", False),
    ]

    with (
        mock.patch.object(wp, "download", return_value=Response(b"png", "image/png")),
        mock.patch.object(
            wp,
            "generate_content",
            side_effect=HttpError("request failed with status 429"),
        ),
    ):
        failed = wp.suggest_one(
            WALLPAPER, api_key="key", vocabulary=[], known_names=frozenset()
        )
    assert failed.tags == ()
    assert "429" in (failed.error or "")


def test_gemini_request_uses_header_key_and_google_search_grounding() -> None:
    payload = wp.build_gemini_payload(b"img", "image/png", "prompt")
    assert json.loads(payload)["tools"] == [{"google_search": {}}]

    with mock.patch.object(
        wp, "fetch", return_value=Response(b'{"ok": true}', "application/json")
    ) as mocked:
        assert wp.generate_content("secret-key", payload) == {"ok": True}
    assert mocked.call_args.kwargs["method"] == "POST"
    assert "secret-key" not in mocked.call_args.args[0]
    assert mocked.call_args.kwargs["headers"]["x-goog-api-key"] == "secret-key"


def test_operator_names_filter_and_offline_fallback() -> None:
    raw = json.dumps(
        {
            "char_002_amiya": {"name": "Amiya"},
            "char_003_kalts": {"name": "Kal'tsit"},
            "token_x": {"name": "Token"},
        }
    ).encode("utf-8")
    assert wp.operator_names_from_table(raw) == {"amiya", "kal'tsit"}

    with mock.patch.object(wp, "download", side_effect=OSError("offline")):
        assert wp.fetch_operator_names() == frozenset()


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
