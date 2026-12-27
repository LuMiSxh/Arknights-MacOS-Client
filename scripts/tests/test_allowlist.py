# SPDX-License-Identifier: MPL-2.0

from pathlib import Path

from lib.allowlist import load_allowlist

DESIGN_RULES = frozenset({"raw-color", "numeric-radius"})
SLEEP_RULES = frozenset({"real-sleep"})
ENTRY = (
    'path = "Sources/A.swift"\nrule = "raw-color"\ncount = 1\nreason = "Shared pill."\n'
)


def write_allowlist(root: Path, text: str) -> Path:
    path = root / "lint-allowlist.toml"
    path.write_text(text, encoding="utf-8")
    return path


def test_entries_map_each_path_and_rule_to_its_count(tmp_path: Path) -> None:
    path = write_allowlist(
        tmp_path,
        """\
[[design-lint]]
path = "Sources/A.swift"
rule = "raw-color"
count = 2
reason = "Shared pill."

[[sleep-lint]]
path = "Tests/B.swift"
count = 1
reason = "Timeout bound."
""",
    )

    assert load_allowlist(path, "design-lint", DESIGN_RULES) == (
        {("Sources/A.swift", "raw-color"): 2},
        [],
    )
    assert load_allowlist(path, "sleep-lint", SLEEP_RULES) == (
        {("Tests/B.swift", "real-sleep"): 1},
        [],
    )


def test_malformed_entry_in_any_table_is_reported_for_every_lint(
    tmp_path: Path,
) -> None:
    path = write_allowlist(
        tmp_path,
        '[[try-lint]]\npath = "Sources/A.swift"\ncount = 0\nreason = "x"\n',
    )

    expected, problems = load_allowlist(path, "design-lint", DESIGN_RULES)

    assert expected == {}
    assert len(problems) == 1
    assert problems[0].startswith("lint-allowlist.toml: [[try-lint]] entry 1: count: ")


def test_unknown_table_is_reported(tmp_path: Path) -> None:
    path = write_allowlist(tmp_path, "[[design_lint]]\n" + ENTRY)

    assert load_allowlist(path, "design-lint", DESIGN_RULES) == (
        {},
        ["lint-allowlist.toml: [[design_lint]]: Extra inputs are not permitted"],
    )


def test_duplicate_path_and_rule_is_reported(tmp_path: Path) -> None:
    path = write_allowlist(
        tmp_path, "[[design-lint]]\n" + ENTRY + "\n[[design-lint]]\n" + ENTRY
    )

    assert load_allowlist(path, "design-lint", DESIGN_RULES) == (
        {("Sources/A.swift", "raw-color"): 1},
        [
            "lint-allowlist.toml: [[design-lint]] entry 2: duplicate Sources/A.swift raw-color"
        ],
    )


def test_missing_allowlist_is_reported(tmp_path: Path) -> None:
    assert load_allowlist(
        tmp_path / "lint-allowlist.toml", "design-lint", DESIGN_RULES
    ) == (
        {},
        ["lint-allowlist.toml: allowlist is missing"],
    )
