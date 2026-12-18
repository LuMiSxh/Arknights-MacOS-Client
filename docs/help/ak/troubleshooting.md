---
title: Arknights troubleshooting
description: Fixes for sign-in, Notices, and server problems
order: 10
---

# Arknights troubleshooting

Fix sign-in, Notices, and server problems here. For launcher, runtime, and start problems, see [Troubleshooting](../troubleshooting.md).

## Sign-in or Notices stay blank

Sign-in opens in a different place for each server:

- **Global, Japan, Korea, and China:** a sign-in window inside the game.
- **China (Bilibili):** the Bilibili login window.
- **Taiwan:** your default browser. Look for a new window or tab.

An in-game window can take up to 90 seconds after the first start, an update, or cache clearing.

1. Wait 90 seconds. Do not press sign-in again.
2. Check your connection and the date and time of your Mac.
3. For Global, Japan, Korea, or China, quit the game. Choose **Settings → Storage → Clear Caches**, then start the game again.
4. If the window stays blank, [report the problem](../README.md#report-a-problem) and name the server.

If the window works but the game rejects your sign-in or locks your account, contact your [publisher](README.md#publisher-support-routing).

## China (Bilibili) login returns to the start

On the first start of a new game environment (Wine prefix), the security check can close. The login then shows its first page again.

1. Quit the game, start it again, and sign in.
2. If the security check still closes, quit the game and choose **Repair**.
3. If it still fails, [report the problem](../README.md#report-a-problem).

## The game cannot connect

The game needs Local Network access. Allow **Arknights Client** in **System Settings → Privacy & Security → Local Network**, then start the game again. If the account or game service also fails outside the launcher, contact your [publisher](README.md#publisher-support-routing).

## A server shows "Not installed"

1. Select the server in **Settings → Installation**.
2. Choose **Location → Change… → Locate Existing Installation…**.
3. Select the folder that directly contains `Arknights.exe`.
4. If the server still shows **Not installed**, choose **Repair**.
