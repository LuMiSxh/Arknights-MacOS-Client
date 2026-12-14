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
4. Follow the setup assistant: choose your server, install the game, and pick how it looks. See [Install and set up Arknights](help/ak/installation.md) or [Install and set up Arknights: Endfield](help/ef/installation.md).
5. Choose **Play** and sign in.

## Requirements

- An Apple silicon Mac: M1 or later, or the MacBook Neo (A18 Pro)
- At least 8 GB of memory
- macOS 15 or later (see [Game runtime](help/runtime.md#macos-support))
- The **x86_64** runtime needs Rosetta 2.
- The **ARM64 (Apple Silicon)** runtime needs macOS 26.5 or later. It does not need Rosetta 2.
- An account for your server
- An internet connection and free space for the game and its updates

> [!NOTE]
> The MacBook Neo has 8 GB of memory and no fan. Close other apps before you play.

## If macOS blocks the app

Releases are ad-hoc signed and not notarized. macOS can block the app. Continue only if the app came from the official release.

1. Open **Arknights Client** once. macOS shows an alert.
2. Open **System Settings → Privacy & Security**.
3. Scroll down and choose **Open Anyway**.
4. Confirm with **Open**.

See [Apple’s steps](https://support.apple.com/en-au/102445). Never override an alert that the app is damaged or will damage your computer.

## Update the launcher

When a launcher update is available, the main window shows **Install Update**. Choose **Install Update**. The launcher installs the update and restarts.

To change automatic checks:

1. Choose **Settings → Updates**.
2. Turn **Launcher updates** on or off under **Automatic checks**.

If the launcher needs a newer runtime, Home shows **Runtime update required**. Choose **Update Runtime**.

