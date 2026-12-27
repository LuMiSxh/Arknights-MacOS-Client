# SPDX-License-Identifier: MPL-2.0

"""Shared runtime manifest fixtures (runtime contract 5) for the script tests."""

from typing import Any

RELEASES = "https://github.com/LuMiSxh/Arknights-MacOS-Runtime/releases/download"


def source(version: str, repository: str, digit: str) -> dict[str, str]:
    return {"version": version, "repository": repository, "commit": digit * 40}


def runtime_manifest(version: str = "0.8.0") -> dict[str, Any]:
    release = f"{RELEASES}/v{version}"
    dxmt = source("0.80-361-g9839e55", "https://github.com/3Shain/dxmt", "3")
    return {
        "schemaVersion": 5,
        "version": version,
        "lanes": {
            "x86_64": {
                "minimumMacOS": "15.0",
                "archive": {
                    "url": f"{release}/runtime-x86_64.tar.xz",
                    "sha256": "a" * 64,
                    "sizeBytes": 400_000_000,
                },
                "deltas": [],
                "components": {
                    "wine": source(
                        "11.17", "https://github.com/dappermint/winecx", "2"
                    ),
                    "dxmt": dxmt,
                    "moltenvk": source(
                        "1.4.2", "https://github.com/KhronosGroup/MoltenVK", "4"
                    ),
                },
            },
            "arm64": {
                "minimumMacOS": "26.0",
                "archive": {
                    "url": f"{release}/runtime-arm64.tar.xz",
                    "sha256": "b" * 64,
                    "sizeBytes": 380_000_000,
                },
                "deltas": [
                    {
                        "from": "0.7.0",
                        "url": f"{release}/runtime-arm64-from-0.7.0.delta.tar.xz",
                        "sha256": "d" * 64,
                        "sizeBytes": 1_000,
                    }
                ],
                "components": {
                    "wine": source("11.18", "https://gitlab.winehq.org/wine/wine", "6"),
                    "dxmt": dxmt,
                },
            },
        },
    }
