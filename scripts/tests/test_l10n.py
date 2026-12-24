# SPDX-License-Identifier: MPL-2.0

import json
import shutil
import tempfile
from pathlib import Path

import l10n
import openpyxl
import pytest
from lib import localization
from lib.common import PROJECT_DIR


def test_format_specifier_parity_allows_reordering_and_rejects_mismatches() -> None:
    assert (
        localization.validate_format_parity(
            "Install %1$@ for %2$@ (%3$lld MB)",
            "为 %2$@ 安装 %1$@\uff08%3$lld MB\uff09",
            key="install",
            locale="zh-Hans",
        )
        == []
    )
    assert (
        localization.validate_format_parity(
            "Progress: %lld%%",
            "进度\uff1a%lld%%",
            key="progress",
            locale="zh-Hans",
        )
        == []
    )
    problems = localization.validate_format_parity(
        "Version %@ (%lld files)",
        "版本 %@",
        key="version",
        locale="zh-Hans",
    )
    assert len(problems) == 1
    assert "mismatch" in problems[0]


def test_pseudolocalize_preserves_format_specifiers_and_markdown() -> None:
    source = "Update **%1$@** to version %2$@ (%lld%%)"
    pseudo = localization.pseudolocalize_text(source)
    assert pseudo.startswith("[")
    assert pseudo.endswith("]")
    assert "**" in pseudo
    assert (
        localization.validate_format_parity(
            source, pseudo, key=source, locale=localization.PSEUDO_LOCALE
        )
        == []
    )


def test_xlsx_export_and_import_round_trip_and_rejects_bad_specifiers(
    tmp_path: Path,
) -> None:
    loc_dir = tmp_path / "Resources/Localization"
    loc_dir.mkdir(parents=True)
    localization.save_xcstrings(
        loc_dir / "Localizable.xcstrings",
        {
            "sourceLanguage": "en",
            "version": "1.0",
            "strings": {
                "Play": {
                    "comment": "Primary launch button",
                    "localizations": {
                        "en": {"stringUnit": {"state": "translated", "value": "Play"}}
                    },
                },
                "Version %@": {
                    "comment": "Version label",
                    "localizations": {
                        "en": {
                            "stringUnit": {"state": "translated", "value": "Version %@"}
                        }
                    },
                },
            },
        },
    )
    localization.save_xcstrings(
        loc_dir / "InfoPlist.xcstrings",
        {"sourceLanguage": "en", "version": "1.0", "strings": {}},
    )
    localization.save_xcstrings(
        loc_dir / "SupportArticles.xcstrings",
        {
            "sourceLanguage": "en",
            "version": "1.0",
            "strings": {
                "SV-ERR.step.1": {
                    "comment": "Step 1",
                    "localizations": {
                        "en": {
                            "stringUnit": {
                                "state": "translated",
                                "value": "Check your connection.",
                            }
                        }
                    },
                }
            },
        },
    )

    xlsx = tmp_path / "zh-Hans.xlsx"
    ui_count, support_count = l10n.export_workbook(tmp_path, "zh-Hans", xlsx)
    assert ui_count == 2
    assert support_count == 1

    # Fill valid translations and verify import.
    wb = openpyxl.load_workbook(xlsx)
    ui_sheet = wb[l10n.UI_SHEET_NAME]
    for row in ui_sheet.iter_rows(min_row=2):
        if row[6].value == "Play":
            row[4].value = "开始游戏"
        elif row[6].value == "Version %@":
            row[4].value = "版本 %@"
    support_sheet = wb[l10n.SUPPORT_SHEET_NAME]
    support_sheet.cell(2, 5).value = "检查您的网络连接。"
    wb.save(xlsx)

    counts = l10n.import_workbook(tmp_path, "zh-Hans", xlsx)
    assert counts["Localizable"] == 2
    assert counts["SupportArticles"] == 1
    assert localization.validate_catalog(loc_dir / "Localizable.xcstrings") == []

    # Now introduce a broken placeholder and verify import fails without mutating.
    wb = openpyxl.load_workbook(xlsx)
    for row in wb[l10n.UI_SHEET_NAME].iter_rows(min_row=2):
        if row[6].value == "Version %@":
            row[4].value = "版本 %lld"
    wb.save(xlsx)

    with pytest.raises(RuntimeError, match="validation errors"):
        l10n.import_workbook(tmp_path, "zh-Hans", xlsx)


def test_xlsx_import_leaves_untouched_needs_review_rows_alone(tmp_path: Path) -> None:
    loc_dir = tmp_path / "Resources/Localization"
    loc_dir.mkdir(parents=True)
    catalog_path = loc_dir / "Localizable.xcstrings"
    localization.save_xcstrings(
        catalog_path,
        {
            "sourceLanguage": "en",
            "version": "1.0",
            "strings": {
                key: {
                    "localizations": {
                        "zh-Hans": {
                            "stringUnit": {"state": "needs_review", "value": value}
                        }
                    }
                }
                for key, value in (("Play", "开始"), ("Stop", "停"), ("Quit", "退出"))
            },
        },
    )
    xlsx = tmp_path / "zh-Hans.xlsx"
    l10n.export_workbook(tmp_path, "zh-Hans", xlsx)
    wb = openpyxl.load_workbook(xlsx)
    for row in wb[l10n.UI_SHEET_NAME].iter_rows(min_row=2):
        if row[6].value == "Stop":
            row[4].value = "停止"
        if row[6].value == "Quit":
            row[0].value = "Translated"
    wb.save(xlsx)

    counts = l10n.import_workbook(tmp_path, "zh-Hans", xlsx)

    assert counts["Localizable"] == 2
    strings = localization.load_xcstrings(catalog_path)["strings"]
    assert {
        key: entry["localizations"]["zh-Hans"]["stringUnit"]
        for key, entry in strings.items()
    } == {
        "Play": {"state": "needs_review", "value": "开始"},
        "Stop": {"state": "translated", "value": "停止"},
        "Quit": {"state": "translated", "value": "退出"},
    }


def test_stage_localized_support_articles_renders_translated_locales_only(
    tmp_path: Path,
) -> None:
    (tmp_path / "scripts/config").mkdir(parents=True)
    (tmp_path / "scripts/config/support-codes.json").write_text(
        json.dumps(
            {
                "codes": [
                    {
                        "code": "SV-ERR",
                        "swiftName": "serviceError",
                        "domain": "service",
                        "title": "Game service error",
                        "status": "active",
                        "summary": "The game service reported an error.",
                        "action": "Wait.",
                        "allowsRetry": True,
                        "allowsRepair": False,
                        "causes": ["Maintenance."],
                        "steps": ["Check connection."],
                        "report": "Include network info.",
                        "legacy": [],
                    }
                ]
            }
        ),
        encoding="utf-8",
    )
    loc_dir = tmp_path / "Resources/Localization"
    loc_dir.mkdir(parents=True)
    localization.save_xcstrings(
        loc_dir / "SupportArticles.xcstrings",
        {
            "sourceLanguage": "en",
            "version": "1.0",
            "strings": {
                "support.heading.what_you_can_do": {
                    "localizations": {
                        "zh-Hans": {
                            "stringUnit": {"state": "translated", "value": "解决方法"}
                        }
                    }
                },
                "SV-ERR.step.1": {
                    "localizations": {
                        "zh-Hans": {
                            "stringUnit": {
                                "state": "translated",
                                "value": "检查网络连接。",
                            }
                        }
                    }
                },
            },
        },
    )

    out_dir = tmp_path / "SupportArticles"
    locales = localization.stage_localized_support_articles(tmp_path, out_dir)
    assert locales == ("zh-Hans",)
    rendered = (out_dir / "zh-Hans/sv-err.md").read_text(encoding="utf-8")
    assert "<!-- recovery-start -->" in rendered
    assert "## 解决方法" in rendered
    assert "1. 检查网络连接。" in rendered
    assert rendered.endswith("Then choose **Help → Save Diagnostics…**.\n")


def test_tracked_string_catalogs_are_valid() -> None:
    for rel_path in (
        localization.LOCALIZABLE_CATALOG,
        localization.INFO_PLIST_CATALOG,
        localization.SUPPORT_ARTICLES_CATALOG,
    ):
        path = PROJECT_DIR / rel_path
        assert path.is_file(), f"Missing catalog {rel_path}"
        assert localization.validate_catalog(path) == []

    if shutil.which("xcrun") is not None:
        with tempfile.TemporaryDirectory() as temp:
            compiled = localization.compile_localization_catalogs(
                PROJECT_DIR, Path(temp), include_pseudo=True
            )
            assert "en" in compiled
            assert localization.PSEUDO_LOCALE in compiled
