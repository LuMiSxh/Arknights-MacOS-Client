# SPDX-License-Identifier: MPL-2.0

import hashlib
import json
import shutil
from collections.abc import Callable
from pathlib import Path
from typing import Any

import licenses
import pytest
import update_runtime as runtime_update
from conftest import RELEASES, runtime_manifest
from lib import generated_blocks
from lib.common import PROJECT_DIR, ScriptError
from lib.project_config import RUNTIME_CONFIG
from runtime_config import load_runtime_config

NEW_TAG = "v99.0.0-rc1"
RELEASE_URL = f"{RELEASES}/{NEW_TAG}"
DOCUMENTS = (
    licenses.NOTICES_DOCUMENT,
    licenses.SOURCE_DOCUMENT,
    licenses.LICENSE_TEXTS_DOCUMENT,
)


def release_bytes(manifest: dict[str, Any] | None = None) -> bytes:
    """Serialize differently from the launcher so a rewrite would be visible."""
    manifest = manifest or runtime_manifest(NEW_TAG.removeprefix("v"))
    return json.dumps(manifest, indent=4).encode("utf-8")


def release_assets(body: bytes) -> dict[str, bytes]:
    """Return one release: `runtime.json` and the `SHA256SUMS` of all assets."""
    manifest = json.loads(body)
    digests = {"runtime.json": hashlib.sha256(body).hexdigest()}
    for lane in manifest["lanes"].values():
        for asset in (lane["archive"], *lane["deltas"]):
            digests[asset["url"].rsplit("/", 1)[1]] = asset["sha256"]
    listing = "".join(f"{digest}  {name}\n" for name, digest in digests.items())
    return {"runtime.json": body, "SHA256SUMS": listing.encode("utf-8")}


def release_fetch(assets: dict[str, bytes]) -> Callable[[str], bytes]:
    """Serve the release assets from memory; fail on any other URL."""
    prefix = f"{RELEASE_URL}/"

    def fetch(url: str) -> bytes:
        assert url.startswith(prefix), url
        return assets[url.removeprefix(prefix)]

    return fetch


def snapshot(root: Path) -> dict[Path, bytes]:
    return {path: (root / path).read_bytes() for path in (RUNTIME_CONFIG, *DOCUMENTS)}


@pytest.fixture
def project(tmp_path: Path) -> Path:
    shutil.copytree(PROJECT_DIR / "docs/legal", tmp_path / "docs/legal")
    (tmp_path / RUNTIME_CONFIG).parent.mkdir(parents=True)
    (tmp_path / RUNTIME_CONFIG).write_text(
        json.dumps(runtime_manifest()), encoding="utf-8"
    )
    licenses.regenerate(tmp_path)
    manifest = load_runtime_config(tmp_path / RUNTIME_CONFIG)
    generated_blocks.write_documents(
        tmp_path, runtime_update.render_documents(tmp_path, manifest)
    )
    return tmp_path


def test_project_runtime_pin_is_current() -> None:
    runtime_update.check(PROJECT_DIR)


def test_update_stores_the_release_manifest_unchanged(project: Path) -> None:
    body = release_bytes()

    changed = runtime_update.update(
        project, NEW_TAG, release_fetch(release_assets(body))
    )

    assert changed == [
        RUNTIME_CONFIG,
        licenses.NOTICES_DOCUMENT,
        licenses.SOURCE_DOCUMENT,
    ]
    assert (project / RUNTIME_CONFIG).read_bytes() == body
    notices = (project / licenses.NOTICES_DOCUMENT).read_text(encoding="utf-8")
    assert (
        f"| x86 | [v99.0.0-rc1](https://github.com/LuMiSxh/Arknights-MacOS-Runtime/"
        f"releases/tag/v99.0.0-rc1) | `{'a' * 64}` | 400000000 bytes |\n"
    ) in notices
    assert (
        f"| arm | WineCX / Wine | 11.18, `{'6' * 40}` | LGPL-2.1-or-later "
        f"| [wine/wine commit](https://gitlab.winehq.org/wine/wine/-/tree/{'6' * 40}) |\n"
    ) in notices
    runtime_update.check(project)


def _edited(edit: Callable[[dict[str, Any]], object]) -> dict[str, bytes]:
    manifest = runtime_manifest(NEW_TAG.removeprefix("v"))
    edit(manifest)
    return release_assets(release_bytes(manifest))


def _relisted(name: str, replacement: str) -> dict[str, bytes]:
    assets = release_assets(release_bytes())
    lines = assets["SHA256SUMS"].decode("utf-8").splitlines(keepends=True)
    assets["SHA256SUMS"] = "".join(
        replacement if line.endswith(f"  {name}\n") else line for line in lines
    ).encode("utf-8")
    return assets


@pytest.mark.parametrize(
    ("assets", "message"),
    [
        pytest.param(
            _relisted("runtime.json", ""),
            "release v99.0.0-rc1 has no runtime.json",
            id="release-without-manifest",
        ),
        pytest.param(
            _relisted("runtime.json", f"{'f' * 64}  runtime.json\n"),
            f"SHA256SUMS lists {'f' * 64} for runtime.json",
            id="manifest-differs",
        ),
        pytest.param(
            _relisted(
                "runtime-arm64-from-0.7.0.delta.tar.xz",
                f"{'f' * 64}  runtime-arm64-from-0.7.0.delta.tar.xz\n",
            ),
            f"SHA256SUMS lists {'f' * 64} for runtime-arm64-from-0.7.0",
            id="delta-differs",
        ),
        pytest.param(
            _relisted("runtime-x86_64.tar.xz", ""),
            "SHA256SUMS does not list runtime-x86_64.tar.xz",
            id="archive-unlisted",
        ),
        pytest.param(
            release_assets(release_bytes(runtime_manifest("98.0.0"))),
            "describes version 98.0.0",
            id="other-release",
        ),
        pytest.param(
            _edited(lambda m: m.update(interface={})),
            "invalid runtime manifest",
            id="unknown-key",
        ),
    ],
)
def test_update_writes_nothing_when_a_check_fails(
    project: Path, assets: dict[str, bytes], message: str
) -> None:
    before = snapshot(project)

    with pytest.raises(ScriptError, match=message):
        runtime_update.update(project, NEW_TAG, release_fetch(assets))

    assert snapshot(project) == before


def test_update_writes_nothing_when_a_document_cannot_be_rendered(
    project: Path,
) -> None:
    source = project / licenses.SOURCE_DOCUMENT
    source.write_text("# Source code\n", encoding="utf-8")
    before = snapshot(project)

    with pytest.raises(ScriptError, match="generated block not found"):
        runtime_update.update(
            project, NEW_TAG, release_fetch(release_assets(release_bytes()))
        )

    assert snapshot(project) == before


def releases_fetch(releases: list[dict[str, object]]) -> Callable[[str], bytes]:
    def fetch(url: str) -> bytes:
        assert url == runtime_update.RELEASES_API
        return json.dumps(releases).encode()

    return fetch


def release_entry(tag: str, published: str, **flags: bool) -> dict[str, object]:
    return {"tag_name": tag, "published_at": published, **flags}


def test_latest_skips_drafts_and_prereleases_by_default() -> None:
    fetch = releases_fetch(
        [
            release_entry("v0.8.0", "2026-05-01T00:00:00Z", draft=True),
            release_entry("v0.7.0-rc2", "2026-04-01T00:00:00Z", prerelease=True),
            release_entry("v0.6.1", "2026-03-01T00:00:00Z"),
            release_entry("v0.6.0", "2026-02-01T00:00:00Z"),
            release_entry("nightly", "2026-06-01T00:00:00Z"),
        ]
    )
    assert runtime_update.latest_tag(fetch, include_prerelease=False) == "v0.6.1"
    assert runtime_update.latest_tag(fetch, include_prerelease=True) == "v0.7.0-rc2"

    prerelease_only = releases_fetch(
        [release_entry("v0.7.0-rc1", "2026-04-01T00:00:00Z", prerelease=True)]
    )
    with pytest.raises(ScriptError, match="--include-prerelease"):
        runtime_update.latest_tag(prerelease_only, include_prerelease=False)


def test_normalize_tag_accepts_semver_and_rejects_traversal() -> None:
    assert runtime_update.normalize_tag("0.7.0-rc2") == "v0.7.0-rc2"
    with pytest.raises(ScriptError, match="not a runtime release tag"):
        runtime_update.normalize_tag("../latest")


def test_check_detects_stale_blocks(project: Path) -> None:
    runtime_update.check(project)
    notices = project / licenses.NOTICES_DOCUMENT
    notices.write_text(
        notices.read_text(encoding="utf-8").replace("/tag/v0.8.0", "/tag/v0.0.0"),
        encoding="utf-8",
    )

    with pytest.raises(ScriptError, match="just runtime update v0.8.0"):
        runtime_update.check(project)
