---
title: Startup and window behavior
description: Hide the launcher while playing or skip the launcher on startup
order: 45
---

# Startup and window behavior

Choose the launcher language and what the launcher does at startup and while you play. The settings are in **Settings → General**.

## Change the launcher language

Choose **Launcher language** in **Settings → General → Language**:

- **System Default** follows your macOS language settings.
- Choosing a language overrides macOS for Arknights Client only.

After you change the language, select **Relaunch to Apply**. You cannot relaunch while the game is running or a download is active.

## Hide the launcher while you play

Choose **After launching** in **Settings → General → Launching**:

- **Keep open** leaves the launcher open behind the game. This is the default.
- **Hide** closes the launcher window and hides its Dock icon. The launcher reopens when the game closes.
- **Hide and quit** closes the launcher window and hides its Dock icon. The launcher quits when the game closes cleanly.

If the game crashes or fails to start, the launcher reopens so you can see the error. The setup assistant asks the same question in its **Preferences** step.

## Skip the launcher on startup

Turn on **Skip launcher on startup** to start your last selected server without opening the launcher window. The launcher quits when the game closes cleanly.

The launcher opens instead of starting the game when something needs you:

- A game update or launcher update is available.
- An unseen announcement or publisher notice is waiting.
- Setup, the runtime, Rosetta, or the ACE Anti-Cheat confirmation needs your input.
- The last server is not installed, or the launch fails.

To open the launcher on any startup, hold **Option** while you open Arknights Client.

## Start the game from a script

Run `open -a "Arknights Client" --args --launch` from Shortcuts, Raycast, or a script to start the last selected server. The command works only when the launcher is not running yet. The launcher still shows its warnings, such as the ACE Anti-Cheat confirmation, and does not start the game while one needs you.

## Control the game from the menu bar

While the launcher window is hidden or not open, the Arknights Client icon appears in the macOS menu bar. Click it to see the game status or choose:

- **Open Launcher** to show the launcher window.
- **Settings…** to open launcher settings.
- **Take Screenshot** while the game runs.
- **Stop Game** to close the running game.
- **Report a Problem…** or **Quit Arknights Client**. While the game runs, the launcher asks you to confirm before it quits and stops the game.

If a notch hides the icon, open Arknights Client from Spotlight, Finder, or **Applications** to show the launcher window again.

## Game menu

Use the **Game** menu in the menu bar to control the game:

- **Play** (**⌘R**) starts the selected server.
- **Stop Game** (**⇧⌘.**) closes the running game.
- **Take Screenshot** saves a picture while the game runs. Turn on [screenshots](integration.md#turn-on-screenshots) first.

## Play launcher music

Turn on **Launcher music** in **Settings → General → Music** and enter a YouTube link. Set the volume and turn on **Now playing** to show the playback controls on Home. The music pauses while the game runs.

## Run setup again

Choose **Run Setup Again…** in **Settings → General → Setup** to go through the setup assistant again.
