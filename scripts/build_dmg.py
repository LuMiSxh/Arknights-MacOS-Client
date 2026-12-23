#!/usr/bin/env -S uv run --locked --no-dev --group packaging
# SPDX-License-Identifier: MPL-2.0

"""Build and verify the distributable application disk image."""

import sys
import tempfile
from pathlib import Path
from typing import Annotated

import typer
from build_app import BuildProfile, build, git_short_commit
from lib.common import run, run_main
from lib.console import info, make_app, success
from lib.project_config import ProjectConfiguration, load_project_configuration


def dmgbuild_arguments(
    app_bundle: Path,
    destination: Path,
    configuration: ProjectConfiguration,
    *,
    profile: BuildProfile = "release",
) -> list[str | Path]:
    project = configuration.project_directory
    app_name = (
        configuration.dev_app_bundle_name
        if profile == "dev"
        else configuration.app_bundle_name
    )
    volume_name = (
        configuration.dev_display_name
        if profile == "dev"
        else configuration.product.display_name
    )
    return [
        sys.executable,
        "-m",
        "dmgbuild",
        "--settings",
        project / "scripts/lib/dmg_settings.py",
        "-D",
        f"app_bundle={app_bundle}",
        "-D",
        f"app_name={app_name}",
        volume_name,
        destination,
    ]


def build_dmg(
    configuration: ProjectConfiguration | None = None,
    strict_licenses: bool = False,
    profile: BuildProfile = "release",
) -> Path:
    configuration = configuration or load_project_configuration()
    project = configuration.project_directory
    commit = git_short_commit(project) if profile == "dev" else None
    app_bundle = build(
        project_configuration=configuration,
        strict_licenses=strict_licenses,
        profile=profile,
        commit=commit,
    )
    dist = project / "dist"
    destination = dist / (
        configuration.dev_dmg_name(commit)
        if profile == "dev"
        else configuration.dmg_name
    )
    with tempfile.TemporaryDirectory(prefix=".dmg-build.", dir=dist) as name:
        staged = Path(name) / destination.name
        info("Creating the compressed disk image")
        run(
            dmgbuild_arguments(app_bundle, staged, configuration, profile=profile),
            cwd=project,
            capture=True,
        )
        info("Verifying the disk image")
        run(["hdiutil", "verify", "-quiet", staged], capture=True)
        staged.replace(destination)
    success(f"Built {destination.relative_to(project)}")
    return destination


app = make_app(__doc__)


@app.command()
def main(
    profile: Annotated[
        BuildProfile,
        typer.Option("--profile", help="Disk image profile (release or dev)."),
    ] = "release",
    strict_licenses: Annotated[
        bool,
        typer.Option("--strict-licenses", help="Fail on an unverified license."),
    ] = False,
) -> None:
    build_dmg(strict_licenses=strict_licenses, profile=profile)


if __name__ == "__main__":
    run_main(app)
