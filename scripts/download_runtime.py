#!/usr/bin/env -S uv run --locked --no-dev
# SPDX-License-Identifier: MPL-2.0

"""Download and prepare the runtime pinned for one architecture."""

from __future__ import annotations

import hashlib
import tempfile
from pathlib import Path
from typing import TYPE_CHECKING, Annotated

import typer
from lib.common import BUILD_DIR, PROJECT_DIR, fail, remove_path, run_main

if TYPE_CHECKING:
    import httpx
from lib.console import info, make_app, make_download_progress, success, warning
from lib.extract_runtime import extract
from lib.http import HttpError, download_file
from lib.project_config import RUNTIME_CONFIG, load_project_configuration
from runtime_config import (
    MAXIMUM_RUNTIME_ARCHIVE_BYTES,
    PREPARED_REVISION_FILE,
    RUNTIME_ARCHITECTURES,
    RuntimeLayout,
    load_runtime_config,
    runtime_is_valid,
)


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as file:
        while chunk := file.read(1024 * 1024):
            digest.update(chunk)
    return digest.hexdigest()


def download(
    url: str,
    output: Path,
    expected_sha256: str,
    user_agent: str,
    expected_size: int | None = None,
    *,
    transport: httpx.BaseTransport | None = None,
) -> None:
    """Fetch `url` with a resumable HTTPS transfer, verify it, and rename it into place."""
    if (
        output.is_file()
        and sha256(output) == expected_sha256
        and (expected_size is None or output.stat().st_size == expected_size)
    ):
        info("Using the verified runtime archive from the local cache")
        return

    partial = output.with_suffix(output.suffix + ".part")
    # A server answers 416 to a Range request past the end, so settle a full partial here.
    if (
        expected_size is not None
        and partial.is_file()
        and partial.stat().st_size >= expected_size
    ):
        if (
            partial.stat().st_size == expected_size
            and sha256(partial) == expected_sha256
        ):
            partial.replace(output)
            return
        partial.unlink()
    info("Downloading the pinned runtime")
    with make_download_progress() as progress:
        task_id = progress.add_task("Runtime archive", total=expected_size)

        def on_progress(written: int, total: int | None) -> None:
            progress.update(task_id, completed=written, total=total or expected_size)

        try:
            actual_size = download_file(
                url,
                partial,
                user_agent=user_agent,
                max_bytes=MAXIMUM_RUNTIME_ARCHIVE_BYTES,
                on_progress=on_progress,
                transport=transport,
            )
        except HttpError as error:
            if "exceeds" in str(error):
                partial.unlink(missing_ok=True)
                fail("runtime archive exceeds the download size limit")
            # Keep the .part file so the next run resumes it.
            fail(f"unable to download the runtime: {error}")

    if expected_size is not None and actual_size != expected_size:
        partial.unlink(missing_ok=True)
        fail(
            "downloaded runtime failed size verification "
            f"(expected {expected_size} bytes, got {actual_size})"
        )
    actual_sha256 = sha256(partial)
    if actual_sha256 != expected_sha256:
        partial.unlink(missing_ok=True)
        fail(
            "downloaded runtime failed SHA-256 verification "
            f"(expected {expected_sha256}, got {actual_sha256})"
        )
    partial.replace(output)


def prepare_runtime(
    url: str,
    checksum: str,
    size_bytes: int,
    layout: RuntimeLayout,
    architecture: str,
    user_agent: str,
    *,
    transport: httpx.BaseTransport | None = None,
) -> Path:
    destination = BUILD_DIR / f"runtime-{architecture}"
    revision_file = destination / PREPARED_REVISION_FILE
    if (
        revision_file.is_file()
        and revision_file.read_text(encoding="utf-8").strip() == checksum
        and runtime_is_valid(destination, layout)
    ):
        info(f"The prepared {architecture} runtime is already current")
        return destination

    cache_dir = BUILD_DIR / "runtime-downloads"
    cache_dir.mkdir(parents=True, exist_ok=True)
    archive = cache_dir / f"{checksum}.tar.xz"
    download(url, archive, checksum, user_agent, size_bytes, transport=transport)

    BUILD_DIR.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(
        prefix=".runtime-download.", dir=BUILD_DIR
    ) as name:
        staging = Path(name)
        info("Extracting the verified runtime")
        runtime = extract(archive, staging / "runtime-archive")
        launcher = runtime / layout.launcher.path
        launcher.parent.mkdir(parents=True, exist_ok=True)
        if not launcher.exists() and not launcher.is_symlink():
            warning("Runtime archive is missing the launcher alias; adding it")
            launcher.symlink_to(layout.launcher.target)
        if not runtime_is_valid(runtime, layout):
            fail(f"runtime archive does not satisfy the {architecture} interface")
        (runtime / PREPARED_REVISION_FILE).write_text(f"{checksum}\n", encoding="utf-8")
        remove_path(destination)
        runtime.replace(destination)
    success(f"The {architecture} runtime is ready")
    return destination


app = make_app(__doc__)


@app.command()
def main(
    architecture: Annotated[
        str,
        typer.Option(
            "--architecture",
            help=f"Runtime lane to download ({', '.join(RUNTIME_ARCHITECTURES)}).",
        ),
    ],
) -> None:
    project_configuration = load_project_configuration()
    config = load_runtime_config(PROJECT_DIR / RUNTIME_CONFIG)
    lane = config.lane(architecture)
    if not lane.runtime.is_available:
        fail(f"the {lane.name} runtime has no published pin yet")
    print(
        prepare_runtime(
            lane.runtime.url,
            lane.runtime.sha256,
            lane.runtime.size_bytes,
            lane.layout,
            lane.name,
            f"{project_configuration.product.bundle_identifier}.build",
        )
    )


if __name__ == "__main__":
    run_main(app)
