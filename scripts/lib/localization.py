# SPDX-License-Identifier: MPL-2.0

"""Shared Apple String Catalog (`.xcstrings`) compilation, validation, and pseudolocalization."""

from __future__ import annotations

import json
import re
import tempfile
from collections import Counter
from pathlib import Path
from typing import Any

from lib.common import fail, run

LOCALIZATION_DIRECTORY = Path("Resources/Localization")
LOCALIZABLE_CATALOG = LOCALIZATION_DIRECTORY / "Localizable.xcstrings"
INFO_PLIST_CATALOG = LOCALIZATION_DIRECTORY / "InfoPlist.xcstrings"
SUPPORT_ARTICLES_CATALOG = LOCALIZATION_DIRECTORY / "SupportArticles.xcstrings"
PSEUDO_LOCALE = "en-XA"

# Matches Swift / Foundation printf format specifiers including positional indices (e.g. %1$@).
FORMAT_SPECIFIER_PATTERN = re.compile(
    r"%(?:(?P<pos>\d+)\$)?[-+#0 ]*(?:\d+|\*)?(?:\.(?:\d+|\*))?"
    r"(?:hh|h|ll|l|q|z|t|j)?(?P<type>[@dDuUxXoOfeEgGcCsSpaf%])"
)
_PSEUDO_TOKEN_PATTERN = re.compile(
    r"(%(?:\d+\$)?[-+#0 ]*(?:\d+|\*)?(?:\.(?:\d+|\*))?(?:hh|h|ll|l|q|z|t|j)?[@dDuUxXoOfeEgGcCsSpaf%]|\*\*|\\n)"
)
_ACCENT_MAP = str.maketrans(
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz",
    "ĄƁČĎĘƑĞĤĮĴĶŁMŇŐƤQŖŞŤŨVŴXŶŽąƀčďęƒğĥįĵķłmňőƥqŗşťũvŵxŷž",
)


def load_xcstrings(path: Path) -> dict[str, Any]:
    """Load and minimally validate an Apple `.xcstrings` JSON catalog."""
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        fail(f"could not read string catalog {path}: {error}")
    if not isinstance(data, dict) or not isinstance(data.get("strings"), dict):
        fail(f"invalid .xcstrings catalog structure in {path}")
    return data


def save_xcstrings(path: Path, catalog: dict[str, Any]) -> None:
    """Write an Apple `.xcstrings` file in Xcode-compatible deterministic JSON formatting."""
    path.parent.mkdir(parents=True, exist_ok=True)
    # Match Xcode's sorted-keys / space-before-colon JSON layout for minimal diffs.
    serialized = json.dumps(
        catalog,
        ensure_ascii=False,
        indent=2,
        sort_keys=True,
        separators=(",", " : "),
    )
    path.write_text(serialized + "\n", encoding="utf-8")


def english_value_for_entry(key: str, entry: dict[str, Any]) -> str:
    """Return the canonical English source string for a catalog entry."""
    localizations = entry.get("localizations")
    if isinstance(localizations, dict):
        english = localizations.get("en")
        if isinstance(english, dict):
            unit = english.get("stringUnit")
            if isinstance(unit, dict) and isinstance(unit.get("value"), str):
                return unit["value"]
    return key


def extract_format_specifiers(text: str) -> list[tuple[int, str]]:
    """Return sorted `(position, normalized_type)` pairs for every non-escaped specifier in `text`."""
    specifiers: list[tuple[int, str]] = []
    implicit_index = 1
    for match in FORMAT_SPECIFIER_PATTERN.finditer(text):
        spec_type = match.group("type")
        if spec_type == "%":
            continue
        pos_text = match.group("pos")
        if pos_text is not None:
            position = int(pos_text)
        else:
            position = implicit_index
            implicit_index += 1
        specifiers.append((position, spec_type))
    return sorted(specifiers)


def validate_format_parity(
    source_text: str,
    translated_text: str,
    *,
    key: str,
    locale: str,
) -> list[str]:
    """Return any format-specifier mismatches between English and a translated string."""
    expected = Counter(extract_format_specifiers(source_text))
    actual = Counter(extract_format_specifiers(translated_text))
    if expected == actual:
        return []
    return [
        (
            f"[{locale}] format specifier mismatch for {key!r}: "
            f"expected {sorted(expected.elements())}, got {sorted(actual.elements())}"
        )
    ]


def validate_catalog(path: Path) -> list[str]:
    """Validate format specifier parity and string-unit shape across all locales in `path`."""
    catalog = load_xcstrings(path)
    problems: list[str] = []
    strings = catalog.get("strings", {})
    for key, entry in sorted(strings.items()):
        if not isinstance(entry, dict):
            problems.append(f"{path.name}: entry {key!r} is not an object")
            continue
        if entry.get("shouldTranslate") is False:
            continue
        english = english_value_for_entry(key, entry)
        localizations = entry.get("localizations")
        if not isinstance(localizations, dict):
            continue
        for locale, loc_data in sorted(localizations.items()):
            if locale == "en" or not isinstance(loc_data, dict):
                continue
            unit = loc_data.get("stringUnit")
            if isinstance(unit, dict):
                value = unit.get("value")
                if not isinstance(value, str):
                    problems.append(
                        f"{path.name} [{locale}]: missing string value for {key!r}"
                    )
                    continue
                if value:
                    problems.extend(
                        validate_format_parity(english, value, key=key, locale=locale)
                    )
            variations = loc_data.get("variations")
            if isinstance(variations, dict):
                plural = variations.get("plural")
                if isinstance(plural, dict):
                    for form, form_data in sorted(plural.items()):
                        if not isinstance(form_data, dict):
                            continue
                        form_unit = form_data.get("stringUnit")
                        if isinstance(form_unit, dict) and isinstance(
                            form_unit.get("value"), str
                        ):
                            problems.extend(
                                validate_format_parity(
                                    english,
                                    form_unit["value"],
                                    key=f"{key}[plural.{form}]",
                                    locale=locale,
                                )
                            )
    return problems


def pseudolocalize_text(text: str) -> str:
    """Accent ASCII text, expand length ~25%, and bracket it while preserving format specifiers."""
    if not text:
        return text
    parts: list[str] = []
    for token in _PSEUDO_TOKEN_PATTERN.split(text):
        if not token:
            continue
        if _PSEUDO_TOKEN_PATTERN.fullmatch(token):
            parts.append(token)
        else:
            parts.append(token.translate(_ACCENT_MAP))
    transformed = "".join(parts)
    pad_len = max(1, min(6, len(text) // 12))
    padding = "!" * pad_len
    return f"[{transformed} {padding}]"


def catalog_with_pseudolocalization(catalog: dict[str, Any]) -> dict[str, Any]:
    """Return a copy of `catalog` with synthesized `en-XA` translations for dev/preview testing."""
    copied: dict[str, Any] = json.loads(json.dumps(catalog))
    strings = copied.get("strings", {})
    for key, entry in strings.items():
        if not isinstance(entry, dict) or entry.get("shouldTranslate") is False:
            continue
        english = english_value_for_entry(key, entry)
        localizations = entry.setdefault("localizations", {})
        if not isinstance(localizations, dict):
            continue
        localizations[PSEUDO_LOCALE] = {
            "stringUnit": {
                "state": "translated",
                "value": pseudolocalize_text(english),
            }
        }
    return copied


def discover_catalog_locales(
    project: Path,
    *,
    include_pseudo: bool = False,
) -> tuple[str, ...]:
    """Return sorted locale codes present across compiled app catalogs, keeping English first."""
    locales: set[str] = {"en"}
    for rel_path in (LOCALIZABLE_CATALOG, INFO_PLIST_CATALOG):
        catalog_path = project / rel_path
        if not catalog_path.is_file():
            continue
        catalog = load_xcstrings(catalog_path)
        for entry in catalog.get("strings", {}).values():
            if not isinstance(entry, dict):
                continue
            locs = entry.get("localizations")
            if isinstance(locs, dict):
                for code, loc_data in locs.items():
                    if not isinstance(loc_data, dict):
                        continue
                    unit = loc_data.get("stringUnit")
                    if (isinstance(unit, dict) and unit.get("value")) or isinstance(
                        loc_data.get("variations"), dict
                    ):
                        locales.add(code)
    if include_pseudo:
        locales.add(PSEUDO_LOCALE)
    else:
        locales.discard(PSEUDO_LOCALE)
    return tuple(
        sorted(
            locales,
            key=lambda code: (
                0 if code == "en" else (2 if code == PSEUDO_LOCALE else 1),
                code,
            ),
        )
    )


def compile_localization_catalogs(
    project: Path,
    output_directory: Path,
    *,
    include_pseudo: bool = False,
) -> tuple[str, ...]:
    """Compile `Localizable.xcstrings` and `InfoPlist.xcstrings` into `.lproj` bundles."""
    output_directory.mkdir(parents=True, exist_ok=True)
    # Remove stale `.lproj` directories so removed languages or dev-only `en-XA` never linger.
    for existing in output_directory.glob("*.lproj"):
        if existing.is_dir():
            for child in existing.rglob("*"):
                if child.is_file():
                    child.unlink()
            for child in sorted(existing.rglob("*"), reverse=True):
                if child.is_dir():
                    child.rmdir()
            existing.rmdir()

    with tempfile.TemporaryDirectory(prefix="xcstrings-compile-") as temp:
        temp_dir = Path(temp)
        for rel_path in (LOCALIZABLE_CATALOG, INFO_PLIST_CATALOG):
            source_path = project / rel_path
            if not source_path.is_file():
                continue
            catalog = load_xcstrings(source_path)
            if not catalog.get("strings"):
                continue
            if include_pseudo and rel_path == LOCALIZABLE_CATALOG:
                catalog = catalog_with_pseudolocalization(catalog)
            staged_catalog = temp_dir / source_path.name
            save_xcstrings(staged_catalog, catalog)
            run(
                [
                    "xcrun",
                    "xcstringstool",
                    "compile",
                    staged_catalog,
                    "--output-directory",
                    output_directory,
                ],
                capture=True,
            )

    compiled = {
        path.stem
        for path in output_directory.glob("*.lproj")
        if path.is_dir() and (include_pseudo or path.stem != PSEUDO_LOCALE)
    }
    compiled.add("en")
    return tuple(
        sorted(
            compiled,
            key=lambda code: (
                0 if code == "en" else (2 if code == PSEUDO_LOCALE else 1),
                code,
            ),
        )
    )


def stage_localized_support_articles(
    project: Path,
    support_articles_dir: Path,
) -> tuple[str, ...]:
    """Render localized `SupportArticles/<lang>/<code>.md` files from `SupportArticles.xcstrings`."""
    catalog_path = project / SUPPORT_ARTICLES_CATALOG
    codes_path = project / "scripts/config/support-codes.json"
    if not catalog_path.is_file() or not codes_path.is_file():
        return ()

    catalog = load_xcstrings(catalog_path)
    strings = catalog.get("strings", {})
    if not strings:
        return ()

    raw_codes = json.loads(codes_path.read_text(encoding="utf-8"))
    active_entries = [
        entry
        for entry in raw_codes.get("codes", [])
        if isinstance(entry, dict) and entry.get("status") == "active"
    ]

    def translated_value(key: str, locale: str, default: str) -> str:
        entry = strings.get(key)
        if not isinstance(entry, dict):
            return default
        locs = entry.get("localizations")
        if not isinstance(locs, dict):
            return default
        loc_data = locs.get(locale)
        if not isinstance(loc_data, dict):
            return default
        unit = loc_data.get("stringUnit")
        if (
            isinstance(unit, dict)
            and isinstance(unit.get("value"), str)
            and unit["value"]
        ):
            return unit["value"]
        return default

    locales: set[str] = set()
    for entry in strings.values():
        if not isinstance(entry, dict):
            continue
        locs = entry.get("localizations")
        if isinstance(locs, dict):
            for code, loc_data in locs.items():
                if code == "en" or not isinstance(loc_data, dict):
                    continue
                unit = loc_data.get("stringUnit")
                if isinstance(unit, dict) and unit.get("value"):
                    locales.add(code)

    staged_locales: list[str] = []
    for locale in sorted(locales):
        written_any = False
        heading_steps = translated_value(
            "support.heading.what_you_can_do", locale, "What you can do"
        )
        heading_report = translated_value(
            "support.heading.report", locale, "Report the problem"
        )
        retry_note = translated_value(
            "support.note.retry",
            locale,
            "Select **Retry** after you finish these steps. Retry repeats the failed operation. It keeps valid downloads and game files.",
        )
        repair_note = translated_value(
            "support.note.repair",
            locale,
            "If the steps do not help, select **Repair**. Repair checks the installed game files and asks you to confirm before it changes them.",
        )
        report_form = translated_value(
            "support.note.report_form",
            locale,
            "Choose **Help → Report a Problem…** if these steps do not solve the problem. The report adds the code, the launcher version, and your Mac details.",
        )
        diagnostics_note = translated_value(
            "support.note.diagnostics",
            locale,
            "A maintainer can ask for a diagnostics file. Then choose **Help → Save Diagnostics…**",
        )

        locale_dir = support_articles_dir / locale
        for item in active_entries:
            code = str(item["code"])
            steps = list(item.get("steps", []))
            translated_steps = [
                translated_value(f"{code}.step.{idx}", locale, step)
                for idx, step in enumerate(steps, start=1)
            ]
            # Only emit a localized article once at least one step or report note is translated.
            report_text = translated_value(
                f"{code}.report", locale, str(item.get("report", ""))
            )
            if translated_steps == steps and report_text == item.get("report", ""):
                continue

            lines = [
                "<!-- recovery-start -->",
                f"## {heading_steps}",
                "",
                *(
                    f"{idx}. {text}"
                    for idx, text in enumerate(translated_steps, start=1)
                ),
                "",
            ]
            if item.get("allowsRetry"):
                lines += [retry_note, ""]
            if item.get("allowsRepair"):
                lines += [repair_note, ""]
            lines += [
                f"## {heading_report}",
                "",
                report_form,
                "",
                report_text,
                "",
                diagnostics_note,
                "",
            ]
            locale_dir.mkdir(parents=True, exist_ok=True)
            (locale_dir / f"{code.lower()}.md").write_text(
                "\n".join(lines), encoding="utf-8"
            )
            written_any = True
        if written_any:
            staged_locales.append(locale)
    return tuple(staged_locales)
