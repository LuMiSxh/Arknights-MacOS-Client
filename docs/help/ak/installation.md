---
title: Install and set up Arknights
description: Choose a server, install the game, and sign in for the first time
order: 5
---

# Install and set up Arknights

The setup assistant runs these steps on the first start after [installing the launcher](../../installation.md). Change any choice later in **Settings**.

## Set up the game

1. **System Check** — The assistant checks for a launcher update.
2. **Server** — Choose the server for your account:

   | Server               | Publisher  |
   | -------------------- | ---------- |
   | **Global**           | Yostar     |
   | **Japan**            | Yostar     |
   | **Korea**            | Yostar     |
   | **Taiwan**           | Gryphline  |
   | **China**            | Hypergryph |
   | **China (Bilibili)** | Hypergryph |

   Nothing downloads on this step.

3. **Install** — The step shows the runtime the launcher picked, the game files location, and Rosetta 2 if needed.
   - The launcher picks the runtime from your macOS version. See [Game runtime](../runtime.md#macos-support).
   - Choose **Change…** to pick another location for the game files.
   - If the **x86_64** runtime needs Rosetta 2, choose **Install Rosetta 2…**, then **Check Again**.
   - Choose **Download and Continue** to download what is missing, or **Continue** if everything is installed. Downloads continue in the background while you finish setup, and the setup rail shows progress. Choose **Pause** to stop and **Resume** to continue. **Back** never stops a download.
   - If a download fails, a support code appears under the failed item or on the setup rail with **Download failed**. Choose **Download and Continue** or **Retry**.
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

The first start is slower. The window can stay blank for up to 90 seconds.

## More servers and existing installations

- **Add a server:** Select it in **Settings → Installation** and start its download.
- **Use existing files:** Choose **Settings → Installation → Location → Change… → Locate Existing Installation…**. Select the game folder. If it shows **Not installed**, run **Repair**.
- **Use another location:** Choose **Choose New Location…** before the download. Use a folder that contains only the game. The launcher asks before it uses a folder with other files, and refuses a folder that overlaps another server. See [Storage](../storage.md#where-files-live).

## Update the game

To update the game, choose **Update** in the main window. If the game is damaged, choose **Settings → Installation → Repair**. If something fails, see [Troubleshooting](../troubleshooting.md).
