#!/usr/bin/env -S uv run --locked --no-dev
# SPDX-License-Identifier: MPL-2.0

"""Print or validate the release notes of one version in CHANGELOG.md."""

import re
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import Annotated, Literal

import typer
from appcast import CANARY_CHANNEL, SPARKLE_VERSION_TAG
from lib.common import PROJECT_DIR, VERSION_PATTERN, fail, run_main
from lib.console import make_app, success
from lib.project_config import load_project_configuration

STABLE_CHANNEL = "stable"
RELEASE_CANDIDATE_SUFFIX = re.compile(r"-rc\.[1-9][0-9]*$")


def base_version(version: str) -> str:
    """Return `X.Y.Z` for a release version that may end in `-rc.N`."""
    return RELEASE_CANDIDATE_SUFFIX.sub("", version)


def extract(text: str, version: str) -> str:
    heading = re.compile(
        rf"^## \[{re.escape(version)}\](?:[ \t]+-[ \t]+[^\r\n]+)?$",
        re.MULTILINE,
    )
    match = heading.search(text)
    if match is None:
        fail(f"CHANGELOG.md does not contain a {version} release section")
    start = match.end()
    next_heading = re.search(r"^## \[", text[start:], re.MULTILINE)
    end = start + next_heading.start() if next_heading else len(text)
    body = text[start:end].strip()
    if not body:
        fail(f"CHANGELOG.md section {version} is empty")
    return body


def validate_release(
    version: str,
    changelog_path: Path,
    marketing_version: str,
    channel: str = STABLE_CHANNEL,
) -> str:
    """Validate the requested version and return its release notes."""
    base = base_version(version) if channel == CANARY_CHANNEL else version
    if not VERSION_PATTERN.fullmatch(base):
        fail("version must use X.Y.Z with numeric components (X.Y.Z-rc.N for canary)")
    release_notes = extract(changelog_path.read_text(encoding="utf-8"), base)
    if marketing_version != base:
        fail(
            "Resources/Info.plist CFBundleShortVersionString "
            f"is {marketing_version!r}, expected {base!r}"
        )
    return release_notes


def latest_published_build(appcast_text: str) -> int:
    """Return the highest `sparkle:version` listed by a published appcast."""
    try:
        root = ET.fromstring(appcast_text)
    except ET.ParseError as error:
        fail(f"could not parse the previous Sparkle appcast: {error}")
    builds: list[int] = []
    for element in root.iter(SPARKLE_VERSION_TAG):
        text = (element.text or "").strip()
        if not re.fullmatch(r"[0-9]+", text):
            fail(f"previous Sparkle appcast has a non-numeric sparkle:version {text!r}")
        builds.append(int(text))
    if not builds:
        fail("previous Sparkle appcast lists no sparkle:version")
    return max(builds)


def bundle_version(
    run_number: int, appcast_text: str | None, minimum_build: int = 0
) -> int:
    """Return the CFBundleVersion that Sparkle orders updates by."""
    published = 0 if appcast_text is None else latest_published_build(appcast_text) + 1
    return max(published, run_number, minimum_build)


app = make_app(__doc__, no_args_is_help=True)


@app.command("notes")
def cmd_notes(version: Annotated[str, typer.Argument()]) -> None:
    """Print the release notes for a version."""
    changelog = (PROJECT_DIR / "CHANGELOG.md").read_text(encoding="utf-8")
    print(extract(changelog, base_version(version)))


@app.command("validate")
def cmd_validate(
    version: Annotated[str, typer.Argument()],
    channel: Annotated[
        Literal["stable", "canary"], typer.Option("--channel")
    ] = STABLE_CHANNEL,
) -> None:
    """Check release metadata against CHANGELOG.md and Info.plist."""
    marketing_version = load_project_configuration().product.marketing_version
    validate_release(version, PROJECT_DIR / "CHANGELOG.md", marketing_version, channel)
    success(f"Release metadata matches {version}")


@app.command("bundle-version")
def cmd_bundle_version(
    run_number: Annotated[int, typer.Argument()],
    previous_appcast: Annotated[Path | None, typer.Option("--previous-appcast")] = None,
    minimum_build: Annotated[int, typer.Option("--minimum-build")] = 0,
) -> None:
    """Print the next CFBundleVersion."""
    appcast_text = (
        previous_appcast.read_text(encoding="utf-8") if previous_appcast else None
    )
    print(bundle_version(run_number, appcast_text, minimum_build))


if __name__ == "__main__":
    run_main(app)
