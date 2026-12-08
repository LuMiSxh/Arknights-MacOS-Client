---
title: Install and set up Arknights
description: Choose a server, install the game, and sign in for the first time
order: 5
---

# Install and set up Arknights

The launcher downloads the game from your server's publisher. The setup assistant runs these steps on the first start. Change any choice later in **Settings**.

## Set up the game

1. **System Check** — The assistant checks for a launcher update.
2. **Server** — Choose the server for your account:

   | Server               | Publisher  | Availability |
   | -------------------- | ---------- | ------------ |
   | **Global**           | Yostar     | Always       |
   | **Japan**            | Yostar     | Always       |
   | **Korea**            | Yostar     | Always       |
   | **Taiwan**           | Gryphline  | Always       |
   | **China**            | Hypergryph | Always       |
   | **China (Bilibili)** | Hypergryph | Always       |

   Nothing downloads on this step.

3. **Install** — The step names your server and its publisher. It shows the runtime the launcher picked, the game files location, and Rosetta 2 if needed.
   - The launcher picks **x86_64** on macOS 15 to 26.4 and **ARM64 (Apple Silicon)** on macOS 26.5 or later. You do not choose.
   - Choose **Change…** to pick another location for the game files.
   - **x86_64** needs Rosetta 2. If it is missing, choose **Install Rosetta 2…**, then **Check Again**.
   - On macOS 28 or later, see [macOS support](../runtime.md#macos-support).
   - Choose **Download and Continue** to download what is missing, or **Continue** if everything is installed. The game and runtime downloads continue in the background while you finish setup. The setup rail shows its progress on every step. Choose **Pause** to stop it and **Resume** to continue. The runtime download pauses and resumes the same way. **Back** never stops a download.
   - If a download fails, the step shows what happened and a support code under the failed item. Choose **Download and Continue** to try again.
   - If the game download fails on a later step, the setup rail shows **Download failed** and its support code. Choose **Retry** to start the download again.
   - See [Game runtime](../runtime.md).
4. **Display** — Choose the display mode and window size. Open **More options** for rendering, frame rate limit, and cursor. Pick an exact size later in **Settings → Game**.
5. **Look** — Choose artwork and Dynamic Theme. Open **More options** for Home controls, branding colors, appearance, launcher information, and the Dock operator.
6. **Updates and Integrations** — Choose update behavior and the daily reset reminder. Choose whether to play launcher music. Open **More options** for Discord presence, music volume, and **Now playing**.

After the launcher verifies the download, **Play** becomes available.

### Anti-cheat

Taiwan, China, and China (Bilibili) use ACE Anti-Cheat. Before the first start, the launcher asks you to confirm that running them on this Mac is unofficial. Use these servers at your own risk.

## First launch

1. Choose **Play**.
2. Sign in through the official game.
   - Taiwan signs in through your default browser.
   - Other servers sign in inside the game.

The first start is slower. The window can stay blank for up to 90 seconds the first time.

> [!TIP]
> Quitting Arknights Client also quits the game. Closing the launcher window does not.

## More servers and existing installations

- **Add a server:** Select it in **Settings → Installation** and start its download.
- **Use existing files:** Choose **Settings → Installation → Location → Change… → Locate Existing Installation…**. Select the game folder. If it shows **Not installed**, run **Repair**.
- **Use another location:** Choose **Choose New Location…** before the download. Use a folder that contains only the game. The game can see its contents. The launcher asks before it uses a folder with other files. It refuses a folder that overlaps another server. **Uninstall Game…** removes only the files the launcher installed and leaves your other files in the folder.

## Update the game

The launcher never downloads game updates without your choice. To update the game, choose **Update** in the main window.

If the game is damaged, choose **Settings → Installation → Repair**. Repair downloads only missing or broken files. If something fails, see [Troubleshooting](../troubleshooting.md).
