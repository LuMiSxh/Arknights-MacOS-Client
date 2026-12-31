# SPDX-License-Identifier: MPL-2.0

from pathlib import Path

import build_compatibility
import pytest
from lib.common import ScriptError, fail


def test_compatibility_manifest_declares_native_sources_once() -> None:
    components = build_compatibility.load_components()
    artifacts = [
        (
            build_compatibility.SUPPORT_ROOT
            / component["directory"]
            / artifact["source"],
            (component["directory"], artifact["output"]),
        )
        for component in components
        for artifact in component["artifacts"]
    ]
    sources, outputs = zip(*artifacts, strict=True)

    assert sorted(sources) == sorted(
        path
        for suffix in ("*.c", "*.m")
        for path in build_compatibility.SUPPORT_ROOT.rglob(suffix)
    )
    assert len(outputs) == len(set(outputs))


def make_support_root(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> Path:
    """Point the script at a support root with one component and return that root."""
    support_root = tmp_path / "RuntimeSupport"
    (support_root / "Shared").mkdir(parents=True)
    (support_root / "Shared/Common.h").write_text("#define VALUE 1\n")
    (support_root / "Example").mkdir()
    (support_root / "Example/example.c").write_text("int main(void) { return 0; }\n")
    manifest = support_root / "support.toml"
    manifest.write_text(
        """
[[components]]
name = "example"
directory = "Example"
artifacts = [{ source = "example.c", output = "example.exe", kind = "windows-executable" }]
"""
    )
    monkeypatch.setattr(build_compatibility, "SUPPORT_ROOT", support_root)
    monkeypatch.setattr(build_compatibility, "MANIFEST", manifest)
    monkeypatch.setattr(build_compatibility, "compiler_versions", lambda: ("zig 1",))
    return support_root


def test_components_compile_again_only_after_an_input_changed(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    support_root = make_support_root(tmp_path, monkeypatch)
    compiled: list[str] = []

    def compile_with_side_file(
        source: Path,
        destination: Path,
        artifact: build_compatibility.Artifact,
        macos_version: str,
    ) -> None:
        compiled.append(source.name)
        destination.write_bytes(b"MZ")
        destination.with_suffix(".pdb").write_bytes(b"debug symbols")

    monkeypatch.setattr(build_compatibility, "compile_artifact", compile_with_side_file)
    build_directory = tmp_path / "build"

    first = build_compatibility.build(build_directory, "15.0")
    files = [path.relative_to(first) for path in first.rglob("*") if path.is_file()]
    assert files == [Path("Example/example.exe")]
    assert build_compatibility.build(build_directory, "15.0") == first
    assert compiled == ["example.c"]

    (support_root / "Shared/Common.h").write_text("#define VALUE 2\n")
    assert build_compatibility.build(build_directory, "15.0") != first
    assert compiled == ["example.c", "example.c"]

    monkeypatch.setattr(build_compatibility, "compiler_versions", lambda: ("zig 2",))
    build_compatibility.build(build_directory, "15.0")
    assert compiled == ["example.c", "example.c", "example.c"]

    build_compatibility.build(build_directory, "16.0")
    assert compiled == ["example.c", "example.c", "example.c", "example.c"]


def test_failed_build_is_not_reused(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    make_support_root(tmp_path, monkeypatch)
    compiled: list[str] = []
    compiler_works = False

    def compile_or_fail(
        source: Path,
        destination: Path,
        artifact: build_compatibility.Artifact,
        macos_version: str,
    ) -> None:
        destination.write_bytes(b"MZ")
        if not compiler_works:
            fail("compiler stopped")
        compiled.append(source.name)

    monkeypatch.setattr(build_compatibility, "compile_artifact", compile_or_fail)
    with pytest.raises(ScriptError, match="compiler stopped"):
        build_compatibility.build(tmp_path / "build", "15.0")

    compiler_works = True
    build_compatibility.build(tmp_path / "build", "15.0")
    assert compiled == ["example.c"]
