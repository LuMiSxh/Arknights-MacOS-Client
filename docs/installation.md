---
title: Installation
description: Requirements, installing the launcher, and allowing it in macOS
order: 10
---

# Installation

The launcher downloads the official PC game from its publisher. It contains no game files.

## Quick start

1. Download `Arknights.Client.dmg` from [GitHub Releases](https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/latest).
2. Open the DMG. Drag **Arknights Client** to **Applications**.
3. Open **Arknights Client**. If macOS blocks it, follow the [steps below](#if-macos-blocks-the-app).
4. Follow the setup assistant: choose your server, install the game, and pick how it looks. See [Install and set up Arknights](help/ak/installation.md).
5. Choose **Play** and sign in.

Read on for the launcher details.

## Requirements

- An Apple silicon Mac: an M-series Mac, or the MacBook Neo (A18 Pro)
- macOS 15 or later (see [Game runtime](help/runtime.md#macos-support))
- The **x86_64** runtime needs Rosetta 2.
- The **ARM64 (Apple Silicon)** runtime needs macOS 26.5 or later. It does not need Rosetta 2.
- An account for your server
- An internet connection and free space for the game and its updates

> [!NOTE]
> The MacBook Neo has 8 GB of memory and no fan.
> The game lists 8 GB of RAM, so macOS and the game share that memory.
> Close other apps before you play.

## Install the launcher

1. Download `Arknights.Client.dmg` from [GitHub Releases](https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/latest).
2. Open the DMG and drag **Arknights Client** to **Applications**.
3. Open the app.

### If macOS blocks the app

Releases are ad-hoc signed and not notarized. macOS can block the app. Continue only if the app came from the official release.

1. Open **Arknights Client** once. macOS shows an alert.
2. Open **System Settings → Privacy & Security**.
3. Scroll down and choose **Open Anyway**.
4. Confirm with **Open**.

See [Apple’s steps](https://support.apple.com/en-au/102445). Never override an alert that the app is damaged or will damage your computer.

## Set up a game

The setup assistant installs and configures your game. For Arknights, see [Install and set up Arknights](help/ak/installation.md).

## Update the launcher

When a launcher update is available, the main window shows **Install Update**. Choose **Install Update**. The launcher installs the update and restarts.

To change automatic checks:

1. Choose **Settings → Updates**.
2. Turn **Launcher updates** on or off under **Automatic checks**.

If the launcher needs a newer runtime, Home shows **Runtime update required**. Choose **Update Runtime**.

