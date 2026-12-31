# SPDX-License-Identifier: MPL-2.0

import json
import textwrap
from pathlib import Path

import licenses
import pytest
from conftest import runtime_manifest
from lib.common import PROJECT_DIR, ScriptError
from lib.project_config import (
    RUNTIME_CONFIG,
    ProjectConfiguration,
    load_project_configuration,
)


def component(**overrides: object) -> dict[str, object]:
    entry: dict[str, object] = {
        "name": "Example",
        "version": "1.0.0",
        "spdx": "MIT",
        "source": "https://example.com/example",
        "files": ["example.txt"],
        "status": "verified",
        "basis": "license-file-in-source",
    }
    entry.update(overrides)
    return entry


@pytest.fixture(scope="module")
def base_configuration() -> ProjectConfiguration:
    return load_project_configuration()


@pytest.fixture(autouse=True)
def route_configuration(
    monkeypatch: pytest.MonkeyPatch, base_configuration: ProjectConfiguration
) -> None:
    """Load the repository's package metadata for each test tree."""
    monkeypatch.setattr(
        licenses,
        "load_project_configuration",
        lambda root: base_configuration.model_copy(update={"project_directory": root}),
    )


@pytest.fixture
def project(tmp_path: Path) -> Path:
    """A minimal project tree that passes every check."""
    root = tmp_path
    (root / "docs/legal/licenses").mkdir(parents=True)
    (root / "docs/legal/licenses/example.txt").write_text("MIT text", encoding="utf-8")
    (root / "Sources/ArknightsCore/Resources").mkdir(parents=True)
    (root / "Sources/ArknightsCore/Resources/Art.png").touch()
    (root / "web").mkdir()
    (root / "web/package.json").write_text(
        json.dumps({"dependencies": {"lib": "1.2.3"}, "devDependencies": {}}),
        encoding="utf-8",
    )
    (root / "Package.resolved").write_text(
        json.dumps({"pins": [{"identity": "pkg", "state": {"version": "2.0.0"}}]}),
        encoding="utf-8",
    )
    (root / RUNTIME_CONFIG).parent.mkdir(parents=True)
    (root / RUNTIME_CONFIG).write_text(json.dumps(runtime_manifest()), encoding="utf-8")
    write_index(
        root,
        [
            component(name="pkg", version="2.0.0", ecosystem="swiftpm", package="pkg"),
            component(
                name="lib",
                version="1.2.3",
                ecosystem="npm",
                package="lib",
                scope="website",
                files=["example.txt"],
            ),
            component(
                name="Art",
                files=[],
                paths=["Art.png"],
                status="unverified",
                basis=None,
                spdx="NOASSERTION",
            ),
        ],
    )
    for name in ("third-party-notices.md", "source-code.md", "license-texts.md"):
        blocks = {
            "third-party-notices.md": ("launcher", "website", "runtime"),
            "source-code.md": ("offer",),
            "license-texts.md": ("texts", "runtime-texts"),
        }[name]
        body = "".join(
            f"<!-- licenses:begin {block} -->\n<!-- licenses:end {block} -->\n"
            for block in blocks
        )
        (root / "docs/legal" / name).write_text(f"# Doc\n\n{body}", encoding="utf-8")
    regenerate(root)
    return root


def regenerate(root: Path, runtime: Path | None = None) -> None:
    licenses.regenerate(root)


def write_index(root: Path, components: list[dict[str, object]]) -> None:
    lines = ["[textOrigins]", '"example.txt" = "test"']
    for entry in components:
        lines.append("[[components]]")
        # JSON strings and string arrays are valid TOML; TOML has no null.
        lines.extend(
            f"{key} = {json.dumps(value)}"
            for key, value in entry.items()
            if value is not None
        )
    (root / licenses.CLIENT_INDEX).write_text("\n".join(lines), encoding="utf-8")


def test_project_inventory_is_current() -> None:
    licenses.check_all(PROJECT_DIR)


def test_new_website_dependency_and_resource_fail(project: Path) -> None:
    (project / "web/package.json").write_text(
        json.dumps({"dependencies": {"lib": "1.2.3", "other": "1.0.0"}}),
        encoding="utf-8",
    )
    (project / "Sources/ArknightsCore/Resources/New.svg").touch()
    (project / "Resources/Fonts").mkdir(parents=True)
    (project / "Resources/Fonts/New.otf").touch()
    with pytest.raises(ScriptError) as error:
        licenses.check_all(project)
    assert "other has no index entry" in str(error.value)
    assert "New.svg: bundled resource has no index entry" in str(error.value)
    assert "New.otf: bundled resource has no index entry" in str(error.value)


def make_runtime(root: Path, status: str = "verified") -> Path:
    runtime = root / "runtime"
    (runtime / "Licenses/runtime").mkdir(parents=True)
    (runtime / "Licenses/runtime/MIT.txt").write_text("MIT", encoding="utf-8")
    entry = component(name="Lib", files=["runtime/MIT.txt"], status=status, spdx="MIT")
    if status == "unverified":
        entry.pop("basis")
    (runtime / "Licenses/index.json").write_text(
        json.dumps({"schemaVersion": 1, "components": [entry]}), encoding="utf-8"
    )
    (runtime / "NOTICE.md").write_text("Runtime notice", encoding="utf-8")
    return runtime


def test_runtime_index_http_sources_load_as_https(tmp_path: Path) -> None:
    runtime = make_runtime(tmp_path)
    index = runtime / "Licenses/index.json"
    document = json.loads(index.read_text(encoding="utf-8"))
    document["components"][0]["source"] = "http://example.org/lib"
    index.write_text(json.dumps(document), encoding="utf-8")
    problems: list[str] = []

    legal = licenses.load_runtime_legal(runtime, problems)

    assert problems == []
    assert legal is not None
    assert legal.components[0].source == "https://example.org/lib"


@pytest.mark.parametrize(
    ("repository", "expected"),
    [
        (
            "https://gitlab.winehq.org/wine/wine",
            "https://gitlab.winehq.org/wine/wine/-/tree/aef7195d4f0eb45087c1d3c2baa596595efe6d96",
        ),
        (
            "https://gitlab.freedesktop.org/mesa/mesa",
            "https://gitlab.freedesktop.org/mesa/mesa/-/tree/aef7195d4f0eb45087c1d3c2baa596595efe6d96",
        ),
        (
            "https://github.com/3Shain/dxmt",
            "https://github.com/3Shain/dxmt/tree/aef7195d4f0eb45087c1d3c2baa596595efe6d96",
        ),
    ],
)
def test_tree_url_uses_each_forge_tree_path(repository: str, expected: str) -> None:
    commit = "aef7195d4f0eb45087c1d3c2baa596595efe6d96"

    assert licenses.tree_url(repository, commit) == expected


def test_runtime_components_take_version_and_source_from_the_first_lane(
    project: Path,
) -> None:
    write_index(
        project,
        [
            {
                "name": "WineCX / Wine",
                "runtimeComponent": "wine",
                "spdx": "LGPL-2.1-or-later",
                "files": ["example.txt"],
                "status": "verified",
                "basis": "runtime-archive-notice",
                "scope": "runtime-reference",
            }
        ],
    )

    licenses.regenerate(project)

    texts = (project / licenses.LICENSE_TEXTS_DOCUMENT).read_text(encoding="utf-8")
    assert (
        "Version 11.17. `LGPL-2.1-or-later`. "
        f"[Source](https://github.com/dappermint/winecx/tree/{'2' * 40})."
    ) in texts
    offer = (project / licenses.SOURCE_DOCUMENT).read_text(encoding="utf-8")
    release = "https://github.com/LuMiSxh/Arknights-MacOS-Runtime/releases/tag/v0.8.0"
    assert f"- The arm runtime release page: [{release}]({release}).\n" in offer


def test_compiled_notices_group_components_by_origin(project: Path) -> None:
    (project / "docs/legal/licenses/example.txt").write_bytes(
        b"MIT text\r\n\r\nSecond line\r\n"
    )
    components = (
        licenses.Component.model_validate(
            component(
                name="Art",
                version="project",
                spdx="LicenseRef-Art",
                source="https://example.com/art",
                files=[],
                basis="repository-authored",
                scope="app",
            )
        ),
        licenses.Component.model_validate(
            component(
                name="Application icon",
                version="",
                spdx="LicenseRef-Commissioned-Artwork",
                source="https://example.com/artwork",
                files=[],
                basis="commissioned-artwork",
                note="(Commissioned artwork by Example Artist.)",
                scope="app",
            )
        ),
        licenses.Component.model_validate(
            component(
                name="Web library",
                version="2.0.0",
                ecosystem="npm",
                package="web",
                scope="website",
            )
        ),
        licenses.Component.model_validate(
            component(
                name="Wallpaper tags",
                version="",
                spdx="MPL-2.0",
                source="https://example.com/tags",
                files=[],
                basis="repository-authored",
                scope="app",
            )
        ),
        licenses.Component.model_validate(
            component(
                name="Oswald (app)",
                version="",
                spdx="OFL-1.1",
                source="https://example.com/oswald",
                files=[],
                scope="app",
            )
        ),
        licenses.Component.model_validate(
            component(
                name="Example",
                version="1.0.0",
                spdx="MIT",
                source="https://example.com/example",
                note="(with a [patch](https://example.com/patch) and `bsdiff` notices)",
                scope="app",
            )
        ),
    )

    text = licenses.render_compiled_notices(project, components, "https://example.com/")

    assert text == textwrap.dedent(
        """\
        Third-Party Notices
        ===================

        This file lists the third-party components, commissioned artwork, and
        project assets bundled with the app. Each third-party component is followed
        by its license text. The app does not contain a runtime. Each installed
        runtime carries its own notices.

        Website: https://example.com/legal/third-party-notices/
        License texts: https://example.com/legal/license-texts/
        Source offer: https://example.com/legal/source-code/


        Third-party components
        ----------------------

        Oswald
          License: OFL-1.1
          Source: https://example.com/oswald


        Example 1.0.0
          License: MIT
          Source: https://example.com/example
          With a patch (https://example.com/patch) and bsdiff notices.

          MIT text

          Second line


        Commissioned artwork
        --------------------

        Application icon
          License: LicenseRef-Commissioned-Artwork
          Source: https://example.com/artwork
          Commissioned artwork by Example Artist.


        Project assets
        --------------

        Art
          License: LicenseRef-Art
          Source: https://example.com/art

        Wallpaper tags
          License: MPL-2.0
          Source: https://example.com/tags
        """
    )
