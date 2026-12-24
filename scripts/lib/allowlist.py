# SPDX-License-Identifier: MPL-2.0

"""Scan Swift sources and check `path:rule:count` allowlists for the lint scripts."""

import re
from collections import Counter
from collections.abc import Callable, Iterable, Sequence
from dataclasses import dataclass
from pathlib import Path

# Allowlist entries look like `path:rule:count`; the count is at least 1.
ENTRY = re.compile(r"([^:]+):([a-z-]+):([1-9][0-9]*)")
# Masking strings before cutting comments keeps a `//` inside a string from hiding the line.
_STRING_LITERAL = re.compile(r'"(?:\\.|[^"\\])*"')
_LINE_COMMENT = re.compile(r"//.*")


def code_of(line: str) -> str:
    """Return `line` with its string literals masked and its trailing comment removed."""
    return _LINE_COMMENT.sub("", _STRING_LITERAL.sub('""', line))


def load_allowlist(
    path: Path,
    *,
    rules: frozenset[str],
    expected_message: str,
) -> tuple[dict[tuple[str, str], int], list[str]]:
    """Return the expected count for each `(path, rule)` and one problem per malformed line.

    `expected_message` formats `{name}`, `{number}`, `{rule}`, and `{entry}` for an
    entry that is not `path:rule:count` with a count of at least 1 and a known rule.
    """
    if not path.is_file():
        return {}, [f"{path.name}: allowlist is missing"]
    expected: dict[tuple[str, str], int] = {}
    problems: list[str] = []
    rule_hint = next(iter(rules)) if len(rules) == 1 else "rule"
    for number, raw in enumerate(
        path.read_text(encoding="utf-8").splitlines(), start=1
    ):
        entry = raw.strip()
        if not entry or entry.startswith("#"):
            continue
        parsed = ENTRY.fullmatch(entry)
        if parsed is None or parsed[2] not in rules:
            problems.append(
                expected_message.format(
                    name=path.name, number=number, rule=rule_hint, entry=entry
                )
            )
        elif (parsed[1], parsed[2]) in expected:
            problems.append(f"{path.name}:{number}: duplicate entry {entry}")
        else:
            expected[(parsed[1], parsed[2])] = int(parsed[3])
    return expected, problems


@dataclass(frozen=True, slots=True)
class Violation:
    """One line in a Swift file that a lint rule reports."""

    path: str
    line: int
    text: str


def scan_swift(
    root: Path,
    source_roots: Iterable[Path],
    violates: Callable[[str, str], bool],
) -> list[Violation]:
    """Return the lines under `source_roots` that `violates` accepts, in path and line order.

    `violates` receives a line and the line above it, or "" for the first line.
    """
    violations: list[Violation] = []
    for source_root in source_roots:
        for path in sorted((root / source_root).rglob("*.swift")):
            relative = path.relative_to(root).as_posix()
            previous = ""
            for number, line in enumerate(
                path.read_text(encoding="utf-8").splitlines(), start=1
            ):
                if violates(line, previous):
                    violations.append(Violation(relative, number, line.strip()))
                previous = line
    return violations


def check_counts(
    allowlist: Path, rule: str, violations: Sequence[Violation]
) -> list[str]:
    """Return one message for each violation beyond its allowlist count, and each stale entry."""
    expected, problems = load_allowlist(
        allowlist,
        rules=frozenset({rule}),
        expected_message="{name}:{number}: expected path:{rule}:count, got {entry!r}",
    )
    found = Counter((violation.path, rule) for violation in violations)
    for violation in violations:
        if found[(violation.path, rule)] > expected.get((violation.path, rule), 0):
            problems.append(
                f"{violation.path}:{violation.line}: {rule}: {violation.text}"
            )
    for (path, _), allowed in sorted(expected.items()):
        actual = found.get((path, rule), 0)
        if actual == 0:
            problems.append(
                f"{path}:{rule}: allowlist entry matches no violation; remove it"
            )
        elif actual != allowed:
            problems.append(
                f"{path}:{rule}: allowlist allows {allowed}, found {actual}; "
                "review and update the count"
            )
    return problems
