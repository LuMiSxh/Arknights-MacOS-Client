---
title: Storage
description: File locations, logs, and what cleanup removes
order: 30
---

# Storage

Each server keeps its own game files in a folder named after the server. Servers from the same publisher share one **game environment** (Wine prefix) for the selected runtime. Each runtime keeps its own game environment, so a runtime switch keeps both. To override or remove a runtime, see [Game runtime](runtime.md).

## Where files live

Paths start with `~/Library/Application Support/com.lumisxh.arknights-client/` unless noted.

| What                 | Location                                                                                       |
| -------------------- | ---------------------------------------------------------------------------------------------- |
| Games                | `Games/global`, `Games/japan`, `Games/korea`, `Games/taiwan`, `Games/china`, `Games/china-bilibili` |
| Game environments    | `Environments/yostar-x86`, `Environments/yostar-arm`, `Environments/gryphline-x86`, `Environments/gryphline-arm`, `Environments/hypergryph-x86`, `Environments/hypergryph-arm` |
| Endfield games       | `Games/endfield-global`, `Games/endfield-china`, `Games/endfield-china-bilibili` |
| Endfield game environments | `Environments/endfield-gryphline-arm`, `Environments/endfield-hypergryph-arm`         |
| Custom icons and artwork | `Artwork/`                                                                                 |
| Playtime statistics  | `playtime.json` (local only, never uploaded)                                                   |
| Runtimes             | `Runtimes/x86-<version>` and `Runtimes/arm-<version>`                                          |
| Runtime downloads    | `Downloads/x86` and `Downloads/arm`                                                            |
| Folder layout record | `layout.json` (do not edit)                                                                    |
| Caches               | `~/Library/Caches/com.lumisxh.arknights-client/`                                               |
| Logs                 | `~/Library/Logs/com.lumisxh.arknights-client/`                                                 |

A custom installation location replaces only the game folder of that server. **Settings → Storage** shows the space each part uses. To open the app data folder, choose **Show in Finder** in the **App Data Folder** row of **Settings → Storage → Logs and data**. macOS backups exclude game folders and game environments.

> [!WARNING]
> The game can see everything in its installation folder. For a custom location, use a folder with only the game. **Uninstall Game…** removes only the files the launcher installed. Your other files and files the game created later stay.

## Logs

**Settings → Storage → Show Logs** opens the log folder.

| File                                                                          | Contains                               |
| ----------------------------------------------------------------------------- | -------------------------------------- |
| `launcher.log`, `launcher.previous.log`                                       | Setup, downloads, updates, and errors  |
| `arknights-yostar.log`, `arknights-gryphline.log`, `arknights-hypergryph.log` | Game start messages for that publisher |
| `unity.log`                                                                   | Messages from the game itself          |
| `unity.previous.log`, `unity.previous-2.log`, `arknights-<publisher>.previous.log`, `arknights-<publisher>.previous-2.log` | The same game logs from the two sessions before |
| `chromium.log`                                                                | The sign-in window                     |
| `sdklogs/<publisher>/`                                                        | Publisher SDK logs (see below)         |

Logs can contain private paths, URLs, account IDs, or access keys. Do not attach them directly. To share logs, choose **Help → Save Diagnostics…**. The launcher saves a zip file to Downloads. The file includes:

- The launcher log and its previous session, and the game runtime and Unity logs from the last three game sessions.
- `environment.json` with app, system, time zone, runtime, game, and settings details, and the last five launcher failures.
- The SDK logs for China, China (Bilibili), and Taiwan.
- The game crash reporter logs from the last 7 days, and the China (Bilibili) platform logs.
- macOS crash reports from the last 7 days for the launcher, Wine, and the game.
- The pinned runtime version.

The file holds no save data, event logs, or settings databases. Nothing is uploaded.

The launcher redacts your home folder, user name, and URL queries. It replaces the values of account, device, and credential keys, such as `uid`, `token`, `nickname`, and `cookie`, with `<redacted>`. It does the same for bearer tokens, JWTs, and email addresses. A secret without a known key name can remain, and IP addresses stay. Review the file before you attach it.

## What cleanup removes

Try **Clear Caches** and **Rebuild…** before **Delete Environment…**.

| Action                  | Where                             | Removes                                                         | Keeps                                      |
| ----------------------- | --------------------------------- | --------------------------------------------------------------- | ------------------------------------------ |
| **Clear Caches**        | Settings → Storage                | Graphics and sign-in window caches (the next start is slower)   | Games, sign-ins, settings                  |
| **Rebuild…**            | Settings → Help → Troubleshooting | Nothing; reruns the Windows environment setup on the next start | Everything                                 |
| **Delete Environment…** | Settings → Help → Danger zone     | The publisher's game environment: sign-ins and Windows settings | All game files and launcher settings       |
| **Reset All Settings…** | Settings → Help → Danger zone     | Launcher preferences and launch options                         | Server, installation locations, game files |
| **Reset Statistics…**   | Settings → Playtime               | Playtime totals                                                 | Everything else                            |
| **Uninstall Game…**     | Settings → Installation           | The game files of the selected server (moved to the Trash)      | Other servers, game environment, launcher  |
| **Remove Runtime…**     | Settings → Runtime                | The runtime you use (set it up again before you play)           | Game files, game environments, launcher    |

## Uninstall completely

1. Choose **Uninstall Game…** for each installed server.
2. Choose **Delete Environment…** in **Settings → Help → Danger zone** for each publisher you used.
3. Choose **Remove Runtime…** and **Remove Other Runtime…** in **Settings → Runtime → Danger zone**.
4. Quit the launcher and move **Arknights Client.app** to the Trash.
5. Optional: Delete the folders in [Where files live](#where-files-live). Open the app data folder with **Settings → Storage → Logs and data**.

Removing only the app keeps game files, game environments, caches, and logs.

## After a launcher update

The first start moves data from launcher versions 0.6 and 0.7 to the current folder layout. Nothing downloads again. Custom locations are never touched.

If the launcher shows **Quit the game first**, quit the game and choose **Try Again**.

If the launcher reports a conflict, do not delete or merge either folder. [Report the problem](README.md#report-a-problem) with the launcher message.

If the data folder comes from a launcher older than 0.6, the launcher shows **Data from an old launcher version**. Choose **Delete Data Folder**, then confirm **Delete**. The launcher starts a fresh setup. Games in a custom folder stay.
