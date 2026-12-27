# SPDX-License-Identifier: MPL-2.0

import hashlib
import io
import tarfile
from pathlib import Path

import download_runtime
import httpx
import pytest
from runtime_config import RuntimeAsset

URL = "https://example.invalid/runtime.tar.gz"


def digest(value: bytes) -> str:
    return hashlib.sha256(value).hexdigest()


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


def _archive_bytes() -> bytes:
    buffer = io.BytesIO()
    with tarfile.open(fileobj=buffer, mode="w:xz") as archive:
        for name in ("bin/wine64", "Licenses/index.json", "NOTICE.md"):
            data = name.encode()
            info = tarfile.TarInfo(f"Runtime/{name}")
            info.size = len(data)
            archive.addfile(info, io.BytesIO(data))
    return buffer.getvalue()


def test_prepare_runtime_extracts_into_the_lane_directory_once(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    payload = _archive_bytes()
    monkeypatch.setattr(download_runtime, "BUILD_DIR", tmp_path / ".build")
    requests: list[str] = []

    def handler(request: httpx.Request) -> httpx.Response:
        requests.append(str(request.url))
        return httpx.Response(200, content=payload)

    other = tmp_path / ".build/runtime-x86"
    other.mkdir(parents=True)
    (other / "keep").write_text("untouched", encoding="utf-8")
    pinned = RuntimeAsset.model_validate(
        {"url": URL, "sha256": digest(payload), "sizeBytes": len(payload)}
    )

    for _ in range(2):
        destination = download_runtime.prepare_runtime(
            pinned, "arm", "fixture-agent", transport=httpx.MockTransport(handler)
        )

    assert requests == [URL]
    assert destination == tmp_path / ".build/runtime-arm"
    assert (destination / "bin/wine64").read_bytes() == b"bin/wine64"
    assert (destination / "Licenses/index.json").read_bytes() == b"Licenses/index.json"
    assert (destination / download_runtime.PREPARED_REVISION_FILE).read_text(
        encoding="utf-8"
    ) == f"{digest(payload)}\n"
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
