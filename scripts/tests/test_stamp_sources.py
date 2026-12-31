# SPDX-License-Identifier: MPL-2.0

import os
from pathlib import Path

from stamp_sources import stamp_sources

EARLIER = 1_700_000_000
LATER = 1_800_000_000
# The first value is SHA-256 of "let value = 1\n" (ccdab916...), the second of "let value = 2\n" (5a538d8c...).
STAMP_FOR_VALUE_ONE = 1_214_805_393
STAMP_FOR_VALUE_TWO = 1_094_714_072


def write_source(path: Path, content: bytes, modified: int) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(content)
    os.utime(path, (modified, modified))


def make_project(root: Path) -> Path:
    write_source(root / "Package.swift", b"// swift-tools-version: 6.2\n", EARLIER)
    write_source(root / "Package.resolved", b"{}\n", LATER)
    write_source(root / "Sources/App/First.swift", b"let value = 1\n", EARLIER)
    write_source(root / "Sources/App/Second.swift", b"let value = 1\n", LATER)
    write_source(root / "Tests/AppTests/Changed.swift", b"let value = 2\n", EARLIER)
    return root


def stamp_of(path: Path) -> int:
    return int(path.stat().st_mtime)


def test_stamp_depends_only_on_content(tmp_path: Path) -> None:
    project = make_project(tmp_path)

    stamp_sources(project)

    assert stamp_of(project / "Sources/App/First.swift") == STAMP_FOR_VALUE_ONE
    assert stamp_of(project / "Sources/App/Second.swift") == STAMP_FOR_VALUE_ONE
    assert stamp_of(project / "Tests/AppTests/Changed.swift") == STAMP_FOR_VALUE_TWO


def test_symlinks_are_not_followed(tmp_path: Path) -> None:
    outside = tmp_path / "outside.swift"
    write_source(outside, b"let value = 3\n", EARLIER)
    project = make_project(tmp_path / "project")
    (project / "Sources/App/Link.swift").symlink_to(outside)

    stamp_sources(project)

    assert stamp_of(outside) == EARLIER
