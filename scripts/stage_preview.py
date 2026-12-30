#!/usr/bin/env -S uv run --locked --no-dev
# SPDX-License-Identifier: MPL-2.0

"""Stage the app resources next to the debug executable for `just preview`."""

from pathlib import Path
from typing import Annotated

import typer
from lib.bundled_resources import stage_app_resources
from lib.common import BUILD_DIR, PROJECT_DIR, run_main
from lib.console import make_app, warning
from lib.localization import (
    compile_localization_catalogs,
    stage_localized_support_articles,
)
from lib.project_config import load_project_configuration
from lib.title_font import stage_title_font
from licenses import stage_bundle

app = make_app(__doc__)


@app.command()
def main(
    binary_dir: Annotated[Path, typer.Argument(help="Debug executable directory.")],
) -> None:
    configuration = load_project_configuration()
    stage_app_resources(configuration, binary_dir)
    compile_localization_catalogs(
        configuration.project_directory,
        binary_dir,
        include_pseudo=True,
    )
    stage_title_font(
        configuration.project_directory,
        binary_dir,
        configuration.project_directory / BUILD_DIR.relative_to(PROJECT_DIR),
    )
    stage_localized_support_articles(
        configuration.project_directory,
        binary_dir / "SupportArticles",
    )
    for message in stage_bundle(
        configuration.project_directory, binary_dir, strict=False
    ):
        warning(message)


if __name__ == "__main__":
    run_main(app)
