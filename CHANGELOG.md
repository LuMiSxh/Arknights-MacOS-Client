---
title: Changelog
description: Release history for Arknights Client
---

# Changelog

All notable changes to this project are documented here.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

> [!IMPORTANT]
> Huge thanks to earph0n3 for providing this client with a Simplified Chinese translation!

### Added

- The launcher is now available in Simplified Chinese. **Launcher language** in **Settings → General → Language** lets you choose a language or follow **System Default**.
- **Arknights Client → Settings…** (⌘,) opens the launcher settings from the menu bar.
- **Game → Play** (⌘R) and **Game → Stop Game** (⇧⌘.) start and stop the game from the menu bar.
- Home and setup now show the time left of a download. Setup now also shows the speed.
- The **Install** step in setup now also shows the free space, and warns you when the drive is too small.
- **Download finished** in **Settings → Integration** sends a notification when an install or update ends while the launcher is in the background. It is off by default.

### Changed

- Updated the runtime to 1.1.0. After the launcher update, choose **Update Runtime** on Home once before you play.
- Quitting Arknights Client while the game runs now asks you to choose **Quit** or **Cancel**. Logging out, restarting, or shutting down the Mac never asks.
- **Cancel** is now the default button in dialogs that confirm a deletion, a reset, or another risky change. **Rebuild game environment** in **Settings → Help → Troubleshooting** now uses the warning color, because it keeps game files and logins.
- On Home, the downloaded size, speed, and time left now sit next to the action buttons.
- New artwork now melts in over the old one, and the Arknights logo morphs into the logo of the next server when you switch servers. The server name in plain text appears only when the logo cannot be loaded.
- Setup, the **Launcher Update** window, and a change of **Settings → Appearance → Appearance** now fade instead of switching at once.
- Status text and buttons on Home, pages in **Settings**, and steps in setup now fade one after the other, so old and new text no longer overlap.
- New pictures in the preset gallery now fade in when they have loaded.
- **Repair** in **Settings → Installation** now asks before it starts, because it may download a lot of data.
- Titles in **Settings**, in setup, and in the launcher's own dialogs now use the Oswald typeface. In a Chinese interface, Chinese titles use Glow Sans SC Condensed.
- Messages about game service, gallery service, and damaged download failures now say what to check before you try again. More preset gallery, artwork, and app icon failures now show a support code and **Get Help**.
- The preset gallery and **Settings → Storage** now say "artwork" everywhere instead of mixing it with "wallpaper".
- In **Settings → Appearance**, **Branding** is now **Logo** and **Branding colors** is now **Logo colors**. In **Settings → Storage**, **Sign-in window data** is now **Sign-in window cache**.
- **Version** in **Settings → Runtime** now shows the version number, also for an outdated runtime. Before, an outdated runtime showed **Not installed**.
- The changelog, release notes, and announcements in the launcher now show nested lists. Each version heading in the changelog links to its release.
- **MPL-2.0 License** and **Third-Party Notices** now appear as plain, fixed-width text. The notices group the components by origin, with clickable links and each license text right after its component.
- Rebuilt the website. The new **Servers** page lists publishers, game sizes, and publisher support.

### Fixed

- The launcher window no longer stays black at startup while the drive with the game files wakes up. Until the game files are checked, Home shows **Checking…** instead of **Install**.
- The **Install** step now shows the space each server really needs. Japan and Korea showed about 3 GB instead of 27 GB, and Taiwan and China showed too much.
- In-game notices now use the GPU, so they scroll and fade smoothly. Their window no longer blinks behind the game on your first click, or flashes black when it opens.
- Pausing a game download now keeps the received data, and startup cleanup no longer deletes the files of an unfinished download. Resuming an interrupted update no longer downloads already updated files again.
- Pausing a runtime update download now shows **Paused** and **Resume**.
- **Discord presence** now also appears when you open or restart Discord while the game runs. Before, the launcher gave up after three attempts.
- A **Music URL** changed while the game runs now applies after the game closes. Changing it no longer starts music that you paused.
- With **Skip launcher on startup** on, clicking a **Screenshot saved** notification or its **Show in Finder** button after quitting no longer starts the game.
- Starting with `--launch` or `--install-and-launch` now shows the **ACE Anti-Cheat client** warning before the first start on a server that uses it.
- A failure or a launcher update prompt is no longer lost when both appear together. After a failed **Stop**, **Show Details** opens the failure again so you can retry.
- Reset reminders now stop after you uninstall the last game, and an empty **Servers** selection stays empty.
- **Run Setup Again…** now keeps your **Override in-game display settings** choice.
- Home no longer stutters for up to a second when you change the artwork or switch servers.
- On Home, the details of the music and version controls no longer spill over the edge while they open or close.
- On Home, a long song title now stops scrolling while the music is paused, and continues when you play it again.
- A new background video with the same first frame as the old one now appears without a relaunch.
- A gallery download that fails halfway no longer replaces the saved gallery, and a failed artwork import no longer blocks the official artwork.
- **Help → Save Diagnostics…** now includes crash reports of Wine and the game, and keeps the end of a large log instead of the start. It also redacts tokens and IDs inside escaped text.
- Hovered rows in **Settings → About** are now readable in light mode.
- Text and icons in the accent color, such as **Play**, are now readable with every artwork, in dark and light mode. Red buttons in light mode and the download details on Home are also easier to read.
- With **Reduce Motion** on, the selection in segmented controls now fades instead of sliding.
- VoiceOver can now switch servers in the daily reset list on Home, and names the setting that each control in **Settings** belongs to.
- Long names in the preset gallery no longer push their picture out of line.
- Short notices and the **Launcher Update** dialog no longer scroll when all their text fits.

### Removed

- The launcher no longer moves data from versions 0.6 and 0.7, or offers **Delete Data Folder** for older data. To keep your 0.6 or 0.7 data, open version 1.0.9 once before you update. Otherwise, the launcher starts a fresh setup.
- **Settings → Runtime** no longer lists **Hardware cursor**, **MetalFX spatial upscaling**, and **Native fullscreen Space**. Every supported runtime has these features.

## [1.0.9] - 2026-12-17

### Fixed

- Installing, updating, or repairing the game no longer fails with **IN-MAN** when a publisher file list repeats leading slashes or identical entries. The installer still rejects conflicting duplicates and unsafe paths.

## [1.0.8] - 2026-12-17

### Added

- **Settings → General** adds options to hide the launcher while playing (and optionally quit when the game closes) or skip the launcher on startup to launch the last server directly.
- When the launcher is hidden or started without a window, its icon appears in the macOS menu bar with game status, screenshot, stop, launcher, and settings controls, and its Dock icon hides so only Arknights stays in the Dock. Hold Option while opening the app to show the launcher, or reopen the app to bring it back. Updates, unseen announcements, setup, and launch failures open the launcher automatically.

### Changed

- Moved launcher music (from **Settings → Integration**) and the setup assistant (from **Settings → Help**) into **Settings → General**.
- Updated the runtime to 1.0.8. The ARM64 runtime uses a newer Wine 11.22 build whose emulator includes the memory fix from 1.0.7 directly. The x86_64 runtime only changes its version number.
- Simplified first-run onboarding from seven steps to three: Server, Install, and Preferences. The update check now runs in the background on Server and stops only when an update is required, downloads start on Install, and Preferences covers display mode, artwork, launcher music, and after-launch behavior while advanced options stay in Settings.

### Fixed

- With **Dynamic Theme** on, the Dock and Finder no longer show the old app icon after the launcher quits. The launcher now replaces the saved icon once after each update.
- A full disk during runtime download, game environment setup, or game install now shows **IN-DSK** instead of **RT-SET** or **FS-WRT**, and a read-only or permission-denied volume shows **FS-WRT**.
- The game now starts when a folder name in the launcher data path ends with a dot, for example a home folder such as `/Users/name.`. Before, runtime setup failed with **RT-SET**.

## [1.0.7] - 2026-12-15

### Fixed

- The ARM64 runtime no longer uses tens of gigabytes of memory while the game runs. The runtime is updated to 1.0.7, which fixes how the ARM64 emulator reserves memory for each game thread. The x86_64 runtime only changes its version number.

## [1.0.6] - 2026-12-14

### Changed

- Updated the runtime to 1.0.6. Wine and DXMT keep their versions. The ARM64 runtime no longer ships the Mesa Vulkan driver, so **Settings → Runtime → Technical details** no longer shows a Mesa row there.
- New app icon and fallback Home artwork, both commissioned for Arknights Client. With **Dynamic Theme** on, the icon glow takes the artwork's accent color.
- **Settings → Appearance → Artwork → Use Default** is now a menu. **Server Artwork** restores the official server artwork, and **Launcher Artwork** applies the commissioned artwork. Onboarding offers both as **Server artwork** and **Launcher artwork**.

### Fixed

- Updating or repairing a game now removes files that the new manifest no longer lists, including stale resource bundles left by earlier installs. Files the game downloads into `PersistentData`, crash logs, and other game-written data stay untouched.
- Installs updated from an older launcher run the same cleanup once at startup, even before the next game update.

## [1.0.5] - 2026-12-08

### Added

- **Settings → Runtime → Technical details** shows a Mesa row with its version and commit when the installed runtime ships Mesa.

### Changed

- Updated the runtime to 1.0.5. DXMT is updated on both architectures, and the ARM64 runtime adds the Mesa Vulkan driver.
- The online help keeps launcher help at the top of **Help** and moves Arknights-only pages under **Help → Arknights**. Install and setup steps have their own page there, and old page addresses redirect.
- **Help → Save Diagnostics…** now redacts account IDs, access keys, tokens, nicknames, device IDs, and email addresses from the logs, and leaves out logs that are not text. Review the file before you attach it.
- The problem report form asks for the server and a diagnostics file up front. It no longer asks for the runtime version, runtime lane, or Wine prefix state, because the diagnostics file holds them.

### Fixed

- **Report a Problem…** now fills in the server when an error is shown.
- Starting the game from the Dock menu or a daily reset reminder notification no longer forces the main launcher window open.
- Switching servers or clearing cached artwork while custom background artwork is set now still loads the official server logo.
- Pausing a game download no longer flickers back to downloading when an in-flight progress update arrives.
- Background launcher update checks and game environment refreshes now resume cleanly after a launcher update gate finishes.
- Hardened runtime archive extraction, download verification, external links in notices and update dialogs, and game-window bridge synchronization.

## [1.0.4] - 2026-12-05

### Fixed

- The launcher could close when opening a settings page with a segmented control on macOS 15. (#145)

## [1.0.3] - 2026-12-01

> [!IMPORTANT]
> Huge thanks to @riverfog7 for providing this client with an [ARM runtime](https://github.com/riverfog7/wine-build-new)!

### Added

- Added video backgrounds. **Choose…** under **Settings → Appearance** accepts an MP4 or MOV video of up to 200 MB with H.264 or HEVC video. The video loops muted behind the Home screen. It pauses when the launcher is hidden or covered, while the game runs, in Low Power Mode, or with **Reduce Motion** on.
- A daily reset reminder notification now has a **Play** button. Choose **Play**, or click the notification, to start the game for that reminder's server.
- Added **Verify Files** to **Settings → Installation**. It checks the game files against the manifest without changing anything.
- Added **Update channel** to **Settings → Updates** and setup. **Canary** offers early builds that may have bugs. Switching to **Stable** never downgrades the launcher.

### Changed

- Setup asks existing players to choose an **Update channel** once. Their other settings stay as they are.
- The **ARM64 (Apple Silicon)** game environment now runs on macOS 26.5 or later.
- **Debug logging** now also records detailed launcher log entries, not only Wine and graphics logs.
- **Save Diagnostics** now includes the last three game sessions' logs and a summary of your recent launcher failures.
- Launcher log lines now show a category, a stable event name, and named fields. The launcher also records settings changes and your time zone.
- A critical launcher update has no **Later** button. **Cancel** remains while the update downloads.
- Launcher update checks now read the update feed from the project website. Launchers 1.0.2 and older still read it from the GitHub release.
- Release candidates reach users on a **Canary** update channel before they become stable. Choose it with **Update channel** (**Stable** or **Canary**).

### Fixed

- A crash while the launcher prepared the game for launch could lose an original game file. The launcher now keeps the backup until the file is back in place.
- Accent buttons, such as **Check Now** in the version details, stay readable on light backgrounds with pale artwork colors.

## [1.0.2] - 2026-11-25

> [!IMPORTANT]
> Huge thanks to @riverfog7 for providing this client with an [ARM runtime](https://github.com/riverfog7/wine-build-new)!

### Added

- Added the **Rounded Dock icon** runtime patch. This was a client behavior that moved into the runtime patch system.
- Added incremental runtime updates. When the installed runtime is the release a delta starts from, the launcher downloads the smaller delta instead of the full runtime archive.

### Changed

- Updated the bundled runtime to v1.0.2.
- Runtime archives use xz compression, so runtime downloads are smaller.
- Switching the runtime no longer downloads it. A runtime that is not installed stays selected, and Home offers its setup.
- You can switch servers while the launcher updates game environments in the background.
- The runtime switch confirmation uses the destructive style.

### Fixed

- Fixed the launcher music never starting. With **Launcher music** on, Home showed no music and no music pill.

## [1.0.1] - 2026-11-20

> [!IMPORTANT]
> Huge thanks to @riverfog7 for providing this client with an [ARM runtime](https://github.com/riverfog7/wine-build-new)!

### Changed

- Updated the runtime to 1.0.1.
- The launcher now chooses the runtime for your macOS version: **ARM64 (Apple Silicon)** on macOS 27 or later, **x86_64** on earlier versions. A runtime chosen in 1.0.0 is replaced by this choice.
- **ARM64 (Apple Silicon)** now requires macOS 27 or later.
- Setup no longer asks you to choose a runtime.
- To pick a runtime yourself, open **Settings → Runtime** and use **Runtime choice** in the **Danger zone**. Choose **Automatic** to let the launcher choose again.

### Fixed

- Fixed the game not starting on macOS 26 after the update to 1.0.0, with **RT-SET** or **GM-CRS**.
- **Uninstall Game…** keeps the install record when the launcher can't read it.
- A failed **Uninstall Game…** restores the game's compatibility files, so the game still starts.
- **Locate Existing Installation…** refuses your home folder, the launcher's data folder, and another server's game folder.

## [1.0.0] - 2026-11-19 (Yanked)

> [!IMPORTANT]
> Huge thanks to @riverfog7 for providing this client with an [ARM runtime](https://github.com/riverfog7/wine-build-new)!

### Added

- Added an **ARM64 (Apple Silicon)** runtime for macOS 26 or later. It uses its own game environment, so the game may look freshly installed after a switch.
- Added runtime downloads with **Pause** and **Resume**.
- Added a **Runtime** settings page with the runtime choice, **Details**, **Remove Runtime…**, and **Runtime patches**.
- Added the **Game runtime** help page.
- Added a light mode under **Settings → Appearance**.
- Added **Home controls** and **Branding colors**: follow the artwork, or stay dark or light.
- Added **Game display** to choose the display the game opens on.
- Added **Custom…** window sizes and **Measure With a Window…**.
- Added **Frame rate limit** (30, 60, or 120 FPS). Set the in-game frame rate to 120 FPS for it to apply.
- Added **Battery Saver mode** with its own frame rate limit.
- Added an optional **Daily reset reminder**.
- Added **Screenshots**: press **⌃⌥S** or your own shortcut to save the game window to **Pictures/Arknights**.
- Added optional **Discord presence**.
- Added a **Help** section and menu with **Report a Problem…** and **Save Diagnostics…**. Diagnostics stay local.
- Added **Contact the developer** and the **App Data Folder** button.
- The failure dialog can copy the support code.

### Changed

- Updated the runtime to 1.0.0.
- Setup has one **Install** step and a new **Look** step. Existing users run setup once more and keep their choices.
- On macOS 28 and later, only **ARM64 (Apple Silicon)** is available.
- A launcher update can require a newer runtime. Home then shows **Update Runtime**.
- After a runtime update, the launcher updates every installed server's game environment in the background.
- Rebuilt the launcher design with one theme for dark and light.
- Reorganized Settings: **Audio** is now **Integration**, recovery actions moved to **Help**, and **Game** is split into **Display** and **Performance**.
- **Frame rate limit**, **Game Mode**, and **Metal Performance HUD** apply only when **Override in-game display settings** is on.
- Gryphline Taiwan is now a stable server.
- Fullscreen opens the game in its own macOS Space.
- **Choose New Location…** installs into the folder you pick, without an `Arknights_EN` subfolder.
- The launcher refuses folders that overlap another server or its own data.
- **Uninstall Game…** in a chosen folder removes only the installed files.
- The launcher moves its data to a new folder layout once.
- Versions before 0.6 can no longer be upgraded in place. The launcher offers **Delete Data Folder** instead.
- Support codes use a short format, for example **IN-DSK**.
- The China (Bilibili) sign-in window stays above the game.
- The launcher remembers muted music, and playlists start on a random track.
- Rebuilt the website in the launcher's design.
- **Help → Save Diagnostics…** now saves `environment.json` instead of `environment.txt`. It also adds the logs of the previous game session, the game's crash logs, and recent macOS crash reports of the launcher, Wine, and the game.

### Fixed

- The Home controls and the update dialog stay inside the window at every size.
- Preset gallery wallpapers load much faster and no longer time out.
- The largest official wallpapers now apply. Unusable images show support code **UI-IMG**.
- The "Wine configuration is being updated" window no longer appears after a runtime update.
- The Notices window no longer stays above other apps (Thanks to @darkwebdev, #118, #119, #120).
- Launcher music fades out once when the game window appears, and track titles stay correct.
- The **Needs attention** dialog responds while Settings is open.
- A slow Game Mode helper no longer blocks quitting.
- **Repair** of a complete game no longer fails with **IN-DSK**. It now needs free space only for the files it downloads.
- **Help → Save Diagnostics…** now finds the SDK logs of China, China (Bilibili), and Taiwan.
- Server artwork that fails to download now retries on its own instead of staying blank until a restart.

### Removed

- Removed the hidden `forceDisableRetina` setting. Choose **Standard** under **Rendering**, or start the game with `--no-retina`.

## [0.7.1] - 2026-10-19

### Changed

- **Dynamic Theme** picks the accent color from vivid details of the artwork more reliably. The launcher calculates existing theme colors again once.
- The control bar, the status line, and the **Installation** settings page no longer redraw completely on each download progress update. Only the progress indicators update.
- The preset gallery scrolls more smoothly. The launcher keeps decoded thumbnails and operator icons in memory and renders icons in the background.
- Settings shows one consistent download status, for example "Downloading · 42%" or "Verifying · 42%". Before the download size is known, it shows "Preparing download" instead of "Downloading 0%".
- Runtime 0.7.1 updates DXMT to 0.80-267 and removes the DXMT frame latency patch. Wine stays on 11.17.

### Fixed

- The game no longer leaks memory in the DXMT display queries. Runtime 0.7.1 releases the display color profiles and the AppKit objects of each query.
- The game no longer leaves a generic "exec" icon in the Dock's recent apps after it closes.
- The operator icon gallery lists newly released operators again. It reads the maintained ArknightsAssets character table instead of the archived one.
- Renamed and new operators replace the cached gallery list when the background refresh finishes. You do not have to reopen the gallery.
- If the Bilibili compatibility setup fails and cannot restore the original files, the launcher now reports the restore failure.

## [0.7.0] - 2026-10-14

### Added

- Added a **Branding** option in Settings and in setup. Turn it off to hide the server logo and its backdrop.
- Added a **Rendering** setting: Retina (default), MetalFX, or Standard.
- Added window sizes (**Fill screen**, **Compact**) and a fullscreen **Resolution** list; exact sizes stay available.
- Added an AI assistance note to the About page and the documentation.
- Added the missing third-party licenses and a script that generates the notices, checks them, and merges the runtime's license index.

### Changed

- Global, Japan, and Korea downloads now accept only `yo-star.com` hosts, including redirects.
- Updates from the three previous releases download only what changed.
- Repair and first-time file checks verify several files at once and finish faster.
- Downloads resume partial files first and start large files early, so the end of a download no longer waits on one large file.
- Installing a second server reuses identical files from an installed one instead of downloading them again.
- Wine environments share Wine's libraries with the launcher instead of copying them, saving about 560 MB per publisher on APFS drives.
- The bundled runtime is 64-bit only and no longer includes GStreamer or FFmpeg, roughly halving the app's size. Existing Wine environments drop their unused 32-bit libraries.
- Updated the pinned Wine and DXMT runtime to Arknights macOS Runtime 0.7.0, which carries its own license texts and notices.
- Settings adapts to small windows and shows the running operation, such as a download, at the bottom of the sidebar.
- **Game Mode** is greyed out with an explanation when Xcode is not installed.
- China and China (Bilibili) no longer need Canary Features; Taiwan remains a Canary server.
- Renamed **China — Bilibili** to **China (Bilibili)**.
- Windowed games use a **Window size** measured like macOS display resolutions; fullscreen uses a separate **Resolution**.
- The launcher now sizes the game by default.
- Everyone updating to 0.7.0 runs setup once more; returning players keep their window mode and rendering.
- **Fullscreen** is now the recommended window mode in setup.
- Rebuilt setup around six plain steps whose answers apply right away.
- The macOS cursor (formerly Canary Hardware Cursor) is now a regular **Cursor** setting.
- Regrouped Settings into **Game** and **Appearance**, with Game Mode, Wine synchronization, and the Metal HUD under **Game → Advanced**.
- Rewrote Settings and setup wording around the real option names: **Server**, **Display mode**, **Rendering**, **Cursor**, and **Resolution**. Technical details moved to tooltips.
- The app bundles one compact, compressed license file instead of many loose files, and the website publishes the full texts.
- Gallery tiles, search pills, sidebar items, and document links now animate when pressed.
- New wallpapers become searchable by operator or event without a launcher update.
- A failed storage migration at startup no longer locks the launcher. The launcher keeps the folders that moved, shows a **Retry** action, and continues startup after a successful retry.
- The installer and full updates are about a third smaller.
- Rewrote the help pages and guides in Simplified Technical English: shorter and easier to follow.
- Launcher animations pause behind Settings and dialogs, while the game runs, and in Low Power Mode.
- Play shows a still glow with one pulse when it becomes ready, instead of a continuous breathing glow.

### Removed

- Removed the Canary frame latency option; the game always uses the standard setting.
- Removed the test-server fallback wallpapers.

### Fixed

- Game helper windows, such as the China (Bilibili) sign-in, no longer leave a stray "wine" Dock entry.
- Fixed wrong game window sizes and fullscreen resolutions on Retina displays.
- Fixed the Dock icon shrinking into a grey frame shortly after launch on multi-display Macs.
- An announcement arriving during setup no longer hides setup ([#94](https://github.com/LuMiSxh/Arknights-MacOS-Client/issues/94)).
- Locally built launchers no longer treat the same published version as a blocking update.
- Setup steps slide in as intended, and each new step starts scrolled to the top.

## [0.6.1] - 2026-10-02

### Added

- Added an off-by-default Canary Hardware Cursor option that hides the game's PRTS cursor so the macOS hardware cursor can appear.

### Changed

- Repair verification progress appears in the HUD, Settings, setup, and developer preview; Pause stops file verification immediately.
- Updated the pinned Wine and DXMT runtime to Arknights macOS Runtime 0.6.1.
- Clarified that macOS 28 remains blocked by current launcher policy and that Legacy Game Test Mode guidance applies only to macOS betas.
- Canary runtime overrides now follow the packaged runtime's declared capabilities, with conservative defaults and saved preferences retained for legacy or unsupported runtimes.
- The Game Mode label no longer says Experimental.
- Extended the Canary Frame Latency range to 0–3 and kept the default at 3. Value 0 waits for the current GPU frame and may significantly reduce FPS or smoothness.
- One Canary permission check now governs region selection, installation, storage listings, playtime statistics, and setup; playtime region lists show only installed regions.
- Refined launcher and HUD motion with softer accents and outline pulses during launch, shutdown, updates, and file operations, while respecting Reduce Motion and Dynamic Type.
- Imported launcher and game icons keep their aspect ratio instead of being stretched to a square.
- Sped up documentation search and moved preset thumbnail decoding off the main actor so large artwork no longer blocks the interface.
- Launcher errors now show recovery steps, with technical details kept in logs; the developer preview uses the same dialogs, actions, and launch availability, replacing inline Rosetta controls.
- Launcher log entries are written in call order without suspending launcher work, and installation task ownership follows the active installation state.
- Clarified first-launch steps for ad-hoc signed, non-notarized releases, including Apple's app-specific Gatekeeper confirmation.
- Release packaging now rejects Sparkle appcasts and update archives that fail cryptographic verification against the tracked update key.
- The developer preview reuses one cleared preference store and data folder instead of leaving new ones behind on every run.
- Streamlined GitHub workflows, gave automated issues a shared label and layout, and let Sparkle signature checks accept OpenSSL 3 or newer.

### Fixed

- Large manifests now use bounded file handles; concurrent installs are serialized, resumed ranges and staged files are validated before promotion, and game files are replaced atomically.
- Paused and partial installations can be moved to Trash from Uninstall Game while idle.
- Download size labels stay aligned when the displayed percentage changes.
- Hardened networking: Yostar notices no longer load remote images, scripts, or stylesheets, and manifest and game-file requests require credential-free HTTPS. Taiwan requests remain restricted to verified CDN hosts.
- Fixed Bilibili payment pages getting stuck while loading by correcting Wine's handling of nested CEF windows, and added DirectWrite CJK font fallbacks for macOS systems using another language.
- Fixed Stop during Wine preparation and startup; it stays retryable and keeps prefix ownership until processes retire and `wineserver -w` confirms shutdown.
- Fixed Wine setup helpers and the game starting after app termination had taken ownership of shutdown.
- Fixed all launch options resetting when a single saved value is no longer supported; the remaining options are kept.
- Fixed China — Bilibili startup with Hardware Cursor enabled and hid the CN-specific PRTS cursor asset.
- Fixed China and China — Bilibili reset countdowns to follow China Standard Time (UTC+8), and refreshed countdowns for every installed client each minute while the region list is open.
- Fixed quitting: it now closes open notices, failure details, and Settings, and no longer blocks macOS logout, restart, or shutdown.
- Kept preset launcher, game, and source icons together when a later icon file commit fails.
- Fixed music controls staying disabled after the game interrupts playback, and kept custom music URLs and playlist IDs out of logs.
- Fixed Now Playing artwork not following launcher icon changes after the window was resized.
- Fixed older announcements reappearing once more than 100 announcements had been dismissed.
- Fixed announcements counting as seen before they were shown and still appearing after announcements were turned off in Settings.
- Fixed playtime statistics being overwritten when the saved file cannot be read, for example after a downgrade; the unreadable file is now kept as `playtime.json.unreadable`.
- Restored focus when dismissing mobile navigation with Escape and made enlarged Mermaid diagrams accessible modal dialogs.
- Fixed live contract summaries and monitor alerts rejecting Taiwan metadata checks.

## [0.6.0] - 2026-09-24

### Added

- Taiwan (Traditional Chinese) PC client support through Gryphline as a Canary region.
- Added runtime-loaded CN and China — Bilibili wordmarks with cached startup restoration and high-contrast rendering on dark surfaces.
- Separate Canary permissions for exposing the Taiwan and China clients, plus a per-client ACE Anti-Cheat warning before their first launch through Wine.

### Changed

- Hardened filesystem cleanup, recovery ownership, and cancellable background work against stale or invalid state.
- Improved checksum verification performance during repair.
- Reduced repeated work when preparing Wine prefixes, searching the Artwork gallery, and calculating storage sizes.
- Moved Rosetta 2 preflight failures from the home status area into the standard failure modal with Install Rosetta, Retry, troubleshooting, and report actions.
- Split runtime compatibility controls into independent ACE Compact, shared CEF, and Bilibili CN flags.
- Updated the pinned Wine and DXMT runtime to Arknights macOS Runtime 0.6.0.
- Removed the regressing experimental Wine/DXMT runtime performance toggle; the independent DXMT frame-latency control remains available behind Canary Features.
- Improved handling of nested China — Bilibili browser dialogs; payment-flow verification remains pending.
- Refined launcher controls, Settings, documents, and dialogs with consistent spacing, shared surfaces, dynamic theming, and progress-aware HUD treatment.
- Improved launcher state feedback and update presentation while pausing decorative motion when the window is inactive.
- Named runtime logs after Arknights and their publisher.
- Rewrote the installation, troubleshooting, storage, and macOS compatibility guides.
- Redesigned the website to match the launcher.
- Improved developer preview controls and centralized builds against the active macOS SDK.

### Removed

- The launcher now ships in English only; removed German localization and language preferences.

### Fixed

- A download on a fast connection can no longer outpace a slow disk and grow in memory without limit.
- Fixed the China — Bilibili notice helper lingering as a separate Dock entry after its game window closes (#80).
- Removed a leak and a per-frame window-server query from the helpers injected into the game and its notice window.
- Preserved China and China — Bilibili access and region selection when upgrading with Canary Features enabled, while respecting explicitly disabled China access.
- Prevented the floating Settings footer from covering content.
- Increased Liquid Glass surface contrast on macOS 27 while preserving accent-colored text on buttons, selects, and inputs (#78).
- Keep native Settings and onboarding toggles on the current macOS geometry by linking app builds against the active SDK while retaining the macOS 15 deployment target.
- Allowed Sparkle to finish installing launcher updates by honoring its quit request once active game and file operations have ended, even while the update dialog is open.
- Selected the Xcode macOS SDK explicitly when compiling the x86_64 PlatformProcess window bridge, avoiding macOS 27 Command Line Tools linker errors.
- Fixed macOS 27 SwiftPM resource packaging and test execution so bundled assets remain available and Swift tests run normally.

## [0.5.2] - 2026-09-14

### Added

- An opt-in Canary toggle for experimental Wine/DXMT runtime performance changes at the next game launch.
- Wallpaper counts to the Artwork gallery's category filter, plus an Operators submenu listing every operator featured in official wallpapers, sorted by how many they appear in (Thanks to @darkwebdev, #73).
- The artist and curated tags to a wallpaper's hover tooltip in the Artwork gallery (Thanks to @darkwebdev, #73).

### Changed

- Updated runtime build inputs to newer WineCX and DXMT revisions and the dappermint 4.6.8 base archive.
- Made the Notices companion modal while open, centering it once over the game and restoring the game's prior input state when it closes.
- Reorganized onboarding around a concise System Check, moved Canary controls into their relevant settings, added loading skeletons, and added confirmation before skipping setup.
- Replaced the Storage overview's "Calculating…" text and the gallery's loading spinner with a stable-sized neutral skeleton.
- Matched the Artwork gallery search field to the type filter's capsule surface and focus treatment.
- Limited Artwork gallery search suggestions to tag/word completions, no longer suggesting whole wallpaper titles as chips.
- Made running games follow macOS audio-output changes by default and removed the Canary toggle.
- Reused recent Storage Settings measurements, skipped redundant Dynamic Theme accent/icon work, and debounced background-music URL reloads while editing.

### Fixed

- Fixed a DXMT device-initialization bug in the local runtime candidate that could crash game startup or leave internal compute pipelines missing.
- Prevented the Notices helper from briefly showing a separate Dock icon when opening.
- Fixed China — Bilibili sign-in so its login and captcha windows render, accept input, and stay accessible above the game.
- Fixed Canary client install sizes displaying as raw megabyte values and segmented controls expanding to the full settings-row height or using uneven pills when a label wraps.
- Made closing the launcher with the red traffic-light button terminate the app instead of leaving it suspended.
- Fixed the launcher taking close to a second to show its cached wallpaper and logo on every launch, caused by an unnecessary app icon re-persist and a slow first-time font lookup blocking the main thread.
- Fixed the Dynamic Theme launcher icon rendering the wrong hue (e.g. blue instead of green) from incorrect color-space math in the icon tinting.
- Fixed embedded troubleshooting links to publisher support so they no longer point to the stale `/help/README/` route (#75).

## [0.5.1] - 2026-09-06

### Added

- Added Hypergryph support actions for China and China — Bilibili account, payment, and game-service issues.
- Added fuzzy full-text search across project documentation with direct links to matching pages and sections.

### Changed

- Clarified publisher-region ownership, publisher-neutral payment routing, and client-specific embedded login-window guidance.
- Made the daily reset pill show the selected client's reset at a glance and expand to list and switch between every installed client's reset time.
- Widened the documentation layout to improve search-result and support-content readability.

### Fixed

- Allowed quitting while Settings is open without dismissing active prompts (Thanks to @darkwebdev, #68).
- Made the expanded daily reset pill fit its regional content and removed its inconsistent row-hover backgrounds.
- Reduced wallpaper thumbnail memory and download usage with bounded decoding and the live Fankit CDN resize request (Thanks to @darkwebdev, #67).
- Prevented Artwork gallery crashes in packaged builds by loading wallpaper tags from app resources (Thanks to @darkwebdev, #70).
- Restored removable tag filters in Artwork gallery search (Thanks to @darkwebdev, #71).
- Made Escape dismiss the launcher update prompt consistently with its Later action (Thanks to @darkwebdev, #69).

## [0.5.0] - 2026-09-03

### Added

- Smoothed game-download speed and remaining-time estimates that account for resumed files, retries, stalls, and checksum recovery (#48).
- The China and China — Bilibili clients behind Canary Features, with separate installations and the same native install, update, repair, storage, playtime, and launch flow as other regions.
- Region-specific official Global, Japan, and Korea wordmarks with isolated runtime caches, startup restoration, localized text fallbacks, and simplified presentation (#37).
- An opt-in Canary Features gate in Settings for containing unfinished functionality without changing the default launcher experience.
- Language switchers to onboarding and Settings for the system default, English, and German.
- A reviewed German translation with English fallback, immediate language redraws, complete native UI coverage, and automatic support for macOS per-app language preferences (#38).
- Donate button for people who want to support the project.
- Dock shortcuts for starting an installed regional client or opening Settings (#46).
- Typo-tolerant preset gallery search with compact suggestions and searchable operator and official-wallpaper metadata.
- Wallpaper type filters and curated tag and title-word suggestions for official artwork presets, plus a monthly workflow that files newly untagged wallpapers (Thanks to @darkwebdev, #61).
- Canary controls for following macOS audio-output changes during play and selecting DXMT's one-to-three-frame latency limit.
- Stable word-based error codes with bundled troubleshooting guides, direct website links, safe report context, and guarded Retry and Repair actions (#57).
- Local playtime statistics with all-time and per-region totals, seven- and thirty-day summaries, a latest-session view, and confirmed local reset (#50).
- Storage overview in Settings with independent installed-region rows, right-aligned usage values, shared runtime data, recreatable caches, diagnostic logs, and targeted cleanup actions (#43).
- Sparkle launcher updates with signed appcast and ZIP release artifacts, while retaining ad-hoc macOS signing (#53).
- A static project website built from the repository documentation, with safe Markdown rendering, base-path-aware navigation, canonical and social metadata, and GitHub Pages release deployment (#56).
- Network-isolated Swift unit and integration levels, a fixture-backed onboarding-to-install workflow, uv-locked pytest coverage for repository scripts (#42).
- Weekly live-contract monitoring for every supported Yostar region (#39).
- A SwiftPM-compatible String Catalog workflow that validates shipping translations and generated localization resources without requiring an Xcode project (#38).

### Changed

- Made runtime archive downloads size-bounded and safely resumable only while their strong ETag still matches.
- Allowed larger official manifests within the bounded installation state, and kept shared game-service and fallback errors provider-neutral and in the selected app language.
- Hardened game configuration and manifest parsing, runtime metadata, compatibility markers, symlink handling, executable names, byte totals, disk-capacity checks, HTTP redirects, and Wine's executable search path.
- Runtime is now pinned to a custom WineCX and DXMT build from [this repo](https://github.com/LuMiSxh/Arknights-MacOS-Runtime).
- Moved runtime build, update, and provenance automation into the dedicated runtime repository (#47).
- Accepted the runtime-owned launcher alias and Wine 11 audio-driver layout when preparing the pinned runtime.
- Unified launcher presentations through one sheet and overlay arbiter, improved Reduce Transparency and Dynamic Type behavior, and kept new native UI copy translated in English and German.
- Limited the main activity status to game and runtime operations instead of replacing it with customization, cache, or Settings success messages.
- Made launcher modals consistently rounded and responsive to the current window size, and let announcement and launcher-update popups fit their content while preserving scrolling for long messages.
- Improved keyboard dismissal, VoiceOver labels, reduced-transparency surfaces, reduced-motion feedback, and German text wrapping (#40).
- Moved expensive artwork processing and installation-state inspection behind bounded background operations with explicit request ownership.
- Loaded smaller CDN-generated gallery thumbnails when an official wallpaper has no dedicated preview image.
- Moved standard game and Wine-prefix locations into publisher-based folders and added a resumable, start-blocking migration for existing default paths; custom locations remain unchanged.
- Split release statistics into manual DMG and Sparkle update downloads, with combined per-release totals and rates.
- Refactored the root launcher model into feature controllers with explicit, narrow dependencies and shared game-domain and configuration contracts (#52).
- Indented subprocess output under its owning repository-script status line.
- Hardened GitHub Actions with per-job timeouts and permissions, stale-run cancellation, dependency caching, workflow linting, and provenance attestations for release artifacts.
- Centralized product, package, localization, and release metadata in `Info.plist` and the evaluated SwiftPM manifest, and promoted `runtime.json` to schema v2.
- Consolidated repository scripts into one locked uv project, isolated packaging-only tools in their own dependency group, and removed single-use helpers and low-value wrapper tests.

### Fixed

- Kept the shared Wine prefix owned until prefix-wide shutdown, preserved the originating region and failure across retries, and made stop, cancellation, and early process-exit cleanup deterministic.
- Prevented stale artwork, logo, icon, preset-cache, metadata, and theme work from overwriting a newer region or user selection.
- Prevented late branding responses from replacing the selected region's logo (#37).
- Matched the clickable areas of themed text fields and compact version and music HUD pills to their visible surfaces (Thanks to @darkwebdev, #60).
- Prevented Settings, onboarding, popup, failure, and Rosetta presentations from masking one another.
- Rejected incomplete wallpaper downloads instead of displaying partially decoded images.
- Accepted unusually large official wallpapers while preserving bounded image validation.
- Restored older official wallpapers whose Fankit entries wrap image URLs in single-element arrays (Thanks to @darkwebdev, #54).
- Kept music and Now Playing state isolated from stale player callbacks and private MediaPlayer queues.
- Kept music Play and Pause controls synchronized when the embedded player reports a delayed state from an earlier action (Thanks to @darkwebdev, #51).

## [0.4.1] - 2026-08-22

### Changed

- Locked launch-only display, Metal HUD, Game Mode, and Wine synchronization settings while a game session is starting or running, and recorded the selected launch configuration in diagnostics.
- Scrolled the current song title only when it is too wide for the music HUD, while preserving a static truncated title when Reduce Motion is enabled.
- Added the Yostar API operation, region, endpoint, HTTP status, and decoding phase to launcher logs without exposing request authorization or response bodies.

### Fixed

- Accepted the official leading-slash convention in game manifests while preserving installer path-containment protections, restoring installs, updates, and repairs for every region (Thanks to @NemesisHoshiko, #36).
- Rejected manifest collisions with installer-owned files and stopped oversized download responses before they can grow temporary files beyond their declared size (Thanks to @NemesisHoshiko, #36).
- Kept installation progress accurate when a checksum failure removes a partial download before retrying.

## [0.4.0] - 2026-08-21

### Added

- Free-space validation before game installation or updates.
- Functional Rosetta 2 preflight and guided installation during setup and launch, including macOS 27 upgrade and Legacy Game Test Mode diagnostics (Thanks to @Sorula2079, #33).
- An optional Metal Performance HUD for native FPS and GPU diagnostics.
- An experimental Game Mode integration that requires the full Xcode app.
- An experimental Danger Zone control for switching new game launches between MSYNC and ESYNC.
- A resumable setup assistant for first installs and 0.3.x upgrades, with update preflight, background installation, and guided settings.
- A Settings Danger Zone for resets, Wine-prefix maintenance, migration, and game removal.
- Optional game-version, server-time, and daily-reset indicators above the Play controls.
- Expandable game-version details with a manual update check.
- Floating HUD pills for region, game version, reset time, and background music.
- Native macOS 15–25 fallbacks while preserving Liquid Glass on macOS 26 (Thanks to @Mickhasinsomnia, #29).
- Custom launcher icons with normalized Dock sizing (Thanks to @RadioNoiseE, #24).
- Drag-and-drop selection for launcher artwork and icons.
- Dynamic Theme colors for controls, HUD elements, and compatible launcher icons.
- Dedicated galleries for official wallpapers and paired Launcher/Game operators, with bounded downloads and caching (Thanks to @darkwebdev, #30; @RadioNoiseE, #24).
- Linked operator presets with a framed Launcher treatment and a simple character Game icon.
- Custom game icons and a normalized "Use Default" option that preserves the original Arknights icon.
- Optional YouTube background music with shuffled playlists, synchronized track titles, volume controls, and now-playing links (Thanks to @darkwebdev, #27).
- Expandable now-playing controls with deterministic playlist navigation and compact mute or volume adjustment (#27).
- Dedicated support actions for GitHub launcher reports and Yostar account, payment, or game-service issues.
- Version-range and display-window options for announcement management.
- Cache cleanup for DXMT shaders, the embedded browser, and downloaded gallery assets.
- Recipe-download tracking in release statistics.

### Changed

- Hardened installer paths, temporary-file handling, and manifest conflict detection.
- Updated the bundled WineCX 11.15 and DXMT 0.80 runtime to the maintained dappermint build `4.5.118`.
- Reduced DXMT logging to error-only output outside diagnostics.
- Matched the launcher's resolution choices to the options offered by the official PC client.
- Made segmented controls consistently honor dynamic and Danger Zone tint colors across supported macOS versions.
- Reorganized Settings and moved music controls into a dedicated Audio section.
- Polished Settings with right-aligned actions, clearer descriptions, and better-positioned scrollbars.
- Attached destructive confirmations directly to their initiating Settings controls.
- Unified popups and bundled-document sheets with the Settings visual language.
- Enlarged the main Settings control.
- Reworked launcher and music lifecycle handling around explicit hierarchical state machines.
- Made prominent button text adapt to the sampled accent's luminance.
- Replaced silent filesystem and process failures with contextual logging or visible errors.
- Kept potentially private log excerpts out of pre-filled GitHub issue URLs.
- Split large UI and service types, centralized limits, and expanded runtime documentation.
- Consolidated development commands, preview scenarios, formatting, and script output.

### Fixed

- Prevented repair, relocation, cache maintenance, and uninstall operations from modifying game files while Arknights is active.
- Made concurrent downloads, Wine helper cancellation, and music player replacement resilient to stale asynchronous work.
- Kept the Notices window above fullscreen gameplay and synchronized while dragging (Thanks to u/Fukksaks5th, #19).
- Prevented the first Notices click from briefly flashing the game during focus handoff (#26).
- Reapplied normalized Wine scrolling on every launch to prevent excessive trackpad speed (Thanks to @darkwebdev, #28).
- Kept running games stoppable when a background refresh or unrelated Settings action reports an error.
- Left-aligned the expanded version text consistently with the music HUD.
- Loaded cached artwork immediately, kept it visible while switching regions, and avoided transitions when the server artwork is unchanged.
- Matched launcher and game icon Dock footprints to native macOS apps (#24).
- Applied custom launcher icons consistently in the Dock, Finder, Spotlight, and macOS Now Playing surfaces.
- Prevented a launch-time crash when macOS requests Now Playing artwork from its MediaPlayer queue.
- Corrected the launcher update status shown in Settings.

## [0.3.0] - 2026-08-17

### Added

- Support for the Japan and Korea Arknights PC clients alongside Global, each installed, updated, and launched independently. Switch regions from Settings → Installation, or from the region switcher in the main window once more than one region is installed.
- A "Report a Problem" button in Settings and on launch failures that opens a pre-filled GitHub bug report with your launcher version, macOS and chip details, and a recent log excerpt.
- Separate `unity.log` and `chromium.log` files for the game and its embedded browser, kept apart from `wine.log` and reachable from the same Logs button in Settings.
- New troubleshooting instructions for development to locate logs faster.

### Changed

- Restored PayPal browser-challenge compatibility by disabling WebGL, GPU rasterization, and accelerated 2D canvas in the embedded browser, while keeping GPU compositing enabled for rendering speed; credit card and PayPal payments have now both been observed to work (Thanks to @darkwebdev).
- Consolidated the Vuplex and PlatformProcess compatibility shims onto one shared file-swap engine, without changing their install or restore behavior.
- Redesigned Settings with clearer grouping, consistent glass and cyan-accented controls, and working hover feedback throughout.
- Expanded launcher and Wine diagnostic logging with clearer detail for troubleshooting, including why a Wine prefix migration ran or was skipped.
- Centralized scattered timeouts, buffer sizes, and retry counts into a single constants file.

### Fixed

- Slowed touchpad scrolling in-game to match Windows mouse-wheel speed (Thanks to u/herr-tibalt).
- Integrated the separate Notices helper with macOS windowing so it remains interactive, stays out of the Dock, and follows the game across window moves and Spaces (Thanks to u/No_Entrepreneur_6542).
- Mapped Command to Control in Wine so standard macOS copy and paste shortcuts work in the in-game browser, and fixed a separate copy-paste sync timeout under Wine.
- Fixed a Chromium sandbox crash in the embedded browser by stubbing the full set of Windows AppContainer APIs it requires, instead of only the one used for OAuth popups (Thanks to @darkwebdev).
- Fixed launcher background artwork and branding decoding failing when regional APIs (such as Japan or Korea) return empty URLs for privacy policies or user agreements.

## [0.2.0] - 2026-08-16

### Added

- High-resolution rendering for sharper game and login-browser output on HiDPI displays.
- Native release-note popups
- Repository hosted one-time announcements
- Isolated (development) UI-state simulator

### Changed

- Replaced per-byte game downloads with buffered streaming and loaded independent launcher metadata in parallel.
- Restored paused downloads as a Resume state and counted existing partial files in progress.
- Made Wine prefix updates and game compatibility components resumable, idempotent, and removable across launcher versions.
- Kept DXMT shader data in the isolated persistent cache and added detailed runtime-stage timings to diagnostics.
- Enabled Chromium GPU compositing while retaining Vuplex's stable CPU texture transfer.
- Used Arknights cyan consistently for active Settings switches and text links.
- Filled draft GitHub Release notes from the matching changelog section.
- Required releases to be built from merged `main` with matching changelog and app-bundle versions.
- Replaced the mixed shell and Python build scripts with uv-managed Python tooling and clearer command output.

### Removed

- Repeated Wine registry processes and no-op prefix writes from normal game launches.

## [0.1.0] - 2026-08-15

### Added

- Resumable game installation, updates, repair, removal, and independent update checks.
- Self-contained DMG with a verified Wine 11.15 and DXMT 0.80 runtime.
- Windowed, borderless, and fullscreen launch options with resolution controls.
- Working in-game web login through a bundled Vuplex compatibility shim.
- Isolated Wine data, native game controls, `Command-Q` support, and launcher/Wine logs.
- Native Apple Silicon launcher for the official Global PC client on macOS 26 and newer.
- Native Liquid Glass interface with official branding, notices, custom artwork, and settings.
- Reproducible local packaging and manually triggered GitHub draft releases.

[unreleased]: https://github.com/LuMiSxh/Arknights-MacOS-Client/compare/v1.0.9...HEAD
[1.0.9]: https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/tag/v1.0.9
[1.0.8]: https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/tag/v1.0.8
[1.0.7]: https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/tag/v1.0.7
[1.0.6]: https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/tag/v1.0.6
[1.0.5]: https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/tag/v1.0.5
[1.0.4]: https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/tag/v1.0.4
[1.0.3]: https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/tag/v1.0.3
[1.0.2]: https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/tag/v1.0.2
[1.0.1]: https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/tag/v1.0.1
[1.0.0]: https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/tag/v1.0.0
[0.7.1]: https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/tag/v0.7.1
[0.7.0]: https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/tag/v0.7.0
[0.6.1]: https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/tag/v0.6.1
[0.6.0]: https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/tag/v0.6.0
[0.5.2]: https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/tag/v0.5.2
[0.5.1]: https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/tag/v0.5.1
[0.5.0]: https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/tag/v0.5.0
[0.4.1]: https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/tag/v0.4.1
[0.4.0]: https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/tag/v0.4.0
[0.3.0]: https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/tag/v0.3.0
[0.2.0]: https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/tag/v0.2.0
[0.1.0]: https://github.com/LuMiSxh/Arknights-MacOS-Client/releases/tag/v0.1.0
