---
title: Troubleshooting
description: Fixes for launcher, runtime, graphics, and start problems
order: 20
---

# Troubleshooting

Find your problem below. For a code such as `IN-DLD`, see [Error codes](errors/README.md).

> [!WARNING]
> Do not delete the game environment (Wine prefix) or the game folder first. Deleting the game environment signs you out. Deleting the game folder forces a new download.

## The game does not start

- **Play is disabled:** Finish the download or pending update.
- **No game window appears:** Quit any leftover Arknights process and start the game again.
- **The game closes right away:** After an update, start the game once more. If it keeps closing, try another installed server, then [report the problem](README.md#report-a-problem).

For sign-in, Notices, or server problems, see [Arknights troubleshooting](ak/troubleshooting.md).

## The download is stuck or fails

1. Wait while the launcher shows **Preparing download** or **Waiting for network…**.
2. Check your connection and the free space on the destination drive.
3. Reopen the launcher and choose **Resume**.
4. If one file keeps failing, try again later.

## An update or repair does not finish

When no other download runs, choose **Settings → Installation → Verify Files**. If it reports damaged or missing files, choose **Repair**.

## The game is slow or looks wrong

1. Open **Settings → Game → Display**.
2. Turn on **Override in-game display settings**.
3. Set **Rendering** to **MetalFX**. See [Display and performance](ak/display.md#display).
4. Set **Window size** to **Compact** or a smaller size, or set **Display mode** to **Fullscreen**. Fullscreen can improve performance.
5. If fullscreen looks grainy, set **Resolution** to **Native**.

If the cursor lags, turn off VSync in the game. Tearing can occur.

## The launcher will not open

- **Cannot verify the developer, or cannot check for malicious software:** Confirm that you downloaded the app from [the official GitHub release](https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/latest). Then follow [Apple's Open Anyway steps](https://support.apple.com/en-au/102445). In **System Settings → Privacy & Security**, choose **Open Anyway**, then **Open**.
- **App is damaged:** Download a fresh DMG from the official release. If the warning stays, report it.
- **App will damage your computer:** Do not open or override it. Report the warning and where you downloaded the app.

## Setup says Rosetta is missing or unavailable

Follow [Rosetta 2](runtime.md#rosetta-2). On a macOS 27 beta, also turn off [Legacy Game Test Mode](runtime.md#legacy-game-test-mode-on-macos-27-beta). On macOS 28 or later, set **Runtime choice** to **Automatic**. See [Override the runtime in Settings](runtime.md#override-the-runtime-in-settings).

## A launcher update is waiting

Launcher updates wait until the game, a download, or a repair finishes. A critical update has no **Later** button, so install it when the window appears. If the first start after an update reports a folder error, see [Storage](storage.md#after-a-launcher-update).

## Collect more detail for a report

Use these options only when a maintainer asks.

### Debug logging

1. Turn on **Debug logging** in **Settings → Help → Troubleshooting**.
2. Start the game. The launcher writes detailed runtime and graphics logs.
3. Turn **Debug logging** off when you finish. The logs grow quickly.

### Graphics diagnostics

Each command applies to one start. Run it in Terminal.

```sh
open "/Applications/Arknights Client.app" --args --graphics-diagnostics
open "/Applications/Arknights Client.app" --args --no-retina
```

- `--graphics-diagnostics` writes detailed graphics logs.
- `--no-retina` starts the game at 1× scaling. It fixes a wrong window size on a Retina display.

To keep 1× scaling, set **Rendering** to **Standard**. Log files are in [Storage](storage.md#logs).

### Runtime patches

Use **Runtime patches** only when a maintainer asks or when a problem started after a runtime update. Each switch turns off one fix that the runtime includes. The game can break with a patch off.

1. Quit the game. The switches stay locked while the game runs.
2. Open **Settings → Runtime → Runtime patches**.
3. Turn off one switch and confirm the warning.
4. Start the game and check whether the problem is gone.

To undo a change, turn the switch on again. **Restore Defaults** turns every patch on. The list shows only the patches your runtime contains.
