# SPDX-License-Identifier: MPL-2.0

import httpx
import pytest
from lib import http


def _transport(
    status: int = 200,
    body: bytes = b"ok",
    headers: dict[str, str] | None = None,
) -> httpx.MockTransport:
    def handler(request: httpx.Request) -> httpx.Response:
        return httpx.Response(
            status, content=body, headers=headers or {}, request=request
        )

    return httpx.MockTransport(handler)


def test_rejects_non_https_urls_and_redirects() -> None:
    with pytest.raises(http.HttpError, match="HTTPS"):
        http.fetch(
            "http://example.com/a.png",
            user_agent="test",
            timeout=5,
            max_bytes=16,
            transport=_transport(),
        )

    with pytest.raises(http.HttpError, match="non-HTTPS"):
        http.fetch(
            "https://example.com/a.png",
            user_agent="test",
            timeout=5,
            max_bytes=16,
            transport=_transport(302, headers={"Location": "http://example.com/b.png"}),
        )


def test_enforces_response_size_limit_and_returns_body_and_content_type() -> None:
    response = http.fetch(
        "https://example.com/a.png",
        user_agent="test",
        timeout=5,
        max_bytes=8,
        transport=_transport(
            200,
            body=b"12345678",
            headers={"Content-Type": "image/png; charset=binary"},
        ),
    )
    assert response == http.Response(b"12345678", "image/png")

    with pytest.raises(http.HttpError, match="exceeds 8 bytes"):
        http.fetch(
            "https://example.com/a.png",
            user_agent="test",
            timeout=5,
            max_bytes=8,
            transport=_transport(200, body=b"123456789"),
        )
