#!/usr/bin/env -S uv run --locked --no-dev
# SPDX-License-Identifier: MPL-2.0

"""Build the game compatibility components bundled with the launcher."""

import hashlib
import struct
import tempfile
import tomllib
from pathlib import Path
from typing import Annotated, Literal, NotRequired, TypedDict

import typer
from lib.common import (
    BUILD_DIR,
    PROJECT_DIR,
    fail,
    output,
    require_file,
    run,
    run_main,
    sha256_file,
)
from lib.console import child_output, info, make_app, success
from lib.project_config import load_project_configuration

SUPPORT_ROOT = PROJECT_DIR / "RuntimeSupport"
MANIFEST = SUPPORT_ROOT / "support.toml"
CACHE_DIRECTORY_NAME = "compatibility"

type ArtifactKind = Literal["windows-executable", "macos-library"]


class Artifact(TypedDict):
    kind: ArtifactKind
    source: str
    output: str
    arguments: NotRequired[list[str]]
    frameworks: NotRequired[list[str]]


class Component(TypedDict):
    name: str
    directory: str
    artifacts: list[Artifact]


def compile_windows(source: Path, destination: Path, *arguments: str) -> None:
    run(
        [
            # Only a compile needs Zig, so `just check shim` skips its download on a cache hit.
            "uv",
            "run",
            "--locked",
            "--no-dev",
            "--group",
            "packaging",
            "python",
            "-m",
            "ziglang",
            "cc",
            "-target",
            "x86_64-windows-gnu",
            "-O2",
            source,
            *arguments,
            "-o",
            destination,
        ]
    )


def validate_pe(path: Path) -> None:
    data = path.read_bytes()
    if len(data) < 0x40 or data[:2] != b"MZ":
        fail(f"expected a Windows PE file: {path}")
    header_offset = struct.unpack_from("<I", data, 0x3C)[0]
    valid = (
        header_offset + 26 <= len(data)
        and data[header_offset : header_offset + 4] == b"PE\0\0"
        and struct.unpack_from("<H", data, header_offset + 4)[0] == 0x8664
        and struct.unpack_from("<H", data, header_offset + 24)[0] == 0x20B
        and not struct.unpack_from("<H", data, header_offset + 22)[0] & 0x2000
    )
    if not valid:
        fail(f"expected a PE32+ x86-64 executable: {path}")


def validate_macho_universal(path: Path) -> None:
    architectures = output(["lipo", "-archs", path]).split()
    if sorted(architectures) != ["arm64", "x86_64"]:
        fail(f"expected a universal Mach-O file: {path}")


def load_components() -> list[Component]:
    try:
        with MANIFEST.open("rb") as file:
            return tomllib.load(file)["components"]
    except (OSError, KeyError, tomllib.TOMLDecodeError) as error:
        fail(f"unable to read compatibility manifest: {error}")


def compile_artifact(
    source: Path, destination: Path, artifact: Artifact, macos_version: str
) -> None:
    kind = artifact["kind"]
    arguments = artifact.get("arguments", [])
    match kind:
        case "windows-executable":
            compile_windows(source, destination, *arguments)
            validate_pe(destination)
        case "macos-library":
            frameworks = [
                argument
                for framework in artifact.get("frameworks", [])
                for argument in ("-framework", framework)
            ]
            run(
                [
                    "xcrun",
                    "--sdk",
                    "macosx",
                    "clang",
                    "-arch",
                    "x86_64",
                    "-arch",
                    "arm64",
                    "-O2",
                    "-dynamiclib",
                    f"-mmacosx-version-min={macos_version}",
                    *arguments,
                    *frameworks,
                    source,
                    "-o",
                    destination,
                ]
            )
            validate_macho_universal(destination)
        case _:
            fail(f"unknown compatibility artifact kind: {kind}")


def compiler_versions() -> tuple[str, ...]:
    """Return the versions of the compilers and the SDK that shape the components."""
    with (PROJECT_DIR / "uv.lock").open("rb") as file:
        packages = tomllib.load(file)["package"]
    zig = next(
        package["version"] for package in packages if package["name"] == "ziglang"
    )
    return (
        zig,
        output(["xcrun", "--sdk", "macosx", "clang", "--version"]),
        output(["xcrun", "--sdk", "macosx", "--show-sdk-build-version"]),
    )


def components_key(compilers: tuple[str, ...], macos_version: str) -> str:
    """Return the cache name for the current sources, this script, `compilers`, and the minimum macOS version."""
    sources = sorted(path for path in SUPPORT_ROOT.rglob("*") if path.is_file())
    inputs = (
        sha256_file(Path(__file__)),
        *(f"{path.relative_to(SUPPORT_ROOT)} {sha256_file(path)}" for path in sources),
        *compilers,
        f"macos-version {macos_version}",
    )
    return hashlib.sha256("\n".join(inputs).encode()).hexdigest()


def build(build_directory: Path, macos_version: str) -> Path:
    """Return the directory with the compiled components.

    They are compiled only when a source, this script, a compiler, the SDK, or the minimum macOS version changed.
    """
    cache = build_directory.resolve() / CACHE_DIRECTORY_NAME
    destination = cache / components_key(compiler_versions(), macos_version)
    if destination.is_dir():
        info("Using the game compatibility components from the local cache")
        return destination
    info("Building the game compatibility components")
    cache.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".build.", dir=cache) as name:
        scratch = Path(name)
        staged = scratch / "staged"
        for component in load_components():
            directory = component["directory"]
            (staged / directory).mkdir(parents=True, exist_ok=True)
            for artifact in component["artifacts"]:
                source = require_file(SUPPORT_ROOT / directory / artifact["source"])
                # Zig writes a .pdb file next to its output, and only the artifact may reach the app.
                compiled = scratch / artifact["output"]
                child_output(f"Compiling {artifact['output']}")
                compile_artifact(source, compiled, artifact, macos_version)
                compiled.replace(staged / directory / artifact["output"])
        staged.replace(destination)
    return destination


app = make_app(__doc__)


@app.command()
def main(
    show_key: Annotated[
        bool,
        typer.Option("--show-key", help="Print the cache key without building."),
    ] = False,
) -> None:
    configuration = load_project_configuration()
    macos_version = configuration.package.macos_version
    if show_key:
        print(components_key(compiler_versions(), macos_version))
        return
    success(f"Components are ready in {build(BUILD_DIR, macos_version)}")


if __name__ == "__main__":
    run_main(app)
