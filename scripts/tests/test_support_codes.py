# SPDX-License-Identifier: MPL-2.0

import pytest
from lib.common import PROJECT_DIR, ScriptError
from lib.project_config import SUPPORT_CODE_CATALOG
from support_codes import check, load_catalog, parse_catalog

RETIRED_CODES = {
    "VIRGA",
    "PEBBLE",
    "GABBRO",
    "BASALT",
    "SCREE",
    "LIMPET",
    "WHELK",
    "SEPIA",
    "ANEMONE",
    "NARWHAL",
    "CRUX",
}


def _entry(**overrides: object) -> dict[str, object]:
    return {
        "code": "IN-DLD",
        "swiftName": "downloadDamaged",
        "domain": "installation",
        "title": "Download damaged",
        "status": "active",
        "summary": "The download is damaged.",
        "action": "Retry the download.",
        "allowsRetry": True,
        "allowsRepair": False,
        "causes": ["The download stopped early."],
        "steps": ["Retry the download."],
        "report": "The download failed.",
        "legacy": [],
        **overrides,
    }


def test_committed_outputs_and_retired_codes_match_catalog() -> None:
    assert check(PROJECT_DIR) == []
    catalog = load_catalog(PROJECT_DIR / SUPPORT_CODE_CATALOG)
    assert set(catalog.legacy_codes) == RETIRED_CODES


@pytest.mark.parametrize(
    ("change", "message"),
    [
        ({"code": "IN-DL"}, "XX-XXX"),
        ({"code": "SV-DLD"}, "code prefix must match its domain"),
        ({"swiftName": "Download"}, "lowerCamelCase"),
        ({"summary": 'Quoted "text".'}, "plain ASCII"),
        ({"legacy": ["IN-DLD"]}, "uppercase letters only"),
    ],
)
def test_invalid_entries_fail(change: dict[str, object], message: str) -> None:
    with pytest.raises(ScriptError, match=message):
        parse_catalog({"codes": [_entry(**change)]}, "catalog")


def test_duplicate_codes_fail() -> None:
    with pytest.raises(ScriptError, match="codes must be unique"):
        parse_catalog({"codes": [_entry(), _entry(swiftName="other")]}, "catalog")
