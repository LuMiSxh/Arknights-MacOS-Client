# SPDX-License-Identifier: MPL-2.0

import plistlib
import subprocess
from pathlib import Path

import build_app
import pytest
from lib.project_config import (
    RUNTIME_CONFIG,
    ProjectConfiguration,
    load_project_configuration,
)


@pytest.fixture(scope="module")
def configuration() -> ProjectConfiguration:
    return load_project_configuration()


def test_app_resources_bundle_the_runtime_configuration(
    configuration: ProjectConfiguration,
) -> None:
    resources = dict(build_app.app_resources(configuration))

    assert resources[configuration.project_directory / RUNTIME_CONFIG] == Path(
        "RUNTIME.json"
    )


def test_bundle_retains_tracked_sparkle_key(tmp_path: Path) -> None:
    source = tmp_path / "Info.plist"
    destination = tmp_path / "app/Contents/Info.plist"
    public_key = "A" * 43 + "="
    source.write_bytes(
        plistlib.dumps(
            {
                "CFBundleIdentifier": "com.example.client",
                "SUPublicEDKey": public_key,
            }
        )
    )

    build_app.configure_info_plist(source, destination)

    metadata = plistlib.loads(destination.read_bytes())
    assert metadata["SUPublicEDKey"] == public_key


def test_bundle_rejects_malformed_sparkle_key(tmp_path: Path) -> None:
    source = tmp_path / "Info.plist"
    destination = tmp_path / "app/Contents/Info.plist"
    source.write_bytes(
        plistlib.dumps(
            {"CFBundleIdentifier": "com.example.client", "SUPublicEDKey": "invalid"}
        )
    )

    with pytest.raises(RuntimeError, match="SUPublicEDKey"):
        build_app.configure_info_plist(source, destination)


def test_sparkle_framework_copy_preserves_symlinks(tmp_path: Path) -> None:
    source = tmp_path / "source/Sparkle.framework"
    (source / "Versions/B").mkdir(parents=True)
    (source / "Versions/B/Sparkle").write_bytes(b"framework")
    (source / "Versions/Current").symlink_to("B")
    (source / "Sparkle").symlink_to("Versions/Current/Sparkle")
    destination = tmp_path / "destination/Sparkle.framework"

    build_app.copy_sparkle_framework(source, destination)

    assert (destination / "Versions/Current").is_symlink()
    assert (destination / "Sparkle").is_symlink()
    assert (destination / "Sparkle").read_bytes() == b"framework"


def test_dev_profile_isolates_bundle_id_stamps_metadata_and_strips_sparkle(
    tmp_path: Path,
) -> None:
    source = tmp_path / "Info.plist"
    destination = tmp_path / "app/Contents/Info.plist"
    public_key = "A" * 43 + "="
    source.write_bytes(
        plistlib.dumps(
            {
                "CFBundleDisplayName": "Arknights Client",
                "CFBundleName": "Arknights Client",
                "CFBundleIdentifier": "com.lumisxh.arknights-client",
                "CFBundleShortVersionString": "1.1.0",
                "CFBundleVersion": "1",
                "SUFeedURL": "https://example.com/appcast.xml",
                "SUEnableAutomaticChecks": True,
                "SUAutomaticallyUpdate": False,
                "SUPublicEDKey": public_key,
            }
        )
    )

    build_app.configure_info_plist(
        source,
        destination,
        profile="dev",
        commit="87b206b3",
        build_date="2026-12-23 12:00 UTC",
        build_version="202612231200",
    )

    metadata = plistlib.loads(destination.read_bytes())
    assert metadata["CFBundleDisplayName"] == "Arknights Client Dev"
    assert metadata["CFBundleName"] == "Arknights Client Dev"
    assert metadata["CFBundleIdentifier"] == "com.lumisxh.arknights-client.dev"
    assert metadata["CFBundleShortVersionString"] == "1.1.0-dev.87b206b3"
    assert metadata["CFBundleVersion"] == "202612231200"
    assert metadata["LauncherBuildProfile"] == "dev"
    assert metadata["LauncherBuildCommit"] == "87b206b3"
    assert metadata["LauncherBuildDate"] == "2026-12-23 12:00 UTC"
    assert "SUFeedURL" not in metadata
    assert "SUEnableAutomaticChecks" not in metadata
    assert "SUAutomaticallyUpdate" not in metadata


def test_release_profile_never_stamps_dev_metadata_and_keeps_sparkle(
    tmp_path: Path,
) -> None:
    source = tmp_path / "Info.plist"
    destination = tmp_path / "app/Contents/Info.plist"
    public_key = "A" * 43 + "="
    source.write_bytes(
        plistlib.dumps(
            {
                "CFBundleDisplayName": "Arknights Client",
                "CFBundleIdentifier": "com.lumisxh.arknights-client",
                "CFBundleShortVersionString": "1.1.0",
                "SUFeedURL": "https://example.com/appcast.xml",
                "SUPublicEDKey": public_key,
            }
        )
    )

    build_app.configure_info_plist(source, destination, profile="release")

    metadata = plistlib.loads(destination.read_bytes())
    assert metadata["CFBundleIdentifier"] == "com.lumisxh.arknights-client"
    assert metadata["LauncherBuildProfile"] == "release"
    assert "LauncherBuildCommit" not in metadata
    assert "LauncherBuildDate" not in metadata
    assert metadata["SUFeedURL"] == "https://example.com/appcast.xml"
    assert metadata["SUPublicEDKey"] == public_key


def test_uncommitted_changes_are_flagged_without_changing_the_build_stamps(
    tmp_path: Path,
) -> None:
    project = tmp_path / "project"
    project.mkdir()
    git = ["git", "-C", str(project), "-c", "user.name=t", "-c", "user.email=t@t"]
    subprocess.run([*git, "init", "--quiet"], check=True)
    (project / "file").write_text("one")
    subprocess.run([*git, "add", "file"], check=True)
    subprocess.run(
        [*git, "commit", "--quiet", "--no-gpg-sign", "-m", "one"], check=True
    )
    assert not build_app.git_has_uncommitted_changes(project)
    (project / "file").write_text("two")
    assert build_app.git_has_uncommitted_changes(project)

    source = tmp_path / "Info.plist"
    destination = tmp_path / "app/Contents/Info.plist"
    source.write_bytes(
        plistlib.dumps(
            {"CFBundleShortVersionString": "1.1.0", "SUPublicEDKey": "A" * 43 + "="}
        )
    )
    build_app.configure_info_plist(
        source, destination, profile="dev", commit="87b206b3", dirty=True
    )

    metadata = plistlib.loads(destination.read_bytes())
    assert metadata["LauncherBuildDirty"] is True
    assert metadata["LauncherBuildCommit"] == "87b206b3"
    assert metadata["CFBundleShortVersionString"] == "1.1.0-dev.87b206b3"


def test_dev_dmg_name_includes_version_and_commit(
    configuration: ProjectConfiguration,
) -> None:
    version = configuration.product.marketing_version
    assert configuration.dev_app_bundle_name == "Arknights Client Dev.app"
    assert configuration.dev_bundle_identifier == "com.lumisxh.arknights-client.dev"
    assert (
        configuration.dev_dmg_name("87b206b3")
        == f"Arknights.Client.Dev-{version}-dev.87b206b3.dmg"
    )
    assert configuration.dev_dmg_name() == f"Arknights.Client.Dev-{version}-dev.dmg"
