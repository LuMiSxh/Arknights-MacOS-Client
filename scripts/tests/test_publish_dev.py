# SPDX-License-Identifier: MPL-2.0

import subprocess
from pathlib import Path

import httpx
import publish_dev
import pytest
from lib.common import ScriptError


def test_load_publish_config_reads_toml_and_applies_env_overrides(
    tmp_path: Path,
) -> None:
    config_path = tmp_path / "scripts/config/dev-publish.toml"
    config_path.parent.mkdir(parents=True)
    config_path.write_text(
        'ssh_host = "box-a"\n'
        'remote_dir = "/srv/files/cdn/dev/"\n'
        'base_url = "https://cdn.example.com/dev/"\n'
        'remote_owner = "filebrowser:filebrowser"\n',
        encoding="utf-8",
    )

    config = publish_dev.load_publish_config(
        project=tmp_path,
        env={"DEV_CDN_SSH_HOST": "box-b", "DEV_CDN_MIN_FREE_MB": "4096"},
    )

    assert config.ssh_host == "box-b"
    assert config.remote_dir == "/srv/files/cdn/dev"
    assert config.base_url == "https://cdn.example.com/dev"
    assert config.remote_owner == "filebrowser:filebrowser"
    assert config.min_free_mb == 4096


def test_load_publish_config_rejects_unsafe_remote_dir_and_http_url(
    tmp_path: Path,
) -> None:
    with pytest.raises(RuntimeError, match="invalid publish configuration"):
        publish_dev.load_publish_config(
            project=tmp_path,
            env={
                "DEV_CDN_SSH_HOST": "box",
                "DEV_CDN_REMOTE_DIR": "/srv/../etc",
                "DEV_CDN_BASE_URL": "https://cdn.example.com/dev",
            },
        )
    with pytest.raises(RuntimeError, match="invalid publish configuration"):
        publish_dev.load_publish_config(
            project=tmp_path,
            env={
                "DEV_CDN_SSH_HOST": "box",
                "DEV_CDN_REMOTE_DIR": "/srv/cdn",
                "DEV_CDN_BASE_URL": "http://cdn.example.com/dev",
            },
        )


def test_load_publish_config_names_a_misspelled_key_without_printing_values(
    tmp_path: Path,
) -> None:
    example = (publish_dev.PROJECT_DIR / publish_dev.EXAMPLE_CONFIG).read_text(
        encoding="utf-8"
    )
    misspelled = example.replace("remote_owner = ", "remote_ownr = ")
    assert misspelled != example
    config_path = tmp_path / "scripts/config/dev-publish.toml"
    config_path.parent.mkdir(parents=True)
    config_path.write_text(misspelled, encoding="utf-8")

    with pytest.raises(RuntimeError) as raised:
        publish_dev.load_publish_config(project=tmp_path, env={})

    message = str(raised.value)
    assert "remote_ownr" in message
    for value in ("your-cdn-host", "cdn.example.com", "filebrowser"):
        assert value not in message


def test_build_subpath_extracts_dev_version_and_validates_label() -> None:
    dmg = Path("dist/Arknights.Client.Dev-1.1.0-dev.87b206b3.dmg")
    assert publish_dev.build_subpath(dmg) == "1.1.0-dev.87b206b3"
    assert publish_dev.build_subpath(dmg, label="zh-hans-rc1") == "zh-hans-rc1"
    assert (
        publish_dev.build_subpath(
            dmg, label="zh-hans", unlisted=True, random_suffix="abc1234567"
        )
        == "zh-hans-abc1234567"
    )
    with pytest.raises(RuntimeError, match="label must start"):
        publish_dev.build_subpath(dmg, label="../escape")


def test_parse_df_available_mb_and_prune_selection() -> None:
    df = "Filesystem 1048576-blocks Used Available Capacity Mounted on\n/dev/sda1 45000 12000 31500 28% /\n"
    assert publish_dev.parse_df_available_mb(df) == 31500
    assert publish_dev.select_prune_targets(["d5", "d4", "d3", "d2", "d1"], keep=2) == [
        "d3",
        "d2",
        "d1",
    ]


def test_remote_install_command_uses_sudo_install_when_owner_is_set() -> None:
    config = publish_dev.PublishConfig(
        ssh_host="cdn",
        remote_dir="/srv/files/cdn/arknights-client/dev",
        base_url="https://cdn.example.com/arknights-client/dev",
        remote_owner="filebrowser:filebrowser",
    )
    command = publish_dev.remote_install_command(
        config=config,
        staging_dir="/tmp/stage",
        target_dir="/srv/files/cdn/arknights-client/dev/test",
        filenames=("app.dmg", "app.dmg.sha256"),
    )
    assert "sudo install -o filebrowser -g filebrowser -m 0644" in command
    assert (
        "sudo chown filebrowser:filebrowser /srv/files/cdn/arknights-client" in command
    )
    assert "rm -rf /tmp/stage" in command

    df_cmd = publish_dev.remote_df_command(config)
    assert df_cmd.startswith("sudo sh -c ")
    assert "df -Pm" in df_cmd

    list_cmd = publish_dev.remote_list_command(config)
    assert list_cmd.startswith("sudo sh -c ")
    assert "ls -1t" in list_cmd


def test_verify_published_url_checks_status_and_content_length() -> None:
    ok_transport = httpx.MockTransport(
        lambda request: httpx.Response(200, headers={"content-length": "1234"})
    )
    publish_dev.verify_published_url(
        "https://cdn.example.com/dev/test.dmg",
        1234,
        transport=ok_transport,
    )

    mismatch_transport = httpx.MockTransport(
        lambda request: httpx.Response(200, headers={"content-length": "999"})
    )
    with pytest.raises(RuntimeError, match="size mismatch"):
        publish_dev.verify_published_url(
            "https://cdn.example.com/dev/test.dmg",
            1234,
            transport=mismatch_transport,
        )


def test_publish_removes_the_staged_upload_when_the_upload_fails(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    dmg = tmp_path / "Arknights.Client.Dev-1.1.0-dev.abc.dmg"
    dmg.write_bytes(b"dmg")
    config = publish_dev.PublishConfig(
        ssh_host="cdn",
        remote_dir="/srv/cdn/dev",
        base_url="https://cdn.example.com/dev",
    )
    commands: list[list[str]] = []

    def fake_run(
        command: list[str], *, capture: bool = False
    ) -> subprocess.CompletedProcess[str]:
        commands.append(command)
        if command[0] == "scp":
            raise ScriptError("upload failed")
        df = "Filesystem MB Used Available Capacity Mounted\n/dev/sda1 9 1 90000 1% /\n"
        return subprocess.CompletedProcess(command, 0, stdout=df)

    monkeypatch.setattr(publish_dev, "require_commands", lambda _: None)
    monkeypatch.setattr(publish_dev, "load_publish_config", lambda: config)
    monkeypatch.setattr(publish_dev.secrets, "token_hex", lambda _: "c0ffee")
    monkeypatch.setattr(publish_dev, "run", fake_run)

    with pytest.raises(ScriptError, match="upload failed"):
        publish_dev.cmd_publish(dmg=dmg, skip_verify=True)

    assert commands[-1] == [
        "ssh",
        "cdn",
        "rm -rf /tmp/arknights-dev-upload.c0ffee",
    ]
