#!/usr/bin/env -S uv run --locked
# SPDX-License-Identifier: MPL-2.0

"""Extract, inspect, and validate launcher localizations."""

from __future__ import annotations

import json
import shutil
import tempfile
from pathlib import Path
from typing import Any

from lib.common import PROJECT_DIR, fail, run, run_main
from lib.console import info, make_app, stdout, success
from lib.localization import (
    INFO_PLIST_CATALOG,
    LOCALIZABLE_CATALOG,
    SUPPORT_ARTICLES_CATALOG,
    compile_localization_catalogs,
    english_value_for_entry,
    load_xcstrings,
    save_xcstrings,
    validate_catalog,
)
from lib.project_config import SUPPORT_CODE_CATALOG
from rich.table import Table
from support_codes import (
    DIAGNOSTICS_NOTE,
    REPAIR_NOTE,
    REPORT_FORM_NOTE,
    REPORT_HEADING,
    RETRY_NOTE,
    STEPS_HEADING,
    load_catalog,
)

SUPPORT_SHARED_STRINGS: tuple[tuple[str, str, str], ...] = (
    (
        "support.heading.what_you_can_do",
        STEPS_HEADING,
        "Recovery section heading in error modals",
    ),
    (
        "support.heading.report",
        REPORT_HEADING,
        "Report section heading in error modals",
    ),
    ("support.note.retry", RETRY_NOTE, "Shown when the error supports Retry"),
    ("support.note.repair", REPAIR_NOTE, "Shown when the error supports Repair"),
    (
        "support.note.report_form",
        REPORT_FORM_NOTE,
        "Guidance to open Help → Report a Problem…",
    ),
    (
        "support.note.diagnostics",
        DIAGNOSTICS_NOTE,
        "Guidance to save diagnostics when asked",
    ),
)


def sync_support_articles_catalog(project: Path) -> int:
    """Sync `Resources/Localization/SupportArticles.xcstrings` from `support-codes.toml`."""
    codes_path = project / SUPPORT_CODE_CATALOG
    catalog_path = project / SUPPORT_ARTICLES_CATALOG
    catalog = (
        load_xcstrings(catalog_path)
        if catalog_path.is_file()
        else {"sourceLanguage": "en", "strings": {}, "version": "1.0"}
    )
    existing_strings: dict[str, Any] = catalog.setdefault("strings", {})
    parsed = load_catalog(codes_path)

    desired: dict[str, tuple[str, str]] = {}
    for key, text, note in SUPPORT_SHARED_STRINGS:
        desired[key] = (text, note)
    for entry in parsed.active:
        desired[f"{entry.code}.title"] = (
            entry.title,
            f"Support code {entry.code} ({entry.domain}) title",
        )
        desired[f"{entry.code}.summary"] = (
            entry.summary,
            f"Support code {entry.code} one-line summary",
        )
        for index, step in enumerate(entry.steps, start=1):
            desired[f"{entry.code}.step.{index}"] = (
                step,
                f"Support code {entry.code} recovery step {index}",
            )
        desired[f"{entry.code}.report"] = (
            entry.report,
            f"Support code {entry.code} bug-report note",
        )

    for key, (english_text, comment) in desired.items():
        current = existing_strings.get(key)
        if not isinstance(current, dict):
            existing_strings[key] = {
                "comment": comment,
                "extractionState": "extracted_with_value",
                "localizations": {
                    "en": {"stringUnit": {"state": "translated", "value": english_text}}
                },
            }
            continue
        previous_en = english_value_for_entry(key, current)
        current["comment"] = comment
        current["extractionState"] = "extracted_with_value"
        locs = current.setdefault("localizations", {})
        locs["en"] = {"stringUnit": {"state": "translated", "value": english_text}}
        if previous_en != english_text:
            for locale, loc_data in locs.items():
                if locale == "en" or not isinstance(loc_data, dict):
                    continue
                unit = loc_data.get("stringUnit")
                if isinstance(unit, dict) and unit.get("state") == "translated":
                    unit["state"] = "needs_review"

    for key, current in existing_strings.items():
        if key not in desired and isinstance(current, dict):
            current["extractionState"] = "stale"

    save_xcstrings(catalog_path, catalog)
    return len(desired)


def extract_swift_catalog(project: Path) -> int:
    """Run Swift compiler localized-string emission and sync into `Localizable.xcstrings`."""
    catalog_path = project / LOCALIZABLE_CATALOG
    if not catalog_path.is_file():
        save_xcstrings(
            catalog_path,
            {"sourceLanguage": "en", "strings": {}, "version": "1.0"},
        )

    sources_prefix = str((project / "Sources").resolve())
    with tempfile.TemporaryDirectory(prefix="arknights-stringsdata-") as temp:
        stringsdata_dir = Path(temp)
        info("Extracting compiler-verified localized strings from Sources/")
        run(
            [
                "swift",
                "build",
                "--arch",
                "arm64",
                "-Xswiftc",
                "-emit-localized-strings",
                "-Xswiftc",
                "-emit-localized-strings-path",
                "-Xswiftc",
                str(stringsdata_dir),
            ],
            cwd=project,
            capture=True,
        )

        # Keep only our own repository's Swift sources, excluding third-party packages.
        project_files: list[Path] = []
        key_areas: dict[str, set[str]] = {}
        for path in sorted(stringsdata_dir.glob("*.stringsdata")):
            payload = json.loads(path.read_text(encoding="utf-8"))
            source = str(payload.get("source", ""))
            if not source.startswith(sources_prefix):
                continue
            tables = payload.get("tables")
            if not isinstance(tables, dict) or not tables:
                continue
            project_files.append(path)
            rel_source = Path(source).resolve().relative_to(project / "Sources")
            area = f"{rel_source.parts[0]} / {rel_source.name}"
            for entries in tables.values():
                if not isinstance(entries, list):
                    continue
                for item in entries:
                    if isinstance(item, dict) and isinstance(item.get("key"), str):
                        key_areas.setdefault(item["key"], set()).add(area)

        if not project_files:
            fail("swift build emitted no project .stringsdata files")

        run(
            [
                "xcrun",
                "xcstringstool",
                "sync",
                str(catalog_path),
                "--stringsdata",
                *(str(path) for path in project_files),
            ],
            cwd=project,
            capture=True,
        )

    catalog = load_xcstrings(catalog_path)
    strings = catalog.get("strings", {})
    for key, entry in list(strings.items()):
        if not isinstance(entry, dict):
            continue
        if entry.get("extractionState") == "stale":
            locs = entry.get("localizations")
            has_other_locales = isinstance(locs, dict) and any(
                lang != "en" for lang in locs
            )
            if not has_other_locales:
                del strings[key]
                continue
        # Remove empty or trivial placeholder-only keys that offer nothing to translate.
        if key == "" or key in {"—", "\u00d7", "%@", "%lld", "%lld%%"}:
            entry["shouldTranslate"] = False
        if not entry.get("comment") and key in key_areas:
            areas = sorted(key_areas[key])
            entry["comment"] = "Area: " + ", ".join(areas[:3])
        locs = entry.setdefault("localizations", {})
        if "en" not in locs:
            locs["en"] = {"stringUnit": {"state": "translated", "value": key}}
    save_xcstrings(catalog_path, catalog)
    return len(
        [
            entry
            for entry in strings.values()
            if isinstance(entry, dict)
            and entry.get("shouldTranslate") is not False
            and entry.get("extractionState") != "stale"
        ]
    )


def _row_status(entry: dict[str, Any], locale: str) -> tuple[str, str]:
    locs = entry.get("localizations")
    if isinstance(locs, dict):
        loc_data = locs.get(locale)
        if isinstance(loc_data, dict):
            unit = loc_data.get("stringUnit")
            if isinstance(unit, dict):
                value = str(unit.get("value", ""))
                state = str(unit.get("state", ""))
                if value and state == "needs_review":
                    return "Needs Review", value
                if value:
                    return "Translated", value
    return "Untranslated", ""


app = make_app(__doc__, no_args_is_help=True)


@app.command("extract")
def cmd_extract() -> None:
    """Extract compiler-verified Swift keys and sync SupportArticles.xcstrings."""
    ui_keys = extract_swift_catalog(PROJECT_DIR)
    support_keys = sync_support_articles_catalog(PROJECT_DIR)
    success(
        f"Extracted {ui_keys} UI key(s) into {LOCALIZABLE_CATALOG} and "
        f"{support_keys} key(s) into {SUPPORT_ARTICLES_CATALOG}"
    )


@app.command("status")
def cmd_status() -> None:
    """Show translation coverage per locale across all catalogs."""
    table = Table(title="Localization Coverage")
    table.add_column("Catalog")
    table.add_column("Locale")
    table.add_column("Translated", justify="right")
    table.add_column("Needs Review", justify="right")
    table.add_column("Missing", justify="right")
    table.add_column("Coverage", justify="right")

    for name, rel_path in (
        ("Localizable", LOCALIZABLE_CATALOG),
        ("InfoPlist", INFO_PLIST_CATALOG),
        ("SupportArticles", SUPPORT_ARTICLES_CATALOG),
    ):
        path = PROJECT_DIR / rel_path
        if not path.is_file():
            continue
        catalog = load_xcstrings(path)
        active = [
            entry
            for entry in catalog.get("strings", {}).values()
            if isinstance(entry, dict)
            and entry.get("shouldTranslate") is not False
            and entry.get("extractionState") != "stale"
        ]
        locales: set[str] = {"en"}
        for entry in active:
            locs = entry.get("localizations")
            if isinstance(locs, dict):
                locales.update(locs.keys())
        total = len(active)
        for locale in sorted(locales):
            translated = 0
            needs_review = 0
            for entry in active:
                status, _ = _row_status(entry, locale)
                if status == "Translated":
                    translated += 1
                elif status == "Needs Review":
                    needs_review += 1
            missing = total - translated - needs_review
            pct = f"{(translated / total * 100):.1f}%" if total else "100.0%"
            table.add_row(
                name, locale, str(translated), str(needs_review), str(missing), pct
            )
    stdout.print(table)


@app.command("check")
def cmd_check() -> None:
    """Validate catalog schema, format specifiers, and compilation (when xcrun is available)."""
    problems: list[str] = []
    for rel_path in (LOCALIZABLE_CATALOG, INFO_PLIST_CATALOG, SUPPORT_ARTICLES_CATALOG):
        path = PROJECT_DIR / rel_path
        if not path.is_file():
            problems.append(f"missing required catalog: {rel_path}")
            continue
        problems.extend(validate_catalog(path))
    if problems:
        fail("localization validation failed:\n" + "\n".join(problems))

    if shutil.which("xcrun") is not None:
        with tempfile.TemporaryDirectory(prefix="l10n-check-") as temp:
            compiled = compile_localization_catalogs(
                PROJECT_DIR, Path(temp), include_pseudo=True
            )
            info(f"Compiled {len(compiled)} locale(s): {', '.join(compiled)}")
    success("Localization catalogs passed validation")


if __name__ == "__main__":
    run_main(app)
