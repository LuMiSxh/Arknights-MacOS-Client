# SPDX-License-Identifier: MPL-2.0

import json
from pathlib import Path

import pytest
import runtime_config
from conftest import runtime_manifest
from lib.project_config import RUNTIME_CONFIG


def _write(path: Path, value: dict[str, object]) -> None:
    path.write_text(json.dumps(value), encoding="utf-8")


@pytest.mark.parametrize(
    ("mutate", "message"),
    [
        (
            lambda v: v["lanes"]["x86"]["runtime"].update(sha256="latest"),
            "lowercase SHA-256",
        ),
        (
            lambda v: v["lanes"]["x86"]["runtime"].update(sizeBytes=0),
            "pin must be complete or empty",
        ),
        (
            lambda v: v["lanes"]["x86"]["runtime"].update(
                url="http://example.com/r.tar.gz"
            ),
            "must use HTTPS",
        ),
        (
            lambda v: v["lanes"]["x86"].update(minimumMacOS="macOS 15"),
            "minimumMacOS must be a version",
        ),
        (lambda v: v.update(runtime={}), "keep the runtime contract in lanes"),
        (
            lambda v: v["lanes"]["x86"]["components"].update(newMedia="2"),
            "missing component sources",
        ),
    ],
)
def test_rejects_invalid_manifests(
    tmp_path: Path, mutate: object, message: str
) -> None:
    config = tmp_path / "runtime.json"
    value = runtime_manifest()
    mutate(value)  # type: ignore[operator]
    _write(config, value)

    with pytest.raises(RuntimeError, match=message):
        runtime_config.load_runtime_config(config)


def test_accepts_an_unpublished_lane_and_rejects_missing_lane_selection(
    tmp_path: Path,
) -> None:
    config = tmp_path / "runtime.json"
    value = runtime_manifest()
    value["lanes"]["arm"]["runtime"] = {
        "name": "Arknights macOS Runtime 0.9.0+arm",
        "version": "0.9.0+arm",
        "url": "",
        "sha256": "",
        "sizeBytes": 0,
        "deltas": [],
    }
    value["lanes"]["arm"]["components"] = {}
    value["lanes"]["arm"]["provenance"] = {}
    _write(config, value)
    loaded = runtime_config.load_runtime_config(config)
    assert not loaded.lane("arm").runtime.is_available

    del value["lanes"]["arm"]
    _write(config, value)
    with pytest.raises(RuntimeError, match="no arm lane"):
        runtime_config.load_runtime_config(config).lane("arm")


@pytest.mark.parametrize("state", ["missing", "stale", "current"])
def test_prepared_runtime_is_used_only_when_it_matches_the_lane_pin(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch, state: str
) -> None:
    (tmp_path / RUNTIME_CONFIG).parent.mkdir(parents=True)
    _write(tmp_path / RUNTIME_CONFIG, runtime_manifest())
    config = runtime_config.load_runtime_config(tmp_path / RUNTIME_CONFIG)
    lane = config.lane("arm")
    directory = tmp_path / ".build" / "runtime-arm"
    monkeypatch.setattr(runtime_config, "runtime_is_valid", lambda *_: True)
    if state != "missing":
        directory.mkdir(parents=True)
        revision = "0" * 64 if state == "stale" else lane.runtime.sha256
        (directory / runtime_config.PREPARED_REVISION_FILE).write_text(
            revision, encoding="utf-8"
        )

    assert runtime_config.prepared_runtime(tmp_path, "arm") == (
        directory if state == "current" else None
    )
    assert runtime_config.prepared_runtime(tmp_path, "x86") is None
