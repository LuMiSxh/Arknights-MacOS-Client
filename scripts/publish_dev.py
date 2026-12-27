#!/usr/bin/env -S uv run --locked --no-dev --group packaging
# SPDX-License-Identifier: MPL-2.0

"""Build, upload, verify, and prune development DMGs on a static HTTPS CDN over SSH."""

from __future__ import annotations

import hashlib
import os
import re
import secrets
import shlex
import tempfile
import tomllib
from collections.abc import Mapping
from pathlib import Path, PurePosixPath
from typing import Annotated

import httpx
import typer
from build_dmg import build_dmg
from lib.common import (
    PROJECT_DIR,
    ScriptError,
    fail,
    require_commands,
    require_file,
    run,
    run_main,
)
from lib.console import info, make_app, stdout, success, warning
from pydantic import BaseModel, ConfigDict, Field, ValidationError, field_validator

LOCAL_CONFIG = Path("scripts/config/dev-publish.toml")
EXAMPLE_CONFIG = Path("scripts/config/dev-publish.example.toml")
SAFE_SLUG_PATTERN = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$")
OWNER_PATTERN = re.compile(r"^[a-z_][a-z0-9_-]*:[a-z_][a-z0-9_-]*$")
DEFAULT_MIN_FREE_MB = 2048


class PublishConfig(BaseModel):
    """Target host and HTTPS prefix for development build uploads."""

    model_config = ConfigDict(frozen=True, extra="forbid")

    ssh_host: str = Field(min_length=1)
    remote_dir: str = Field(min_length=2)
    base_url: str = Field(min_length=9)
    remote_owner: str | None = None
    min_free_mb: int = Field(default=DEFAULT_MIN_FREE_MB, ge=128)

    @field_validator("remote_dir")
    @classmethod
    def _validate_remote_dir(cls, value: str) -> str:
        normalized = value.rstrip("/")
        path = PurePosixPath(normalized)
        if not path.is_absolute() or ".." in path.parts or len(path.parts) < 2:
            raise ValueError("remote_dir must be a safe absolute POSIX path")
        return normalized

    @field_validator("base_url")
    @classmethod
    def _validate_base_url(cls, value: str) -> str:
        normalized = value.rstrip("/")
        if not normalized.startswith("https://"):
            raise ValueError("base_url must start with https://")
        return normalized

    @field_validator("remote_owner")
    @classmethod
    def _validate_owner(cls, value: str | None) -> str | None:
        if value is None or not value.strip():
            return None
        trimmed = value.strip()
        if OWNER_PATTERN.fullmatch(trimmed) is None:
            raise ValueError("remote_owner must be formatted as user:group")
        return trimmed


def _describe_errors(error: ValidationError) -> str:
    """Name each invalid key and its reason. The values hold server details, so they stay out."""
    return "; ".join(
        f"{'.'.join(str(part) for part in item['loc'])}: {item['msg']}"
        for item in error.errors(include_input=False)
    )


def load_publish_config(
    project: Path = PROJECT_DIR,
    env: Mapping[str, str] | None = None,
) -> PublishConfig:
    """Load publish settings from `scripts/config/dev-publish.toml` overlaid with `DEV_CDN_*` env vars."""
    environment = os.environ if env is None else env
    raw: dict[str, object] = {}
    config_path = project / LOCAL_CONFIG
    if config_path.is_file():
        try:
            loaded = tomllib.loads(config_path.read_text(encoding="utf-8"))
        except (OSError, tomllib.TOMLDecodeError) as error:
            fail(f"could not parse {LOCAL_CONFIG}: {error}")
        if not isinstance(loaded, dict):
            fail(f"{LOCAL_CONFIG} must contain a TOML table")
        raw.update(loaded)

    env_overrides: dict[str, object] = {
        "ssh_host": environment.get("DEV_CDN_SSH_HOST"),
        "remote_dir": environment.get("DEV_CDN_REMOTE_DIR"),
        "base_url": environment.get("DEV_CDN_BASE_URL"),
        "remote_owner": environment.get("DEV_CDN_REMOTE_OWNER"),
    }
    if min_free := environment.get("DEV_CDN_MIN_FREE_MB"):
        try:
            env_overrides["min_free_mb"] = int(min_free)
        except ValueError:
            fail("DEV_CDN_MIN_FREE_MB must be an integer")

    raw.update(
        {
            key: value
            for key, value in env_overrides.items()
            if value is not None and value != ""
        }
    )

    if not raw:
        fail(
            f"no publish configuration found; copy {EXAMPLE_CONFIG} to "
            f"{LOCAL_CONFIG} or set DEV_CDN_SSH_HOST, DEV_CDN_REMOTE_DIR, and DEV_CDN_BASE_URL"
        )
    try:
        return PublishConfig.model_validate(raw)
    except ValidationError as error:
        fail(f"invalid publish configuration: {_describe_errors(error)}")


def sha256_file(path: Path) -> str:
    """Compute the lowercase hexadecimal SHA-256 digest of `path`."""
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def build_subpath(
    dmg_path: Path,
    *,
    label: str | None = None,
    unlisted: bool = False,
    random_suffix: str | None = None,
) -> str:
    """Return the safe subdirectory name under `remote_dir` for one upload."""
    if label is not None:
        if SAFE_SLUG_PATTERN.fullmatch(label) is None:
            fail(
                "label must start with an alphanumeric character and use only letters, "
                "numbers, dots, dashes, or underscores"
            )
        base = label
    else:
        stem = dmg_path.stem
        match = re.search(r"(\d+\.\d+\.\d+-dev(?:\.[0-9a-f]+)?)$", stem)
        base = match.group(1) if match else re.sub(r"[^A-Za-z0-9._-]+", "-", stem)
    if unlisted:
        suffix = random_suffix or secrets.token_hex(5)
        return f"{base}-{suffix}"
    return base


def parse_df_available_mb(df_output: str) -> int:
    """Parse available megabytes from `df -Pm` output."""
    lines = [line.strip() for line in df_output.splitlines() if line.strip()]
    if len(lines) < 2:
        fail(f"unexpected df output: {df_output!r}")
    columns = lines[-1].split()
    if len(columns) < 4:
        fail(f"unexpected df row: {lines[-1]!r}")
    try:
        return int(columns[3])
    except ValueError:
        fail(f"could not parse available MB from df row: {lines[-1]!r}")


def remote_df_command(config: PublishConfig) -> str:
    """Build a remote command that runs `df -Pm` on the nearest existing directory."""
    inner = (
        f"d={shlex.quote(config.remote_dir)}; "
        'while [ ! -e "$d" ] && [ "$d" != "/" ]; do d=$(dirname "$d"); done; '
        'df -Pm "$d"'
    )
    if config.remote_owner:
        return f"sudo sh -c {shlex.quote(inner)}"
    return inner


def remote_list_command(config: PublishConfig) -> str:
    """Build a remote command that lists uploaded build folders newest-first."""
    quoted = shlex.quote(config.remote_dir)
    inner = f"if [ -d {quoted} ]; then ls -1t {quoted}; fi"
    if config.remote_owner:
        return f"sudo sh -c {shlex.quote(inner)}"
    return inner


def remote_install_command(
    *,
    config: PublishConfig,
    staging_dir: str,
    target_dir: str,
    filenames: tuple[str, ...],
) -> str:
    """Build the remote shell command that atomically installs uploaded files with proper ownership."""
    prefix = "sudo " if config.remote_owner else ""
    parts = [
        "set -euo pipefail",
        f"{prefix}mkdir -p {shlex.quote(target_dir)}",
    ]
    if config.remote_owner:
        owner = shlex.quote(config.remote_owner)
        parent_dir = str(PurePosixPath(config.remote_dir).parent)
        dirs = " ".join(
            shlex.quote(path)
            for path in (parent_dir, config.remote_dir, target_dir)
            if path != "/"
        )
        parts.append(f"sudo chown {owner} {dirs}")
        parts.append(f"sudo chmod 0755 {dirs}")
    for filename in filenames:
        staged = shlex.quote(f"{staging_dir}/{filename}")
        dest = shlex.quote(f"{target_dir}/{filename}")
        if config.remote_owner:
            user, group = config.remote_owner.split(":", maxsplit=1)
            parts.append(
                f"sudo install -o {shlex.quote(user)} -g {shlex.quote(group)} -m 0644 {staged} {dest}"
            )
        else:
            parts.append(f"install -m 0644 {staged} {dest}")
    parts.append(f"rm -rf {shlex.quote(staging_dir)}")
    return " && ".join(parts)


def verify_published_url(
    url: str,
    expected_bytes: int,
    *,
    transport: httpx.BaseTransport | None = None,
) -> None:
    """Confirm the uploaded file is reachable over HTTPS with the expected size."""
    with httpx.Client(
        transport=transport, follow_redirects=True, timeout=30.0
    ) as client:
        response = client.head(url)
    if response.status_code != 200:
        fail(
            f"CDN verification failed: HEAD {url} returned HTTP {response.status_code}"
        )
    content_length = response.headers.get("content-length")
    if content_length is not None and int(content_length) != expected_bytes:
        fail(
            f"CDN verification size mismatch: expected {expected_bytes} bytes, "
            f"got {content_length}"
        )


def select_prune_targets(entries: list[str], keep: int) -> list[str]:
    """Given entries sorted newest-first, return the older entries to remove."""
    if keep < 0:
        fail("--keep must be zero or positive")
    return entries[keep:]


app = make_app(__doc__, no_args_is_help=True)


@app.command("publish")
def cmd_publish(
    dmg: Annotated[
        Path | None,
        typer.Option(
            "--dmg", help="Existing dev DMG to upload; builds one when omitted."
        ),
    ] = None,
    label: Annotated[
        str | None,
        typer.Option(
            "--label", help="Subdirectory label under remote_dir (e.g. zh-hans-rc1)."
        ),
    ] = None,
    unlisted: Annotated[
        bool,
        typer.Option(
            "--unlisted", help="Append a random token to the upload directory."
        ),
    ] = False,
    skip_verify: Annotated[
        bool,
        typer.Option(
            "--skip-verify", help="Skip the post-upload HTTPS HEAD verification."
        ),
    ] = False,
) -> None:
    """Build (when needed), upload, and verify a development DMG on the CDN host."""
    require_commands(("ssh", "scp"))
    config = load_publish_config()
    dmg_path = require_file(dmg) if dmg is not None else build_dmg(profile="dev")

    file_size = dmg_path.stat().st_size
    digest = sha256_file(dmg_path)
    subpath = build_subpath(dmg_path, label=label, unlisted=unlisted)
    target_dir = f"{config.remote_dir}/{subpath}"

    info(f"Checking free disk space on {config.ssh_host}")
    df_result = run(
        ["ssh", config.ssh_host, remote_df_command(config)],
        capture=True,
    )
    available_mb = parse_df_available_mb(df_result.stdout)
    if available_mb < config.min_free_mb:
        fail(
            f"{config.ssh_host} only has {available_mb} MB free under {config.remote_dir} "
            f"(minimum {config.min_free_mb} MB); run `just dev prune --apply` first"
        )

    staging_dir = f"/tmp/arknights-dev-upload.{secrets.token_hex(6)}"
    sidecar_name = f"{dmg_path.name}.sha256"
    with tempfile.TemporaryDirectory(prefix="dev-publish-") as temp:
        sidecar = Path(temp) / sidecar_name
        sidecar.write_text(f"{digest}  {dmg_path.name}\n", encoding="utf-8")

        info(
            f"Uploading {dmg_path.name} ({file_size / (1024 * 1024):.1f} MiB) to {config.ssh_host}"
        )
        run(
            ["ssh", config.ssh_host, f"mkdir -p {shlex.quote(staging_dir)}"],
            capture=True,
        )
        try:
            run(
                [
                    "scp",
                    "-q",
                    str(dmg_path),
                    str(sidecar),
                    f"{config.ssh_host}:{staging_dir}/",
                ]
            )
            install_cmd = remote_install_command(
                config=config,
                staging_dir=staging_dir,
                target_dir=target_dir,
                filenames=(dmg_path.name, sidecar_name),
            )
            run(["ssh", config.ssh_host, install_cmd], capture=True)
        finally:
            # A failed cleanup must not replace the upload error or fail a finished publish.
            try:
                run(
                    ["ssh", config.ssh_host, f"rm -rf {shlex.quote(staging_dir)}"],
                    capture=True,
                )
            except ScriptError as error:
                warning(f"could not remove {staging_dir}: {error}")

    download_url = f"{config.base_url}/{subpath}/{dmg_path.name}"
    if not skip_verify:
        info(f"Verifying {download_url}")
        verify_published_url(download_url, file_size)

    success(f"Published {download_url}")
    stdout.print()
    stdout.print(f"[bold]URL:[/bold]    {download_url}")
    stdout.print(f"[bold]SHA256:[/bold] {digest}")
    stdout.print()
    stdout.print("[dim]Tester install note:[/dim]")
    stdout.print(
        f"Download: {download_url}\n"
        f"SHA-256:  {digest}\n"
        "Drag 'Arknights Client Dev.app' to Applications and open it.\n"
        "macOS blocks the first start. "
        "Choose System Settings → Privacy & Security → Open Anyway.\n"
        "It keeps its own settings and data. If you import your installed games, "
        "both apps use the same game files."
    )


@app.command("list")
def cmd_list() -> None:
    """List uploaded development build folders on the CDN host (newest first)."""
    require_commands(("ssh",))
    config = load_publish_config()
    result = run(["ssh", config.ssh_host, remote_list_command(config)], capture=True)
    entries = [line.strip() for line in result.stdout.splitlines() if line.strip()]
    if not entries:
        info("No development builds uploaded yet.")
        return
    for entry in entries:
        stdout.print(f"{entry}  ({config.base_url}/{entry}/)")


@app.command("prune")
def cmd_prune(
    keep: Annotated[
        int,
        typer.Option("--keep", help="Number of newest build folders to keep."),
    ] = 5,
    apply: Annotated[
        bool,
        typer.Option("--apply", help="Delete older folders (dry run when omitted)."),
    ] = False,
) -> None:
    """Remove older development build folders from the CDN host."""
    require_commands(("ssh",))
    config = load_publish_config()
    result = run(["ssh", config.ssh_host, remote_list_command(config)], capture=True)
    entries = [line.strip() for line in result.stdout.splitlines() if line.strip()]
    targets = select_prune_targets(entries, keep)
    if not targets:
        info(f"Nothing to prune ({len(entries)} build folders, keeping {keep}).")
        return

    prefix = "sudo " if config.remote_owner else ""
    for entry in targets:
        if SAFE_SLUG_PATTERN.fullmatch(entry) is None:
            warning(f"Skipping unexpected remote entry: {entry}")
            continue
        remote_target = f"{config.remote_dir}/{entry}"
        if apply:
            run(
                [
                    "ssh",
                    config.ssh_host,
                    f"{prefix}rm -rf {shlex.quote(remote_target)}",
                ],
                capture=True,
            )
            info(f"Removed {remote_target}")
        else:
            info(f"[dry-run] Would remove {remote_target}")
    if not apply:
        warning("Dry run only; pass --apply to delete the folders listed above.")
    else:
        success(f"Pruned {len(targets)} old development build folder(s).")


if __name__ == "__main__":
    run_main(app)
