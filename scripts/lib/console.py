# SPDX-License-Identifier: MPL-2.0

"""Rich-backed console output for repository scripts.

Status lines (`info`, `child_output`, `success`, `warning`, `error`) always write to
stderr so scripts that emit values or paths to stdout remain pipeable. Structured
tables and summaries print to stdout through `stdout`.
"""

from collections.abc import Iterable

import typer
from rich import box
from rich.console import Console, RenderableType
from rich.progress import (
    BarColumn,
    DownloadColumn,
    Progress,
    SpinnerColumn,
    TextColumn,
    TimeRemainingColumn,
    TransferSpeedColumn,
)
from rich.table import Table
from rich.text import Text
from rich.theme import Theme

THEME = Theme(
    {
        "accent": "bold cyan",
        "muted": "dim",
        "ok": "bold green",
        "warn": "bold yellow",
        "err": "bold red",
    }
)

stdout = Console(theme=THEME, highlight=False, soft_wrap=True)
stderr = Console(stderr=True, theme=THEME, highlight=False, soft_wrap=True)

_SYMBOLS = {
    "info": ("→", "accent"),
    "child": ("↳", "muted"),
    "success": ("✓", "ok"),
    "warning": ("!", "warn"),
    "error": ("✗", "err"),
}


def _status(kind: str, message: str, indent: str = "") -> None:
    symbol, style = _SYMBOLS[kind]
    stderr.print(Text.assemble(indent, (symbol, style), " ", message))


def info(message: str) -> None:
    _status("info", message)


def child_output(message: str) -> None:
    _status("child", message, indent="  ")


def success(message: str) -> None:
    _status("success", message)


def warning(message: str) -> None:
    _status("warning", message)


def error(message: str) -> None:
    _status("error", message)


def section(title: str) -> Text:
    return Text.assemble(("→", "accent"), " ", (title, "bold"))


def make_table(
    *columns: tuple[str, str],
    show_footer: bool = False,
) -> Table:
    """Create a consistently styled table. Each column is `(header, justify)`."""
    table = Table(
        box=box.SIMPLE_HEAVY,
        header_style="muted",
        footer_style="bold",
        border_style="muted",
        show_footer=show_footer,
        pad_edge=False,
        padding=(0, 1),
    )
    for header, justify in columns:
        table.add_column(header, justify=justify)  # type: ignore[arg-type]
    return table


def kv_table(rows: Iterable[tuple[str, str | RenderableType]]) -> Table:
    """Create a borderless two-column key/value grid for concise summaries."""
    grid = Table.grid(padding=(0, 2))
    grid.add_column(style="muted", no_wrap=True)
    grid.add_column()
    for key, value in rows:
        grid.add_row(key, value)
    return grid


def make_download_progress() -> Progress:
    """Return a Rich progress bar on stderr for streaming file downloads."""
    return Progress(
        SpinnerColumn(style="accent"),
        TextColumn("[bold]{task.description}"),
        BarColumn(complete_style="accent", finished_style="ok"),
        DownloadColumn(),
        TransferSpeedColumn(),
        TimeRemainingColumn(),
        console=stderr,
        transient=True,
    )


def make_app(
    help_text: str | None = None, *, no_args_is_help: bool = False
) -> typer.Typer:
    """Create a Typer CLI with consistent Rich help and `-h`/`--help` support."""
    return typer.Typer(
        help=help_text,
        add_completion=False,
        rich_markup_mode="rich",
        no_args_is_help=no_args_is_help,
        context_settings={"help_option_names": ["-h", "--help"]},
    )
