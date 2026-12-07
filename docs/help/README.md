---
title: Help
description: Help for common problems
order: 20
---

# Help

Find the page for your task or problem.

- Something does not work → [Troubleshooting](troubleshooting.md)
- The launcher shows a code such as `IN-DLD` → [Error codes](errors/README.md)
- File locations and cleanup → [Storage](storage.md)
- Show your session on Discord → [Discord presence](discord-presence.md)
- Get a notification before the daily reset → [Daily reset reminder](daily-reset-reminder.md)
- Save a picture of the game window → [Screenshots](screenshots.md)
- Supported macOS versions, or override the game runtime → [Game runtime](runtime.md)
- Change rendering, window size, or frame rate → [Display and performance](display.md)
- General questions → [FAQ](faq.md)

## Publisher support routing

The publisher of your server handles accounts, payments, game servers, and in-game data.

| Server                  | Contact                                                       |
| ----------------------- | ------------------------------------------------------------- |
| Global, Japan, or Korea | [Yostar Support](https://account.yo-star.com/contact)         |
| Taiwan                  | [Gryphline Support](https://www.gryphline.com/en-us/contacts) |
| China, China (Bilibili) | [Hypergryph Support](https://user.hypergryph.com/support)     |

For an unexpected charge, first contact the payment provider on the transaction.

## Report a problem

To report a problem, use one of these options:

- Choose **Help → Report a Problem…** in the menu bar.
- Choose **Report a Problem** next to an error.
- Choose **Settings → Help → Report a Problem…**.

The launcher opens a GitHub issue with the launcher version, macOS version, chip, memory size, and runtime name. It adds the error code and server when an error is shown. Add what you did and what happened.

You do not need logs at first. If a maintainer asks for logs, choose **Help → Save Diagnostics…** or **Settings → Help → Diagnostics → Save…**. The launcher saves a zip file to Downloads.

The file lists your app, system, game, and settings details in `environment.json`. It also holds the launcher log, the last three game sessions' logs, the five most recent launcher failures, the SDK and crash reporter logs, macOS crash reports from the last 7 days, and the pinned runtime version. It does not hold save data. Nothing is uploaded. Review the file before you attach it to the issue. It can contain account IDs and access keys.

> [!WARNING]
> GitHub issues are public. Never post passwords, tokens, or payment details.
