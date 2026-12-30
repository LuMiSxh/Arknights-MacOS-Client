#!/usr/bin/env -S uv run --locked --no-dev --group packaging
# SPDX-License-Identifier: MPL-2.0

"""Build and ad-hoc sign the native application bundle."""

import base64
import binascii
import os
import plistlib
import shutil
import subprocess
import tempfile
from datetime import UTC, datetime
from pathlib import Path
from typing import Annotated, Literal

import typer
from build_compatibility import build as build_compatibility
from lib.bundled_resources import app_resources, stage_app_resources
from lib.common import (
    BUILD_DIR,
    DIST_DIR,
    PROJECT_DIR,
    copy_file,
    fail,
    output,
    remove_path,
    require_commands,
    require_file,
    run,
    run_main,
)
from lib.console import info, make_app, success, warning
from lib.localization import (
    compile_localization_catalogs,
    stage_localized_support_articles,
)
from lib.project_config import (
    INFO_PLIST,
    ProjectConfiguration,
    dev_identifier,
    dev_name,
    load_project_configuration,
)
from lib.title_font import stage_title_font
from licenses import stage_bundle
from swift_build import run_swift_build

SPARKLE_FRAMEWORK_NAME = "Sparkle.framework"
SPARKLE_PUBLIC_KEY_BYTES = 32
BuildProfile = Literal["release", "dev"]
DEV_SPARKLE_KEYS_TO_STRIP = (
    "SUFeedURL",
    "SUEnableAutomaticChecks",
    "SUAutomaticallyUpdate",
)


def git_short_commit(project: Path) -> str | None:
    """Return the short HEAD commit SHA, or None when git metadata is unavailable."""
    result = subprocess.run(
        ["git", "rev-parse", "--short=8", "HEAD"],
        cwd=project,
        check=False,
        capture_output=True,
        text=True,
    )
    commit = result.stdout.strip()
    return commit if result.returncode == 0 and commit else None


def git_has_uncommitted_changes(project: Path) -> bool:
    """Return whether git reports modified or untracked files in the project."""
    result = subprocess.run(
        ["git", "status", "--porcelain"],
        cwd=project,
        check=False,
        capture_output=True,
        text=True,
    )
    return result.returncode == 0 and bool(result.stdout.strip())


def sparkle_framework(binary_dir: Path, configuration: ProjectConfiguration) -> Path:
    """Find the validated Sparkle artifact emitted by SwiftPM."""
    project = configuration.project_directory
    expected_version = configuration.package.exact_dependency_version("sparkle")
    roots = (
        binary_dir,
        project / BUILD_DIR.relative_to(PROJECT_DIR) / "artifacts/sparkle",
    )
    for root in roots:
        for candidate in sorted(root.rglob(SPARKLE_FRAMEWORK_NAME)):
            if not candidate.is_dir():
                continue
            version = candidate / "Versions/Current"
            binary = version / "Sparkle"
            if not binary.is_file() or not (version / "Updater.app").is_dir():
                continue
            try:
                with (version / "Resources/Info.plist").open("rb") as file:
                    metadata = plistlib.load(file)
            except (OSError, plistlib.InvalidFileException) as error:
                fail(f"could not read Sparkle framework metadata: {error}")
            if metadata.get("CFBundleShortVersionString") != expected_version:
                fail(f"expected Sparkle {expected_version}, found {metadata}")
            for service in ("Downloader.xpc", "Installer.xpc"):
                if not (version / "XPCServices" / service).is_dir():
                    fail(f"Sparkle framework is missing {service}")
            return candidate
    fail("SwiftPM did not produce a validated Sparkle.framework artifact")


def copy_sparkle_framework(source: Path, destination: Path) -> Path:
    """Copy Sparkle while retaining framework symlinks and executable modes."""
    remove_path(destination)
    shutil.copytree(source, destination, symlinks=True)
    return destination


def configure_info_plist(
    source: Path,
    destination: Path,
    *,
    profile: BuildProfile = "release",
    commit: str | None = None,
    build_date: str | None = None,
    build_version: str | None = None,
    dirty: bool = False,
    localizations: tuple[str, ...] = ("en",),
) -> None:
    try:
        with source.open("rb") as file:
            metadata = plistlib.load(file)
    except (OSError, plistlib.InvalidFileException) as error:
        fail(f"could not read application Info.plist: {error}")

    validate_sparkle_public_key(metadata)

    metadata["CFBundleDevelopmentRegion"] = "en"
    metadata["CFBundleLocalizations"] = list(localizations)

    if profile == "dev":
        display_name = metadata.get("CFBundleDisplayName", "Arknights Client")
        bundle_name = metadata.get("CFBundleName", display_name)
        bundle_id = metadata.get("CFBundleIdentifier", "com.lumisxh.arknights-client")
        marketing_version = metadata.get("CFBundleShortVersionString", "0.0.0")
        now = datetime.now(UTC)
        metadata["CFBundleDisplayName"] = dev_name(display_name)
        metadata["CFBundleName"] = dev_name(bundle_name)
        metadata["CFBundleIdentifier"] = dev_identifier(bundle_id)
        metadata["CFBundleShortVersionString"] = (
            f"{marketing_version}-dev.{commit}"
            if commit
            else f"{marketing_version}-dev"
        )
        metadata["CFBundleVersion"] = build_version or now.strftime("%Y%m%d%H%M")
        metadata["LauncherBuildProfile"] = "dev"
        if commit:
            metadata["LauncherBuildCommit"] = commit
        else:
            metadata.pop("LauncherBuildCommit", None)
        # A separate key, so the commit and version strings used for comparisons stay stable.
        if dirty:
            metadata["LauncherBuildDirty"] = True
        else:
            metadata.pop("LauncherBuildDirty", None)
        metadata["LauncherBuildDate"] = build_date or now.strftime("%Y-%m-%d %H:%M UTC")
        for key in DEV_SPARKLE_KEYS_TO_STRIP:
            metadata.pop(key, None)
    else:
        metadata["LauncherBuildProfile"] = "release"
        metadata.pop("LauncherBuildCommit", None)
        metadata.pop("LauncherBuildDirty", None)
        metadata.pop("LauncherBuildDate", None)

    destination.parent.mkdir(parents=True, exist_ok=True)
    with destination.open("wb") as file:
        plistlib.dump(metadata, file, fmt=plistlib.FMT_XML, sort_keys=False)
    destination.chmod(0o644)


def validate_sparkle_public_key(metadata: dict[str, object]) -> None:
    public_key = metadata.get("SUPublicEDKey")
    if not isinstance(public_key, str) or not public_key:
        fail("SUPublicEDKey must be configured in the source Info.plist")
    if any(character.isspace() for character in public_key):
        fail("SUPublicEDKey must not contain whitespace")
    try:
        decoded = base64.b64decode(public_key, validate=True)
    except (ValueError, binascii.Error) as error:
        fail(f"SUPublicEDKey must be valid base64: {error}")
    if len(decoded) != SPARKLE_PUBLIC_KEY_BYTES:
        fail("SUPublicEDKey must decode to 32 bytes")


def sign_code(path: Path) -> None:
    run(
        ["codesign", "--force", "--sign", "-", "--timestamp=none", path],
        capture=True,
    )


def sign_sparkle_framework(framework: Path) -> None:
    version = (framework / "Versions/Current").resolve()
    sign_code(version / "Autoupdate")
    for service in sorted((version / "XPCServices").glob("*.xpc")):
        executable = service / "Contents/MacOS" / service.stem
        require_file(executable)
        sign_code(executable)
        sign_code(service)
    updater = version / "Updater.app"
    updater_executable = updater / "Contents/MacOS/Updater"
    require_file(updater_executable)
    sign_code(updater_executable)
    sign_code(updater)
    sign_code(version / "Sparkle")
    sign_code(framework)


def ensure_framework_rpath(binary: Path) -> None:
    rpath = "@executable_path/../Frameworks"
    if rpath not in output(["otool", "-l", binary]):
        run(["install_name_tool", "-add_rpath", rpath, binary])


def copy_compatibility_helpers(source: Path, destination: Path) -> tuple[Path, ...]:
    files = sorted(path for path in source.rglob("*") if path.is_file())
    if not files:
        fail("compatibility build produced no artifacts")
    copied = []
    for artifact in files:
        packaged = destination / artifact.relative_to(source)
        copy_file(artifact, packaged)
        copied.append(packaged)
    return tuple(copied)


def validate_inputs(configuration: ProjectConfiguration) -> None:
    require_commands(
        (
            "codesign",
            "install_name_tool",
            "lipo",
            "otool",
            "plutil",
            "swift",
            "xcrun",
        )
    )
    project = configuration.project_directory
    require_file(project / INFO_PLIST)
    for source, _ in app_resources(configuration):
        if not source.exists():
            fail(f"required resource not found: {source}")


def build(
    configuration: str = "release",
    project_configuration: ProjectConfiguration | None = None,
    strict_licenses: bool = False,
    profile: BuildProfile = "release",
    commit: str | None = None,
) -> Path:
    project_configuration = project_configuration or load_project_configuration()
    project = project_configuration.project_directory
    validate_inputs(project_configuration)
    architectures = project_configuration.product.architecture_priority
    info(
        f"Building the {profile} ({configuration}) executable for {', '.join(architectures)}"
    )
    run_swift_build(project_configuration, configuration)
    binary_dir = Path(
        run_swift_build(
            project_configuration,
            configuration,
            show_bin_path=True,
            capture=True,
        ).stdout.strip()
    )
    binary = binary_dir / project_configuration.product.executable_name
    if not os.access(binary, os.X_OK):
        fail(f"{configuration} executable not found: {binary}")

    bundle_name = (
        project_configuration.dev_app_bundle_name
        if profile == "dev"
        else project_configuration.app_bundle_name
    )
    resolved_commit = (
        (commit if commit is not None else git_short_commit(project))
        if profile == "dev"
        else None
    )

    dirty = profile == "dev" and git_has_uncommitted_changes(project)

    dist = project / DIST_DIR.relative_to(PROJECT_DIR)
    app_bundle = dist / bundle_name
    dist.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".app-build.", dir=dist) as name:
        staged_app = Path(name) / bundle_name
        macos = staged_app / "Contents/MacOS"
        resources = staged_app / "Contents/Resources"
        macos.mkdir(parents=True)
        resources.mkdir(parents=True)
        copy_file(binary, macos / project_configuration.product.executable_name, 0o755)
        stage_app_resources(project_configuration, resources)
        compiled_locales = compile_localization_catalogs(
            project,
            resources,
            include_pseudo=(profile == "dev"),
        )
        stage_title_font(
            project, resources, project / BUILD_DIR.relative_to(PROJECT_DIR)
        )
        stage_localized_support_articles(project, resources / "SupportArticles")
        configure_info_plist(
            project / INFO_PLIST,
            staged_app / "Contents/Info.plist",
            profile=profile,
            commit=resolved_commit,
            dirty=dirty,
            localizations=compiled_locales,
        )

        helper_root = project / BUILD_DIR.relative_to(PROJECT_DIR) / "helpers"
        remove_path(helper_root)
        info("Building the game compatibility components")
        build_compatibility(helper_root)
        compatibility = resources / "Compatibility"
        helpers = copy_compatibility_helpers(helper_root, compatibility)
        for helper in (path for path in helpers if path.suffix == ".dylib"):
            sign_code(helper)
        run(["plutil", "-lint", staged_app / "Contents/Info.plist"], capture=True)

        framework = copy_sparkle_framework(
            sparkle_framework(binary_dir, project_configuration),
            staged_app / "Contents/Frameworks/Sparkle.framework",
        )
        ensure_framework_rpath(macos / project_configuration.product.executable_name)
        sign_sparkle_framework(framework)
        for message in stage_bundle(project, resources, strict_licenses):
            warning(message)

        info("Ad-hoc signing the application bundle")
        run(
            ["codesign", "--force", "--sign", "-", "--timestamp=none", staged_app],
            capture=True,
        )
        remove_path(app_bundle)
        staged_app.replace(app_bundle)
        run(["xattr", "-c", app_bundle])
        run(
            ["codesign", "--verify", "--deep", "--strict", "--verbose=2", app_bundle],
            capture=True,
        )
    success(f"Built {app_bundle.relative_to(project)}")
    return app_bundle


app = make_app(__doc__)


@app.command()
def main(
    configuration: Annotated[
        Literal["debug", "release"],
        typer.Option("--configuration", help="SwiftPM build configuration."),
    ] = "release",
    profile: Annotated[
        BuildProfile,
        typer.Option("--profile", help="App bundle profile (release or dev)."),
    ] = "release",
    strict_licenses: Annotated[
        bool,
        typer.Option("--strict-licenses", help="Fail on an unverified license."),
    ] = False,
) -> None:
    build(configuration, strict_licenses=strict_licenses, profile=profile)


if __name__ == "__main__":
    run_main(app)
