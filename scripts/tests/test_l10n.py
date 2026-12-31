# SPDX-License-Identifier: MPL-2.0

import shutil
import tempfile
from pathlib import Path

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


def test_stage_localized_support_articles_renders_translated_locales_only(
    tmp_path: Path,
) -> None:
    (tmp_path / "scripts/config").mkdir(parents=True)
    (tmp_path / "scripts/config/support-codes.toml").write_text(
        """\
[[codes]]
code = "SV-ERR"
swiftName = "serviceError"
domain = "service"
title = "Game service error"
status = "active"
summary = "The game service reported an error."
action = "Wait."
allowsRetry = true
allowsRepair = false
causes = ["Maintenance."]
steps = ["Check connection."]
report = "Include network info."
legacy = []
""",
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
