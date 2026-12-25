<div align="center">

<img src="Resources/AppIcon.png" width="112" height="112" alt="Arknights Client app icon" />

# Arknights Client

**Play Arknights PC on Apple Silicon Macs.** This free, unofficial launcher downloads the publisher's Windows game and runs it on your Mac. You do not need Windows or CrossOver.

[![Release](https://img.shields.io/github/v/release/LuMiSxh/Arknights-MacOS-Client?style=flat-square&labelColor=1f1f2a&color=475dcc)](https://github.com/LuMiSxh/Arknights-MacOS-Client/releases)
[![macOS 15+](https://img.shields.io/badge/macOS-15%2B-475dcc?style=flat-square&labelColor=1f1f2a)](https://lumisxh.github.io/Arknights-MacOS-Client/help/runtime/)
[![Apple Silicon](https://img.shields.io/badge/Apple%20Silicon-required-475dcc?style=flat-square&labelColor=1f1f2a)](https://lumisxh.github.io/Arknights-MacOS-Client/installation/#requirements)
[![MPL-2.0 license](https://img.shields.io/badge/license-MPL--2.0-475dcc?style=flat-square&labelColor=1f1f2a)](LICENSE)

<img src="Resources/github/landing-page.webp" width="3232" height="1790" alt="Arknights Client ready to launch the official PC client on macOS, showing commissioned artwork of Amiya and Perlica" />

**[Download](https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/latest)** · [Website](https://lumisxh.github.io/Arknights-MacOS-Client/) · [Installation](https://lumisxh.github.io/Arknights-MacOS-Client/installation/) · [Troubleshooting](https://lumisxh.github.io/Arknights-MacOS-Client/help/troubleshooting/) · [Changelog](https://lumisxh.github.io/Arknights-MacOS-Client/changelog/)

</div>

## Get started

1. Check the [requirements](https://lumisxh.github.io/Arknights-MacOS-Client/installation/#requirements). You need an Apple silicon Mac with macOS 15 or later and free space for the game.
2. Download **Arknights.Client.dmg** from the [latest release](https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/latest). Drag the app to **Applications**.
3. Open the app. Releases are not notarized, so macOS can block it. The [installation guide](https://lumisxh.github.io/Arknights-MacOS-Client/installation/#if-macos-blocks-the-app) shows how to allow it.
4. Choose your server. The setup assistant downloads the official game files.

You can play the Global, Japan, Korea, Taiwan, China, and China (Bilibili) servers.

> [!NOTE]
> Arknights Client is an unofficial community project. It is not affiliated with Gryphline, Hypergryph, Yostar, or Bilibili. Release builds include no game files or downloaded artwork.
>
> This project uses AI coding assistants. Read [AI assistance](https://lumisxh.github.io/Arknights-MacOS-Client/ai-assistance/).

## Features

- Install, resume, update, repair, and remove the PC game for each server. Each server keeps its own game files.
- Windowed, borderless, or fullscreen play, with Retina, MetalFX, or Standard rendering.
- Official sign-in for each server.
- A setup assistant that downloads the game in the background.
- Custom artwork, a preset gallery, dynamic theme colors, and custom launcher and game icons.
- A Dock menu, optional game-version, server-time, and daily-reset indicators, and optional YouTube background music.
- Screenshots, Discord presence, and a daily reset reminder.
- Separate launcher and game update checks, cache clearing, and logs.

## Support

The publisher of your server handles account, payment, and in-game problems. See the [Help section](https://lumisxh.github.io/Arknights-MacOS-Client/help/) and [publisher support contacts](https://lumisxh.github.io/Arknights-MacOS-Client/help/ak/#publisher-support-routing).

## Development

You need Swift 6.4, the matching Xcode command-line tools, [`just`](https://github.com/casey/just), and [`uv`](https://docs.astral.sh/uv/).

```sh
git clone https://github.com/LuMiSxh/Arknights-MacOS-Client.git
cd Arknights-MacOS-Client
just check
```

| Command            | Purpose                                                     |
| ------------------ | ----------------------------------------------------------- |
| `just check`       | Run source checks and network-denied Python and Swift tests |
| `just integration` | Run the network-denied onboarding-to-download workflow      |
| `just ci`          | Run deterministic tests and build the release configuration |
| `just app run`     | Build the app and open it                                   |
| `just web`         | Start the local documentation website                       |

Run `just --list` for all commands. [`runtime.json`](scripts/config/runtime.json) pins the tested runtime for each architecture. Contributor documentation is in [`docs/development/`](docs/development/README.md) and [`docs/legal/`](docs/legal/README.md).

## License

Arknights Client is licensed under the [Mozilla Public License 2.0](LICENSE).

Copyright © 2026 LuMiSxh. Arknights and its artwork belong to their respective owners.
