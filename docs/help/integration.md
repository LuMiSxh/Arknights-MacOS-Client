---
title: Screenshots and Discord presence
description: Save pictures of the game window and show your session on Discord
order: 46
---

# Screenshots and Discord presence

Screenshots, the download notification, and Discord presence are off by default. Turn them on in **Settings → Integration**.

## Screenshots

Save a PNG of the game window with a keyboard shortcut. The picture leaves out the cursor.

### Turn on screenshots

1. Open **Settings → Integration**.
2. Set **Shortcut** to **⌃⌥S (Default)**.
3. Allow Screen Recording when macOS asks.
4. Start the game and press the shortcut.

To use another key, choose **Record Shortcut…** in the **Shortcut** menu and press the keys. Press **Escape** to cancel.

A shortcut needs **⌃**, **⌥**, or **⌘**, unless it is an **F1** to **F20** key on its own. The shortcut works only while the game runs. At other times other apps keep the key.

While the game runs, you can also choose **Game → Take Screenshot**, **Take Screenshot** in the Dock menu, or **Take Screenshot** in the menu bar icon menu.

### Choose where files go

The launcher saves files to **Pictures/Arknights**. To use another folder, open **Save to** and choose **Choose Folder…**.

A file name looks like `Arknights Global 2026-11-02 at 21.14.05.png`. The launcher never replaces a file. It adds ` (2)` to the name when the file exists.

Turn on **Notify when saved** to get a notification with a **Show in Finder** button. If no notification appears, turn on notifications for Arknights Client in macOS.

### Screen Recording is off

If macOS blocks window capture, **Settings → Integration** shows **Screen Recording is off for Arknights Client**. The shortcut stays off.

1. Choose **Open System Settings**.
2. Turn on Arknights Client under **Screen & System Audio Recording**.
3. Quit the launcher and open it again.
4. Press the shortcut again.

macOS can ask you to confirm Screen Recording again from time to time.

If a screenshot fails, see [GM-SCP](errors/gm-scp.md) and [GM-SCW](errors/gm-scw.md). Screenshots stay on your Mac.

## Download finished notification

Turn on **Download finished** in **Settings → Integration** to get a notification when an install or update ends. The notification appears only when the launcher is not the front window.

Allow notifications when macOS asks. If macOS blocks them, **Settings → Integration** shows **Notifications are off for Arknights Client**, and **Download finished** turns off.

## Discord presence

Turn on **Discord presence** in **Settings → Integration**. While the game runs, your Discord profile shows **Playing Arknights**, your server, and the session time. The card has a **Website** button.

The launcher sends this data only to the Discord app on your Mac. It does not read your Discord account or send playtime totals.

You can open or restart Discord at any time. While the game runs, the status appears within about 10 seconds.
