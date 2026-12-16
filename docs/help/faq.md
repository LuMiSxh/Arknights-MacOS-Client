---
title: Frequently asked questions
description: Answers about the project, servers, updates, and privacy
order: 10
---

# Frequently asked questions

## Is this an official launcher?

No. It is a community project, not affiliated with Yostar, Gryphline, Hypergryph, or Bilibili. It downloads the official game from your publisher. Publishers can treat third-party launchers as they choose.

## Does the download include the game?

No. The DMG contains only the launcher. The launcher downloads the runtime and the game after you choose a server.

## Which servers can I play?

Global, Japan, Korea, Taiwan, China, and China (Bilibili). Each server has its own files and versions. Servers install side by side.

## Do I need an internet connection?

Yes. The game has no offline mode.

## Does the launcher update the game on its own?

No. It downloads only when you choose **Update**. Launcher updates never change game files.

## Which update channel should I choose?

Choose **Stable** unless you want to test new builds. **Canary** also offers release candidates and early builds, which can have bugs. Change the channel in **Settings → Updates**.

Switching to **Stable** never downgrades the launcher.

## What is the difference between update, resume, verify, and repair?

- **Update** downloads only changed files.
- **Resume** continues an interrupted download.
- **Verify Files** checks every file and changes nothing. It shows **All files are intact.** or the number of damaged or missing files, and offers **Repair**.
- **Repair** downloads missing or damaged files again.

Find **Verify Files** and **Repair** in **Settings → Installation**. They are unavailable while the game or another installation task runs.

## Does the launcher change the game files?

Yes. It adds compatibility files for the runtime. It restores the originals before every update or repair.

## Can I quit the launcher while playing?

Quitting the launcher quits the game. Closing the launcher window while playing moves its controls to the macOS menu bar instead. You can also hide the launcher automatically or skip it on startup in **Settings → General**.

## Why do notices still appear with announcements turned off?

The setting covers only project announcements. Publisher notices come from the game.

## How do I change the game volume in a per-app volume tool?

With the **ARM64** runtime, tools such as FineTune and SoundSource list the game as its own **Arknights** entry.

With the **x86_64** runtime, they list the game under **Arknights Client**. That entry also holds the launcher music. To change the music, use **Settings → Integration**.
