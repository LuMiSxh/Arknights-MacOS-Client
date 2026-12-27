# SPDX-License-Identifier: MPL-2.0

"""Find real sleeps in Swift tests. Tests wait on events, bounded timeouts, or injected clocks.

Each [[sleep-lint]] entry in lint-allowlist.toml names a file and the exact number of its
genuine sleeps: wall-clock timeout bounds or live-contract probes. A count that differs from the
scan is an error, so a new sleep in a listed file fails until its count is reviewed.
"""

import re
from pathlib import Path

from lib.allowlist import check_counts, code_of, load_allowlist, scan_swift
from lib.project_config import LINT_ALLOWLIST

TEST_SOURCE_ROOT = Path("Tests")
RULE = "real-sleep"
# A method call such as `clock.sleep(until:)` is not a real sleep, so the bare C form skips a
# preceding `.` or identifier character.
REAL_SLEEP = re.compile(
    r"\bTask\.sleep\s*\(|\bThread\.sleep\s*\(|\busleep\s*\(|(?<![\w.])sleep\s*\("
)
# A `func sleep(` declaration implements the Clock protocol and waits on nothing.
FAKE_CLOCK_DECLARATION = re.compile(r"\bfunc\s+sleep\s*\(")


def _is_real_sleep(line: str, _previous: str) -> bool:
    code = code_of(line)
    return bool(REAL_SLEEP.search(code)) and not FAKE_CLOCK_DECLARATION.search(code)


def check(root: Path) -> list[str]:
    """Return one message for each unexpected real sleep and each stale or miscounted entry."""
    expected, problems = load_allowlist(
        root / LINT_ALLOWLIST, "sleep-lint", frozenset({RULE})
    )
    if problems:
        return problems
    violations = scan_swift(root, (TEST_SOURCE_ROOT,), RULE, _is_real_sleep)
    return check_counts(expected, violations)
