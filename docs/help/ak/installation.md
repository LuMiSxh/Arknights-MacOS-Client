---
title: Install and set up Arknights
description: "Set up Arknights on Mac: choose a server, install the official PC game, pick display preferences, and sign in for the first time."
order: 5
---

# Install and set up Arknights

The setup assistant opens on the first start after you [install the launcher](../../installation.md). It has three steps. You can change every choice later in **Settings**.

If a newer launcher is available, the assistant asks you to install it first.

## Set up the game

1. In the **Server** step, choose the server for your account. Nothing downloads yet.

   | Server               | Publisher  |
   | -------------------- | ---------- |
   | **Global**           | Yostar     |
   | **Japan**            | Yostar     |
   | **Korea**            | Yostar     |
   | **Taiwan**           | Gryphline  |
   | **China**            | Hypergryph |
   | **China (Bilibili)** | Hypergryph |

2. In the **Install** step, check the runtime, the game files location, and Rosetta 2.
   - The launcher picks the runtime from your macOS version. See [Game runtime](../runtime.md#macos-support).
   - To pick another location, choose **Change…** next to **Game files**.
   - **Install** shows the space the game needs and the free space on the drive. A warning appears when the drive is too small. Free up space or choose a new location.
   - If the **x86_64** runtime needs Rosetta 2, choose **Install Rosetta 2…**, then **Check Again**.
3. Choose **Download and Continue**. If everything is installed, choose **Continue**.
4. In the **Preferences** step, choose the display mode, window size, artwork, launcher music, and what happens after launching.

The download continues in the background while you finish setup. The setup assistant shows the progress, the download speed, and the time left. Choose **Pause** to stop and **Resume** to continue. **Back** never stops a download.

If a download fails, a support code appears with **Download failed**. Choose **Retry** or **Download and Continue**.

When the launcher has verified the download, **Play** becomes available.

### Servers with ACE Anti-Cheat

Taiwan, China, and China (Bilibili) use ACE Anti-Cheat. Before the first start, the launcher asks you to confirm that running these servers on this Mac is unofficial. Use them at your own risk.

## Sign in and play

1. Choose **Play**.
2. Sign in through the official game.
   - Taiwan signs in through your default browser.
   - China (Bilibili) opens the Bilibili login window.
   - The other servers sign in inside the game.

The first start is slower. The window can stay blank for up to 90 seconds. The game then downloads more files. Keep about 30 GB free for the complete game.

## Add a server or use existing files

- **Add a server:** Select it in **Settings → Installation** and start its download.
- **Use existing files:** Choose **Settings → Installation → Location → Change… → Locate Existing Installation…**, then select the game folder. If it shows **Not installed**, choose **Repair**.
- **Use another location:** Choose **Choose New Location…** before the download. Use a folder that holds only the game. The launcher asks before it uses a folder with other files. It refuses a folder that overlaps another server. See [Storage](../storage.md#where-files-live).

## Update or repair the game

To update the game, choose **Update** in the main window. The main window shows the download speed and the time left. The time left appears only when the speed is steady.

To get a notification when a download ends while the launcher is in the background, turn on **Download finished** in [Settings → Integration](../integration.md#download-finished-notification).

If the game is damaged, choose **Settings → Installation → Repair**. For other failures, see [Troubleshooting](../troubleshooting.md).
