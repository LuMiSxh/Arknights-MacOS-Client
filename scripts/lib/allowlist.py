# SPDX-License-Identifier: MPL-2.0

"""Load the lint allowlist and compare its counts with the hits that the lint scripts find."""

import re
import tomllib
from collections import Counter
from collections.abc import Callable, Iterable, Mapping, Sequence
from dataclasses import dataclass
from pathlib import Path
from typing import Annotated, Any

from pydantic import BaseModel, ConfigDict, Field, ValidationError

# Masking strings before cutting comments keeps a "//" inside a string from hiding the line.
_STRING_LITERAL = re.compile(r'"(?:\\.|[^"\\])*"')
_LINE_COMMENT = re.compile(r"//.*")
_STRICT = ConfigDict(extra="forbid", frozen=True, strict=True)

type Allowance = dict[tuple[str, str], int]


class AllowEntry(BaseModel):
    model_config = _STRICT

    path: Annotated[str, Field(min_length=1)]
    rule: str | None = None
    count: Annotated[int, Field(ge=1)]
    reason: Annotated[str, Field(pattern=r"\S")]


class LintAllowlist(BaseModel):
    """The tables of lint-allowlist.toml. Any other table is an error."""

    model_config = _STRICT

    design_lint: list[AllowEntry] = Field(default_factory=list, alias="design-lint")
    sleep_lint: list[AllowEntry] = Field(default_factory=list, alias="sleep-lint")
    try_lint: list[AllowEntry] = Field(default_factory=list, alias="try-lint")


def code_of(line: str) -> str:
    """Return `line` with its string literals masked and its trailing comment removed."""
    return _LINE_COMMENT.sub("", _STRING_LITERAL.sub('""', line))


def load_allowlist(
    path: Path, lint: str, rules: frozenset[str]
) -> tuple[Allowance, list[str]]:
    """Return the allowed count for each (path, rule) of the lint, or the problems found.

    The whole file is validated on each call. An entry may omit "rule" only for a lint with one rule.
    """
    if not path.is_file():
        return {}, [f"{path.name}: allowlist is missing"]
    try:
        data = tomllib.loads(path.read_text(encoding="utf-8"))
    except (OSError, tomllib.TOMLDecodeError) as error:
        return {}, [f"{path.name}: cannot read the allowlist: {error}"]
    try:
        allowlist = LintAllowlist.model_validate(data)
    except ValidationError as error:
        return {}, [_problem(path.name, detail) for detail in error.errors()]
    default_rule = next(iter(rules)) if len(rules) == 1 else None
    expected: Allowance = {}
    problems: list[str] = []
    entries = getattr(allowlist, lint.replace("-", "_"))
    for index, entry in enumerate(entries, start=1):
        where = f"{path.name}: [[{lint}]] entry {index}"
        rule = entry.rule if entry.rule is not None else default_rule
        if rule is None:
            problems.append(f"{where}: rule: missing")
        elif rule not in rules:
            problems.append(f"{where}: rule: unknown rule {rule!r}")
        elif (entry.path, rule) in expected:
            problems.append(f"{where}: duplicate {entry.path} {rule}")
        else:
            expected[(entry.path, rule)] = entry.count
    return expected, problems


def _problem(name: str, detail: Mapping[str, Any]) -> str:
    table, *position = detail["loc"]
    if not position:
        return f"{name}: [[{table}]]: {detail['msg']}"
    entry, *key = position
    where = f"{name}: [[{table}]] entry {entry + 1}"
    return f"{where}: {'.'.join(map(str, key)) or 'entry'}: {detail['msg']}"


@dataclass(frozen=True, slots=True)
class Violation:
    """One line in a Swift file that a lint rule reports."""

    path: str
    line: int
    rule: str
    text: str


def scan_swift(
    root: Path,
    source_roots: Iterable[Path],
    rule: str,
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
                    violations.append(Violation(relative, number, rule, line.strip()))
                previous = line
    return violations


def check_counts(
    expected: Mapping[tuple[str, str], int], violations: Sequence[Violation]
) -> list[str]:
    """Return one message for each violation beyond its allowed count, and each stale entry."""
    problems: list[str] = []
    found = Counter((violation.path, violation.rule) for violation in violations)
    for violation in violations:
        key = (violation.path, violation.rule)
        if found[key] > expected.get(key, 0):
            problems.append(
                f"{violation.path}:{violation.line}: {violation.rule}: {violation.text}"
            )
    for (path, rule), allowed in sorted(expected.items()):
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
