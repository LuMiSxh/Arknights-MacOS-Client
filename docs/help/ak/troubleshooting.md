---
title: Arknights troubleshooting
description: Fixes for sign-in, Notices, and server problems
order: 10
---

# Arknights troubleshooting

For launcher, runtime, and start problems, see [Troubleshooting](../troubleshooting.md).

## A server shows “Not installed”

1. Select the server in **Settings → Installation**.
2. Choose **Location → Change… → Locate Existing Installation…** and select the folder that directly contains `Arknights.exe`.
3. If the server still shows **Not installed**, run **Repair**.

## Sign-in or Notices stay blank

Sign-in opens in a different place by server:

- **Global, Japan, Korea, and China:** a sign-in window inside the game.
- **China (Bilibili):** the login window of Bilibili.
- **Taiwan:** the default browser of your Mac. Look for a new window or tab.

An in-game window can take up to 90 seconds after first start, an update, or cache clearing.

1. Wait 90 seconds. Do not press sign-in again.
2. Check your connection and the Mac date and time.
3. For Global, Japan, Korea, or China, quit the game. Choose **Settings → Storage → Clear Caches**, then restart.
4. If the window stays blank, [report the problem](../README.md#report-a-problem) with the server.

If the window works but your sign-in is rejected or the account is locked, contact your [publisher](README.md#publisher-support-routing).

## China (Bilibili) login returns to the start

On the first start of a new game environment, the security check can close. The login then shows its first page again.

1. Quit the game, start it again, and sign in.
2. If the security check still closes, quit the game and choose **Repair**.
3. If it still fails, [report the problem](../README.md#report-a-problem).

## The game cannot connect

The game needs Local Network access to connect through Wine. Allow **Arknights Client** in **System Settings → Privacy & Security → Local Network**, then restart the game. If the account or game service also fails outside the launcher, contact your [publisher](README.md#publisher-support-routing).
