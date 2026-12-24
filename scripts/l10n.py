#!/usr/bin/env -S uv run --locked
# SPDX-License-Identifier: MPL-2.0

"""Extract, export (.xlsx), import, inspect, and validate launcher localizations."""

from __future__ import annotations

import json
import shutil
import tempfile
from pathlib import Path
from typing import Annotated, Any

import openpyxl
import typer
from lib.common import PROJECT_DIR, fail, run, run_main
from lib.console import info, make_app, stdout, success
from lib.localization import (
    INFO_PLIST_CATALOG,
    LOCALIZABLE_CATALOG,
    PSEUDO_LOCALE,
    SUPPORT_ARTICLES_CATALOG,
    compile_localization_catalogs,
    english_value_for_entry,
    extract_format_specifiers,
    load_xcstrings,
    save_xcstrings,
    validate_catalog,
    validate_format_parity,
)
from lib.project_config import SUPPORT_CODE_CATALOG
from openpyxl.styles import Alignment, Font, PatternFill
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

DEFAULT_EXPORT_DIR = Path(".build/l10n")
UI_SHEET_NAME = "Launcher UI"
SUPPORT_SHEET_NAME = "Troubleshooting Articles"
GUIDE_SHEET_NAME = "Guide & Glossary"

STARTER_GLOSSARY: tuple[tuple[str, str, str], ...] = (
    ("Arknights", "明日方舟", "Official game title"),
    (
        "Arknights Client",
        "Arknights Client",
        "Keep app product name in English (or pair with subtitle)",
    ),
    ("Global", "国际服", "Yostar Global server"),
    ("Japan", "日服", "Yostar Japan server"),
    ("Korea", "韩服", "Yostar Korea server"),
    ("Taiwan", "繁中服", "Gryphline Taiwan server"),
    ("China", "官服", "Hypergryph Mainland China (official) server"),
    ("China (Bilibili)", "B服", "Hypergryph Mainland China (Bilibili) server"),
    ("Server", "服务器", "Game server / region"),
    (
        "Game environment",
        "游戏环境",
        "Wine prefix storing sign-ins and Windows settings",
    ),
    ("Runtime", "运行环境", "Managed Wine + DXMT runtime bundle"),
    ("Sign-in window", "登录窗口", "Embedded publisher sign-in / notices window"),
    ("Operator", "干员", "Arknights character / operator"),
    ("Daily reset", "每日刷新", "04:00 server daily reset"),
    (
        "Support code",
        "支持代码",
        "Keep code identifiers like SV-ERR / IN-DLD in English",
    ),
    ("Game Mode", "游戏模式", "macOS Game Mode"),
    ("Battery Saver", "省电模式", "Launcher Battery Saver mode"),
    ("MetalFX", "MetalFX", "Keep Apple technology names in English"),
    ("Rosetta 2", "Rosetta 2", "Keep Apple technology names in English"),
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
    """Sync `Resources/Localization/SupportArticles.xcstrings` from `support-codes.json`."""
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


def _placeholder_summary(english: str) -> str:
    specs = extract_format_specifiers(english)
    if not specs:
        return ""
    return ", ".join(
        f"%{pos}${kind}" if len(specs) > 1 else f"%{kind}" for pos, kind in specs
    )


def export_workbook(
    project: Path,
    locale: str,
    destination: Path,
    *,
    only_pending: bool = False,
    include_support: bool = True,
) -> tuple[int, int]:
    """Export translatable UI and optional support-article rows into a styled `.xlsx` workbook."""
    workbook = openpyxl.Workbook()
    header_fill = PatternFill("solid", fgColor="1E293B")
    header_font = Font(bold=True, color="FFFFFF")
    status_fills = {
        "Untranslated": PatternFill("solid", fgColor="FEF3C7"),
        "Needs Review": PatternFill("solid", fgColor="DBEAFE"),
        "Translated": PatternFill("solid", fgColor="DCFCE7"),
    }
    wrap = Alignment(vertical="top", wrap_text=True)

    # Sheet 1: Guide & Glossary
    guide = workbook.active
    assert guide is not None
    guide.title = GUIDE_SHEET_NAME
    guide.append(["Arknights Client — Translator Guide"])
    guide["A1"].font = Font(bold=True, size=14)
    instructions = [
        (
            "How to translate",
            f"Fill in the 'Translation ({locale})' column on the '{UI_SHEET_NAME}' tab (and optionally '{SUPPORT_SHEET_NAME}'). Save and email the file back — no Git or coding required.",
        ),
        (
            "Placeholders",
            "Keep tokens like %@, %lld, %1$@, %2$@ exact. You may reorder positional tokens (%1$@, %2$@) to fit natural grammar.",
        ),
        (
            "Formatting",
            "Keep Markdown **bold** markers and ellipses (…) intact. Do not translate error codes (SV-ERR, IN-DLD) or brand names.",
        ),
        (
            "Status colors",
            "Yellow = Untranslated, Blue = English changed (Needs Review), Green = Translated. If a blue translation still fits, change its Status to Translated.",
        ),
    ]
    for title, text in instructions:
        guide.append([title, text])
    guide.append([])
    guide.append(
        [
            "English Term",
            "Suggested zh-Hans" if locale == "zh-Hans" else f"Glossary ({locale})",
            "Notes",
        ]
    )
    glossary_header_row = guide.max_row
    for col in range(1, 4):
        cell = guide.cell(glossary_header_row, col)
        cell.fill = header_fill
        cell.font = header_font
    for eng, zh, note in STARTER_GLOSSARY:
        guide.append([eng, zh if locale == "zh-Hans" else "", note])
    guide.column_dimensions["A"].width = 24
    guide.column_dimensions["B"].width = 48
    guide.column_dimensions["C"].width = 56
    for row in guide.iter_rows(min_row=2, max_col=3):
        for cell in row:
            cell.alignment = wrap

    def populate_sheet(
        sheet_title: str,
        catalog_specs: tuple[tuple[str, Path], ...],
    ) -> int:
        sheet = workbook.create_sheet(sheet_title)
        headers = [
            "Status",
            "Area / Context",
            "English",
            "Placeholders",
            f"Translation ({locale})",
            "Translator Notes",
            "Key",
            "Catalog",
        ]
        sheet.append(headers)
        for col_idx in range(1, len(headers) + 1):
            cell = sheet.cell(1, col_idx)
            cell.fill = header_fill
            cell.font = header_font
        sheet.freeze_panes = "A2"

        count = 0
        for catalog_name, rel_path in catalog_specs:
            path = project / rel_path
            if not path.is_file():
                continue
            catalog = load_xcstrings(path)
            for key, entry in sorted(catalog.get("strings", {}).items()):
                if not isinstance(entry, dict):
                    continue
                if (
                    entry.get("shouldTranslate") is False
                    or entry.get("extractionState") == "stale"
                ):
                    continue
                status, existing = _row_status(entry, locale)
                if only_pending and status == "Translated":
                    continue
                english = english_value_for_entry(key, entry)
                comment = str(entry.get("comment", ""))
                placeholders = _placeholder_summary(english)
                sheet.append(
                    [
                        status,
                        comment,
                        english,
                        placeholders,
                        existing,
                        "",
                        key,
                        catalog_name,
                    ]
                )
                row_idx = sheet.max_row
                sheet.cell(row_idx, 1).fill = status_fills[status]
                for col_idx in range(1, len(headers) + 1):
                    sheet.cell(row_idx, col_idx).alignment = wrap
                count += 1

        widths = {
            "A": 15,
            "B": 32,
            "C": 48,
            "D": 16,
            "E": 48,
            "F": 28,
            "G": 34,
            "H": 16,
        }
        for col, width in widths.items():
            sheet.column_dimensions[col].width = width
        return count

    ui_count = populate_sheet(
        UI_SHEET_NAME,
        (("Localizable", LOCALIZABLE_CATALOG), ("InfoPlist", INFO_PLIST_CATALOG)),
    )
    support_count = (
        populate_sheet(
            SUPPORT_SHEET_NAME, (("SupportArticles", SUPPORT_ARTICLES_CATALOG),)
        )
        if include_support
        else 0
    )

    destination.parent.mkdir(parents=True, exist_ok=True)
    workbook.save(destination)
    return ui_count, support_count


def import_workbook(
    project: Path,
    locale: str,
    source_file: Path,
) -> dict[str, int]:
    """Validate and merge translations from an `.xlsx` workbook into `.xcstrings` catalogs."""
    if locale in {"en", PSEUDO_LOCALE}:
        fail(f"cannot import translations for reserved locale {locale!r}")

    workbook = openpyxl.load_workbook(source_file, data_only=True)
    catalog_paths = {
        "Localizable": project / LOCALIZABLE_CATALOG,
        "InfoPlist": project / INFO_PLIST_CATALOG,
        "SupportArticles": project / SUPPORT_ARTICLES_CATALOG,
    }
    catalogs = {
        name: load_xcstrings(path)
        for name, path in catalog_paths.items()
        if path.is_file()
    }

    errors: list[str] = []
    updates: list[tuple[str, str, str]] = []
    for sheet_name in (UI_SHEET_NAME, SUPPORT_SHEET_NAME):
        if sheet_name not in workbook.sheetnames:
            continue
        sheet = workbook[sheet_name]
        rows = list(sheet.iter_rows(values_only=True))
        if not rows:
            continue
        header = [str(cell).strip() if cell is not None else "" for cell in rows[0]]
        try:
            status_col = header.index("Status")
            key_col = header.index("Key")
            catalog_col = header.index("Catalog")
            translation_col = next(
                idx for idx, name in enumerate(header) if name.startswith("Translation")
            )
        except ValueError, StopIteration:
            fail(
                f"sheet {sheet_name!r} is missing required Status/Key/Catalog/Translation columns"
            )

        for row_number, row in enumerate(rows[1:], start=2):
            key = row[key_col] if key_col < len(row) else None
            catalog_name = row[catalog_col] if catalog_col < len(row) else None
            translation = row[translation_col] if translation_col < len(row) else None
            if not key or not catalog_name or translation is None:
                continue
            translated_text = str(translation).strip()
            if not translated_text:
                continue
            catalog = catalogs.get(str(catalog_name))
            if catalog is None:
                errors.append(
                    f"{sheet_name} row {row_number}: unknown catalog {catalog_name!r}"
                )
                continue
            entry = catalog.get("strings", {}).get(str(key))
            if not isinstance(entry, dict):
                errors.append(f"{sheet_name} row {row_number}: unknown key {key!r}")
                continue
            english = english_value_for_entry(str(key), entry)
            parity = validate_format_parity(
                english,
                translated_text,
                key=str(key),
                locale=locale,
            )
            if parity:
                errors.extend(f"{sheet_name} row {row_number}: {msg}" for msg in parity)
                continue
            status, current = _row_status(entry, locale)
            confirmed = status == "Needs Review" and row[status_col] == "Translated"
            if translated_text == current.strip() and not confirmed:
                continue
            updates.append((str(catalog_name), str(key), translated_text))

    if errors:
        fail("import aborted due to validation errors:\n" + "\n".join(errors[:20]))

    counts: dict[str, int] = dict.fromkeys(catalogs, 0)
    for catalog_name, key, translated_text in updates:
        entry = catalogs[catalog_name]["strings"][key]
        locs = entry.setdefault("localizations", {})
        locs[locale] = {"stringUnit": {"state": "translated", "value": translated_text}}
        counts[catalog_name] += 1

    for catalog_name, count in counts.items():
        if count > 0:
            save_xcstrings(catalog_paths[catalog_name], catalogs[catalog_name])
    return counts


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


@app.command("export")
def cmd_export(
    locale: Annotated[
        str, typer.Argument(help="Target BCP-47 locale, e.g. zh-Hans, ja, ko.")
    ],
    only_pending: Annotated[
        bool,
        typer.Option(
            "--only-pending", help="Include only untranslated or needs-review strings."
        ),
    ] = False,
    include_support: Annotated[
        bool,
        typer.Option(
            "--include-support/--no-support",
            help="Include Troubleshooting Articles tab.",
        ),
    ] = True,
    out: Annotated[
        Path | None,
        typer.Option("--out", help="Output .xlsx path."),
    ] = None,
) -> None:
    """Export a translator-friendly .xlsx workbook for `locale`."""
    destination = out or (
        PROJECT_DIR / DEFAULT_EXPORT_DIR / f"arknights-client-{locale}.xlsx"
    )
    ui_count, support_count = export_workbook(
        PROJECT_DIR,
        locale,
        destination,
        only_pending=only_pending,
        include_support=include_support,
    )
    success(
        f"Exported {ui_count} UI row(s) and {support_count} troubleshooting row(s) to {destination}"
    )


@app.command("import")
def cmd_import(
    locale: Annotated[str, typer.Argument(help="Target BCP-47 locale, e.g. zh-Hans.")],
    file: Annotated[Path, typer.Argument(help="Completed .xlsx workbook to import.")],
) -> None:
    """Validate and merge a completed translator workbook into `.xcstrings`."""
    counts = import_workbook(PROJECT_DIR, locale, file)
    summary = ", ".join(f"{name}: {count}" for name, count in counts.items())
    success(f"Imported {locale} translations ({summary})")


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
