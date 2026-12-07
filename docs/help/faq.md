---
title: Frequently asked questions
description: Answers about the project, servers, updates, and privacy
order: 10
---

# Frequently asked questions

## Is this an official launcher?

No. It is a community project. It is not affiliated with Yostar, Gryphline, Hypergryph, or Bilibili. It downloads the official game from your publisher. Publishers can treat third-party launchers as they choose.

## Does the download include the game?

No. The DMG contains only the launcher and an Applications shortcut. The launcher downloads the runtime and the game after you choose a server.

## Which servers can I play?

You can play these servers: Global, Japan, Korea, Taiwan, China, and China (Bilibili). Each server has separate files and versions. Servers install side by side.

## Do I need an internet connection?

Yes. The game has no offline mode.

## Does the launcher update the game on its own?

No. It downloads only when you choose **Update**. Launcher updates work the same way. They never change game files.

## Which update channel should I choose?

Choose **Stable** unless you want to test new builds. Stable offers tested launcher releases.

**Canary** also offers release candidates and early builds. They can have bugs. Choose **Canary** in **Settings → Updates**.

Switching to **Stable** never downgrades the launcher. You keep your current version until a newer Stable release is available.

## What is the difference between update, resume, verify, and repair?

- **Update** downloads only changed files.
- **Resume** continues an interrupted download.
- **Verify Files** checks every file against the manifest and changes nothing. It shows **All files are intact.** or the number of damaged or missing files, and offers **Repair**.
- **Repair** checks every file and downloads missing or damaged files again.

Find **Verify Files** and **Repair** in **Settings → Installation**. They are unavailable while the game or another installation task runs.

## Does the launcher change the game files?

Yes. It adds compatibility files for Wine. It restores the originals before every update or repair. Do not replace the compatibility files.

## Why does macOS ask for Local Network access?

The game needs it to connect through Wine.

## Can I quit the launcher while playing?

No. Quitting the launcher quits the game. Closing its window does not.

## Why does the Bilibili login return to the start?

On the first start of a new game environment (Wine prefix), the security check of China (Bilibili) can close. The login then shows its first page again.

1. Quit the game.
2. Start it again and sign in.
3. If the security check still closes, quit the game and choose **Repair**.
4. If it still fails, [report the problem](README.md#report-a-problem).

## Why do notices still appear with announcements turned off?

The setting covers only project announcements. Publisher notices come from the game.

## Does “Report a Problem…” upload my logs?

No. It opens a public GitHub issue with basic error and Mac details. Logs are not included. You can review the details before sending.

See [Report a problem](README.md#report-a-problem).

## Is Game Mode required?

No. It is optional and off by default. It needs the full Xcode app. Without Xcode, the setting is greyed out.

## Who helps with accounts and payments?

Contact your publisher.

See [Publisher support routing](ak/README.md#publisher-support-routing).

## How do I change the game volume in a per-app volume tool?

It depends on the runtime. With **ARM64**, tools such as FineTune and SoundSource list the game as its own **Arknights** entry. Change the game volume there.

With **x86_64**, these tools list the game under **Arknights Client**, not **Arknights**. That runtime gives the game no app bundle of its own, so the tools assign its audio to the launcher. Use the **Arknights Client** entry for the game volume. That entry also contains the launcher music.

To change launcher music settings, use **Settings → Integration**.
