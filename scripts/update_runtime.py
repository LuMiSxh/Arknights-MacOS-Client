#!/usr/bin/env -S uv run --locked --no-dev
# SPDX-License-Identifier: MPL-2.0

"""Pin a published runtime release and update every mention of it."""

from __future__ import annotations

import hashlib
import json
import re
import urllib.parse
from collections.abc import Callable, Mapping
from pathlib import Path
from typing import Annotated

import typer
from lib import generated_blocks
from lib.common import PROJECT_DIR, fail, run_main
from lib.console import info, make_app, success
from lib.http import HttpError
from lib.http import fetch as http_fetch
from lib.project_config import RUNTIME_CONFIG, load_project_configuration
from licenses import (
    NOTICES_DOCUMENT,
    Component,
    generate_documents,
    load_client_components,
    tree_url,
)
from runtime_config import (
    REPOSITORY,
    REPOSITORY_URL,
    RUNTIME_ARCHITECTURES,
    SHA256_PATTERN,
    RuntimeManifest,
    load_runtime_config,
    parse_runtime_manifest,
)

RELEASES_API = f"https://api.github.com/repos/{REPOSITORY}/releases?per_page=100"
BLOCK_NAMESPACE = "runtime"
TAG_PATTERN = re.compile(r"^v[0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.]+)?$")
MAXIMUM_ASSET_BYTES = 8 * 1_024 * 1_024
CHECKSUMS_ASSET = "SHA256SUMS"
MANIFEST_ASSET = "runtime.json"

Fetch = Callable[[str], bytes]


def https_fetcher(user_agent: str) -> Fetch:
    """Return a bounded HTTPS GET that follows redirects to HTTPS URLs only."""

    def fetch(url: str) -> bytes:
        try:
            return http_fetch(
                url,
                user_agent=user_agent,
                timeout=30,
                max_bytes=MAXIMUM_ASSET_BYTES,
            ).body
        except HttpError as error:
            fail(str(error))

    return fetch


def normalize_tag(value: str) -> str:
    tag = value if value.startswith("v") else f"v{value}"
    if TAG_PATTERN.fullmatch(tag) is None:
        fail(f"not a runtime release tag: {value}")
    return tag


def latest_tag(fetch: Fetch, include_prerelease: bool) -> str:
    """Return the newest published runtime release; skip drafts."""
    releases = json.loads(fetch(RELEASES_API))
    if not isinstance(releases, list):
        fail("GitHub returned an invalid release list")
    published = [
        release
        for release in releases
        if isinstance(release, dict)
        and not release.get("draft")
        and (include_prerelease or not release.get("prerelease"))
        and isinstance(release.get("tag_name"), str)
        and TAG_PATTERN.fullmatch(release["tag_name"])
        and isinstance(release.get("published_at"), str)
    ]
    if not published:
        hint = (
            ""
            if include_prerelease
            else "; pass --include-prerelease to accept a prerelease"
        )
        fail(f"no published runtime release found{hint}")
    return max(published, key=lambda release: release["published_at"])["tag_name"]


def asset_url(tag: str, name: str) -> str:
    return f"{REPOSITORY_URL}/releases/download/{tag}/{name}"


def parse_checksums(text: bytes) -> dict[str, str]:
    digests: dict[str, str] = {}
    for line in text.decode("utf-8").splitlines():
        digest, _, name = line.partition("  ")
        if re.fullmatch(SHA256_PATTERN, digest) is None or not name or name in digests:
            fail(f"SHA256SUMS has an invalid or repeated line: {line!r}")
        digests[name] = digest
    return digests


def _verify_listed(checksums: Mapping[str, str], name: str, digest: str) -> None:
    listed = checksums.get(name)
    if listed is None:
        fail(f"SHA256SUMS does not list {name}")
    if listed != digest:
        fail(f"SHA256SUMS lists {listed} for {name}, expected {digest}")


def fetch_manifest(fetch: Fetch, tag: str) -> tuple[bytes, RuntimeManifest]:
    """Download `runtime.json` of a release and check it against `SHA256SUMS`."""
    checksums = parse_checksums(fetch(asset_url(tag, CHECKSUMS_ASSET)))
    if MANIFEST_ASSET not in checksums:
        fail(
            f"release {tag} has no {MANIFEST_ASSET}; "
            "releases up to v1.1.0-rc2 do not publish one and cannot be pinned"
        )
    raw = fetch(asset_url(tag, MANIFEST_ASSET))
    _verify_listed(checksums, MANIFEST_ASSET, hashlib.sha256(raw).hexdigest())
    manifest = parse_runtime_manifest(raw, f"{MANIFEST_ASSET} of {tag}")
    if manifest.tag != tag:
        fail(f"{MANIFEST_ASSET} of {tag} describes version {manifest.version}")
    for lane in RUNTIME_ARCHITECTURES:
        for asset in manifest.lane(lane).assets:
            _verify_listed(checksums, asset.name, asset.sha256)
    return raw, manifest


def _slug(repository: str) -> str:
    return urllib.parse.urlparse(repository).path.strip("/")


def render_components_block(
    manifest: RuntimeManifest, components: tuple[Component, ...]
) -> str:
    lines = [
        "| Runtime | Component | Version or revision | License | Exact provenance source |",
        "| --- | --- | --- | --- | --- |",
    ]
    for lane in RUNTIME_ARCHITECTURES:
        for key, source in manifest.lane(lane).components:
            entry = next((c for c in components if c.runtime_component == key), None)
            if entry is None:
                fail(
                    "docs/legal/licenses/index.toml has no entry for runtimeComponent "
                    f"{key}"
                )
            lines.append(
                f"| {lane} | {entry.name} | {source.version}, `{source.commit}` "
                f"| {entry.spdx} | [{_slug(source.repository)} commit]"
                f"({tree_url(source.repository, source.commit)}) |"
            )
    return "\n".join(lines) + "\n"


def render_build_block(manifest: RuntimeManifest) -> str:
    release = f"[{manifest.tag}]({REPOSITORY_URL}/releases/tag/{manifest.tag})"
    lines = [
        "| Runtime | Release | Archive SHA-256 | Archive size |",
        "| --- | --- | --- | --- |",
    ]
    for lane in RUNTIME_ARCHITECTURES:
        archive = manifest.lane(lane).archive
        lines.append(
            f"| {lane} | {release} | `{archive.sha256}` | {archive.size_bytes} bytes |"
        )
    return (
        "The client pins one runtime archive per architecture. The launcher downloads "
        "the archive for your Mac; the app bundle does not contain a runtime. Each "
        "archive carries its own build provenance, license texts, and notices. The "
        "client does not generate a runtime closure inventory."
        "\n\n" + "\n".join(lines) + "\n"
    )


def runtime_blocks(root: Path, manifest: RuntimeManifest) -> dict[str, str]:
    problems: list[str] = []
    components = load_client_components(root, manifest, problems)
    if problems:
        fail("\n".join(problems))
    return {
        "components": render_components_block(manifest, components),
        "build": render_build_block(manifest),
    }


def render_documents(root: Path, manifest: RuntimeManifest) -> dict[Path, str]:
    """Return the documents with their `runtime` blocks filled from `manifest`."""
    return generated_blocks.render_documents(
        root,
        {NOTICES_DOCUMENT: runtime_blocks(root, manifest)},
        BLOCK_NAMESPACE,
    )


def check(root: Path) -> None:
    """Fail when `runtime.json` is invalid or a `runtime` block is stale; no network."""
    manifest = load_runtime_config(root / RUNTIME_CONFIG)
    stale = generated_blocks.stale_documents(root, render_documents(root, manifest))
    if stale:
        fail(
            "\n".join(
                f"{path}: runtime blocks are stale; "
                f"run just runtime update {manifest.tag}"
                for path in stale
            )
        )


def update(root: Path, tag: str, fetch: Fetch) -> list[Path]:
    """Store `runtime.json` of `tag` unchanged and regenerate the blocks built from it."""
    raw, manifest = fetch_manifest(fetch, tag)
    documents = generate_documents(root, manifest)
    documents[NOTICES_DOCUMENT] = generated_blocks.apply_blocks(
        documents[NOTICES_DOCUMENT], runtime_blocks(root, manifest), BLOCK_NAMESPACE
    )
    # Every check and render has passed; only now change files.
    changed: list[Path] = []
    target = root / RUNTIME_CONFIG
    if target.read_bytes() != raw:
        target.write_bytes(raw)
        changed.append(RUNTIME_CONFIG)
    return [*changed, *generated_blocks.write_documents(root, documents)]


app = make_app(__doc__)


@app.command()
def main(
    tag: Annotated[str, typer.Argument(help="Release tag or 'latest'.")] = "latest",
    include_prerelease: Annotated[
        bool,
        typer.Option("--include-prerelease", help="Let latest select a prerelease."),
    ] = False,
    check_only: Annotated[
        bool, typer.Option("--check", help="Verify without writing.")
    ] = False,
) -> None:
    if check_only:
        check(PROJECT_DIR)
        success("The runtime pin and its generated blocks are current")
        return

    product = load_project_configuration().product
    fetch = https_fetcher(f"{product.bundle_identifier}.build")
    info("Resolving the runtime release")
    resolved_tag = (
        latest_tag(fetch, include_prerelease) if tag == "latest" else normalize_tag(tag)
    )
    info(f"Pinning the runtime {resolved_tag}")
    changed = update(PROJECT_DIR, resolved_tag, fetch)
    for path in changed:
        info(f"Updated {path}")
    success(
        f"The runtime {resolved_tag} is pinned"
        if changed
        else f"The runtime {resolved_tag} was already pinned"
    )


if __name__ == "__main__":
    run_main(app)
