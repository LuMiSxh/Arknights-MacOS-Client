---
title: Play Arknights on Mac
description: How Arknights Client compares with PlayCover for playing Arknights on an Apple silicon Mac, and which other options this project has not measured
order: 3
---

# Play Arknights on Mac

Arknights Client plays the official Arknights PC game on an Apple silicon Mac. PlayCover plays the mobile game. This page lists what the project has measured and what it has not.

## Arknights Client

- It runs the Windows PC build. You need no virtual machine or Windows.
- It needs an Apple silicon Mac with macOS 15 or later. See [Game runtime](../runtime.md#macos-support).
- It supports the Global, Japan, Korea, Taiwan, China, and China (Bilibili) servers. See [Install and set up Arknights](installation.md).
- The PC build lets you choose the resolution, window mode, and frame rate. See [Display and performance](display.md).
- The game reads the mouse and keyboard directly and has shortcuts for common actions.
- The PC install is about 30 GB.

## PlayCover

- It runs the mobile build natively.
- The mobile build follows the device screen.
- It emulates touch from the mouse.
- The iOS app is about 3.3 GB.

## What the project measured

The project compared both on one Apple M4 Mac with 16 GB of memory. Both played stage LS-5 in a window at 60 FPS.

| Arknights Client runtime | CPU compared with PlayCover | GPU compared with PlayCover |
| ------------------------ | --------------------------- | --------------------------- |
| **ARM64 (Apple Silicon)** | About 1.7 times              | About 1.3 times             |
| **x86_64**               | About 3 times               | About 2.6 times             |

In the main menu, the **ARM64 (Apple Silicon)** runtime used about the same CPU as PlayCover and less GPU. The PC build costs more memory and disk space than the mobile build.

These numbers come from one setup, so yours will differ. See [Performance](../../performance.md) for the charts, the test method, and the caveats.

## Other options

The project has not measured CrossOver, Whisky, Boot Camp, or a virtual machine. This page makes no claim about them.

To pick a server and start, see [Install and set up Arknights](installation.md). For common questions, see the [FAQ](../faq.md).
