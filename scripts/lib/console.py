# SPDX-License-Identifier: MPL-2.0

"""Plain status lines for repository scripts.

All output goes to stderr, so scripts that print a result to stdout (paths, values) stay
pipeable. Every status is a plain line: CI logs are not terminals.
"""

import os
import sys

USE_COLOR = sys.stderr.isatty() and os.environ.get("NO_COLOR") is None
USE_UNICODE = "UTF" in (sys.stderr.encoding or "").upper()

_SYMBOLS = {
    "info": ("→", "->"),
    "child": ("↳", "->"),
    "success": ("✓", "OK"),
    "warning": ("!", "!!"),
    "error": ("✗", "XX"),
}
_CODES = {
    "info": "36;1",
    "child": "90",
    "success": "32;1",
    "warning": "33;1",
    "error": "31;1",
}


def styled(text: str, code: str, *, enabled: bool | None = None) -> str:
    use_color = USE_COLOR if enabled is None else enabled
    return f"\033[{code}m{text}\033[0m" if use_color else text


def _line(kind: str, message: str, indent: str = "") -> None:
    symbol = _SYMBOLS[kind][0 if USE_UNICODE else 1]
    print(f"{indent}{styled(symbol, _CODES[kind])} {message}", file=sys.stderr)


def info(message: str) -> None:
    _line("info", message)


def child_output(message: str) -> None:
    _line("child", message, indent="  ")


def success(message: str) -> None:
    _line("success", message)


def warning(message: str) -> None:
    _line("warning", message)


def error(message: str) -> None:
    _line("error", message)
