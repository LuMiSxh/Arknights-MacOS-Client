# SPDX-License-Identifier: MPL-2.0

"""Find silent `try?` in the Swift targets that own filesystem, process, and network work.

A `try?` passes only when its line or the line above carries `// best effort:`, and that form is for
removing app-owned temporary files. Other failures go through `log.attempt` or are handled.
Each [[try-lint]] entry in lint-allowlist.toml names a file and the exact number of unmarked
`try?` it may keep. A count that differs from the scan is an error, so a new hit in a listed file
fails until its count is reviewed.
"""

import re
from pathlib import Path

from lib.allowlist import check_counts, code_of, load_allowlist, scan_swift
from lib.project_config import LINT_ALLOWLIST

TRY_LINT_SOURCE_ROOTS = (
    Path("Sources/ArknightsCore"),
    Path("Sources/ArknightsCustomization"),
    Path("Sources/ArknightsGameInstallation"),
    Path("Sources/ArknightsGameRuntime"),
    Path("Sources/ArknightsInfrastructure"),
    Path("Sources/ArknightsLauncherServices"),
    Path("Sources/ArknightsPresence"),
)
RULE = "silent-try"
BEST_EFFORT_MARKER = "// best effort:"
SILENT_TRY = re.compile(r"\btry\?")


def _is_silent_try(line: str, previous: str) -> bool:
    if not SILENT_TRY.search(code_of(line)):
        return False
    return BEST_EFFORT_MARKER not in line and BEST_EFFORT_MARKER not in previous


def check(root: Path) -> list[str]:
    """Return one message for each unmarked `try?` beyond its allowlist count, and each stale entry."""
    expected, problems = load_allowlist(
        root / LINT_ALLOWLIST, "try-lint", frozenset({RULE})
    )
    if problems:
        return problems
    violations = scan_swift(root, TRY_LINT_SOURCE_ROOTS, RULE, _is_silent_try)
    return check_counts(expected, violations)
