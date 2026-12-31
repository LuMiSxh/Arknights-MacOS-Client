#!/usr/bin/env -S uv run --locked --no-dev
# SPDX-License-Identifier: MPL-2.0

"""Validate, merge, and render the third-party license inventory."""

from __future__ import annotations

import json
import re
import textwrap
import tomllib
import zlib
from collections.abc import Iterable, Sequence
from dataclasses import dataclass
from pathlib import Path
from typing import Annotated, Any, Literal
from urllib.parse import urlparse

import typer
from lib.common import PROJECT_DIR, fail, run_main, safe_relative_path
from lib.console import info, make_app, success, warning
from lib.generated_blocks import render_documents, stale_documents, write_documents
from lib.project_config import (
    FONT_DIRECTORY,
    RUNTIME_CONFIG,
    load_project_configuration,
)
from pydantic import (
    BaseModel,
    ConfigDict,
    Field,
    StrictStr,
    ValidationError,
    field_validator,
    model_validator,
)
from runtime_config import (
    REPOSITORY_URL,
    RUNTIME_ARCHITECTURES,
    RuntimeManifest,
    load_runtime_config,
    prepared_runtime,
)

SCHEMA_VERSION = 1

type Status = Literal["verified", "unverified"]
type Scope = Literal["app", "website", "runtime-reference", "runtime"]
type Ecosystem = Literal["swiftpm", "npm"]

VERIFIED: Status = "verified"
APP_SCOPE: Scope = "app"
WEBSITE_SCOPE: Scope = "website"
RUNTIME_REFERENCE_SCOPE: Scope = "runtime-reference"
RUNTIME_SCOPE: Scope = "runtime"
SWIFTPM: Ecosystem = "swiftpm"
NPM: Ecosystem = "npm"
RUNTIME_TEXTS_BLOCK = "runtime-texts"
CLIENT_SCOPES: tuple[Scope, ...] = (APP_SCOPE, WEBSITE_SCOPE, RUNTIME_REFERENCE_SCOPE)

LICENSE_DIRECTORY = Path("docs/legal/licenses")
CLIENT_INDEX = LICENSE_DIRECTORY / "index.toml"
NOTICES_DOCUMENT = Path("docs/legal/third-party-notices.md")
SOURCE_DOCUMENT = Path("docs/legal/source-code.md")
LICENSE_TEXTS_DOCUMENT = Path("docs/legal/license-texts.md")
BUNDLE_NOTICES_NAME = "ThirdPartyNotices.deflate"
RESOURCE_SUBDIRECTORY = Path("Resources")
RUNTIME_LICENSE_DIRECTORY = "Licenses"
RUNTIME_NOTICE_FILE = "NOTICE.md"

GITLAB_HOSTS = frozenset({"gitlab.winehq.org", "gitlab.freedesktop.org"})
COMMISSIONED_BASIS = "commissioned-artwork"
REPOSITORY_BASIS = "repository-authored"


class Component(BaseModel):
    """One third-party or bundled component and its license evidence."""

    model_config = ConfigDict(extra="ignore", frozen=True, populate_by_name=True)

    name: Annotated[StrictStr, Field(min_length=1)]
    version: StrictStr = ""
    spdx: Annotated[StrictStr, Field(min_length=1)]
    source: StrictStr = ""
    files: tuple[StrictStr, ...]
    status: Status
    scope: Scope
    basis: StrictStr | None = None
    notice: StrictStr | None = None
    candidates: tuple[StrictStr, ...] = ()
    ecosystem: Ecosystem | None = None
    package: StrictStr | None = None
    paths: tuple[StrictStr, ...] = ()
    note: StrictStr | None = None
    runtime_component: StrictStr | None = Field(default=None, alias="runtimeComponent")

    @field_validator("files", "paths")
    @classmethod
    def _validate_paths(cls, values: tuple[str, ...]) -> tuple[str, ...]:
        return tuple(
            safe_relative_path(item, f"unsafe path {item!r}") for item in values
        )

    @field_validator("notice")
    @classmethod
    def _validate_notice(cls, value: str | None) -> str | None:
        return (
            safe_relative_path(value, f"unsafe notice path {value!r}")
            if value
            else value
        )

    @model_validator(mode="after")
    def _validate_rules(self) -> Component:
        if self.status == VERIFIED and not self.basis:
            raise ValueError("a verified component needs a basis")
        if self.ecosystem is not None and not self.package:
            raise ValueError("ecosystem needs a package and a known name")
        return self

    @property
    def is_verified(self) -> bool:
        return self.status == VERIFIED


@dataclass(frozen=True, slots=True)
class RuntimeLegal:
    """The license index, notice, and directory a runtime archive carries."""

    components: tuple[Component, ...]
    license_directory: Path
    notice: Path | None


def read_json(path: Path) -> Any:
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        fail(f"unable to read {path}: {error}")


def read_toml(path: Path) -> dict[str, Any]:
    try:
        return tomllib.loads(path.read_text(encoding="utf-8"))
    except (OSError, tomllib.TOMLDecodeError) as error:
        fail(f"unable to read {path}: {error}")


def tree_url(repository: str, commit: str) -> str:
    """Return the browsable source tree URL of a commit."""
    tree = "/-/tree/" if urlparse(repository).hostname in GITLAB_HOSTS else "/tree/"
    return f"{repository}{tree}{commit}"


def runtime_component(manifest: RuntimeManifest, key: str) -> tuple[str, str] | None:
    """Return the pinned version and source tree of a runtime component."""
    for lane in RUNTIME_ARCHITECTURES:
        source = dict(manifest.lane(lane).components).get(key)
        if source is not None:
            return source.version, tree_url(source.repository, source.commit)
    return None


def parse_components(
    raw: object,
    label: str,
    scopes: tuple[Scope, ...],
    problems: list[str],
    manifest: RuntimeManifest | None = None,
) -> tuple[Component, ...]:
    """Validate raw index entries; append every defect to `problems`."""
    if not isinstance(raw, list) or not raw:
        problems.append(f"{label}: components must be a non-empty list")
        return ()
    components: list[Component] = []
    for position, entry in enumerate(raw):
        where = f"{label}: component {position}"
        if not isinstance(entry, dict):
            problems.append(f"{where} must be an object")
            continue
        name = entry.get("name")
        where = f"{label}: {name!r}" if isinstance(name, str) and name else where
        data = dict(entry)
        data.setdefault("scope", scopes[0])
        derived = data.get("runtimeComponent")
        unpinned = False
        if isinstance(derived, str) and manifest is not None:
            found = runtime_component(manifest, derived)
            if found is None:
                unpinned = True
            else:
                data["version"] = data.get("version") or found[0]
                data["source"] = data.get("source") or found[1]
        try:
            component = Component.model_validate(data)
        except ValidationError as error:
            problems.append(f"{where}: {error}")
            continue
        if component.scope not in scopes:
            problems.append(f"{where}: scope must be one of {', '.join(scopes)}")
            continue
        if not unpinned and (
            not component.version
            or not component.source
            or not component.source.startswith("https://")
        ):
            problems.append(f"{where}: version and an HTTPS source are required")
            continue
        components.append(component)
    names = [component.name for component in components]
    for duplicate in sorted({name for name in names if names.count(name) > 1}):
        problems.append(f"{label}: duplicate component {duplicate!r}")
    return tuple(components)


def load_client_components(
    root: Path, manifest: RuntimeManifest, problems: list[str]
) -> tuple[Component, ...]:
    document = read_toml(root / CLIENT_INDEX)
    return parse_components(
        document.get("components"), str(CLIENT_INDEX), CLIENT_SCOPES, problems, manifest
    )


def load_runtime_legal(
    runtime: Path | None, problems: list[str]
) -> RuntimeLegal | None:
    """Read the license index of a prepared runtime; None when it carries none."""
    if runtime is None:
        return None
    directory = runtime / RUNTIME_LICENSE_DIRECTORY
    index = directory / "index.json"
    if not index.is_file():
        return None
    label = f"runtime {RUNTIME_LICENSE_DIRECTORY}/index.json"
    document = read_json(index)
    if (
        not isinstance(document, dict)
        or document.get("schemaVersion") != SCHEMA_VERSION
    ):
        problems.append(f"{label}: schemaVersion must be {SCHEMA_VERSION}")
        return None
    raw_components = document.get("components")
    if isinstance(raw_components, list):
        # Runtime 0.7.0-rc1 links libpng.org over HTTP; the site serves HTTPS.
        for entry in raw_components:
            source = entry.get("source") if isinstance(entry, dict) else None
            if isinstance(source, str) and source.startswith("http://"):
                entry["source"] = "https://" + source.removeprefix("http://")
    components = parse_components(raw_components, label, (RUNTIME_SCOPE,), problems)
    for component in components:
        for relative in (
            *component.files,
            *([component.notice] if component.notice else []),
        ):
            if (
                not (directory / relative).is_file()
                or (directory / relative).is_symlink()
            ):
                problems.append(
                    f"{label}: {component.name!r} lists missing file {relative}"
                )
    notice = runtime / RUNTIME_NOTICE_FILE
    return RuntimeLegal(components, directory, notice if notice.is_file() else None)


def swiftpm_pins(root: Path) -> dict[str, str]:
    document = read_json(root / "Package.resolved")
    return {pin["identity"]: pin["state"]["version"] for pin in document["pins"]}


def website_dependencies(root: Path) -> dict[str, str]:
    manifest = read_json(root / "web/package.json")
    versions = {**manifest["dependencies"], **manifest.get("devDependencies", {})}
    return {name: re.sub(r"^.*#v?", "", version) for name, version in versions.items()}


def check_inventory(root: Path, components: tuple[Component, ...]) -> list[str]:
    """Cross-check the client index against the files that declare what ships."""
    problems: list[str] = []
    pins = swiftpm_pins(root)
    packages = {c.package: c for c in components if c.ecosystem == SWIFTPM}
    for identity, version in sorted(pins.items()):
        entry = packages.get(identity)
        if entry is None:
            problems.append(
                f"Package.resolved: {identity} {version} has no index entry"
            )
        elif entry.version != version:
            problems.append(
                f"Package.resolved: {identity} is {version}, the index says {entry.version}"
            )
    problems.extend(
        f"{CLIENT_INDEX}: swiftpm package {name} is not in Package.resolved"
        for name in sorted(set(packages) - set(pins))
    )

    manifest = read_json(root / "web/package.json")
    shipped = {c.package: c for c in components if c.ecosystem == NPM}
    versions = website_dependencies(root)
    for name in sorted(manifest["dependencies"]):
        if name not in shipped:
            problems.append(f"web/package.json: {name} has no index entry")
    for name, entry in sorted(shipped.items()):
        if versions.get(name) != entry.version:
            problems.append(
                f"web/package.json: {name} is {versions.get(name)}, the index says {entry.version}"
            )

    problems.extend(
        f"{CLIENT_INDEX}: the source link of {c.name} is not for version {c.version}"
        for c in components
        if c.ecosystem and not c.source.endswith(c.version)
    )

    covered = {path for component in components for path in component.paths}
    configuration = load_project_configuration(root)
    resource_directory = (
        configuration.package.resource_target_path / RESOURCE_SUBDIRECTORY
    )
    bundled = [
        path
        for directory in (resource_directory, FONT_DIRECTORY)
        for path in sorted((root / directory).glob("*"))
    ]
    problems.extend(
        f"{path.relative_to(root)}: bundled resource has no index entry"
        for path in bundled
        if path.name not in covered
    )
    problems.extend(
        f"{CLIENT_INDEX}: {name} is not in {resource_directory} or {FONT_DIRECTORY}"
        for name in sorted(covered - {path.name for path in bundled})
    )

    directory = root / LICENSE_DIRECTORY
    origins = read_toml(root / CLIENT_INDEX).get("textOrigins", {})
    referenced = {file for component in components for file in component.files}
    problems.extend(
        f"{CLIENT_INDEX}: textOrigins has no entry for {name}"
        for name in sorted(referenced - set(origins))
    )
    problems.extend(
        f"{LICENSE_DIRECTORY}/{name}: listed text file is missing"
        for name in sorted(referenced)
        if not (directory / name).is_file()
    )
    problems.extend(
        f"{LICENSE_DIRECTORY}/{path.name}: license text has no index entry"
        for path in sorted(directory.glob("*.txt"))
        if path.name not in referenced
    )
    return problems


def _license_cell(component: Component) -> str:
    if component.is_verified:
        return f"`{component.spdx}`"
    if component.candidates:
        candidates = ", ".join(f"`{value}`" for value in component.candidates)
        return f"License not yet verified (candidates: {candidates})"
    return "License not yet verified"


def render_table(components: Iterable[Component], link: str, notes: bool = True) -> str:
    lines = [
        "| Component | Version | License | Status | Text |",
        "| --- | --- | --- | --- | --- |",
    ]
    for component in components:
        texts = ", ".join(
            f"[`{Path(file).name}`]({link}{file})" if link else f"`{file}`"
            for file in component.files
        )
        label = f"[{component.name}]({component.source})"
        if notes and component.note:
            label += f" {component.note}"
        status = "Verified" if component.is_verified else "Not yet verified"
        lines.append(
            f"| {label} | {component.version} | {_license_cell(component)} | {status} | {texts or 'None'} |"
        )
    return "\n".join(lines) + "\n"


def render_source_offer(manifest: RuntimeManifest) -> str:
    lines = [
        "## Written offer for LGPL and GPL components\n\n",
        "The runtimes contain software under the GNU LGPL and GNU GPL licenses, such as ",
        "Wine. Anyone can ask for the complete corresponding source of any such ",
        "component in a release. This offer is valid for three years after you ",
        "download the release.\n\n",
        "To ask, fill in the ",
        "[Source code request](https://github.com/LuMiSxh/Arknights-MacOS-Client/issues/new?template=source-request.yml) ",
        "issue form. Name the version of the app, the architecture, and the component. ",
        "The maintainer then sends the source or the exact public location of the source.\n\n",
        "### Sources already online\n\n",
    ]
    release = f"{REPOSITORY_URL}/releases/tag/{manifest.tag}"
    for architecture in RUNTIME_ARCHITECTURES:
        lines.append(
            f"- The {architecture} runtime release page: [{release}]({release}).\n"
        )
    lines.append(
        "- The pinned source trees of the runtime components, as `runtime.json` records "
        "them. [Third-party notices](third-party-notices.md) links each tree.\n"
        "- The license texts and notices inside each runtime archive. An installed "
        f"runtime keeps them in its `{RUNTIME_LICENSE_DIRECTORY}/` directory and "
        f"`{RUNTIME_NOTICE_FILE}`.\n"
    )
    return "".join(lines)


def document_blocks(
    components: tuple[Component, ...], manifest: RuntimeManifest
) -> tuple[dict[str, str], dict[str, str]]:
    app = [c for c in components if c.scope == APP_SCOPE]
    website = [c for c in components if c.scope == WEBSITE_SCOPE]
    notices = {
        "launcher": (
            "## Launcher components\n\n"
            "These components ship inside the app. `Not yet verified` means that the project "
            "has not confirmed the license of the component.\n\n"
            + render_table(app, "licenses/")
        ),
        "website": (
            "## Website components\n\n"
            "The documentation website embeds these packages. They are not part of the app. "
            "The website build also embeds the transitive dependencies of these packages. Each "
            "dependency keeps its own license.\n\n" + render_table(website, "licenses/")
        ),
        "runtime": (
            "## Runtime components\n\n"
            "The launcher downloads one runtime archive for your Mac. "
            "The app bundle does not contain a runtime. Each archive lists its components and "
            f"licenses in `{RUNTIME_LICENSE_DIRECTORY}/index.json` and carries its own "
            f"`{RUNTIME_NOTICE_FILE}`, which stay with the installed runtime. "
            "The client does not generate a runtime closure inventory.\n"
        ),
    }
    return notices, {"offer": render_source_offer(manifest)}


class _Slugger:
    def __init__(self) -> None:
        self._used: dict[str, int] = {}

    def slug(self, heading: str) -> str:
        base = re.sub(r"[^\w\- ]", "", heading.lower()).replace(" ", "-")
        count = self._used.get(base)
        self._used[base] = (count or 0) + 1
        return base if count is None else f"{base}-{count}"


def _fenced(text: str) -> str:
    body = text.replace("\r\n", "\n").strip("\n")
    longest = max((len(run) for run in re.findall(r"`+", body)), default=0)
    fence = "`" * max(3, longest + 1)
    return f"{fence}text\n{body}\n{fence}\n"


def render_license_texts(
    root: Path, components: tuple[Component, ...]
) -> dict[str, str]:
    slugger = _Slugger()
    printed: dict[Path, tuple[str, str]] = {}
    directory = root / LICENSE_DIRECTORY

    def section(title: str, intro: str, members: Iterable[Component]) -> str:
        slugger.slug(title)
        text = f"## {title}\n\n{intro}\n\n"
        for member in members:
            files = (*member.files, *([member.notice] if member.notice else []))
            if not member.source or not files:
                continue
            anchor = slugger.slug(member.name)
            text += (
                f"### {member.name}\n\n"
                f"Version {member.version}. {_license_cell(member)}. "
                f"[Source]({member.source}).\n\n"
            )
            for file in files:
                path = directory / file
                if path in printed:
                    owner, owner_anchor = printed[path]
                    text += (
                        f"The text of `{Path(file).name}` is under "
                        f"[{owner}](#{owner_anchor}).\n\n"
                    )
                    continue
                printed[path] = (member.name, anchor)
                text += (
                    f"Text: `{Path(file).name}`\n\n"
                    + _fenced(path.read_text(encoding="utf-8"))
                    + "\n"
                )
        return text

    parts = [
        section(
            "Launcher components",
            "These components ship inside the app. Project-owned resources use the "
            "license of the repository and have no separate text.",
            (c for c in components if c.scope == APP_SCOPE),
        ),
        section(
            "Website components",
            "The documentation website embeds these packages. They are not part of the app.",
            (c for c in components if c.scope == WEBSITE_SCOPE),
        ),
    ]
    runtime_text = section(
        "Runtime components",
        "These entries describe the runtimes that the launcher can download. "
        "Each runtime archive carries the authoritative license texts and "
        f"notices in its `{RUNTIME_LICENSE_DIRECTORY}/` directory and "
        f"`{RUNTIME_NOTICE_FILE}`. They stay with the installed runtime.",
        (c for c in components if c.scope == RUNTIME_REFERENCE_SCOPE),
    )
    return {
        "texts": "".join(parts).rstrip("\n") + "\n",
        RUNTIME_TEXTS_BLOCK: runtime_text.rstrip("\n") + "\n",
    }


def load_legal(
    root: Path, manifest: RuntimeManifest, runtime: Path | None
) -> tuple[tuple[Component, ...], RuntimeLegal | None]:
    problems: list[str] = []
    components = load_client_components(root, manifest, problems)
    legal = load_runtime_legal(runtime, problems)
    if problems:
        fail("\n".join(problems))
    return components, legal


def generate_documents(root: Path, manifest: RuntimeManifest) -> dict[Path, str]:
    components, _ = load_legal(root, manifest, None)
    notices, source = document_blocks(components, manifest)
    texts = render_license_texts(root, components)
    return render_documents(
        root,
        {
            NOTICES_DOCUMENT: notices,
            SOURCE_DOCUMENT: source,
            LICENSE_TEXTS_DOCUMENT: texts,
        },
        "licenses",
    )


def _unverified_warnings(components: Iterable[Component]) -> list[str]:
    return [
        f"{c.name} {c.version}: license not yet verified"
        for c in components
        if not c.is_verified
    ]


def check_all(
    root: Path, runtime: Path | None = None, strict: bool = False
) -> list[str]:
    manifest = load_runtime_config(root / RUNTIME_CONFIG)
    components, legal = load_legal(root, manifest, runtime)
    problems = check_inventory(root, components)
    if not problems:
        problems.extend(
            f"{path}: generated blocks are stale; run just generate"
            for path in stale_documents(root, generate_documents(root, manifest))
        )
    warnings = _unverified_warnings([*components, *(legal.components if legal else ())])
    if runtime is not None and legal is None:
        warnings.insert(0, f"the runtime has no {RUNTIME_LICENSE_DIRECTORY}/index.json")
    elif legal is not None and legal.notice is None:
        warnings.insert(0, f"the runtime has no {RUNTIME_NOTICE_FILE}")
    if strict and warnings:
        problems.extend(warnings)
        warnings = []
    if problems:
        fail("\n".join(problems))
    return warnings


def _plain(markdown: str) -> str:
    """Reduce the inline Markdown of the index to plain text."""
    return re.sub(r"\[([^\]]+)\]\(([^)]+)\)", r"\1 (\2)", markdown).replace("`", "")


def _plain_name(component: Component) -> str:
    """Return the name without the (app) marker, which only the website table needs."""
    return component.name.removesuffix(" (app)")


def _plain_entry(component: Component) -> str:
    version = "" if component.version in ("", "project") else f" {component.version}"
    entry = (
        f"{_plain_name(component)}{version}\n"
        f"  License: {_plain(_license_cell(component))}\n"
        f"  Source: {component.source}"
    )
    if component.note:
        # The website shows a note in parentheses after the name. Here it is a sentence.
        note = _plain(component.note).removeprefix("(").removesuffix(")").strip()
        if note:
            sentence = f"{note[0].upper()}{note[1:]}".rstrip(".") + "."
            entry += "\n" + textwrap.fill(
                sentence,
                width=88,  # The app shows 90 columns.
                initial_indent="  ",
                subsequent_indent="  ",
                break_long_words=False,
                break_on_hyphens=False,
            )
    return entry


def _license_block(root: Path, component: Component) -> str:
    """Return the component's license texts, indented under its metadata."""
    texts = [
        (root / LICENSE_DIRECTORY / file).read_text(encoding="utf-8")
        for file in component.files
    ]
    body = "\n\n".join(
        text.replace("\r\n", "\n").replace("\r", "\n").strip("\n") for text in texts
    )
    return textwrap.indent(body, "  ")


def _app_groups(
    components: Iterable[Component],
) -> tuple[tuple[str, list[Component]], ...]:
    """Split the app components by origin, in the order the notices list them."""
    shipped = [component for component in components if component.scope == APP_SCOPE]
    return (
        (
            "Third-party components",
            [
                component
                for component in shipped
                if component.basis not in (COMMISSIONED_BASIS, REPOSITORY_BASIS)
            ],
        ),
        (
            "Commissioned artwork",
            [c for c in shipped if c.basis == COMMISSIONED_BASIS],
        ),
        ("Project assets", [c for c in shipped if c.basis == REPOSITORY_BASIS]),
    )


def _app_section(root: Path, title: str, components: Sequence[Component]) -> str:
    """Return a heading and its components, each followed by its license text."""
    entries = []
    for component in components:
        entry = _plain_entry(component)
        if component.files:
            entry += "\n\n" + _license_block(root, component)
        entries.append(entry)
    # Components with license texts need more space between them than metadata-only lines.
    separator = "\n\n\n" if any(c.files for c in components) else "\n\n"
    return f"{title}\n{'-' * len(title)}\n\n" + separator.join(entries)


def render_compiled_notices(
    root: Path, components: tuple[Component, ...], site_url: str
) -> str:
    """Return the app's notices as plain text in the layout of the LICENSE file."""
    header = f"""\
Third-Party Notices
===================

This file lists the third-party components, commissioned artwork, and
project assets bundled with the app. Each third-party component is followed
by its license text. The app does not contain a runtime. Each installed
runtime carries its own notices.

Website: {site_url}legal/third-party-notices/
License texts: {site_url}legal/license-texts/
Source offer: {site_url}legal/source-code/"""
    sections = [
        _app_section(root, title, group)
        for title, group in _app_groups(components)
        if group
    ]
    return "\n\n\n".join([header, *sections]) + "\n"


def compress_notices(text: str) -> bytes:
    """Return raw deflate data, which Apple's Compression framework reads as zlib."""
    compressor = zlib.compressobj(9, zlib.DEFLATED, -15)
    return compressor.compress(text.encode("utf-8")) + compressor.flush()


def regenerate(root: Path) -> list[Path]:
    manifest = load_runtime_config(root / RUNTIME_CONFIG)
    return write_documents(root, generate_documents(root, manifest))


def stage_bundle(root: Path, resources: Path, strict: bool) -> list[str]:
    manifest = load_runtime_config(root / RUNTIME_CONFIG)
    components, _ = load_legal(root, manifest, None)
    problems = check_inventory(root, components)
    if problems:
        fail("\n".join(problems))
    warnings = _unverified_warnings(c for c in components if c.scope == APP_SCOPE)
    if strict and warnings:
        fail("strict license check failed:\n" + "\n".join(warnings))
    site_url = load_project_configuration(root).site_url
    text = render_compiled_notices(root, components, site_url)
    (resources / BUNDLE_NOTICES_NAME).write_bytes(compress_notices(text))
    return warnings


app = make_app(__doc__)


@app.command()
def main(
    action: Annotated[
        Literal["generate"],
        typer.Argument(help="Action to perform."),
    ] = "generate",
    check_only: Annotated[
        bool, typer.Option("--check", help="Verify without writing.")
    ] = False,
    runtime: Annotated[
        Path | None, typer.Option("--runtime", help="Prepared runtime directory.")
    ] = None,
    strict: Annotated[
        bool, typer.Option("--strict", help="Fail on unverified licenses.")
    ] = False,
) -> None:
    _ = action
    resolved_runtime = runtime.resolve() if runtime else prepared_runtime(PROJECT_DIR)
    if check_only:
        for message in check_all(PROJECT_DIR, resolved_runtime, strict):
            warning(message)
        success("License inventory is consistent")
        return

    for path in regenerate(PROJECT_DIR):
        info(f"Updated {path}")
    success("Generated blocks are current")


if __name__ == "__main__":
    run_main(app)
