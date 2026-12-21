#!/usr/bin/env -S uv run --locked --no-dev
# SPDX-License-Identifier: MPL-2.0

"""Regenerate the layered app icon, README preview, and fallback assets."""

import shutil
import subprocess
from pathlib import Path
from typing import Annotated

import typer
from lib.common import (
    BUILD_DIR,
    PROJECT_DIR,
    fail,
    remove_path,
    require_command,
    require_directory,
    require_file,
    run,
    run_main,
)
from lib.console import info, make_app, success, warning
from lib.project_config import (
    ASSET_CATALOG,
    RESOURCES_DIRECTORY,
    ProjectConfiguration,
    load_project_configuration,
)

DEFAULT_ICON_COMPOSER = Path(
    "/Applications/Icon Composer.app/Contents/Executables/ictool"
)
RESOURCE_SUBDIRECTORY = Path("Resources")


def icon_composer() -> Path:
    # Xcode's `/usr/bin/ictool` shim on PATH lacks `--export-image`; prefer Icon Composer's.
    if DEFAULT_ICON_COMPOSER.is_file():
        return DEFAULT_ICON_COMPOSER
    discovered = shutil.which("ictool")
    if discovered:
        return Path(discovered)
    fail("Icon Composer command not found; install Icon Composer or add ictool to PATH")


def compile_arguments(
    source: Path,
    destination: Path,
    configuration: ProjectConfiguration,
) -> list[str | Path]:
    return [
        "actool",
        source,
        "--compile",
        destination,
        "--output-partial-info-plist",
        destination / "Info.plist",
        "--app-icon",
        configuration.product.icon_name,
        "--enable-on-demand-resources",
        "NO",
        "--target-device",
        "mac",
        "--minimum-deployment-target",
        configuration.package.macos_version,
        "--platform",
        "macosx",
        "--notices",
        "--warnings",
        "--errors",
        "--output-format",
        "human-readable-text",
    ]


def write_tint_source(rendered: Path, destination: Path) -> None:
    """Ship the render as 8-bit PNG; the 16-bit export is 5x larger and is drawn at 8 bits."""
    run(
        [
            "magick",
            rendered,
            "-depth",
            "8",
            "-define",
            "png:compression-level=9",
            destination,
        ]
    )


def generate(
    configuration: ProjectConfiguration | None = None,
    *,
    allow_fallback: bool = False,
) -> None:
    configuration = configuration or load_project_configuration()
    project = configuration.project_directory
    icon_name = configuration.product.icon_name
    icon_filename = configuration.product.icon_filename
    require_command("actool")
    require_command("sips")
    require_command("magick")
    composer = icon_composer()
    source = require_directory(project / RESOURCES_DIRECTORY / f"{icon_name}.icon")

    build_directory = project / BUILD_DIR.relative_to(PROJECT_DIR)
    rendered = build_directory / f"{icon_name}.png"
    preview = project / RESOURCES_DIRECTORY / f"{icon_name}.png"
    tint_source = (
        configuration.resource_target_directory
        / RESOURCE_SUBDIRECTORY
        / f"{icon_name}TintSource.png"
    )
    catalog = build_directory / f"{icon_name}.xcassets"
    iconset = catalog / f"{icon_name}.appiconset"
    compiled = build_directory / f"{icon_name}.compiled"
    dynamic = build_directory / f"{icon_name}.dynamic"
    output_icns = project / "Resources" / icon_filename
    output_assets = project / ASSET_CATALOG
    for path in (catalog, compiled, dynamic):
        remove_path(path)
    for path in (iconset, compiled, dynamic):
        path.mkdir(parents=True)

    info("Rendering the Icon Composer source")
    run(
        [
            composer,
            source,
            "--export-image",
            "--output-file",
            rendered,
            "--platform",
            "macOS",
            "--rendition",
            "Default",
            "--width",
            "1024",
            "--height",
            "1024",
            "--scale",
            "1",
        ]
    )
    run(
        ["sips", "--resampleHeightWidth", "512", "512", rendered, "--out", preview],
        capture=True,
    )
    write_tint_source(rendered, tint_source)

    info("Compiling the native layered icon")
    result = subprocess.run(
        [str(value) for value in compile_arguments(source, dynamic, configuration)],
        text=True,
        capture_output=True,
        check=False,
    )
    (dynamic / "actool.log").write_text(result.stdout + result.stderr, encoding="utf-8")
    if (
        result.returncode == 0
        and (dynamic / icon_filename).is_file()
        and (dynamic / "Assets.car").is_file()
    ):
        shutil.copyfile(dynamic / icon_filename, output_icns)
        shutil.copyfile(dynamic / "Assets.car", output_assets)
        success("Built the native layered app icon")
        return

    if not allow_fallback:
        fail(
            "native .icon compilation failed; see "
            f"{dynamic / 'actool.log'}. Rerun with --allow-fallback to ship the "
            "asset-catalog fallback."
        )
    warning("Native .icon compilation is unavailable; using the asset-catalog fallback")
    contents = require_file(
        project / RESOURCES_DIRECTORY / f"{icon_name}AssetContents.json"
    )
    shutil.copyfile(contents, iconset / "Contents.json")
    for size in (16, 32, 128, 256, 512):
        for scale, pixels in ((1, size), (2, size * 2)):
            suffix = "" if scale == 1 else "@2x"
            output = iconset / f"icon_{size}x{size}{suffix}.png"
            run(["magick", rendered, "-resize", f"{pixels}x{pixels}", output])
    run(compile_arguments(catalog, compiled, configuration))
    shutil.copyfile(require_file(compiled / icon_filename), output_icns)
    shutil.copyfile(require_file(compiled / "Assets.car"), output_assets)
    success("Built the asset-catalog app icon fallback")


app = make_app(__doc__)


@app.command()
def main(
    allow_fallback: Annotated[
        bool,
        typer.Option(
            "--allow-fallback",
            help="Ship the asset-catalog fallback when native .icon compilation fails.",
        ),
    ] = False,
) -> None:
    generate(allow_fallback=allow_fallback)


if __name__ == "__main__":
    run_main(app)
