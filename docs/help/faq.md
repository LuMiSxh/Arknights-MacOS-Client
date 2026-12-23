---
title: Frequently asked questions
description: "Arknights Client FAQ for Mac: cost, CrossOver and Windows, PlayCover and emulator comparison, servers, updates, privacy, and game files."
order: 10
---

# Frequently asked questions

## Is this an official launcher?

No. It is a community project and has no affiliation with Yostar, Gryphline, Hypergryph, or Bilibili. It downloads the official game from your publisher. Publishers can treat third-party launchers as they choose.

## Does the download include the game?

No. The DMG contains only the launcher. After you choose a server, the launcher downloads the runtime and the game.

## Which servers can I play?

Global, Japan, Korea, Taiwan, China, and China (Bilibili). Each server has its own files and versions. Servers install side by side.

## Do I need CrossOver, Parallels, or Windows?

No. The launcher downloads its own runtime and runs the official PC game on Apple silicon Macs. You need no CrossOver license, Parallels, virtual machine, or Windows installation. See [Installation](../installation.md) for requirements and [Game runtime](runtime.md) for the runtime your macOS version uses.

## How does this compare with PlayCover or Android emulators?

This launcher runs the official Arknights PC build through its own runtime, not the mobile build or an Android emulator. The PC build is 30 GB and has sharper assets, native mouse and keyboard input, custom window sizes, and MetalFX rendering. PlayCover runs the iOS build natively, so it measured lower CPU and GPU use; the PC build costs more CPU, GPU, memory, and disk. See [Play Arknights on Mac](ak/arknights-on-mac.md) and [Performance](../performance.md) for the benchmarks.

## Do I need an internet connection?

Yes. The game has no offline mode.

## Does the launcher update the game on its own?

No. It checks for game updates, but it downloads only when you choose **Update**. Launcher updates never change game files.

## Which update channel should I choose?

Choose **Stable** unless you want to test new builds. **Canary** also offers release candidates and early builds, which can have bugs. Change the channel in **Settings → Updates**. Switching to **Stable** never downgrades the launcher.

## What is the difference between update, resume, verify, and repair?

- **Update** downloads only changed files.
- **Resume** continues an interrupted download.
- **Verify Files** checks every file and changes nothing. It shows **All files are intact.** or the number of damaged or missing files, and offers **Repair**.
- **Repair** downloads missing or damaged files again.

Find **Verify Files** and **Repair** in **Settings → Installation**. They are unavailable while the game or another installation task runs.

## Does the launcher change the game files?

Yes. It adds compatibility files for the runtime. It restores the originals before every update or repair.

## Can I quit the launcher while I play?

No. Quitting the launcher quits the game. While the game runs, the launcher asks you to confirm with **Quit** or **Cancel**. Logging out or shutting down the Mac never asks. If you close the launcher window while you play, its controls move to the macOS menu bar. To hide the launcher automatically, see [Startup and window behavior](general.md).

## Why do notices appear with announcements turned off?

**Announcements** in **Settings → Updates** covers only project announcements. Publisher notices come from the game.

## How do I change the game volume in a per-app volume tool?

Tools such as FineTune and SoundSource list the game by runtime:

- With the **ARM64 (Apple Silicon)** runtime, the game has its own **Arknights** entry.
- With the **x86_64** runtime, the game appears under **Arknights Client**. That entry also holds the launcher music. To change the music, use **Settings → General → Music**.
