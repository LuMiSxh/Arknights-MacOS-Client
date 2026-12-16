---
title: Screenshots and Discord presence
description: Save pictures of the game window and show your session on Discord
order: 46
---

# Screenshots and Discord presence

Both features are off by default. Turn them on in **Settings → Integration**.

## Screenshots

Save a PNG of the game window with a keyboard shortcut. The picture leaves out the cursor.

### Turn it on

1. Open **Settings → Integration**.
2. Choose **Shortcut**. The default is **⌃⌥S**.
3. Allow Screen Recording when macOS asks.
4. Start the game and press the shortcut.

To use another key, choose **Record Shortcut…** and press the keys. Press **Escape** to cancel.

Each shortcut needs **⌃**, **⌥**, or **⌘**, unless it is an **F1** to **F20** key on its own.

While the game runs, you can also choose **Game → Take Screenshot**, **Take Screenshot** in the Dock menu, or **Take Screenshot** in the menu bar icon menu when the launcher is hidden.

### Where files go

The launcher saves files to **Pictures/Arknights**. Choose **Save to** and then **Choose Folder…** to use another folder.

A file name looks like `Arknights Global 2026-11-02 at 21.14.05.png`. The launcher never replaces a file. It adds ` (2)` to the name when the file exists.

Turn on **Notify when saved** to get a banner with a **Show in Finder** button. If no banner appears, turn on notifications for Arknights Client in macOS.

### How it works

The shortcut works only while the game runs. Other apps keep the key at all other times, and the game does not receive it. The picture shows the game window even when another window covers it.

### Screen Recording is off

macOS needs your permission to capture a window. If permission is off, **Settings → Integration** shows **Screen Recording is off for Arknights Client**. The shortcut stays off.

1. Choose **Open System Settings**.
2. Turn on Arknights Client under **Screen & System Audio Recording**.
3. Quit the launcher and open it again.
4. Choose the shortcut again.

macOS can ask you to confirm Screen Recording again from time to time.

If a screenshot fails, see [GM-SCP](errors/gm-scp.md) and [GM-SCW](errors/gm-scw.md). Screenshots stay on your Mac.

## Discord presence

Turn on **Discord presence** in **Settings → Integration**. While the game runs, your profile shows **Playing Arknights**, your server, for example **Global**, and the session time. The card has a **Website** button.

The launcher sends this data only to the Discord app on your Mac. It does not read your Discord account or send account data or playtime totals.

Discord must be open before the game starts. If Discord starts later, start the game again to show presence.
