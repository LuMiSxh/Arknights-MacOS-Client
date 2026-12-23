---
title: Game runtime
description: "Arknights Client on Mac game runtime: supported macOS versions, how the launcher picks x86_64 or ARM64, Rosetta 2, and recovery from a failed runtime."
order: 41
---

# Game runtime

The runtime is the set of files that runs the Windows game on your Mac. The launcher downloads it separately from the game files. You need no virtual machine or Windows.

Only Apple silicon Macs work: M-series Macs and the MacBook Neo (A18 Pro).

## Which runtime your Mac uses

The launcher picks the runtime for your Mac. You do not choose one during setup.

| Runtime                   | How it runs               | macOS               |
| ------------------------- | ------------------------- | ------------------- |
| **x86_64**                | Through Rosetta 2         | macOS 15 to 27      |
| **ARM64 (Apple Silicon)** | Natively on Apple silicon | macOS 26.5 or later |

## macOS support

| macOS              | Runtime the launcher uses                                       |
| ------------------ | --------------------------------------------------------------- |
| macOS 15 to 26.4   | **x86_64**                                                      |
| macOS 26.5 to 27   | **ARM64 (Apple Silicon)**. You can override it with **x86_64**. |
| macOS 28 and later | **ARM64 (Apple Silicon)**                                       |

From macOS 28, the launcher blocks the x86_64 runtime, because Apple ends general Rosetta support after macOS 27. See Apple's [Rosetta details](https://support.apple.com/en-au/102527) and [developer notice](https://developer.apple.com/news/?id=w5ngl9k2).

The launcher decides again after every macOS or launcher update. If the runtime it needs is missing, Home shows **Runtime setup required**. Choose **Set Up Runtime** to download it. The game environment (Wine prefix) of the other runtime stays on disk.

## Download the runtime

The **Install** step of setup shows the runtime the launcher picked.

1. Choose **Download and Continue**. If the runtime is already installed, choose **Continue**.
2. Finish setup. The runtime keeps downloading in the background.

Setup and the **Active runtime** panel in **Settings → Runtime** show a progress bar and the downloaded size. Home shows the percentage and speed. Choose **Pause** to stop the download and **Resume** to continue. You cannot pause while the runtime installs.

## Update the runtime

A launcher update can require a newer runtime. Home then shows **Runtime update required** and **Update Runtime** instead of **Play**.

1. Choose **Update Runtime** on Home, or in **Settings → Runtime → Maintenance**.
2. Wait for the download to finish.
3. Choose **Play** when the button returns.

The **Active runtime** panel shows **Update available**, the required version, and the installed version. The launcher removes the old runtime after the update. It never downloads a runtime on its own.

After a runtime update, the launcher updates the game environment of each installed server in the background, one server at a time. It starts when the launcher is idle. **Play** pauses it, and it continues after the game closes. Other actions wait until it finishes.

## Rosetta 2

The x86_64 runtime needs Rosetta 2. macOS can ask you to install it during setup. If the launcher reports Rosetta 2 as missing or unavailable:

1. Choose **Install Rosetta 2…**, or run this command in Terminal:

   ```sh
   softwareupdate --install-rosetta --agree-to-license
   ```

2. Restart the Mac.
3. Choose **Check Again**.
4. On a macOS 27 beta, also turn off Legacy Game Test Mode. See the next section.

## Legacy Game Test Mode on macOS 27 beta

Legacy Game Test Mode exists only in the macOS 27 beta. It disables Rosetta and can crash other processes. When the launcher detects the mode through Apple's `game-test-tool`, it blocks the launch.

1. Run this command in Terminal:

   ```sh
   sudo game-test-tool disable
   ```

2. Restart the Mac.
3. Choose **Check Again**.

See Apple's [macOS 27 release notes](https://developer.apple.com/documentation/macos-release-notes/macos-27-release-notes?changes=l_2).

## Override the runtime in Settings

Override the runtime only to work around a problem. The **Active runtime** panel in **Settings → Runtime** shows the runtime in use. It has no picker.

1. Open **Settings → Runtime**.
2. In the **Danger zone**, open **Runtime choice**.
3. Choose **Automatic** or a runtime. The menu lists only the runtimes your macOS allows.
4. Read the warning about the separate game environment.
5. Choose **Switch**.

**Switch** selects the runtime at once and does not download it. If the runtime is missing, Home shows **Runtime setup required** instead of **Play**. **Automatic** returns to the runtime the launcher picks.

The next game launch uses the new runtime. If a macOS update no longer allows your override, the launcher ignores it. The menu is disabled while the game or a download runs.

### What a switch changes

- Each runtime keeps its own game environment. A switch keeps both and copies no sign-ins, settings, or resources. The game can treat the new game environment as a fresh install and ask you to sign in and download resources again.
- **Remove Other Runtime…** in the **Danger zone** deletes the runtime you are not using. Its game environment stays on disk.
- **Remove Runtime…** in the **Danger zone** deletes the runtime you use. Its game environment stays on disk. Set up the runtime again before you play.

See [Storage](storage.md#where-files-live) for the folders.

## A runtime fails

Home shows **Needs attention**. The **Active runtime** panel and the **Install** step show a message and a support code. Open the page for the code:

- [`RT-MIS`](errors/rt-mis.md): runtime not installed
- [`RT-SET`](errors/rt-set.md): runtime setup failed
- [`RT-VER`](errors/rt-ver.md): runtime verification failed
- [`RT-BND`](errors/rt-bnd.md): runtime information unreadable
- [`RT-ROS`](errors/rt-ros.md): Rosetta missing
- [`RT-BLK`](errors/rt-blk.md): Intel translation blocked

If a download fails:

1. Check the connection and free disk space.
2. Choose **Download and Continue** again.

If the Mac cannot run the runtime, set **Runtime choice** to **Automatic** in the **Danger zone**, or update macOS. If a launcher release does not include the ARM64 download, update the launcher.

If another operation runs, wait for it to finish, then try again. If nothing helps, [report a problem](README.md#report-a-problem) and name the runtime in use.
