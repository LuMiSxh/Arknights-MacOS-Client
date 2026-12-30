# SPDX-License-Identifier: MPL-2.0

"""Subset the bundled title font to the Chinese characters that the app catalogs use."""

import hashlib
import tempfile
from collections.abc import Iterator
from pathlib import Path

import fontTools
from fontTools import subset
from fontTools.ttLib import TTFont

from lib.common import copy_file, remove_path, require_file
from lib.console import warning
from lib.localization import (
    INFO_PLIST_CATALOG,
    LOCALIZABLE_CATALOG,
    SUPPORT_ARTICLES_CATALOG,
    load_xcstrings,
)
from lib.project_config import FONT_DIRECTORY

# The source font and its subset in the app bundle have the same file name.
TITLE_FONT_NAME = "GlowSansSC-Condensed-Bold.otf"
TITLE_FONT_SOURCE = FONT_DIRECTORY / TITLE_FONT_NAME
TITLE_FONT_CATALOGS = (
    LOCALIZABLE_CATALOG,
    INFO_PLIST_CATALOG,
    SUPPORT_ARTICLES_CATALOG,
)
CHINESE_LOCALE = "zh-Hans"
# Swift uses the font only for ideographs, CJK punctuation, and full-width forms, all from here up.
FIRST_CJK_CODE_POINT = 0x2E80
CACHE_DIRECTORY_NAME = "title-font"
# Bump when the subset options change, so that a cached subset made with older options is not reused.
SUBSET_OPTIONS_VERSION = 1
# Copyright, family and style names, PostScript name, and the license text and URL.
KEPT_NAME_IDS = [0, 1, 2, 4, 6, 13, 14]


def _unit_values(node: object) -> Iterator[str]:
    """Yield every `stringUnit` value below `node`, including plural, device, and substitution variations."""
    if not isinstance(node, dict):
        return
    unit = node.get("stringUnit")
    if isinstance(unit, dict) and isinstance(unit.get("value"), str):
        yield unit["value"]
    for child in node.values():
        yield from _unit_values(child)


def chinese_characters(project: Path) -> str:
    """Return the sorted CJK characters of every zh-Hans value in the app catalogs."""
    characters: set[str] = set()
    for relative in TITLE_FONT_CATALOGS:
        path = project / relative
        if not path.is_file():
            continue
        for entry in load_xcstrings(path)["strings"].values():
            if not isinstance(entry, dict) or not isinstance(
                entry.get("localizations"), dict
            ):
                continue
            for text in _unit_values(entry["localizations"].get(CHINESE_LOCALE)):
                characters.update(text)
    return "".join(sorted(c for c in characters if ord(c) >= FIRST_CJK_CODE_POINT))


def subset_key(source: bytes, characters: str) -> str:
    """Return the cache name of the subset of `source` that holds `characters`."""
    digest = hashlib.sha256(source)
    digest.update(
        f"\0{fontTools.version}\0{SUBSET_OPTIONS_VERSION}\0{characters}".encode()
    )
    return digest.hexdigest()


def _report_missing(source: Path, characters: str) -> None:
    with TTFont(source) as font:
        cmap = font.getBestCmap()
    missing = "".join(c for c in characters if ord(c) not in cmap)
    if missing:
        warning(f"the title font has no glyph for these characters: {missing}")


def _write_subset(source: Path, characters: str, destination: Path) -> None:
    options = subset.Options()
    options.name_IDs = KEPT_NAME_IDS
    options.recalc_timestamp = False
    with TTFont(source, recalcBBoxes=False, recalcTimestamp=False) as font:
        subsetter = subset.Subsetter(options=options)
        subsetter.populate(unicodes=[ord(c) for c in characters])
        subsetter.subset(font)
        font.save(destination)


def title_font_subset(project: Path, build_directory: Path) -> Path | None:
    """Return the cached subset for the zh-Hans characters, or None when no Chinese text uses it.

    The subset is built only on a cache miss. A character that the font lacks is reported
    and left out of the subset.
    """
    characters = chinese_characters(project)
    if not characters:
        return None
    source = require_file(project / TITLE_FONT_SOURCE)
    _report_missing(source, characters)
    cache = build_directory / CACHE_DIRECTORY_NAME
    destination = cache / f"{subset_key(source.read_bytes(), characters)}.otf"
    if not destination.is_file():
        cache.mkdir(parents=True, exist_ok=True)
        with tempfile.NamedTemporaryFile(
            dir=cache, suffix=".part", delete=False
        ) as handle:
            partial = Path(handle.name)
        try:
            _write_subset(source, characters, partial)
            partial.replace(destination)
        finally:
            partial.unlink(missing_ok=True)
    return destination


def stage_title_font(project: Path, resources: Path, build_directory: Path) -> None:
    """Stage the subset as `TITLE_FONT_NAME` in `resources`, replacing an older copy.

    Nothing is staged when no zh-Hans value uses a CJK character.
    """
    staged = resources / TITLE_FONT_NAME
    remove_path(staged)
    subset_path = title_font_subset(project, build_directory)
    if subset_path is not None:
        copy_file(subset_path, staged)
