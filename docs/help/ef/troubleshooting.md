---
title: "Arknights: Endfield troubleshooting"
description: "Fix launch, shader, graphics, and update problems in Arknights: Endfield"
order: 10
---

# Arknights: Endfield troubleshooting

For launcher problems and support codes, see [Troubleshooting](../troubleshooting.md) and [Error codes](../errors/README.md).

## Home shows Requires macOS 26.5+

Endfield needs macOS 26.5 or later and the **ARM64 (Apple Silicon)** runtime. Update macOS, then set up the runtime in **Settings → Runtime**.

## The first launch takes several minutes

The game prepares its graphics shaders on the first launch. Wait for it to finish, and do not force quit the game.

## Graphics glitches or crashes with DLSS

1. Open **Settings → Game → Runtime patches**.
2. Turn off **DLSS and Frame Generation**.
3. Start the game again.

To undo this, turn the switch on again or choose **Restore Defaults**.

## The game closes at launch

Endfield starts only through the official starter.

1. In **Settings → Game → Danger zone**, keep **Official launcher helper** on.
2. If the problem stays, choose **Rebuild game environment** in **Settings → Help → Troubleshooting**.
3. If that does not help, choose **Delete Environment…** in the **Danger zone** of **Settings → Help**. Your game files stay on disk.

## Black screen with Sidecar

Play on a display that is connected to the Mac, not on an iPad through Sidecar.

## Downloads or updates fail

- Check the connection and free disk space. Then choose **Install** or **Update** again. The download resumes from the last finished part.
- Check that the server in **Settings → Installation** matches your account and game folder.

## Account, payment, or server problems

The publisher of your server handles accounts, payments, game servers, and in-game data. Contact your [publisher](README.md#publisher-support-routing).
