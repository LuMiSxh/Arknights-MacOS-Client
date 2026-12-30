# SPDX-License-Identifier: MPL-2.0

import json
import shutil
from pathlib import Path

from fontTools.ttLib import TTFont
from lib.common import PROJECT_DIR
from lib.title_font import (
    TITLE_FONT_NAME,
    TITLE_FONT_SOURCE,
    stage_title_font,
    title_font_subset,
)

CHINESE_CATALOG = {
    "strings": {
        "settings.title": {
            "localizations": {
                "en": {"stringUnit": {"state": "translated", "value": "Settings 中文"}},
                "zh-Hans": {
                    "variations": {
                        "device": {
                            "mac": {
                                "stringUnit": {"state": "translated", "value": "设置·"}
                            }
                        }
                    }
                },
            }
        },
        "files.count": {
            "localizations": {
                "zh-Hans": {
                    "variations": {
                        "plural": {
                            "one": {
                                "stringUnit": {
                                    "state": "translated",
                                    "value": "%lld 个文件。",
                                }
                            },
                            "other": {
                                "stringUnit": {
                                    "state": "translated",
                                    "value": "%lld 个文件",
                                }
                            },
                        }
                    }
                }
            }
        },
        "items.selected": {
            "localizations": {
                "zh-Hans": {
                    "substitutions": {
                        "count": {
                            "argNum": 1,
                            "formatSpecifier": "lld",
                            "variations": {
                                "plural": {
                                    "one": {
                                        "stringUnit": {
                                            "state": "translated",
                                            "value": "已选 %arg 项",
                                        }
                                    },
                                    "other": {
                                        "stringUnit": {
                                            "state": "translated",
                                            "value": "已选 %arg 项\uff0c共 %lld",
                                        }
                                    },
                                }
                            },
                        }
                    }
                }
            }
        },
    }
}

ENGLISH_ONLY_CATALOG = {
    "strings": {
        "settings.title": {
            "localizations": {
                "en": {"stringUnit": {"state": "translated", "value": "Settings"}}
            }
        }
    }
}


def make_project(root: Path, catalog: dict[str, object]) -> Path:
    project = root / "project"
    localization = project / "Resources/Localization"
    localization.mkdir(parents=True)
    (localization / "Localizable.xcstrings").write_text(
        json.dumps(catalog), encoding="utf-8"
    )
    font = project / TITLE_FONT_SOURCE
    font.parent.mkdir(parents=True)
    shutil.copyfile(PROJECT_DIR / TITLE_FONT_SOURCE, font)
    return project


def test_subset_holds_exactly_the_chinese_characters_of_the_zh_hans_values(
    tmp_path: Path,
) -> None:
    subset_path = title_font_subset(
        make_project(tmp_path, CHINESE_CATALOG), tmp_path / "build"
    )

    assert subset_path is not None
    with TTFont(subset_path) as font:
        assert set(font.getBestCmap()) == {ord(c) for c in "设置个文件。已选项\uff0c共"}
        assert font["name"].getDebugName(0) == "Glow Sans (c) 2021 Project Welai"
        assert font["name"].getDebugName(6) == "GlowSansSC-Condensed-Bold"
        assert (
            font["name"]
            .getDebugName(13)
            .startswith(
                "This Font Software is licensed under the SIL Open Font License, Version 1.1."
            )
        )


def test_second_call_reuses_the_cached_subset(tmp_path: Path) -> None:
    project = make_project(tmp_path, CHINESE_CATALOG)
    build = tmp_path / "build"
    first = title_font_subset(project, build)
    assert first is not None
    sentinel = b"cached by an earlier build"
    first.write_bytes(sentinel)

    assert title_font_subset(project, build) == first
    assert first.read_bytes() == sentinel


def test_stage_copies_the_subset_under_its_staged_name(tmp_path: Path) -> None:
    project = make_project(tmp_path, CHINESE_CATALOG)
    build = tmp_path / "build"
    resources = tmp_path / "resources"
    resources.mkdir()

    stage_title_font(project, resources, build)

    subset_path = title_font_subset(project, build)
    assert subset_path is not None
    assert (resources / TITLE_FONT_NAME).read_bytes() == subset_path.read_bytes()


def test_no_chinese_strings_stages_nothing_and_removes_a_stale_copy(
    tmp_path: Path,
) -> None:
    project = make_project(tmp_path, ENGLISH_ONLY_CATALOG)
    resources = tmp_path / "resources"
    resources.mkdir()
    stale = resources / TITLE_FONT_NAME
    stale.write_bytes(b"stale copy from an earlier build")

    stage_title_font(project, resources, tmp_path / "build")

    assert list(resources.iterdir()) == []
