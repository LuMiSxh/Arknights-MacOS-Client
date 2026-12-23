# SPDX-License-Identifier: MPL-2.0

import scan_untagged_wallpapers as wp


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
