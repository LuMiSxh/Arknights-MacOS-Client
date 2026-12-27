# SPDX-License-Identifier: MPL-2.0

import json
from collections.abc import Callable
from pathlib import Path
from typing import Any

import pytest
import runtime_config
from conftest import runtime_manifest
from lib.common import ScriptError
from lib.project_config import RUNTIME_CONFIG


def _x86(manifest: dict[str, Any]) -> dict[str, Any]:
    return manifest["lanes"]["x86_64"]


@pytest.mark.parametrize(
    ("mutate", "message"),
    [
        (lambda m: m.update(schemaVersion=4), "schemaVersion"),
        (lambda m: m.update(architecture="x86"), "architecture"),
        (lambda m: m["lanes"].pop("arm64"), "arm64"),
        (lambda m: _x86(m)["archive"].update(sha256="latest"), "sha256"),
        (lambda m: _x86(m)["archive"].update(sizeBytes=0), "sizeBytes"),
        (lambda m: _x86(m)["archive"].update(sizeBytes="1"), "sizeBytes"),
        (lambda m: _x86(m).update(minimumMacOS="15.0.1"), "minimumMacOS"),
        (lambda m: _x86(m)["components"].pop("moltenvk"), "moltenvk"),
        (
            lambda m: _x86(m)["components"]["wine"].update(commit="abc"),
            "commit",
        ),
        (
            lambda m: _x86(m)["components"]["wine"].update(
                repository="https://example.com/wine.git"
            ),
            ".git suffix",
        ),
        (
            lambda m: _x86(m)["archive"].update(
                url=_x86(m)["archive"]["url"].replace("v0.8.0", "v0.7.0")
            ),
            "asset URL must be",
        ),
        (
            lambda m: m["lanes"]["arm64"]["deltas"].append(
                m["lanes"]["arm64"]["deltas"][0]
            ),
            "repeat a from version",
        ),
    ],
)
def test_rejects_invalid_manifests(
    mutate: Callable[[dict[str, Any]], object], message: str
) -> None:
    manifest = runtime_manifest()
    mutate(manifest)

    with pytest.raises(ScriptError, match=message):
        runtime_config.parse_runtime_manifest(
            json.dumps(manifest).encode("utf-8"), "runtime.json"
        )


@pytest.mark.parametrize("state", ["missing", "stale", "current"])
def test_prepared_runtime_is_used_only_when_it_matches_the_lane_pin(
    tmp_path: Path, state: str
) -> None:
    (tmp_path / RUNTIME_CONFIG).parent.mkdir(parents=True)
    (tmp_path / RUNTIME_CONFIG).write_text(
        json.dumps(runtime_manifest()), encoding="utf-8"
    )
    directory = tmp_path / ".build" / "runtime-arm"
    if state != "missing":
        directory.mkdir(parents=True)
        revision = "0" * 64 if state == "stale" else "b" * 64
        (directory / runtime_config.PREPARED_REVISION_FILE).write_text(
            revision, encoding="utf-8"
        )

    assert runtime_config.prepared_runtime(tmp_path, "arm") == (
        directory if state == "current" else None
    )
    assert runtime_config.prepared_runtime(tmp_path) is None
