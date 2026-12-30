# SPDX-License-Identifier: MPL-2.0

"""Read and validate the project metadata used by packaging scripts."""

from __future__ import annotations

import json
import plistlib
import re
from collections.abc import Mapping
from pathlib import Path, PurePosixPath
from typing import Annotated, Any

from pydantic import (
    AfterValidator,
    BaseModel,
    BeforeValidator,
    ConfigDict,
    Field,
    StrictStr,
    ValidationError,
    field_validator,
)

from lib.common import PROJECT_DIR, fail, is_safe_relative_path, output, require_file

ARCHITECTURE_PATTERN = re.compile(r"^[A-Za-z0-9_]+$")
SPARKLE_DELTA_SOURCE_COUNT = 3
# Releases up to 0.6.x shipped `.zip` update archives; newer ones ship `.tar.xz`.
# Sparkle 2.9.6, the oldest shipped updater, extracts both.
SPARKLE_ARCHIVE_SUFFIXES = (".tar.xz", ".zip")
# Sparkle treats clients below build 18 (0.6.0) as informational-only, because newer
# releases cannot migrate their data.
MINIMUM_MIGRATABLE_BUILD = 18
# Fixed tag of the prerelease whose `appcast.xml` asset is the canonical Sparkle feed.
APPCAST_FEED_TAG = "appcast-feed"
# File name of the Sparkle feed, served from the website root.
APPCAST_FILE = "appcast.xml"
# App bundle metadata and compiled icon catalog, relative to the repository root.
RESOURCES_DIRECTORY = Path("Resources")
INFO_PLIST = RESOURCES_DIRECTORY / "Info.plist"
ASSET_CATALOG = RESOURCES_DIRECTORY / "Assets.car"
FONT_DIRECTORY = RESOURCES_DIRECTORY / "Fonts"
# Support-code outputs, relative to the repository root. The catalog generates them.
SUPPORT_CODE_CATALOG = Path("scripts/config/support-codes.toml")
# Pinned runtime configuration, relative to the repository root.
RUNTIME_CONFIG = Path("scripts/config/runtime.json")
SUPPORT_CODE_ARTICLES = Path("docs/help/errors")
SUPPORT_CODE_SWIFT = Path("Sources/ArknightsCore/Shared/Support/SupportCode.swift")
ISSUE_REPORT_TEMPLATE = Path(".github/ISSUE_TEMPLATE/problem-report.yml")
# Design-literal lint: the Swift tree it scans and the token files that define the literals it
# enforces.
DESIGN_LINT_SOURCE_ROOT = Path("Sources")
DESIGN_LINT_EXEMPT_FILES = (
    Path("Sources/ArknightsDesignSystem/LauncherTheme.swift"),
    Path("Sources/ArknightsDesignSystem/LauncherVisuals.swift"),
    Path("Sources/ArknightsDesignSystem/LauncherTokens.swift"),
    Path("Sources/ArknightsDesignSystem/AdaptiveGlass.swift"),
)
# Allowlist for the design-literal, real-sleep, and silent-try lints.
LINT_ALLOWLIST = Path("scripts/config/lint-allowlist.toml")

_IGNORE_EXTRA = ConfigDict(extra="ignore", frozen=True, populate_by_name=True)


def sparkle_archive_names(stem: str, version: str) -> set[str]:
    """Return every asset name a release's Sparkle update archive may have used."""
    return {
        name
        for suffix in SPARKLE_ARCHIVE_SUFFIXES
        for name in (f"{stem}{suffix}", f"{stem}.{version}{suffix}")
    }


def github_asset_stem(display_name: str) -> str:
    """Return the dotted filename stem GitHub uses for release assets."""
    stem = re.sub(r"[^A-Za-z0-9]+", ".", display_name).strip(".")
    if not stem:
        fail("display name must contain a GitHub-safe asset component")
    return stem


def github_asset_name(filename: str) -> str:
    """Return the filename GitHub stores when a release asset is uploaded."""
    return re.sub(r"[^A-Za-z0-9._-]+", ".", filename)


def release_page_url(repository: str, version: str) -> str:
    """Return the GitHub release page URL for a version tag."""
    return f"https://github.com/{repository}/releases/tag/v{version}"


def _safe_component(value: str) -> str:
    if value in {".", ".."} or "/" in value or "\\" in value or "\0" in value:
        raise ValueError("must be a safe path component")
    return value


def _safe_relative_path(value: object) -> Path:
    if isinstance(value, Path):
        value = value.as_posix()
    if not is_safe_relative_path(value):
        raise ValueError("must be a safe relative path")
    return Path(*PurePosixPath(value).parts)


NonEmptyStr = Annotated[StrictStr, Field(min_length=1)]
SafeComponent = Annotated[NonEmptyStr, AfterValidator(_safe_component)]
SafePath = Annotated[Path, BeforeValidator(_safe_relative_path)]


class ProductMetadata(BaseModel):
    """Product properties declared by the app's Info.plist."""

    model_config = _IGNORE_EXTRA

    display_name: SafeComponent = Field(alias="CFBundleDisplayName")
    bundle_name: SafeComponent = Field(alias="CFBundleName")
    executable_name: SafeComponent = Field(alias="CFBundleExecutable")
    bundle_identifier: NonEmptyStr = Field(alias="CFBundleIdentifier")
    marketing_version: NonEmptyStr = Field(alias="CFBundleShortVersionString")
    icon_name: SafeComponent = Field(alias="CFBundleIconName")
    icon_file: SafeComponent = Field(alias="CFBundleIconFile")
    minimum_macos_version: NonEmptyStr = Field(alias="LSMinimumSystemVersion")
    sparkle_feed_url: NonEmptyStr = Field(alias="SUFeedURL")
    architecture_priority: tuple[NonEmptyStr, ...] = Field(
        alias="LSArchitecturePriority"
    )

    @field_validator("sparkle_feed_url")
    @classmethod
    def _validate_feed_url(cls, value: str) -> str:
        if not value.startswith("https://") or not value.endswith(f"/{APPCAST_FILE}"):
            raise ValueError(
                f"SUFeedURL must be an HTTPS URL ending in /{APPCAST_FILE}"
            )
        return value

    @field_validator("architecture_priority")
    @classmethod
    def _validate_architectures(cls, values: tuple[str, ...]) -> tuple[str, ...]:
        if len(values) != len(set(values)):
            raise ValueError("LSArchitecturePriority must not contain duplicates")
        if any(ARCHITECTURE_PATTERN.fullmatch(v) is None for v in values):
            raise ValueError(
                "LSArchitecturePriority must contain Swift architecture names"
            )
        return values

    @property
    def icon_filename(self) -> str:
        return (
            self.icon_file if Path(self.icon_file).suffix else f"{self.icon_file}.icns"
        )


class _PackagePlatform(BaseModel):
    model_config = _IGNORE_EXTRA
    platform_name: str = Field(default="", alias="platformName")
    version: NonEmptyStr


class _PackageProduct(BaseModel):
    model_config = _IGNORE_EXTRA
    name: SafeComponent
    type: dict[str, Any]


class _PackageResource(BaseModel):
    model_config = _IGNORE_EXTRA
    path: SafePath
    rule: dict[str, Any]


class _PackageTarget(BaseModel):
    model_config = _IGNORE_EXTRA
    name: NonEmptyStr
    type: str = ""
    path: SafePath | None = None
    resources: tuple[_PackageResource, ...] = ()


class _PackageDump(BaseModel):
    model_config = _IGNORE_EXTRA
    name: SafeComponent
    platforms: tuple[_PackagePlatform, ...]
    products: tuple[_PackageProduct, ...]
    targets: tuple[_PackageTarget, ...]
    dependencies: tuple[dict[str, Any], ...] = ()


class PackageMetadata(BaseModel):
    """Build properties resolved by SwiftPM's package manifest evaluation."""

    model_config = ConfigDict(frozen=True)

    name: str
    macos_version: str
    executable_product_name: str
    resource_target_path: Path
    copy_resource_paths: tuple[Path, ...]
    exact_dependency_versions: tuple[tuple[str, str], ...]
    test_target_names: tuple[str, ...] = ()

    def exact_dependency_version(self, identity: str) -> str:
        versions = dict(self.exact_dependency_versions)
        if identity not in versions:
            fail(f"package dependency {identity} must use an exact version")
        return versions[identity]


def dev_name(name: str) -> str:
    """Return the development-build form of a product name."""
    return f"{name} Dev"


def dev_identifier(identifier: str) -> str:
    """Return the development-build form of a bundle identifier."""
    return f"{identifier}.dev"


class ProjectConfiguration(BaseModel):
    """Validated metadata and paths derived from both project declarations."""

    model_config = ConfigDict(frozen=True)

    project_directory: Path
    product: ProductMetadata
    package: PackageMetadata

    @property
    def app_bundle_name(self) -> str:
        return f"{self.product.display_name}.app"

    @property
    def dev_display_name(self) -> str:
        return dev_name(self.product.display_name)

    @property
    def dev_bundle_identifier(self) -> str:
        return dev_identifier(self.product.bundle_identifier)

    @property
    def dev_app_bundle_name(self) -> str:
        return f"{self.dev_display_name}.app"

    def dev_dmg_name(self, commit: str | None = None) -> str:
        stem = github_asset_stem(self.dev_display_name)
        suffix = f"-dev.{commit}" if commit else "-dev"
        return f"{stem}-{self.product.marketing_version}{suffix}.dmg"

    @property
    def site_url(self) -> str:
        """Return the website root, which serves the Sparkle feed beside the site pages."""
        return self.product.sparkle_feed_url.removesuffix(APPCAST_FILE)

    @property
    def release_asset_stem(self) -> str:
        return github_asset_stem(self.product.display_name)

    @property
    def dmg_name(self) -> str:
        return f"{self.release_asset_stem}.dmg"

    @property
    def sparkle_update_name(self) -> str:
        return f"{self.release_asset_stem}.tar.xz"

    @property
    def copied_resource_source_paths(self) -> tuple[Path, ...]:
        return tuple(
            self.resource_target_directory / path
            for path in self.package.copy_resource_paths
        )

    @property
    def resource_target_directory(self) -> Path:
        return self.project_directory / self.package.resource_target_path


def load_project_configuration(
    project_dir: Path = PROJECT_DIR,
    package_dump: Mapping[str, Any] | str | bytes | None = None,
) -> ProjectConfiguration:
    """Load project metadata, evaluating Package.swift through SwiftPM when needed."""
    project_dir = project_dir.resolve()
    plist = _read_plist(project_dir / INFO_PLIST)
    dump = _read_package_dump(project_dir, package_dump)
    try:
        product = ProductMetadata.model_validate(plist)
        package = _package_metadata(_PackageDump.model_validate(dump))
    except ValidationError as error:
        fail(f"invalid project configuration: {error}")
    _validate_agreement(product, package)
    return ProjectConfiguration(
        project_directory=project_dir, product=product, package=package
    )


def _read_plist(path: Path) -> Mapping[str, Any]:
    require_file(path)
    try:
        with path.open("rb") as file:
            value = plistlib.load(file)
    except (OSError, plistlib.InvalidFileException) as error:
        fail(f"could not read Info.plist: {error}")
    if not isinstance(value, Mapping):
        fail("Info.plist must contain a dictionary")
    return value


def _read_package_dump(
    project_dir: Path, package_dump: Mapping[str, Any] | str | bytes | None
) -> Mapping[str, Any]:
    raw = (
        output(["swift", "package", "dump-package"], cwd=project_dir)
        if package_dump is None
        else package_dump
    )
    if isinstance(raw, Mapping):
        return raw
    try:
        value = json.loads(raw)
    except (TypeError, json.JSONDecodeError) as error:
        fail(f"could not parse swift package dump-package output: {error}")
    if not isinstance(value, Mapping):
        fail("swift package dump-package output must contain a dictionary")
    return value


def _package_metadata(dump: _PackageDump) -> PackageMetadata:
    executable_products = [p for p in dump.products if "executable" in p.type]
    if len(executable_products) != 1:
        fail("package must declare exactly one executable product")
    macos_versions = [p.version for p in dump.platforms if p.platform_name == "macos"]
    if len(macos_versions) != 1:
        fail("package must declare exactly one macOS platform")
    resource_owners = [t for t in dump.targets if t.type != "test" and t.resources]
    if len(resource_owners) != 1 or resource_owners[0].path is None:
        fail("package must declare resources on exactly one non-test target")
    owner = resource_owners[0]
    exact_deps = tuple(
        (source["identity"], source["requirement"]["exact"][0])
        for dep in dump.dependencies
        for source in dep.get("sourceControl", [])
        if "exact" in source["requirement"]
    )
    return PackageMetadata(
        name=dump.name,
        macos_version=macos_versions[0],
        executable_product_name=executable_products[0].name,
        resource_target_path=owner.path,
        copy_resource_paths=tuple(r.path for r in owner.resources if "copy" in r.rule),
        exact_dependency_versions=exact_deps,
        test_target_names=tuple(t.name for t in dump.targets if t.type == "test"),
    )


def _validate_agreement(product: ProductMetadata, package: PackageMetadata) -> None:
    if product.display_name != product.bundle_name:
        fail("CFBundleDisplayName and CFBundleName must agree")
    if product.executable_name != package.executable_product_name:
        fail("CFBundleExecutable must match the executable product name")
    if product.icon_name != product.icon_file:
        fail("CFBundleIconName and CFBundleIconFile must agree")
    if package.macos_version != product.minimum_macos_version:
        fail("package macOS platform must match LSMinimumSystemVersion")
