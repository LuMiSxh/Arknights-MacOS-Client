---
title: Design
description: Interface and interaction principles for the native macOS launcher
order: 20
---

# Design

The launcher must feel like a current macOS app first, and an Arknights launcher second. Build every surface from `LauncherTheme` (colour), `LauncherTokens` (spacing, radius, size, type), `LauncherMotion`, and `AdaptiveGlass`. A feature that needs a different interaction contract owns its component.

## Wording

- Sentence case for subtitles, panel headers, row labels, rail captions, setup questions, and dialog titles. Title Case for buttons and menu items. Keep capitals in feature names such as Game Mode and Battery Saver.
- No period at the end of a label, header, subtitle, or dialog title. Paragraphs keep periods.
- Start every button with a verb. Add "…" only when the button opens something that asks for input or confirmation. A button that opens a browser, Finder, or Mail has no ellipsis and carries an external-link icon.
- A switch label is a noun phrase naming the feature. Its detail says what On does.
- User terms: server, game environment, runtime, sign-in window, and the game. Developer terms (Wine, DXMT, prefix, `gamepolicyctl`, partial files, registry) appear only in a control that selects that technology, in the Runtime page's **Details** panel, in collapsed expert panels, or once as "(Wine prefix)" in a game environment confirmation.
- Use one name per concept, and different names for adjacent levels (a page and its panel). A setup rail label equals its page title, and a setup question header equals its Settings row label.
- A destructive confirmation names the scope it changes: the server, the runtime, or the game environment.

## Explanations and errors

- Give a row a detail when its label does not make the effect obvious: one or two present-tense sentences, starting with what the control does.
- Never put information needed to choose correctly only in a tooltip, such as permissions, restarts, or data loss.
- Every disabled control shows its reason in the same panel, phrased as something the user can do ("Quit the game to change these settings."). One activity-to-reason mapping supplies the text.
- A saved choice that became unavailable stays selectable as `<Name> (unavailable)`.
- Show a failure inline under the step or row that failed. It states what happened, what to do, and the **Support code**. A blocking failure also shows **Needs attention** and **Show Details** in the control bar, without repeating the error text.
- When the saved data layout cannot be read, show a blocking startup failure with **Retry** and the help actions.

## Controls

- Danger (red) is only for actions that lose data or sign the user out. They use the danger tone, `role: .destructive`, an ellipsis, and a confirmation titled `<Verb> <object>?` with Cancel as the default.
- A risky but reversible change uses the warning tone and a confirmation. A recoverable action, such as clearing a cache, stays neutral.
- Every destructive action sits in its page's **Danger zone**, last on the page. So does every runtime-level override that can break launching, such as **Runtime choice**, although it destroys nothing.
- A row has at most two buttons. Move further choices into a menu.
- Switch for on or off, segmented control for up to three short options, menu for the rest.
- Hide a dependent setting while its parent is off. Disable it with a reason when something outside it blocks it.
- A panel shows at most six rows. Hide a panel that has no working controls.
- Name the page and panel in every `docs/help` path. A rename updates `docs/help`, this page, `CHANGELOG.md`, and setup in the same change.
- Show an override's effective value in the row's detail.

## Setup

- Setup starts no download until the server, runtime, and install location are chosen. Downloads and runtime installs start only in the Install step.
- Accepting every default produces a working setup. Setup asks only what matters for the first launch (Server, Install, and Preferences) and leaves advanced options in Settings.
- Every choice applies at once, with the same actions as Settings.
- **Back** never cancels work.
- A rerun after a release explains why it is required, reuses current choices, and hides Skip Setup until the user finishes.
- Ask macOS for notification permission only when the user turns on a reminder or the **Download finished** notification.
- The Install step shows the required size and the free space, and turns the line into a warning when the drive is too small.
- Every download surface (Home, Settings, setup rail) words speed, remaining time, and stalls through `DownloadProgressFormatting`. The estimate hides while the rate is unknown or stalled.
- Verify Intel execution in the Install step, and never present Legacy Game Test Mode as a stable-OS step.
- Failures of setup-started work show inline while setup is visible. Home shows a pending failure when setup closes.
- Route launcher, compatibility, and embedded-browser reports to the GitHub form, and account, payment, and game-service issues to the [publisher support routing table](../help/ak/README.md#publisher-support-routing).

## Home

- The artwork fills the window under the traffic lights. Add no title strip.
- One control bar shows the current state, the version, and one primary action. Download progress appears in the same bar. Use crisp strokes only, with no blurred glow.
- Show no completion message after an install.
- The state selects the action: install or resume, pause, update, set up runtime, play, or stop. Update checks never download game data. **Play** stays disabled until the selected runtime is installed and the server is ready.
- After a runtime update, the launcher refreshes game environments in the background without status. **Play** stays enabled and cancels the refresh.
- Each server owns its game directory and installed manifest, and Home shows only the active server.
- Home has its own colour scheme, independent of the Appearance setting. Automatic follows the artwork: the score mixes median brightness of the whole image with the median under the controls, and two thresholds keep the previous choice so the scheme does not flicker.

## Visual language

- Read every colour from a `LauncherTheme` role. Write no colour literal in a view.
- The accent comes from the artwork and marks the primary operation, progress, selection, and interaction highlights. Keep secondary actions, status text, surfaces, and borders neutral. Do not tint neutrals with the accent hue or use accent-coloured shadows.
- Use `LauncherVisuals.cyan` only when no artwork accent exists.
- Keep warning and danger panels on neutral backgrounds. Semantic colour goes only on the header, icon, edge, and relevant actions.
- Guard every macOS 26 Liquid Glass API through `AdaptiveGlass.swift`. macOS 15 to 25 use a translucent material instead.
- Do not place blurred blobs behind text. Use a scrim sized to the content.
- Use radius tokens only. A nested radius equals the outer radius minus the padding, with a 4 pt minimum. Keep every margin, padding, and gap on a 4 pt grid.
- Use regular and medium weights, and semibold only for rare emphasis. Never use a weight change to show selection. Write no `.system(size:` in a view.
- `AdaptiveSegmentedControl` handles every segmented selection. Every segment has a text label, and icons are all or none.

## Motion

- `LauncherMotion` is the only motion source. Views use no raw curves, springs, or durations.
- Springs have at most 0.15 bounce. A hovered control changes surface or opacity, never scale or position.
- The primary action shows at most one ambient effect: a still halo with one arrival pulse, only for an enabled Play.
- Use the `.replace` symbol effect, never `.magic`. Determinate progress stays linear.
- `ContinuousMotion` drives all continuous decorative motion. Add no other timer or animation loop. `DecorativeMotionVisibility` closes its gate when the app is inactive or hidden, the window is not visible, the game runs, or Low Power Mode is on. Reduce Motion also freezes the loops.

## App shell

- The **Game** menu holds **Play**, **Stop Game**, and **Take Screenshot**. Each item calls the action that the Home and Dock controls use, and it is disabled when the action does not apply.
- A user-initiated quit while the game runs asks **Quit** or **Cancel** in an alert, because quitting stops the game. Logout, restart, shutdown, and Sparkle update quits never ask.
- Game download progress appears as a whole-percent Dock badge and in the menu bar status line. The badge changes once per percent and clears when the download ends.

## Accessibility and input

- Give every icon-only control an accessible label that matches its visible action.
- Use semantic controls, never gesture-only or hover-only actions. Return and Space never start Play or Install from an unrelated focused control.
- Support Reduce Motion, Reduce Transparency, Differentiate Without Colour, VoiceOver, Full Keyboard Access, and large text.
- Let labels wrap. Never truncate a label when that hides the operation or the error name.

## Reviewing a UI change

Use the debug simulator. Check an empty server, an installed server, an active operation, and a failure with its recovery path. Repeat with keyboard navigation, VoiceOver, Reduce Motion, and large text.

## Artwork, notices, and icons

- The default image comes from the official Global launcher configuration and is cached locally. The service exposes one active image, so do not build a carousel from historical CDN URLs.
- When no artwork is available, Home shows the bundled commissioned artwork with the fallback accent. It is the only artwork a release bundles.
- **Use Default** offers **Server Artwork**, which removes the custom artwork, and **Launcher Artwork**, which saves the bundled artwork as custom artwork so server refreshes keep it.
- Do not bundle official wallpapers in public releases. The [Global Fan Kit terms](https://www.arknights.global/fankit/precautions) do not clearly permit redistribution inside third-party software.
- Show an official notice's HTML as native formatted text, once per app launch. Never run notice content in a web view.
- The shipping icon is the commissioned silhouette artwork, full bleed in the squircle. Dynamic Theme rotates its glow hue. It is an Icon Composer document packaged as an asset catalog, which stops macOS 26 from placing a legacy ICNS on a gray backing plate.
- Dynamic Theme recolours only the Launcher icon, never the Game icon. A custom image replaces one destination and ends automatic preset refreshes.
- Never patch icon resources inside `Arknights.exe`. For **Use Default**, the Wine game process keeps the original executable icon, and the runtime draws it on the 412/512 grid with rounded corners when **Rounded Dock icon** is on.
