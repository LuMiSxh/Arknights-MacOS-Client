# SPDX-License-Identifier: MPL-2.0

"""Load and validate the pinned runtime manifest (runtime contract 5)."""

from pathlib import Path
from typing import Annotated, Final, Literal

from lib.common import BUILD_DIR, PROJECT_DIR, fail
from lib.console import warning
from lib.project_config import RUNTIME_CONFIG
from pydantic import (
    BaseModel,
    ConfigDict,
    Field,
    ValidationError,
    field_validator,
    model_validator,
)

REPOSITORY = "LuMiSxh/Arknights-MacOS-Runtime"
REPOSITORY_URL = f"https://github.com/{REPOSITORY}"
SHA256_PATTERN = r"^[0-9a-f]{64}$"
# Lane name of the launcher and local tooling to lane key of the manifest.
RUNTIME_ARCHITECTURES: Final = {"x86": "x86_64", "arm": "arm64"}
DEFAULT_LANE: Final = "x86"
MAXIMUM_RUNTIME_ARCHIVE_BYTES = 600 * 1_024 * 1_024
PREPARED_REVISION_FILE = ".arknights-runtime-archive-sha256"

_STRICT = ConfigDict(extra="forbid", frozen=True, strict=True)

type _NonEmpty = Annotated[str, Field(min_length=1)]


class RuntimeAsset(BaseModel):
    model_config = _STRICT
    url: str
    sha256: Annotated[str, Field(pattern=SHA256_PATTERN)]
    size_bytes: int = Field(alias="sizeBytes", gt=0, le=MAXIMUM_RUNTIME_ARCHIVE_BYTES)

    @property
    def name(self) -> str:
        return self.url.rsplit("/", 1)[-1]


class RuntimeDelta(RuntimeAsset):
    from_version: str = Field(alias="from", pattern=r"^[0-9]+\.[0-9]+\.[0-9]+$")


class ComponentSource(BaseModel):
    model_config = _STRICT
    version: _NonEmpty
    repository: Annotated[str, Field(pattern=r"^https://\S+$")]
    commit: Annotated[str, Field(pattern=r"^[0-9a-f]{40}$")]

    @field_validator("repository")
    @classmethod
    def _validate_repository(cls, value: str) -> str:
        if value.endswith(".git"):
            raise ValueError("repository must not have a .git suffix")
        return value


class Arm64Components(BaseModel):
    model_config = _STRICT
    wine: ComponentSource
    dxmt: ComponentSource


class X86Components(Arm64Components):
    moltenvk: ComponentSource


class RuntimeLane[Components: Arm64Components](BaseModel):
    """The archive, deltas, and component sources of one architecture."""

    model_config = _STRICT
    minimum_macos: str = Field(alias="minimumMacOS", pattern=r"^[0-9]+\.[0-9]+$")
    archive: RuntimeAsset
    deltas: tuple[RuntimeDelta, ...]
    components: Components

    @property
    def assets(self) -> tuple[RuntimeAsset, ...]:
        return (self.archive, *self.deltas)


class _Lanes(BaseModel):
    model_config = _STRICT
    x86_64: RuntimeLane[X86Components]
    arm64: RuntimeLane[Arm64Components]


class RuntimeManifest(BaseModel):
    model_config = _STRICT
    schema_version: Literal[5] = Field(alias="schemaVersion")
    version: str = Field(pattern=r"^[0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.]+)?$")
    lanes: _Lanes

    @property
    def tag(self) -> str:
        return f"v{self.version}"

    def lane(
        self, name: str
    ) -> RuntimeLane[X86Components] | RuntimeLane[Arm64Components]:
        """Return the lane that the launcher calls `name`."""
        match name:
            case "x86":
                return self.lanes.x86_64
            case "arm":
                return self.lanes.arm64
            case _:
                fail(f"runtime lane must be {' or '.join(RUNTIME_ARCHITECTURES)}")

    @model_validator(mode="after")
    def _validate_release_assets(self) -> RuntimeManifest:
        base = f"{REPOSITORY_URL}/releases/download/{self.tag}"
        for name, architecture in RUNTIME_ARCHITECTURES.items():
            lane = self.lane(name)
            expected = [
                (lane.archive, f"runtime-{architecture}.tar.xz"),
                *(
                    (d, f"runtime-{architecture}-from-{d.from_version}.delta.tar.xz")
                    for d in lane.deltas
                ),
            ]
            for asset, asset_name in expected:
                if asset.url != f"{base}/{asset_name}":
                    raise ValueError(
                        f"{architecture} asset URL must be {base}/{asset_name}"
                    )
            starts = [delta.from_version for delta in lane.deltas]
            if len(starts) != len(set(starts)):
                raise ValueError(f"{architecture} deltas repeat a from version")
        return self


def parse_runtime_manifest(data: bytes, label: str) -> RuntimeManifest:
    try:
        return RuntimeManifest.model_validate_json(data)
    except ValidationError as error:
        fail(f"invalid runtime manifest ({label}): {error}")


def load_runtime_config(path: Path) -> RuntimeManifest:
    try:
        data = path.read_bytes()
    except OSError as error:
        fail(f"unable to read {path}: {error}")
    return parse_runtime_manifest(data, path.name)


def prepared_runtime(root: Path, lane: str = DEFAULT_LANE) -> Path | None:
    """Return the prepared runtime of one lane if it matches that lane's pin."""
    pinned = load_runtime_config(root / RUNTIME_CONFIG).lane(lane)
    directory = root / BUILD_DIR.relative_to(PROJECT_DIR) / f"runtime-{lane}"
    if not directory.is_dir():
        return None
    revision = directory / PREPARED_REVISION_FILE
    if (
        revision.is_file()
        and revision.read_text(encoding="utf-8").strip() == pinned.archive.sha256
    ):
        return directory
    warning(
        f"{directory} does not match runtime.json; "
        f"run just runtime download --architecture {lane}"
    )
    return None
