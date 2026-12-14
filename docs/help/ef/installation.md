---
title: "Install and set up Arknights: Endfield"
description: "Requirements, servers, installation, and first launch for Arknights: Endfield (Canary)"
order: 5
---

# Install and set up Arknights: Endfield

Arknights: Endfield support is in Canary testing. Install the launcher first from [Installation](../../installation.md).

## Requirements

- An Apple silicon Mac with macOS 26.5 or later
- At least 16 GB of memory
- The **ARM64 (Apple Silicon)** runtime. The **x86_64** runtime does not run Endfield. See [Game runtime](../runtime.md).

## Switch games and choose a server

1. Choose the game button to the left of the Home control bar, then choose **Arknights: Endfield**. You can also choose **Game → Arknights: Endfield (Canary)** (`⌘2`).
2. Open **Settings → Installation** and choose the server for your account:

   | Server               | Publisher  |
   | -------------------- | ---------- |
   | **Global**           | Gryphline  |
   | **China**            | Hypergryph |
   | **China (Bilibili)** | Hypergryph |

You cannot switch games or servers while a download or the game runs.

## Install and update

1. Switch to Endfield.
2. Choose **Install** on Home.

The launcher downloads split archive parts, extracts files as parts arrive, and deletes finished parts to keep peak disk use low. An interrupted download resumes from the last finished part.

Updates apply an incremental patch when the publisher provides one, and fall back to the full download otherwise.

## Existing installations and custom folders

- **Use existing files:** Open **Settings → Installation → Location** and choose **Change…**. Select the folder that contains `Endfield.exe`.
- **Use another location:** Choose **Change…** before you start the download. Each server keeps its own game folder and game environment. See [Storage](../storage.md#where-files-live).

## First launch

Choose **Play**. The first launch prepares graphics shaders for several minutes. Later launches reuse the compiled shader cache and start faster.

If something fails, see [Arknights: Endfield troubleshooting](troubleshooting.md) or [Troubleshooting](../troubleshooting.md).
