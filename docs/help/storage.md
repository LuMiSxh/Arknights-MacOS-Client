---
title: Storage
description: File locations, logs, and what cleanup removes
order: 30
---

# Storage

Find where the launcher keeps files, share logs safely, and free disk space. Each server keeps its own game files in a folder named after the server.

Servers from the same publisher share one game environment (Wine prefix) for the selected runtime. Each runtime keeps its own game environment, so a runtime switch keeps both. See [Game runtime](runtime.md).

## Where files live

Paths start with `~/Library/Application Support/com.lumisxh.arknights-client/` unless noted.

| What                     | Location                                                                    |
| ------------------------ | --------------------------------------------------------------------------- |
| Games                    | `Games/<server>`, such as `Games/global` or `Games/china-bilibili`          |
| Game environments        | `Environments/<publisher>-<runtime>`, such as `Environments/yostar-arm`     |
| Runtimes                 | `Runtimes/x86-<version>` and `Runtimes/arm-<version>`                       |
| Custom icons and artwork | `Artwork/`                                                                  |
| Playtime statistics      | `playtime.json` (local only, never uploaded)                                |
| Caches                   | `~/Library/Caches/com.lumisxh.arknights-client/`                            |
| Logs                     | `~/Library/Logs/com.lumisxh.arknights-client/`                              |

A custom installation location replaces only the game folder of that server. **Settings → Storage** shows the space each part uses. macOS backups exclude game folders and game environments.

To open the app data folder:

1. Open **Settings → Storage**.
2. Find **Logs and data**.
3. Choose **Show in Finder** in the **App Data Folder** row.

> [!WARNING]
> The game can see everything in its installation folder. For a custom location, use a folder that holds only the game. **Uninstall Game…** removes only the files the launcher installed. Your other files and files the game created later stay.

## Logs

Choose **Settings → Storage → Show Logs** to open the log folder.

| File                                                     | Contains                                         |
| -------------------------------------------------------- | ------------------------------------------------ |
| `launcher.log`, `launcher.previous.log`                  | Setup, downloads, updates, and errors            |
| `arknights-yostar.log`, `arknights-gryphline.log`, `arknights-hypergryph.log` | Game start messages for that publisher |
| `unity.log`                                              | Messages from the game itself                    |
| `chromium.log`                                           | The sign-in window                               |
| `sdklogs/<publisher>/`                                   | Publisher SDK logs                               |

The game start logs and `unity.log` also keep the two sessions before the latest. Their file names contain `.previous` and `.previous-2`.

### Share logs safely

Logs can contain private paths, URLs, account IDs, or access keys. Do not attach them directly. Attach a diagnostics file instead, as described in [Report a problem](README.md#report-a-problem).

The diagnostics file includes:

- The launcher log, and the runtime and game logs from the last three game sessions.
- The log of the sign-in window.
- `environment.json` with app, system, time zone, runtime, game, and settings details, and the last five launcher failures.
- The SDK logs for China, China (Bilibili), and Taiwan.
- The game crash reporter logs from the last 7 days, and the China (Bilibili) platform logs.
- macOS crash reports from the last 7 days for the launcher, the runtime, and the game.
- The runtime version that this launcher expects.

The file keeps only the end of a log that is larger than 32 MiB.

The file holds no save data, event logs, or settings databases. Nothing is uploaded.

The launcher redacts your home folder, user name, and URL queries. It replaces the values of account, device, and credential keys, such as `uid`, `token`, `nickname`, and `cookie`, with `<redacted>`. It does the same for email addresses and sign-in tokens (bearer tokens and JWTs). A secret without a known key name can remain, and IP addresses stay.

## What cleanup removes

Try **Clear Caches** and **Rebuild…** before **Delete Environment…**.

| Action                  | Where                             | Removes                                                         | Keeps                                      |
| ----------------------- | --------------------------------- | --------------------------------------------------------------- | ------------------------------------------ |
| **Clear Caches**        | **Settings → Storage** | Graphics and sign-in window caches (the next start is slower)   | Games, sign-ins, settings                  |
| **Clear Gallery Cache** | **Settings → Storage** | Cached preset data, avatars, and wallpapers                     | Your current artwork, games, settings      |
| **Rebuild…**            | **Settings → Help → Troubleshooting** | Nothing; sets up the game environment again on the next start   | Everything                                 |
| **Delete Environment…** | **Settings → Help → Danger zone** | The publisher's game environment: sign-ins and Windows settings | All game files and launcher settings       |
| **Reset All Settings…** | **Settings → Help → Danger zone** | Launcher preferences and launch options                         | Server, installation locations, game files |
| **Reset Statistics…**   | **Settings → Playtime** | Playtime totals                                                 | Everything else                            |
| **Uninstall Game…**     | **Settings → Installation** | The game files of the selected server (moved to the Trash)      | Other servers, game environment, launcher  |
| **Remove Runtime…**     | **Settings → Runtime → Danger zone** | The runtime you use (set it up again before you play)           | Game files, game environments, launcher    |

## Uninstall completely

1. Choose **Uninstall Game…** for each installed server.
2. Choose **Delete Environment…** in **Settings → Help → Danger zone** for each publisher you used.
3. Choose **Remove Runtime…** and **Remove Other Runtime…** in **Settings → Runtime → Danger zone**.
4. Quit the launcher and move **Arknights Client.app** to the Trash.
5. Optional: Delete the folders in [Where files live](#where-files-live).

Removing only the app keeps game files, game environments, caches, and logs.

## After a launcher update

A launcher update keeps your data in place. Your games do not download again. The update can [require a newer runtime](runtime.md#update-the-runtime).

> [!WARNING]
> The launcher no longer moves data from versions 0.6 and 0.7. To keep that data, update to version 1.0.9 first and open it once. Then update to the current version. Otherwise, the launcher starts a fresh setup.

If the launcher reports a data folder error, quit apps that use the folder, then choose **Retry**. If the error stays, [report the problem](README.md#report-a-problem) with the launcher message.
