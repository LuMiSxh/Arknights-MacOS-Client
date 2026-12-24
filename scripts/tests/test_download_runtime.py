# SPDX-License-Identifier: MPL-2.0

import hashlib
import io
import tarfile
from pathlib import Path, PurePosixPath

import download_runtime
import httpx
import pytest
from conftest import runtime_manifest
from runtime_config import RuntimeLayout

URL = "https://example.invalid/runtime.tar.gz"


def digest(value: bytes) -> str:
    return hashlib.sha256(value).hexdigest()


def layout() -> RuntimeLayout:
    return RuntimeLayout.model_validate(runtime_manifest()["lanes"]["arm"]["interface"])


def required_paths(files: RuntimeLayout) -> tuple[PurePosixPath, ...]:
    return (*files.executables, *files.required_regular_files)


def create_runtime(runtime: Path) -> None:
    files = layout()
    for relative in required_paths(files):
        path = runtime / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.touch()
    for relative in files.executables:
        (runtime / relative).chmod(0o755)
    launcher = runtime / files.launcher.path
    launcher.parent.mkdir(parents=True, exist_ok=True)
    launcher.symlink_to(files.launcher.target)


def test_download_resumes_over_https_and_skips_verified_cache(tmp_path: Path) -> None:
    output = tmp_path / "runtime.tar.gz"
    partial = tmp_path / "runtime.tar.gz.part"
    partial.write_bytes(b"prefix")
    seen_headers: list[dict[str, str]] = []

    def handler(request: httpx.Request) -> httpx.Response:
        seen_headers.append(dict(request.headers))
        return httpx.Response(206, content=b"suffix")

    transport = httpx.MockTransport(handler)
    expected = digest(b"prefixsuffix")
    download_runtime.download(
        URL, output, expected, "fixture-agent", 12, transport=transport
    )
    assert seen_headers[0]["range"] == "bytes=6-"
    assert seen_headers[0]["user-agent"] == "fixture-agent"
    assert output.read_bytes() == b"prefixsuffix"
    assert not partial.exists()

    # Second call hits verified cache without making another request.
    download_runtime.download(
        URL, output, expected, "fixture-agent", 12, transport=transport
    )
    assert len(seen_headers) == 1


@pytest.mark.parametrize(
    ("body", "expected_hash_source", "expected_size", "ceiling", "match"),
    [
        (b"tampered", b"runtime", None, None, "SHA-256"),
        (b"runtime", b"runtime", 8, None, "size verification"),
        (b"x" * 11, b"x" * 11, None, 10, "size limit"),
    ],
)
def test_download_rejects_invalid_archive_and_removes_partial(
    tmp_path: Path,
    monkeypatch: pytest.MonkeyPatch,
    body: bytes,
    expected_hash_source: bytes,
    expected_size: int | None,
    ceiling: int | None,
    match: str,
) -> None:
    output = tmp_path / "runtime.tar.gz"
    if ceiling is not None:
        monkeypatch.setattr(download_runtime, "MAXIMUM_RUNTIME_ARCHIVE_BYTES", ceiling)
    transport = httpx.MockTransport(lambda _: httpx.Response(200, content=body))

    with pytest.raises(RuntimeError, match=match):
        download_runtime.download(
            URL,
            output,
            digest(expected_hash_source),
            "fixture-agent",
            expected_size,
            transport=transport,
        )

    assert not output.exists()
    assert not (tmp_path / "runtime.tar.gz.part").exists()


def test_download_preserves_partial_after_network_failure(tmp_path: Path) -> None:
    output = tmp_path / "runtime.tar.gz"
    partial = tmp_path / "runtime.tar.gz.part"
    partial.write_bytes(b"prefix")
    transport = httpx.MockTransport(lambda _: httpx.Response(503))

    with pytest.raises(RuntimeError, match="unable to download"):
        download_runtime.download(
            URL, output, digest(b""), "fixture-agent", transport=transport
        )

    assert partial.read_bytes() == b"prefix"
    assert not output.exists()


@pytest.mark.parametrize(
    "mutation", ("wrong-link", "executable-directory", "file-link", "outside-root")
)
def test_rejects_invalid_runtime_layout(tmp_path: Path, mutation: str) -> None:
    files = layout()
    runtime = tmp_path / "runtime" if mutation == "outside-root" else tmp_path
    create_runtime(runtime)
    if mutation == "wrong-link":
        launcher = runtime / files.launcher.path
        launcher.unlink()
        launcher.symlink_to("wrong")
    elif mutation == "executable-directory":
        executable = runtime / files.executables[0]
        executable.unlink()
        executable.mkdir()
    elif mutation == "file-link":
        required = runtime / files.required_regular_files[0]
        target = required.with_name("real-file")
        required.replace(target)
        required.symlink_to(target.name)
    else:
        outside = tmp_path / "outside"
        escaped_parent = (runtime / files.executables[0]).parent
        outside_parent = outside / escaped_parent.relative_to(runtime)
        outside_parent.parent.mkdir(parents=True, exist_ok=True)
        escaped_parent.replace(outside_parent)
        escaped_parent.symlink_to(outside_parent)
    assert not download_runtime.runtime_is_valid(runtime, files)


def test_runtime_is_valid_checks_declared_paths_and_internal_symlinks(
    tmp_path: Path,
) -> None:
    files = layout()
    create_runtime(tmp_path)
    assert download_runtime.runtime_is_valid(tmp_path, files)

    # Internal executable symlink stays valid.
    executable = tmp_path / files.executables[0]
    target = executable.with_name("internal-executable")
    executable.replace(target)
    executable.symlink_to(target.name)
    assert download_runtime.runtime_is_valid(tmp_path, files)

    # Removing any declared path invalidates the runtime.
    for index, missing in enumerate(required_paths(files)):
        copy = tmp_path / f"case-{index}"
        create_runtime(copy)
        (copy / missing).unlink()
        assert not download_runtime.runtime_is_valid(copy, files), missing


def _archive_bytes() -> bytes:
    files = layout()
    buffer = io.BytesIO()
    with tarfile.open(fileobj=buffer, mode="w:xz") as archive:
        for relative in required_paths(files):
            if relative == files.launcher.path or relative.is_relative_to(
                files.dxmt.payload_directory
            ):
                continue
            data = b"#!/bin/sh\n" if relative in files.executables else b""
            info = tarfile.TarInfo(f"Runtime/{relative}")
            info.size = len(data)
            info.mode = 0o755 if relative in files.executables else 0o644
            archive.addfile(info, io.BytesIO(data))
        launcher = tarfile.TarInfo(f"Runtime/{files.launcher.path}")
        launcher.type = tarfile.SYMTYPE
        launcher.linkname = str(files.launcher.target)
        archive.addfile(launcher)
        for library in files.dxmt.libraries:
            info = tarfile.TarInfo(f"Runtime/DXMT/x64/{library}")
            archive.addfile(info, io.BytesIO(b""))
        for extra in ("Licenses/index.json", "NOTICE.md"):
            info = tarfile.TarInfo(f"Runtime/{extra}")
            archive.addfile(info, io.BytesIO(b""))
    return buffer.getvalue()


def test_prepare_runtime_selects_the_lane_directory(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    payload = _archive_bytes()
    monkeypatch.setattr(download_runtime, "BUILD_DIR", tmp_path / ".build")
    transport = httpx.MockTransport(lambda _: httpx.Response(200, content=payload))
    other = tmp_path / ".build/runtime-x86"
    other.mkdir(parents=True)
    (other / "keep").write_text("untouched", encoding="utf-8")

    destination = download_runtime.prepare_runtime(
        URL,
        digest(payload),
        len(payload),
        layout(),
        "arm",
        "fixture-agent",
        transport=transport,
    )

    assert destination == tmp_path / ".build/runtime-arm"
    assert (destination / "bin/wine64").is_file()
    assert (destination / "DXMT/x64/dxgi.dll").is_file()
    assert (destination / "Licenses/index.json").is_file()
    assert (destination / "NOTICE.md").is_file()
    assert (destination / download_runtime.PREPARED_REVISION_FILE).read_text(
        encoding="utf-8"
    ).strip() == digest(payload)
    assert (other / "keep").read_text(encoding="utf-8") == "untouched"


@pytest.mark.parametrize(
    ("leftover", "expected_requests"),
    [(b"runtime", 0), (b"damaged", 1)],
)
def test_download_settles_a_full_size_partial_before_resuming(
    tmp_path: Path, leftover: bytes, expected_requests: int
) -> None:
    output = tmp_path / "runtime.tar.gz"
    (tmp_path / "runtime.tar.gz.part").write_bytes(leftover)
    ranges: list[str | None] = []

    def handler(request: httpx.Request) -> httpx.Response:
        ranges.append(request.headers.get("range"))
        if "range" in request.headers:
            return httpx.Response(416)
        return httpx.Response(200, content=b"runtime")

    download_runtime.download(
        URL,
        output,
        digest(b"runtime"),
        "fixture-agent",
        7,
        transport=httpx.MockTransport(handler),
    )

    assert ranges == [None] * expected_requests
    assert output.read_bytes() == b"runtime"
    assert not (tmp_path / "runtime.tar.gz.part").exists()
