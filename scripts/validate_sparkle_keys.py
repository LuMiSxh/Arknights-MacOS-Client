#!/usr/bin/env -S uv run --locked --no-dev
# SPDX-License-Identifier: MPL-2.0

"""Check the Sparkle signing key against the app and verify the signed release files."""

import base64
import binascii
import hmac
import os
import plistlib
import subprocess
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import Annotated
from urllib.parse import unquote, urlparse

import appcast as sparkle_appcast
import typer
from appcast import verify
from lib.common import fail, run_main
from lib.console import make_app, success
from lib.project_config import MINIMUM_MIGRATABLE_BUILD

KEY_BYTES = 32
PKCS8_ED25519_PREFIX = bytes.fromhex("302e020100300506032b657004220420")
SPKI_ED25519_PREFIX = bytes.fromhex("302a300506032b6570032100")
OPENSSL_GUIDANCE = (
    "deriving the Sparkle public key needs OpenSSL 3 or newer; on macOS run "
    "`brew install openssl@3` and put its bin directory first in PATH"
)


def decode_key(value: str, label: str) -> bytes:
    try:
        key = base64.b64decode(value, validate=True)
    except (ValueError, binascii.Error) as error:
        fail(f"{label} must be valid base64: {error}")
    if len(key) != KEY_BYTES:
        fail(f"{label} must decode to exactly {KEY_BYTES} bytes")
    return key


def derive_public_key(seed: bytes, openssl: str = "openssl") -> bytes:
    """Derive the Ed25519 public key from Sparkle's 32-byte seed."""
    try:
        result = subprocess.run(
            [openssl, "pkey", "-inform", "DER", "-pubout", "-outform", "DER"],
            input=PKCS8_ED25519_PREFIX + seed,
            capture_output=True,
            check=True,
        )
    except OSError, subprocess.CalledProcessError:
        fail(OPENSSL_GUIDANCE)
    if not result.stdout.startswith(SPKI_ED25519_PREFIX):
        fail("OpenSSL returned an unexpected Ed25519 public-key format")
    return result.stdout.removeprefix(SPKI_ED25519_PREFIX)


def validate_keys(public_key: str, private_key: str, openssl: str = "openssl") -> None:
    expected = decode_key(public_key, "SUPublicEDKey")
    seed = decode_key(private_key, "SPARKLE_ED25519_PRIVATE_KEY")
    if not hmac.compare_digest(expected, derive_public_key(seed, openssl)):
        fail("Sparkle public and private keys do not match")


def public_key_from_plist(path: Path) -> str:
    try:
        with path.open("rb") as file:
            public_key = plistlib.load(file).get("SUPublicEDKey")
    except (OSError, plistlib.InvalidFileException) as error:
        fail(f"could not read Sparkle application Info.plist: {error}")
    if not isinstance(public_key, str) or not public_key:
        fail("SUPublicEDKey is missing from the application Info.plist")
    return public_key


def item_enclosures(item: ET.Element) -> list[tuple[str, str]]:
    """Return `(file name, edSignature)` for every enclosure of an item, deltas included."""
    return [
        (
            Path(unquote(urlparse(enclosure.get("url", "")).path)).name,
            enclosure.get(sparkle_appcast.ED_SIGNATURE_ATTRIBUTE, ""),
        )
        for enclosure in item.iter("enclosure")
    ]


def verify_release(
    sign_update: Path,
    private_key: str,
    appcast: Path,
    update_file: Path,
    delta_directory: Path,
    build: int,
) -> None:
    """Verify the feed, then each enclosure of item `build` against the file it names."""
    verify(sign_update, private_key, appcast)
    root = sparkle_appcast.parse(appcast.read_bytes(), "release")
    enclosures = item_enclosures(sparkle_appcast.new_item(root, build))
    if not any(name == update_file.name for name, _ in enclosures):
        fail(f"Sparkle appcast has no enclosure for {update_file.name!r}")
    for name, signature in enclosures:
        path = update_file if name == update_file.name else delta_directory / name
        if not signature or not path.is_file():
            fail(f"Sparkle appcast enclosure {name!r} is unsigned or has no file")
        verify(sign_update, private_key, path, signature)


app = make_app(__doc__)


@app.command()
def main(
    plist: Annotated[Path, typer.Option("--plist")],
    sign_update: Annotated[
        Path | None, typer.Option("--sign-update", help="Sparkle sign_update path.")
    ] = None,
    appcast: Annotated[Path | None, typer.Option("--appcast")] = None,
    update_file: Annotated[Path | None, typer.Option("--update-file")] = None,
    delta_directory: Annotated[Path | None, typer.Option("--delta-directory")] = None,
    build: Annotated[
        int | None, typer.Option("--build", help="CFBundleVersion of the new release.")
    ] = None,
) -> None:
    private_key = os.environ.get("SPARKLE_ED25519_PRIVATE_KEY", "")
    if not private_key:
        fail("SPARKLE_ED25519_PRIVATE_KEY is required")
    validate_keys(public_key_from_plist(plist), private_key)
    if appcast:
        if not (sign_update and update_file and delta_directory and build is not None):
            fail(
                "--appcast needs --sign-update, --update-file, --delta-directory, and --build"
            )
        sparkle_appcast.validate_appcast_gate(appcast, build, MINIMUM_MIGRATABLE_BUILD)
        verify_release(
            sign_update, private_key, appcast, update_file, delta_directory, build
        )
    success("Sparkle signing key and release signatures validated")


if __name__ == "__main__":
    run_main(app)
