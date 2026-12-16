# SPDX-License-Identifier: MPL-2.0

"""Load and validate the pinned runtime configuration."""

import json
import os
import re
from collections.abc import Mapping
from pathlib import Path, PurePosixPath
from typing import Annotated, Any, Literal

from lib.common import BUILD_DIR, PROJECT_DIR, fail, is_safe_relative_path
from lib.console import warning
from lib.project_config import RUNTIME_CONFIG
from pydantic import (
    BaseModel,
    BeforeValidator,
    ConfigDict,
    Field,
    StrictBool,
    StrictInt,
    StrictStr,
    ValidationError,
    field_validator,
    model_validator,
)

SCHEMA_VERSION = 4
SHA256_PATTERN = re.compile(r"^[0-9a-f]{64}$")
RELEASE_VERSION_PATTERN = re.compile(r"^[0-9]+\.[0-9]+\.[0-9]+$")
COMMIT_PATTERN = re.compile(r"^[0-9a-f]{40}$")
MINIMUM_MACOS_PATTERN = re.compile(r"^[0-9]+\.[0-9]+(?:\.[0-9]+)?$")
RUNTIME_ARCHITECTURES = {"x86": "x86_64", "arm": "aarch64"}
MAXIMUM_RUNTIME_ARCHIVE_BYTES = 600 * 1_024 * 1_024
PREPARED_REVISION_FILE = ".arknights-runtime-archive-sha256"

_STRICT = ConfigDict(extra="forbid", frozen=True, populate_by_name=True)


def _safe_component(value: str) -> str:
    if not value or PurePosixPath(value).name != value or value in (".", ".."):
        raise ValueError(f"must be a single safe path component: {value!r}")
    return value


def _safe_relative(value: Any) -> PurePosixPath:
    if isinstance(value, PurePosixPath):
        text = value.as_posix()
    elif isinstance(value, str):
        text = value
    else:
        raise TypeError("path must be a string")
    if not is_safe_relative_path(text):
        raise ValueError(f"path must be safe and relative: {value!r}")
    return PurePosixPath(text)


SafeRelativePath = Annotated[PurePosixPath, BeforeValidator(_safe_relative)]


def _unique_paths(values: Any) -> tuple[PurePosixPath, ...]:
    if not isinstance(values, (list, tuple)) or not all(
        isinstance(v, (str, PurePosixPath)) for v in values
    ):
        raise TypeError("must be a string array")
    paths = tuple(_safe_relative(v) for v in values)
    if not paths or len(paths) != len(set(paths)):
        raise ValueError("must be a non-empty array without duplicates")
    return paths


class RuntimeSymlink(BaseModel):
    model_config = _STRICT
    path: SafeRelativePath
    target: SafeRelativePath

    @field_validator("target")
    @classmethod
    def _validate_target(cls, value: PurePosixPath) -> PurePosixPath:
        if len(value.parts) != 1:
            raise ValueError("launcher target must be relative to its directory")
        return value


class DXMTLayout(BaseModel):
    model_config = _STRICT
    payload_directory: SafeRelativePath = Field(alias="payloadDirectory")
    destinations: tuple[tuple[str, str], ...]
    libraries: tuple[str, ...]

    @field_validator("destinations", mode="before")
    @classmethod
    def _validate_destinations(cls, value: Any) -> tuple[tuple[str, str], ...]:
        if isinstance(value, dict):
            items = list(value.items())
        elif isinstance(value, (list, tuple)):
            items = list(value)
        else:
            raise TypeError("destinations must be an object")
        if not items:
            raise ValueError("destinations must be non-empty")
        pairs: list[tuple[str, str]] = []
        for entry in items:
            if not isinstance(entry, tuple) or len(entry) != 2:
                raise TypeError("DXMT destinations must be (arch, dir) pairs")
            arch, win_dir = entry
            if not isinstance(arch, str) or not isinstance(win_dir, str):
                raise TypeError("DXMT destinations must map strings to strings")
            pairs.append((_safe_component(arch), _safe_component(win_dir)))
        return tuple(pairs)

    @field_validator("libraries", mode="before")
    @classmethod
    def _validate_libraries(cls, value: Any) -> tuple[str, ...]:
        if (
            not isinstance(value, (list, tuple))
            or not value
            or not all(isinstance(v, str) for v in value)
        ):
            raise ValueError("libraries must be a non-empty string array")
        if len(value) != len(set(value)):
            raise ValueError("libraries contains duplicates")
        return tuple(_safe_component(v) for v in value)


class RuntimeFeatures(BaseModel):
    model_config = _STRICT
    hardware_cursor: StrictBool = Field(alias="hardwareCursor")
    metal_fx_spatial_upscaling: StrictBool = Field(alias="metalFXSpatialUpscaling")
    native_fullscreen_space: StrictBool = Field(alias="nativeFullscreenSpace")


class RuntimeLayout(BaseModel):
    model_config = _STRICT
    features: RuntimeFeatures
    executables: Annotated[tuple[PurePosixPath, ...], BeforeValidator(_unique_paths)]
    required_files: Annotated[
        tuple[PurePosixPath, ...], BeforeValidator(_unique_paths)
    ] = Field(alias="requiredFiles")
    mac_driver: SafeRelativePath = Field(alias="macDriver")
    launcher: RuntimeSymlink
    dxmt: DXMTLayout

    @property
    def required_regular_files(self) -> tuple[PurePosixPath, ...]:
        dxmt_files = tuple(
            self.dxmt.payload_directory / architecture / library
            for architecture, _ in self.dxmt.destinations
            for library in self.dxmt.libraries
        )
        return (*self.required_files, self.mac_driver, *dxmt_files)

    @property
    def required_paths(self) -> tuple[PurePosixPath, ...]:
        return (*self.executables, *self.required_regular_files)


class RuntimeDelta(BaseModel):
    model_config = _STRICT
    from_version: StrictStr = Field(alias="from")
    url: StrictStr
    sha256: StrictStr
    size_bytes: StrictInt = Field(
        alias="sizeBytes", gt=0, le=MAXIMUM_RUNTIME_ARCHIVE_BYTES
    )

    @field_validator("from_version")
    @classmethod
    def _validate_from_version(cls, value: str) -> str:
        if not RELEASE_VERSION_PATTERN.fullmatch(value):
            raise ValueError("delta must start from a release version")
        return value

    @field_validator("url")
    @classmethod
    def _validate_url(cls, value: str) -> str:
        if not value.startswith("https://"):
            raise ValueError("URL must use HTTPS")
        return value

    @field_validator("sha256")
    @classmethod
    def _validate_sha256(cls, value: str) -> str:
        if not SHA256_PATTERN.fullmatch(value):
            raise ValueError("checksum must be lowercase SHA-256")
        return value


class PinnedRuntime(BaseModel):
    model_config = _STRICT
    name: Annotated[StrictStr, Field(min_length=1)]
    version: Annotated[StrictStr, Field(min_length=1)]
    url: StrictStr
    sha256: StrictStr
    size_bytes: StrictInt = Field(
        alias="sizeBytes", ge=0, le=MAXIMUM_RUNTIME_ARCHIVE_BYTES
    )
    deltas: tuple[RuntimeDelta, ...]

    @field_validator("version")
    @classmethod
    def _validate_version(cls, value: str) -> str:
        return _safe_component(value)

    @model_validator(mode="after")
    def _validate_pin_completeness(self) -> PinnedRuntime:
        if self.url and not self.url.startswith("https://"):
            raise ValueError("URL must use HTTPS")
        if self.sha256 and not SHA256_PATTERN.fullmatch(self.sha256):
            raise ValueError("checksum must be lowercase SHA-256")
        if (self.url or self.sha256 or self.size_bytes) and not (
            self.url and self.sha256 and self.size_bytes > 0
        ):
            raise ValueError("runtime pin must be complete or empty")
        return self

    @property
    def is_available(self) -> bool:
        return bool(self.url) and bool(self.sha256) and self.size_bytes > 0


class _LaneDocument(BaseModel):
    model_config = _STRICT
    minimum_macos: StrictStr = Field(alias="minimumMacOS")
    prefix_revision: StrictInt = Field(alias="prefixRevision", ge=1)
    runtime: PinnedRuntime
    layout: RuntimeLayout = Field(alias="interface")
    components: dict[StrictStr, StrictStr] = Field(default_factory=dict)
    provenance: dict[StrictStr, Any] = Field(default_factory=dict)

    @field_validator("minimum_macos")
    @classmethod
    def _validate_macos(cls, value: str) -> str:
        if not MINIMUM_MACOS_PATTERN.fullmatch(value):
            raise ValueError("minimumMacOS must be a version")
        return value

    @model_validator(mode="after")
    def _validate_provenance(self) -> _LaneDocument:
        if not self.components and not self.provenance:
            return self
        if self.components and not self.provenance:
            raise ValueError("provenance is required when components are present")
        if any(not k or not v for k, v in self.components.items()):
            raise ValueError("component names and versions must be non-empty strings")
        source_names = {
            k.removesuffix("Repository")
            for k in self.provenance
            if k.endswith("Repository")
        }
        commit_names = {
            k.removesuffix("Commit") for k in self.provenance if k.endswith("Commit")
        }
        if source_names != commit_names:
            raise ValueError("provenance repository and commit entries must be paired")
        missing = {"build", *self.components} - source_names
        if missing:
            raise ValueError(
                f"provenance is missing component sources: {', '.join(sorted(missing))}"
            )
        for name in source_names:
            repo = self.provenance[f"{name}Repository"]
            commit = self.provenance[f"{name}Commit"]
            if not isinstance(repo, str) or not repo.startswith("https://"):
                raise ValueError(f"provenance repository must use HTTPS: {name}")
            if not isinstance(commit, str) or not COMMIT_PATTERN.fullmatch(commit):
                raise ValueError(
                    f"provenance commit must be a lowercase Git commit: {name}"
                )
        return self


_FORBIDDEN_ROOT_KEYS = ("armInterface", "runtime", "buildRecipe", "interface")


class _RuntimeManifestDocument(BaseModel):
    model_config = ConfigDict(extra="allow", frozen=True, populate_by_name=True)
    schema_version: Literal[4] = Field(alias="schemaVersion")
    architecture: Literal["x86", "arm"]
    lanes: dict[Literal["x86", "arm"], _LaneDocument]

    @model_validator(mode="after")
    def _validate_selected_lane(self) -> _RuntimeManifestDocument:
        extras = self.model_extra or {}
        if any(key in extras for key in _FORBIDDEN_ROOT_KEYS):
            raise ValueError("keep the runtime contract in lanes")
        if not self.lanes:
            raise ValueError("lanes must be a non-empty object")
        if self.architecture not in self.lanes:
            raise ValueError(f"architecture names a missing lane: {self.architecture}")
        return self


class RuntimeLaneConfiguration(BaseModel):
    """The pinned runtime, interface, and provenance of one architecture."""

    model_config = ConfigDict(frozen=True)
    name: str
    minimum_macos: str
    runtime: PinnedRuntime
    layout: RuntimeLayout
    components: Mapping[str, str]
    provenance: Mapping[str, Any]


class RuntimeConfiguration(BaseModel):
    model_config = ConfigDict(frozen=True)
    raw: dict[str, Any]
    lanes: Mapping[str, RuntimeLaneConfiguration]
    architecture: str

    def lane(self, architecture: str) -> RuntimeLaneConfiguration:
        """Return the configuration of one explicitly named lane."""
        if architecture not in RUNTIME_ARCHITECTURES:
            fail(
                "runtime configuration architecture must be "
                + " or ".join(RUNTIME_ARCHITECTURES)
            )
        lane = self.lanes.get(architecture)
        if lane is None:
            fail(f"runtime configuration has no {architecture} lane")
        return lane

    @property
    def selected(self) -> RuntimeLaneConfiguration:
        return self.lane(self.architecture)


def _contained_file(root: Path, path: Path) -> bool:
    return path.is_file() and path.resolve(strict=True).is_relative_to(root)


def runtime_is_valid(directory: Path, layout: RuntimeLayout) -> bool:
    try:
        root = directory.resolve(strict=True)
        if not all(
            _contained_file(root, directory / path)
            and os.access(directory / path, os.X_OK)
            for path in layout.executables
        ):
            return False
        if not all(
            not (directory / path).is_symlink()
            and _contained_file(root, directory / path)
            for path in layout.required_regular_files
        ):
            return False
        launcher = directory / layout.launcher.path
        return (
            launcher.is_symlink()
            and launcher.readlink() == Path(layout.launcher.target)
            and launcher.resolve(strict=True).is_relative_to(root)
        )
    except OSError:
        return False


def prepared_runtime(root: Path, architecture: str | None = None) -> Path | None:
    """Return the prepared runtime of one lane if it matches that lane's pin."""
    config = load_runtime_config(root / RUNTIME_CONFIG)
    lane = config.lane(architecture or config.architecture)
    if not lane.runtime.is_available:
        warning(f"the {lane.name} runtime has no published pin yet")
        return None
    directory = root / BUILD_DIR.relative_to(PROJECT_DIR) / f"runtime-{lane.name}"
    if not directory.is_dir():
        return None
    revision = directory / PREPARED_REVISION_FILE
    if (
        revision.is_file()
        and revision.read_text(encoding="utf-8").strip() == lane.runtime.sha256
        and runtime_is_valid(directory, lane.layout)
    ):
        return directory
    warning(
        f"{directory} does not match runtime.json; "
        f"run just runtime download --architecture {lane.name}"
    )
    return None


def read_config(config: Path) -> dict[str, Any]:
    try:
        value: Any = json.loads(config.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        fail(f"unable to read {config}: {error}")
    if not isinstance(value, dict):
        fail("runtime configuration root must be an object")
    return value


def load_runtime_config(config_path: Path) -> RuntimeConfiguration:
    raw = read_config(config_path)
    try:
        doc = _RuntimeManifestDocument.model_validate(raw)
    except ValidationError as error:
        fail(f"invalid runtime configuration ({config_path.name}): {error}")
    lanes = {
        name: RuntimeLaneConfiguration(
            name=name,
            minimum_macos=lane.minimum_macos,
            runtime=lane.runtime,
            layout=lane.layout,
            components=lane.components,
            provenance=lane.provenance,
        )
        for name, lane in doc.lanes.items()
    }
    return RuntimeConfiguration(raw=raw, lanes=lanes, architecture=doc.architecture)
