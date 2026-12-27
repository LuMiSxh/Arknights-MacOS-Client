---
title: Installation
description: "Install Arknights Client on Mac: requirements, allowing the launcher in macOS, and setting up the official Arknights PC client on Apple silicon."
order: 10
---

# Installation

Install the launcher, allow it in macOS, and set up the game. The launcher downloads the official PC game from its publisher and contains no game files.

## Install the launcher

1. Download `Arknights.Client.dmg` from [GitHub Releases](https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/latest).
2. Open the DMG and drag **Arknights Client** to **Applications**.
3. Open **Arknights Client**. If macOS blocks it, follow [If macOS blocks the app](#if-macos-blocks-the-app).
4. Follow the setup assistant. See [Install and set up Arknights](help/ak/installation.md).
5. Choose **Play** and sign in.

## Requirements

- An Apple silicon Mac: an M-series Mac or the MacBook Neo (A18 Pro).
- macOS 15 or later. The runtime that your macOS version allows is listed in [Game runtime](help/runtime.md#macos-support).
- Rosetta 2 for the **x86_64** runtime. The **ARM64 (Apple Silicon)** runtime needs macOS 26.5 or later and no Rosetta 2.
- An account for your server.
- An internet connection and about 30 GB of free space for the game. Updates need extra space.

The MacBook Neo has 8 GB of memory and no fan. Close other apps before you play.

## If macOS blocks the app

macOS can block the app because the releases are not notarized (checked) by Apple. Continue only if the app came from the official release.

1. Open **Arknights Client** once. macOS shows an alert.
2. Open **System Settings → Privacy & Security**.
3. Scroll down and choose **Open Anyway**.
4. Choose **Open** to confirm.

See [Apple's steps](https://support.apple.com/en-au/102445). Never override an alert that says the app is damaged or will damage your computer.

## Update the launcher

When an update is available, the main window shows **Install Update**.

1. Choose **Install Update**.
2. Wait while the launcher restarts.

To change automatic checks, turn **Launcher updates** on or off in **Settings → Updates → Automatic checks**.

If the launcher needs a newer runtime, Home shows **Runtime update required**. Choose **Update Runtime**.

<details>
<summary>Servers and language</summary>

The launcher supports every official server. See [the server list](help/ak/installation.md#set-up-the-game).

The launcher uses the language of your Mac if a translation exists. Otherwise, it uses English. To choose a language yourself, see [Change the launcher language](help/general.md#change-the-launcher-language).

Players also know the game by these names:

- アークナイツ Mac PC版
- 明日方舟 Mac
- 명일방주 Mac

</details>
