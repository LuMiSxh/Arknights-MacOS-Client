#!/usr/bin/env -S uv run --locked --no-dev
# SPDX-License-Identifier: MPL-2.0

"""Set the modification times of the Swift sources from their content.

SwiftPM rebuilds a file whose modification time changed, and a checkout changes all of them,
which defeats a restored build cache. Deriving each time from the file's content keeps
unchanged files unchanged.
"""

import os
from collections.abc import Iterator
from pathlib import Path

from lib.common import (
    PROJECT_DIR,
    require_directory,
    require_file,
    run_main,
    sha256_file,
)
from lib.console import make_app, success

STAMP_BASE = 1_000_000_000
SOURCE_DIRECTORIES = ("Sources", "Tests")
MANIFESTS = ("Package.swift", "Package.resolved")


def stamp_time(path: Path) -> int:
    """Return the modification time, in seconds since the epoch, that `path` gets from its content."""
    return STAMP_BASE + int(sha256_file(path)[:7], 16)


def source_files(project: Path) -> Iterator[Path]:
    """Yield the manifests and the regular files under the source directories, without following symlinks."""
    for name in MANIFESTS:
        yield require_file(project / name)
    for name in SOURCE_DIRECTORIES:
        directory = require_directory(project / name)
        for path in directory.rglob("*", recurse_symlinks=False):
            if path.is_file(follow_symlinks=False):
                yield path


def stamp_sources(project: Path) -> list[Path]:
    """Set the modification time of each source file from its content, and return the files."""
    paths = list(source_files(project))
    for path in paths:
        stamp = stamp_time(path)
        os.utime(path, (stamp, stamp))
    return paths


app = make_app(__doc__)


@app.command()
def main() -> None:
    paths = stamp_sources(PROJECT_DIR)
    success(f"Stamped {len(paths)} source files")


if __name__ == "__main__":
    run_main(app)
