# SPDX-License-Identifier: MPL-2.0

"""Bounded HTTPS requests shared by repository scripts that read remote data."""

from collections.abc import Callable, Iterator, Mapping
from contextlib import contextmanager
from dataclasses import dataclass
from pathlib import Path

import httpx

MAX_REDIRECTS = 5


class HttpError(OSError):
    """A request that failed, left HTTPS, or returned more than the allowed bytes."""


@dataclass(frozen=True, slots=True)
class Response:
    body: bytes
    content_type: str


@contextmanager
def _open_https_stream(
    url: str,
    *,
    user_agent: str,
    timeout: float,
    headers: Mapping[str, str] | None = None,
    data: bytes | None = None,
    method: str | None = None,
    transport: httpx.BaseTransport | None = None,
) -> Iterator[httpx.Response]:
    current_url = httpx.URL(url)
    if current_url.scheme != "https":
        raise HttpError(f"remote URL must use HTTPS: {url}")

    request_method = method or ("POST" if data is not None else "GET")
    request_headers = {"User-Agent": user_agent, **(headers or {})}
    request_body = data

    try:
        with httpx.Client(
            timeout=timeout, follow_redirects=False, transport=transport
        ) as client:
            for _ in range(MAX_REDIRECTS + 1):
                with client.stream(
                    request_method,
                    current_url,
                    headers=request_headers,
                    content=request_body,
                ) as response:
                    if response.is_redirect and "location" in response.headers:
                        next_url = current_url.join(response.headers["location"])
                        if next_url.scheme != "https":
                            raise HttpError(
                                f"request redirected to a non-HTTPS URL: {next_url}"
                            )
                        current_url = next_url
                        if response.status_code in {301, 302, 303}:
                            request_method = "GET"
                            request_body = None
                        continue
                    if response.status_code >= 400:
                        raise HttpError(
                            f"request failed with status {response.status_code}: {current_url}"
                        )
                    yield response
                    return
            raise HttpError(f"too many redirects: {url}")
    except HttpError:
        raise
    except httpx.HTTPError as error:
        raise HttpError(f"request failed: {current_url}: {error}") from error


def fetch(
    url: str,
    *,
    user_agent: str,
    timeout: float,
    max_bytes: int,
    headers: Mapping[str, str] | None = None,
    data: bytes | None = None,
    method: str | None = None,
    transport: httpx.BaseTransport | None = None,
) -> Response:
    """Return the body of an HTTPS request, following redirects only to HTTPS URLs."""
    with _open_https_stream(
        url,
        user_agent=user_agent,
        timeout=timeout,
        headers=headers,
        data=data,
        method=method,
        transport=transport,
    ) as response:
        content_type = response.headers.get("Content-Type", "").split(";")[0].strip()
        chunks = bytearray()
        for chunk in response.iter_bytes():
            chunks.extend(chunk)
            if len(chunks) > max_bytes:
                raise HttpError(
                    f"remote response exceeds {max_bytes} bytes: {response.url}"
                )
        return Response(bytes(chunks), content_type)


def download_file(
    url: str,
    partial: Path,
    *,
    user_agent: str,
    max_bytes: int,
    timeout: float = 60.0,
    on_progress: Callable[[int, int | None], None] | None = None,
    transport: httpx.BaseTransport | None = None,
) -> int:
    """Stream an HTTPS resource into `partial`, resuming when the server supports Range."""
    existing = partial.stat().st_size if partial.is_file() else 0
    headers = {"Range": f"bytes={existing}-"} if existing > 0 else None

    with _open_https_stream(
        url,
        user_agent=user_agent,
        timeout=timeout,
        headers=headers,
        transport=transport,
    ) as response:
        resuming = existing > 0 and response.status_code == 206
        written = existing if resuming else 0
        content_length = response.headers.get("Content-Length")
        total = (
            written + int(content_length)
            if content_length and content_length.isdigit()
            else None
        )
        if on_progress is not None:
            on_progress(written, total)
        partial.parent.mkdir(parents=True, exist_ok=True)
        with partial.open("ab" if resuming else "wb") as file:
            for chunk in response.iter_bytes(chunk_size=256 * 1024):
                written += len(chunk)
                if written > max_bytes:
                    raise HttpError(
                        f"remote response exceeds {max_bytes} bytes: {response.url}"
                    )
                file.write(chunk)
                if on_progress is not None:
                    on_progress(written, total)
        return written
