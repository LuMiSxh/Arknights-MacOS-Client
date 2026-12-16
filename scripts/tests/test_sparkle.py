# SPDX-License-Identifier: MPL-2.0

import hashlib
import stat
import subprocess
import sys
from pathlib import Path

import appcast
import pytest
import sparkle_deltas

KEY = "THROWAWAY-SEED"
NAMESPACE = appcast.SPARKLE_NAMESPACE
INFO_LINK = "https://github.com/owner/repo/releases/tag/v0.8.0"
MARKER = "<!-- sparkle-signatures:\n"

FAKE_SIGN_UPDATE = f"""#!{sys.executable}
import hashlib, sys
marker = {MARKER!r}
key = sys.stdin.read()
path = sys.argv[-1]
content = open(path).read()
text, _, tail = content.partition(marker)
digest = hashlib.sha256(key.encode() + text.encode()).hexdigest()
if "--verify" in sys.argv:
    sys.exit(0 if tail.split("edSignature: ")[1].split()[0] == digest else 1)
open(path, "w").write(text + marker + "edSignature: " + digest + "\\n-->\\n")
"""


def _item(
    build: int,
    tag: str,
    channel: str | None = None,
    *,
    gated: bool = True,
    deltas: str = "",
) -> str:
    chan = f"<sparkle:channel>{channel}</sparkle:channel>" if channel else ""
    gate = (
        "<sparkle:informationalUpdate><sparkle:belowVersion>18</sparkle:belowVersion>"
        "</sparkle:informationalUpdate><link>https://example.com/info</link>"
        if gated
        else ""
    )
    return (
        f"<item><sparkle:version>{build}</sparkle:version>{chan}{gate}"
        f'<enclosure url="https://h/releases/download/{tag}/App.tar.xz" '
        f'sparkle:edSignature="sig{build}" />{deltas}</item>'
    )


def _feed(*items: str) -> str:
    return f'<rss xmlns:sparkle="{NAMESPACE}"><channel>{"".join(items)}</channel></rss>'


CANONICAL = _feed(
    _item(28, "v1.0.2", None),
    _item(30, "v1.0.3-rc.1", "canary"),
    _item(31, "v1.0.3-rc.2", "canary"),
)


@pytest.fixture
def sign_update(tmp_path: Path) -> Path:
    path = tmp_path / "sign_update"
    path.write_text(FAKE_SIGN_UPDATE)
    path.chmod(path.stat().st_mode | stat.S_IXUSR)
    return path


def _run_cli(monkeypatch: pytest.MonkeyPatch, *arguments: object) -> None:
    monkeypatch.setattr(sys, "argv", ["appcast.py", *map(str, arguments)])
    appcast.app(standalone_mode=False)


def _channels(path: Path) -> dict[int, str | None]:
    root = appcast.parse(path.read_text(), "test")
    return {
        appcast.item_build_version(entry): appcast.item_channel(entry)
        for entry in root.findall("./channel/item")
    }


def _assert_signed(path: Path) -> None:
    text, _, tail = path.read_text().partition(MARKER)
    expected = hashlib.sha256((KEY + text).encode()).hexdigest()
    assert tail.split("edSignature: ")[1].split()[0] == expected


def test_gate_and_critical_apply_only_to_newest_item_per_channel() -> None:
    root = appcast.parse(
        _feed(
            _item(28, "v1.0.2", None, gated=False),
            _item(30, "v1.0.3-rc.1", "canary", gated=False),
            _item(31, "v1.0.3-rc.2", "canary", gated=False),
        ),
        "test",
    )
    with pytest.raises(RuntimeError, match="informationalUpdate"):
        appcast.validate_update_gate(root, 31, 18)

    appcast.annotate_update_gate(root, 31, 18, INFO_LINK)
    appcast.annotate_critical_update(root, 31)
    appcast.validate_update_gate(appcast.parse(appcast.serialize(root), "rt"), 31, 18)

    # Replacing gate updates belowVersion; wrong minimum fails validation.
    appcast.annotate_update_gate(root, 31, 17, INFO_LINK)
    with pytest.raises(RuntimeError, match="belowVersion 18"):
        appcast.validate_update_gate(root, 31, 18)

    # Stable 28 is newest in stable; older canary 30 and missing build 99 fail.
    appcast.annotate_critical_update(root, 28)
    with pytest.raises(RuntimeError, match="not the newest in the canary channel"):
        appcast.annotate_update_gate(root, 30, 18, INFO_LINK)
    with pytest.raises(RuntimeError, match="exactly once"):
        appcast.annotate_critical_update(root, 99)


@pytest.mark.parametrize(
    ("tag", "message"),
    [
        ("v1.0.2", "not the newest in the stable channel"),
        ("v1.0.3-rc.1", "not the newest in the stable channel"),
        ("v9.9.9", "no item for release v9.9.9"),
    ],
    ids=("older-stable", "older-canary", "unknown-tag"),
)
def test_promote_rejects_downgrades_and_unknown_tags(tag: str, message: str) -> None:
    root = appcast.parse(CANONICAL, "test")
    appcast.promote_to_stable(root, "v1.0.3-rc.2")

    with pytest.raises(RuntimeError, match=message):
        appcast.promote_to_stable(root, tag)


def test_cli_promote_and_legacy_sign_and_verify(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch, sign_update: Path
) -> None:
    monkeypatch.setenv("SPARKLE_ED25519_PRIVATE_KEY", KEY)
    source = tmp_path / "canonical.xml"
    source.write_text(CANONICAL)

    promoted = tmp_path / "promoted.xml"
    _run_cli(
        monkeypatch,
        *("promote", "--appcast", source, "--output", promoted),
        *("--sign-update", sign_update, "--tag", "v1.0.3-rc.2"),
    )
    assert _channels(promoted) == {28: None, 30: "canary", 31: None}
    _assert_signed(promoted)

    # Rerunning promote on an already-promoted item is idempotent.
    again = tmp_path / "again.xml"
    _run_cli(
        monkeypatch,
        *("promote", "--appcast", promoted, "--output", again),
        *("--sign-update", sign_update, "--tag", "v1.0.3-rc.2"),
    )
    assert _channels(again) == {28: None, 30: "canary", 31: None}

    legacy = tmp_path / "legacy.xml"
    _run_cli(
        monkeypatch,
        *("legacy", "--appcast", source, "--output", legacy),
        *("--sign-update", sign_update),
    )
    assert _channels(legacy) == {28: None}
    _assert_signed(legacy)

    monkeypatch.delenv("SPARKLE_ED25519_PRIVATE_KEY")
    with pytest.raises(RuntimeError, match="PRIVATE_KEY is required"):
        _run_cli(
            monkeypatch,
            *("legacy", "--appcast", source, "--output", tmp_path / "out.xml"),
            *("--sign-update", sign_update),
        )


def test_merge_and_check_preserved_detect_tampering_and_drops(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    canonical = tmp_path / "canonical.xml"
    canonical.write_text(CANONICAL)
    generated = tmp_path / "generated.xml"
    generated.write_text(_feed(_item(32, "v1.0.4", None)))
    merged = tmp_path / "merged.xml"

    _run_cli(
        monkeypatch,
        *("merge", "--canonical", canonical, "--generated", generated),
        *("--output", merged, "--build", 32),
    )
    assert _channels(merged) == {28: None, 30: "canary", 31: "canary", 32: None}
    _run_cli(
        monkeypatch, "check-preserved", "--canonical", canonical, "--appcast", merged
    )

    merged.write_text(merged.read_text().replace("sig30", "forged", 1))
    with pytest.raises(RuntimeError, match="canonical Sparkle item 30"):
        _run_cli(
            monkeypatch,
            "check-preserved",
            "--canonical",
            canonical,
            "--appcast",
            merged,
        )

    shrunk = tmp_path / "shrunk.xml"
    shrunk.write_text(_feed(_item(28, "v1.0.2", None), _item(32, "v1.0.4", None)))
    with pytest.raises(RuntimeError, match="canonical Sparkle item 30"):
        _run_cli(
            monkeypatch,
            "check-preserved",
            "--canonical",
            canonical,
            "--appcast",
            shrunk,
        )


def test_finalize_deltas_renames_gates_signs_and_preserves_older_deltas(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    calls: list[tuple[list[object], dict[str, object]]] = []

    def fake_run(command, **kwargs):
        calls.append((command, kwargs))
        return subprocess.CompletedProcess(command, 0, stdout=b"", stderr=b"")

    monkeypatch.setattr(appcast.subprocess, "run", fake_run)
    feed_path = tmp_path / "appcast.xml"
    feed_path.write_text(
        _feed(
            _item(
                40,
                "v0.7.0",
                gated=False,
                deltas='<sparkle:deltas><enclosure url="https://h/v40/Old39-38.delta" /></sparkle:deltas>',
            ),
            _item(
                42,
                "v0.8.0",
                gated=False,
                deltas='<sparkle:deltas><enclosure url="https://h/v42/Example%20Client42-41.delta" /></sparkle:deltas>',
            ),
        )
    )
    (tmp_path / "Example Client42-41.delta").write_bytes(b"delta")
    output = tmp_path / "dist"

    published = sparkle_deltas.finalize_deltas(
        tmp_path,
        feed_path,
        output,
        Path("/tools/sign_update"),
        "SECRET",
        build=42,
        minimum_build=18,
        info_link=INFO_LINK,
    )

    assert [p.name for p in published] == ["Example.Client42-41.delta"]
    assert (output / "Example.Client42-41.delta").read_bytes() == b"delta"
    content = feed_path.read_text()
    assert "Example.Client42-41.delta" in content
    assert "%20" not in content
    assert "Old39-38.delta" in content
    assert "<sparkle:belowVersion>18</sparkle:belowVersion>" in content
    assert calls[0][1]["input"] == b"SECRET"


def test_finalize_deltas_validation_and_signing_errors(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    feed_path = tmp_path / "appcast.xml"
    feed_path.write_text(_feed(_item(30, "v0.8.0", gated=False)))
    out = tmp_path / "out"

    with pytest.raises(RuntimeError, match="information link"):
        sparkle_deltas.finalize_deltas(
            tmp_path, feed_path, out, Path("x"), "K", build=30, minimum_build=18
        )
    with pytest.raises(RuntimeError, match="PRIVATE_KEY is required"):
        sparkle_deltas.finalize_deltas(
            tmp_path, feed_path, out, Path("x"), "", build=30
        )

    monkeypatch.setattr(
        appcast.subprocess,
        "run",
        lambda cmd, **_: subprocess.CompletedProcess(
            cmd, 1, stdout=b"ERROR! bad key", stderr=b""
        ),
    )
    with pytest.raises(RuntimeError, match="bad key"):
        sparkle_deltas.finalize_deltas(
            tmp_path, feed_path, out, Path("x"), "K", build=30
        )
