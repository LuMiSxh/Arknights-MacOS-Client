#!/usr/bin/env -S uv run --locked --no-dev
# SPDX-License-Identifier: MPL-2.0

"""Print project metadata derived from Info.plist and Package.swift.

With github-env, print the release-job names as NAME=value lines for GITHUB_ENV.
"""

from collections.abc import Callable
from typing import Annotated

import typer
from lib.common import fail, run_main
from lib.console import make_app
from lib.project_config import (
    SPARKLE_DELTA_SOURCE_COUNT,
    ProjectConfiguration,
    load_project_configuration,
)

FIELDS: dict[str, Callable[[ProjectConfiguration], str]] = {
    "app-bundle-name": lambda cfg: cfg.app_bundle_name,
    "dev-app-bundle-name": lambda cfg: cfg.dev_app_bundle_name,
    "display-name": lambda cfg: cfg.product.display_name,
    "dmg-name": lambda cfg: cfg.dmg_name,
    "executable-name": lambda cfg: cfg.product.executable_name,
    "release-asset-stem": lambda cfg: cfg.release_asset_stem,
    "sparkle-update-name": lambda cfg: cfg.sparkle_update_name,
    "sparkle-delta-sources": lambda _: str(SPARKLE_DELTA_SOURCE_COUNT),
    "marketing-version": lambda cfg: cfg.product.marketing_version,
    "test-targets": lambda cfg: "\n".join(cfg.package.test_target_names),
    "swift-architecture-arguments": lambda cfg: " ".join(
        f"--arch {arch}" for arch in cfg.product.architecture_priority
    ),
}

# One run exports these names, so the release job parses Package.swift once.
GITHUB_ENV_COMMAND = "github-env"
GITHUB_ENVIRONMENT: dict[str, str] = {
    "APP_NAME": "app-bundle-name",
    "DISPLAY_NAME": "display-name",
    "DMG_NAME": "dmg-name",
    "UPDATE_NAME": "sparkle-update-name",
    "DELTA_SOURCES": "sparkle-delta-sources",
}

app = make_app(__doc__)


@app.command()
def main(
    field: Annotated[
        str,
        typer.Argument(help=f"One of: {', '.join((*FIELDS, GITHUB_ENV_COMMAND))}"),
    ],
) -> None:
    if field not in FIELDS and field != GITHUB_ENV_COMMAND:
        fail(
            f"unknown field {field!r}; expected one of {', '.join((*FIELDS, GITHUB_ENV_COMMAND))}"
        )
    configuration = load_project_configuration()
    if field == GITHUB_ENV_COMMAND:
        for name, key in GITHUB_ENVIRONMENT.items():
            print(f"{name}={FIELDS[key](configuration)}")
        return
    print(FIELDS[field](configuration))


if __name__ == "__main__":
    run_main(app)
