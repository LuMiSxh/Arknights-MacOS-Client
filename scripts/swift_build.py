#!/usr/bin/env -S uv run --locked --no-dev
# SPDX-License-Identifier: MPL-2.0

"""Build SwiftPM products with the active macOS SDK recorded in Mach-O metadata."""

import os
import subprocess
from typing import Annotated, Literal

import typer
from lib.common import output, run, run_main
from lib.console import make_app
from lib.project_config import ProjectConfiguration, load_project_configuration


def active_macos_sdk(sdk_name: str = "macosx") -> tuple[str, str]:
    """Return the requested macOS SDK path and version supplied by Xcode."""
    return (
        output(["xcrun", "--sdk", sdk_name, "--show-sdk-path"]),
        output(["xcrun", "--sdk", sdk_name, "--show-sdk-version"]),
    )


def swift_build_command(
    project_configuration: ProjectConfiguration,
    build_configuration: str,
    sdk_version: str,
    *,
    sdk_name: str = "macosx",
    show_bin_path: bool = False,
) -> tuple[str, ...]:
    """Build with the package minimum and selected SDK as distinct platform versions."""
    arguments = [
        "xcrun",
        "--sdk",
        sdk_name,
        "swift",
        "build",
        "--configuration",
        build_configuration,
    ]
    for architecture in project_configuration.product.architecture_priority:
        arguments.extend(("--arch", architecture))
    arguments.extend(
        (
            "-Xlinker",
            "-platform_version",
            "-Xlinker",
            "macos",
            "-Xlinker",
            project_configuration.package.macos_version,
            "-Xlinker",
            sdk_version,
        )
    )
    if show_bin_path:
        arguments.append("--show-bin-path")
    return tuple(arguments)


def swift_build_environment(sdk_path: str) -> dict[str, str]:
    """Keep SDK lookup and linker metadata aligned for SwiftPM and the linker."""
    environment = os.environ.copy()
    environment["SDKROOT"] = sdk_path
    return environment


def run_swift_build(
    project_configuration: ProjectConfiguration,
    build_configuration: str,
    *,
    sdk_name: str = "macosx",
    show_bin_path: bool = False,
    capture: bool = False,
) -> subprocess.CompletedProcess[str]:
    """Build a SwiftPM product using the selected SDK and return the process result."""
    sdk_path, sdk_version = active_macos_sdk(sdk_name)
    return run(
        swift_build_command(
            project_configuration,
            build_configuration,
            sdk_version,
            sdk_name=sdk_name,
            show_bin_path=show_bin_path,
        ),
        cwd=project_configuration.project_directory,
        capture=capture,
        environment=swift_build_environment(sdk_path),
    )


app = make_app(__doc__)


@app.command()
def main(
    configuration: Annotated[
        Literal["debug", "release"],
        typer.Option("--configuration", help="SwiftPM build configuration."),
    ] = "debug",
    show_bin_path: Annotated[
        bool,
        typer.Option("--show-bin-path", help="Print the built binary directory."),
    ] = False,
) -> None:
    project_configuration = load_project_configuration()
    run_swift_build(project_configuration, configuration)
    if show_bin_path:
        # SwiftPM prints the path without building, so the build above must run first.
        result = run_swift_build(
            project_configuration,
            configuration,
            show_bin_path=True,
            capture=True,
        )
        print(result.stdout.strip())


if __name__ == "__main__":
    run_main(app)
