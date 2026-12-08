---
title: Design
description: Interface and interaction principles for the native macOS launcher
order: 20
---

# Design

The launcher must feel like a current macOS app first, and an Arknights launcher second.

## How it looks and works

- Home fills the window. The artwork or video runs under the traffic lights, Branding sits at the upper left, Settings at the upper right, and one control bar at the bottom states the current operation and starts it. Status pills, such as the version and server time, sit above the bar.
- The control bar shows download progress in place, with a progress rail along its outer edge. It expands while a pill or the progress surface needs room.
- Settings is a sheet sized from the window within `AppConstants.Settings` limits. Its rail groups pages by owner: the active game's pages first, Runtime among them, then Launcher pages, then Support. Pages are stacks of quiet glass panels.
- Setup takes over the Home window: a rail on the left, one task per page on the right.
- A failure shows inline under the step or row that failed. A blocking problem also puts **Needs attention** and **Show Details** in the control bar, without repeating the error text.
- The Dock menu offers the same primary actions as Home, one per installed server.
- Every surface takes its colour from `LauncherTheme`, its spacing, radius, sizes, and type from `LauncherTokens`, its motion from `LauncherMotion`, and its glass from `AdaptiveGlass`. The accent comes from the artwork. Reuse these shared types; a feature that needs a different interaction contract owns its component.

## Wording

- Sentence case for page subtitles, panel headers, row labels, rail captions, setup questions, and dialog titles. Title Case for buttons and menu items. Keep capitals in feature names: Game Mode, Battery Saver, Dynamic Theme, MetalFX, Discord.
- No period at the end of a label, header, subtitle, or dialog title; a dialog title may end with "?". Paragraphs keep periods.
- Start every button with a verb. Name the object when the row has another action or the action is destructive.
- Add "…" only when a button opens a dialog, sheet, or panel that asks for input or confirmation. A button that opens a browser, Finder, or Mail has no ellipsis and carries an external-link icon.
- Repeat the trigger text, without "…", as the main button of a confirmation.
- A switch label is a noun phrase naming the feature. Its detail says what On does.
- User terms: server, game environment, runtime, sign-in window, and the game. Name the runtime architecture when it matters. Use one term per concept: rail, page, panel, row, dialog, setup, docs.
- Developer terms (Wine, DXMT, prefix, gamepolicyctl, partial files, registry) appear only in a control that selects that technology, in the Runtime page's **Details** panel, in collapsed expert panels, or once as "(Wine prefix)" in a game environment confirmation. Explain such a control in user terms.
- Write sizes and times as "120 FPS", "1280 × 720", "50%", and "04:00 server time". Format byte sizes with `ByteCountFormatter` and show "None" when nothing is stored. Write "and", not "&". Use the typographic apostrophe (’).
- Settings rail page names and captions are single words. A setup rail label equals its page title exactly and may wrap. Give each setup question header the same text as its Settings row label.
- Use different names for adjacent levels: a page and its panel, and a panel and its only row.
- Write the version as "Version 1.2.3", without a "v" prefix. Use one label for each action. A danger zone or destructive confirmation names the scope it changes: the server, the runtime, or the game environment.

## Explanations

- Give every row a detail when the label does not make the effect obvious: one or two present-tense sentences of 25 words or fewer, starting with what the control does.
- Never put information needed to choose correctly only in a tooltip: permissions, restarts, when changes apply, data loss. A tooltip gives background only, in 40 words or fewer.
- State a fact that applies to every row of a page or panel once, in a page note or a panel footnote.
- Add one **Learn more** link to a panel that needs a longer explanation, pointing at the matching page in `docs/help`.
- **Runtime** is the user term for the files that run the game. Name it (x86_64 or ARM64) when a choice or state depends on it, and do not explain it with Wine internals. An advanced display or compatibility option names the technology it controls, such as MetalFX or Wine sync.

## Layout and controls

- Label and detail sit on the left of a row, the control at the trailing edge. Other text inside a panel uses the shared footnote component.
- A row has at most two buttons. Move further choices into a menu.
- Switch for on or off, segmented control for up to three short options, menu for other choices. Use native controls first, then the shared components in `Sources/ArknightsCore/Shared/UI/Components`; create a custom control only for a different interaction contract.
- A dependent setting sits directly below its parent. Hide it while the parent is off, and disable it with a reason when something outside it blocks it.
- Danger (red) is only for actions that lose data or sign the user out. Such an action always uses the danger tone, `role: .destructive`, an ellipsis, and a confirmation.
- A risky but reversible change uses the warning tone and a confirmation. A recoverable action, such as clearing a cache, stays neutral.
- Title a confirmation `<Verb> <object>?` and name its scope. Say what is lost and what stays, in two sentences or fewer. Cancel is the default.
- Accent marks the primary action. A normal button may carry an accent hint, such as an icon. Accent buttons have no per-screen limit.
- Use a quiet modal header with a hairline rule. Modal actions sit in a floating footer with one default action and neutral dismiss and support actions, on a second row when they do not fit. The current operation owns the only prominent action colour.

## Disabled, busy, and errors

- Every disabled control shows its reason in the same panel: a detail swap, a panel footnote, or one page banner when the whole page is locked.
- Write each reason as something the user can do, such as "Quit the game to change these settings." Take every reason from one activity-to-reason mapping.
- Disabled controls look disabled, including switches, sliders, and tinted buttons.
- A saved choice that became unavailable stays selectable as `<Name> (unavailable)`, with a detail that says what happens instead.
- A busy button changes its label, such as to "Checking…", and keeps its width. Disable only that button.
- Show a failure inline under the step or row that failed, using the shared inline failure component. It states what happened, what to do, and the **Support code**.
- Show a blocked macOS permission as a status row directly under the feature it blocks, while that feature is on or while a denial turned it off. The row has a warning icon, a sentence-case label without a period, and **Open System Settings**.
- When saved data cannot be migrated, show a blocking startup notice with a sentence-case title, one sentence of action, and only the actions that resolve it, such as **Delete Data Folder** and **Quit**. No ordinary dismissal.

## Settings pages

- Order panels on each page: most used first, then an optional collapsed advanced panel, then the **Danger zone** last. Every destructive action sits in its page's **Danger zone**. A menu picker there tints its chevron chip with the danger role, not the accent.
- A panel shows at most six rows; split a larger panel by user task. Hide a panel that has no working controls.
- Page actions stay inside the page. The floating footer holds only **Done**.
- Name the page and panel in every `docs/help` path. A rename updates `docs/help`, design.md, `CHANGELOG.md`, and setup in the same change.
- When an override changes a row's effective value, show that value in the row's detail.
- The rail holds the active game's pages first. For Arknights: Game, Installation, Runtime, Storage, and Playtime. Then Launcher: Appearance, Integration, and Updates. Then Support: Help, About, and Developer in debug builds. The rail strip also shows the current game operation and a runtime install, with the Runtime page's title.
- Group related controls in quiet glass panels. Switch pages without transitions, and mark the selected rail row with the accent. Game opens first; later, Settings returns to the last page while the app runs.
- Keep warning and danger panels on neutral backgrounds; semantic colour goes only on the header, icon, edge, and relevant actions. Read every semantic colour from `LauncherTheme`: danger (`dangerText`, `dangerInk`, `dangerSurface`, `dangerGlassTint`, `dangerGlassStroke`), warning (`warningInk`, `warning`, `warningGlassTint`, `warningGlassStroke`), success (`successInk`), and accent for the primary operation and intentional selection. Light mode darkens `dangerText`, `warningInk`, and `successInk` to at least 4.5:1 on the light sheet; dark mode keeps the brand values.

### Page contents

- **Runtime**: Active runtime, Maintenance, Compatibility, Runtime patches, Danger zone.
  - Active runtime shows only the runtime the launcher chose, with its summary and a checkmark once installed. It has no picker. A secondary line shows the installed version, the download size while the runtime is missing, and the macOS requirement only when this Mac does not meet it. It offers **Download**, **Pause**, and **Resume**, and a footnote when the user chose a runtime in the Danger zone.
  - Maintenance offers **Update Runtime** when the runtime is outdated, and the Rosetta 2 status for x86_64. It hides when it has neither.
  - Compatibility holds the Wine sync setting and is always expanded.
  - Runtime patches follows Compatibility in the warning tone. It opens with a note to keep the defaults, holds one toggle per patch the selected runtime contains, then **Restore Defaults**. Turning a patch off opens a destructive confirmation; turning one on needs none. A running game locks the panel.
  - Danger zone holds **Runtime choice**, the only writer of a lane override, **Remove Runtime…**, and **Remove Other Runtime…**. Removals confirm, keep the game environment, and fail inline with a support code. A runtime change warns only when a game environment exists and applies at the next launch. Choosing an uninstalled runtime keeps it selected, and Home then offers its setup. The page links **Game runtime** as **About game runtimes**.
- **Installation**: a page banner while the launcher is busy, then **Server**, **Location**, **Maintenance**, and a **Danger zone**. Location holds **Game files** with the install folder and status, **Show in Finder**, and the **Change…** menu. Maintenance offers **Verify Files**, which reports a result without changing files, and **Repair**. The Danger zone holds **Uninstall Game…**, which names the server in its confirmation.
- **Appearance**: Artwork, Theme, Home screen, and Dock icons. Theme holds Dynamic Theme, Appearance, Home controls, and Branding colors. Home screen holds Branding, Game version, and Server time and reset countdown.
- **Integration**: Notifications, Music, Screenshots, and Discord. Notifications holds the daily reset reminder, a server menu limited to installed servers, and a status row with **Open System Settings** when macOS blocks notifications.
- **Storage**: Game installations, Shared runtime data, Recreatable caches, Logs and data, and Measurements, with no Danger zone. **Clear Caches** and **Clear Gallery Cache** are neutral. Logs and data holds **Show Logs** and **App Data Folder** with **Show in Finder**; Measurements holds **Refresh sizes**.
- **Game**: Display, Performance, and Battery Saver. Performance holds **Frame rate limit** as a segmented control. Battery Saver holds **Battery Saver mode** and, while it is on, **Battery Saver frame rate limit**; it applies whenever it is on. While **Override in-game display settings** is off, affected rows say so in their detail. A custom window size uses **Custom…** with a width and height or a measured game window; `GameDisplaySize.validatedCustom` validates it, keeps the entered value, and fits it to the screen only at launch.
- **Updates**: Update channel (**Stable** and **Canary**), Automatic checks (**Launcher updates** and **Game updates**), and Project news (**Announcements**).
- **Help**: Troubleshooting holds Setup assistant, **Debug logging**, and the neutral **Rebuild game environment**, which asks for confirmation. Help also holds **Report** and **Get help**; its Danger zone holds **Delete Environment…** and **Reset All Settings…**.
- **About**: **Show in Finder**, **View on GitHub**, and **Donate**. The Runtime page's **Details** panel shows the runtime version, and **Technical details** expands to Wine, DXMT, Mesa, and capability rows.
- Bundled Markdown renders as native text, parsed once when the document opens. Tables fit their column widths and scroll sideways when wide. A missing or unreadable document shows an error state.

## Setup

- Setup appears as an operation briefing in the launcher window: the left column shows the route, the right column one task, and installation status sits inside its step.
- The steps are System Check, Server, Install, Display, Look, Updates and Integrations, then Ready. A step raises its title from the rail, and the page title equals the rail label.
- Footer primary is only **Continue**, **Download and Continue**, **Install Update**, or **Finish Setup**.
- Start no download until the server, runtime, and install location are chosen. Game downloads and runtime installs start only in the Install step, whose footer is **Download and Continue** while something is missing and **Continue** otherwise.
- The Server step starts no download. It notes that each server has its own publisher and that anti-cheat may block or flag the game on a Mac. Global stays preselected.
- The Install step subtitle reads "Set up the runtime and game files for <server> from <publisher>". It shows the runtime the launcher chose, with its installed version, download size, and macOS requirement, and offers no runtime choice. It links **Game runtime** as **About game runtimes**.
- Show Rosetta 2 only while x86_64 is the runtime in use. Verify Intel execution in the Install step. Explain the macOS 27 beta-only Legacy Game Test Mode recovery, and never present it as a stable-OS step.
- Ask the **Update channel** question in Updates and Integrations, with Stable (recommended) and Canary. Ask the daily reset reminder question there too, with Off (recommended), At reset, and 1 hour before. Ask macOS for notification permission only when the user picks a reminder, and keep Off if macOS refuses.
- Each step asks the questions that matter for the first launch and puts the rest under a collapsed **More options**. Accepting every default produces a working setup. Order questions as the Settings pages order them, and use the same action and label as Settings for a control that changes a setting.
- Ask each question with an answer card (`OnboardingQuestion`): one answer, several answers with checkboxes, or action cards that open a chooser. Mark the recommended answer, and end Display with a one-sentence summary.
- Show a running download on every step, with **Pause** and **Resume**. **Back** never cancels work. A step that cannot continue says why on the page and offers one action; never show an empty panel.
- While setup is visible, failures of setup-started work show inline under the failed item with the shared inline failure component. This covers the game install and update, the Rosetta 2 check and install, and the runtime install. Home waits and shows a pending failure when setup closes.
- Runtime setup failures follow the game rule: Home shows **Needs attention** under the primary action, and the failure dialog opens once with details and **Retry** when a retry can help. A failed game download shows "Download failed" in the rail, with the support code and **Retry**.
- Before a lane change in Settings, show the runtime switch warning, but only when a game environment exists. It states that the runtimes use separate game environments, that the game may ask for sign-in and resources again, and that the switch can add a download. Apply it in both directions.
- Apply each choice at once, with the same actions as Settings. The user reopens the assistant from **Settings → Help → Troubleshooting**.
- When a release requires a rerun, open with a **Why setup is required** panel that explains why. The rerun reuses the current server, runtime, location, and preferences, and downloads nothing unless one of them changes. Hide Skip Setup until the user finishes; first runs stay skippable.
- End with a plain statement that the launcher is an unofficial community project. Route launcher, game compatibility, and embedded-browser reports to the pre-filled GitHub form. Route account, payment, and game-service issues through the [publisher support routing table](../help/ak/README.md#publisher-support-routing).
- Make every step and state reachable in the developer preview. Move a step transition in the direction of travel, or crossfade.

## Home

- Let the artwork fill the window and extend it under the traffic lights. Do not add a title strip.
- Show Branding at the upper left: the server logo and its scrim. Turn off Branding to hide both. Show Settings at the upper right.
- Show one compact control bar at the bottom as a capsule, or as a rounded rectangle with a fixed radius while the HUD expands.
- Show only the current state, the version, and one primary action. Show one primary operation at a time.
- Show download progress in the same bar, with the progress rail along the outer edge and an inner inset. Use crisp strokes only, with no blurred glow or glint. In the compact state show the percentage first, then transfer size, speed, and remaining time.
- Show a runtime download with the same status line and progress rail as a game download.
- Do not show a completion message after an install. Home moves straight to the next state.
- When the installed runtime is older than the launcher's pin, show **Runtime update required** and make the primary action **Update Runtime**. When the game is installed and the selected runtime is missing, show **Runtime setup required** and make the primary action **Set Up Runtime**.
- Give each Home surface its own Home theme. Home controls and Branding each take Automatic, Dark, or Light. Home ignores the Appearance setting.

### Interaction contract

The current state selects the action:

| State                               | Action                    |
| ----------------------------------- | ------------------------- |
| Selected server absent or partial   | **Install** or **Resume** |
| Cancellable download                | **Pause**                 |
| Newer game manifest available       | **Update**                |
| Selected runtime absent             | **Set Up Runtime**        |
| Server ready                        | **Play**                  |
| The server’s game session is active | **Stop**                  |

- Use one control for these actions and keep secondary controls neutral. Update checks never download game data; a download starts only when the user selects the update action. **Play** stays disabled until the selected runtime is installed and the server is ready.
- After a runtime update, the launcher updates the game environments of installed servers in the background, with no status or progress. **Play** stays enabled and cancels it. The server switcher stays available; other locked controls show "Wait for the game environment update to finish."
- Each server owns its game directory and installed manifest, and the Home action and status capsule show only the active server. See [Installation architecture](architecture/installation.md) and [Launch and process lifecycle](architecture/launch-and-process-lifecycle.md).
- For a blocking failure, the status capsule shows **Needs attention** and **Show Details** without repeating the error text, support code, or Rosetta recovery controls. During setup, keep the Rosetta prerequisites and the installation recovery in the setup step. Do not turn a transient check failure into an install or play action.

## Visual language

### Colour roles

- Get every colour from a `LauncherTheme` role, read with `@Environment(\.launcherTheme)`. Do not write a colour literal or `Color(red:` in a view.
- Text: `textPrimary`, `textSecondary`, `textTertiary`. Surfaces: `groupFill`, `controlFill`, `trackFill`, `footerFill`. Edges: `hairline`, `dialogHairline`, `controlStroke`, `rowDivider`. Accent: `accentFill` for solid fills, `accentInk` for text and icons on a surface. Danger: `danger` for solid fills, `dangerText` for text, `dangerInk` for a label on a danger button, `dangerGlassTint` for glass.

### Accent

- The accent comes from the artwork, and Dynamic Theme sets it. It marks the current primary operation, progress, selection, and interaction highlights. Install, Update, and Play use it as a prominent Liquid Glass tint.
- Keep secondary actions, non-default retry buttons, status text, surfaces, borders, and secondary controls neutral. Links, including About and the legal links, use `accentInk`.
- Do not use accent-coloured shadows or tint neutrals with the accent hue.
- Use `LauncherVisuals.cyan` (#18D1FF) only when no artwork accent exists. Write no other fixed cyan value.

### Light and dark mode

- Appearance is System, Light, or Dark, and applies to Settings, setup, and dialogs. Home has its own colour scheme: Home controls and Branding each use a Home theme.
- Automatic follows the artwork: the score mixes the median brightness of the whole image with the median under the Home controls, and the launcher caches it per artwork. A score between two thresholds keeps the previous choice, so the scheme does not flicker near a boundary.
- Branding follows its own scheme. In light mode the scrim is white, and the scrim shows only when Branding is on.

### Glass and surfaces

- Guard every macOS 26 Liquid Glass API through `AdaptiveGlass.swift`, using `adaptiveGlassEffect` and `launcherSurface`.
- On macOS 26 and later, glass uses Liquid Glass; on macOS 15 to 25, a translucent material replaces it. On macOS 27, glass sits on a backplate: black in dark mode and white in light mode.
- Danger uses tinted glass at 36% opacity in dark mode and 40% in light mode, with `dangerInk` for danger text.
- Secondary actions use quiet filled neutral surfaces with a hairline border. Surfaces use no gradients except a small tone shift inside one neutral.
- Do not place blurred blobs behind text. Use a scrim sized to the content.
- Neutral borders are hairlines at 6–12% opacity. Semantic and high-contrast borders may be stronger.

### Shape, spacing, and type

- Use radius tokens only from `LauncherTokens.Radius`. A nested radius equals the outer radius minus the padding, with a 4 pt minimum. Collapsed HUD surfaces and the primary action may use capsules.
- Put every margin, padding, gap, and fixed size on a 4 pt grid, with a 2 pt step only inside small controls.
- Use one value for each role: `LauncherTokens.Spacing.page` for page margins, `LauncherTokens.Spacing.section` for section gaps, and `LauncherTokens.Layout.railWidth` for the Settings and setup rails.
- Use size and colour for hierarchy, with regular and medium weights. Use semibold only for rare emphasis; never bold or heavier, and never a weight change to show selection.
- Use fonts from `LauncherTokens.Typography`, or a semantic text style with an allowed weight. Do not write `.system(size:` in a view.

### Selection controls

- Toggles, checkboxes, sliders, pickers, and segmented controls show their on state in the accent.
- Text fields use a neutral surface. A focused field uses the accent for its border, not a white focus ring. Keyboard focus rings use the accent at 90% opacity.
- `AdaptiveSegmentedControl` handles every segmented selection. Every segment takes a text label, which is its accessible name. Add an icon to every segment, or to none; the control shows icons only when every segment has one. The Appearance control uses icons; Home controls and Branding use text only. The selected segment has the selected accessibility trait and shows a checkmark with Differentiate Without Colour on.

## Motion

`LauncherMotion` (`Sources/ArknightsCore/Shared/UI/LauncherMotion.swift`) is the only motion source. Views do not use raw curves, springs, or durations.

- `launcherAnimation(_:value:)` animates a value change with a `LauncherMotion.Role`: `press`, `release`, `hoverIn`, `hoverOut`, `state`, `select`, `morph`, `present`, and `dismiss`. `withLauncherAnimation(_:reduceMotion:hops:_:)` runs a state change with a role.
- `LauncherMotion.Curve` names a purpose for animations that are not roles, such as `crossfade`, `page`, and `disclosure`. Use it with `LauncherMotion.animation(_:reduceMotion:)` and `LauncherMotion.staggered(_:index:reduceMotion:)`.
- `LauncherMotion.Cycle` sets loop periods. The halo and indeterminate pulses use `Cycle.pulse`; the progress sweep uses its own phase timings. `LauncherMotion.fade(reduceMotion:)` returns the state animation.
- Under Reduce Motion, `launcherAnimation` and `withLauncherAnimation` use a short fade, and `animation(_:reduceMotion:)` and `staggered(_:index:reduceMotion:)` return no animation.
- Springs have little or no bounce, at most 0.15. Controls respond at once: a held control uses `press` and scales to 0.95, or 0.97 for subtle controls such as segments; a released control uses `release`.
- A hovered control changes its surface or opacity. Do not scale or lift it on hover, and show no pointer-following sheen.
- The primary action shows at most one ambient effect: a still accent halo that plays one pulse when it appears, with no repeating loop. Show the halo only for an enabled Play.
- Overlays, such as the update dialog, enter with `present` and leave with `dismiss`. Overlays and the control bar enter with opacity and a small scale. Native sheets keep their platform motion.
- Use the `.replace` symbol effect, never `.magic`. Selection moves between items with `select`: the segmented thumb and the Settings rail slide the selected row. Artwork and theme colours use `crossfade`. Settings pages do not animate card insertion. Determinate progress stays linear.

## Motion gating

`ContinuousMotion` (`Sources/ArknightsCore/Shared/UI/Components/ContinuousMotion.swift`) drives all continuous decorative motion, at most 30 times per second, for every loop: the progress sweep, the indeterminate and skeleton pulses, and the music title scroll. Do not add another timer or animation loop for decorative motion.

`DecorativeMotionVisibility` closes the gate when the app is inactive or hidden, the window is not visible, miniaturized, or occluded, the game runs (including loops inside sheets), or Low Power Mode is on.

- A closed gate freezes each loop's phase, which resumes when the gate opens. Reduce Motion also freezes the loop; a caller can pass a fixed `reducedMotionPhase`.
- The Home layer pauses its loops while a sheet, the update overlay, or setup covers it. Loops inside sheets and overlays run when the other conditions allow.

## Accessibility and input

- Give every icon-only control an accessible label and a useful hint. The visible label and the VoiceOver label describe the same action.
- Keep settings, gallery items, document links, and modal Done actions reachable by keyboard. A focused primary action keeps focus when its title changes.
- Use semantic controls, never gesture-only or hover-only actions. Return and Space never start Play or Install from an unrelated focused control.
- Support Reduce Motion, Reduce Transparency, Differentiate Without Colour, VoiceOver, Full Keyboard Access, and the largest practical text size. State changes stay clear without animation, colour, or precise pointer input.
- Let English labels wrap. Do not use fixed-width labels or truncate a label when that hides the operation or the error name.

## Reviewing a UI change

Use the debug simulator. Check an empty region, an installed region, an active operation, and a failure with its recovery path. Repeat with keyboard navigation, VoiceOver, Reduce Motion, and normal and large text. The release matrix is in [Testing architecture](testing.md).

## Dock menu

- Show a Play entry for each installed region, disabled while a refresh or another launcher or game operation runs.
- Route a Dock launch through the normal refresh and launch guards, and open the main window when the launch does not start, such as when an update, Rosetta, or another recovery step needs attention.

## Artwork

The default image comes from the official Global launcher configuration and is cached locally. Neither the repository nor the DMG includes it. The service exposes one active image, not a playlist, so do not build a carousel from historical CDN URLs.

A user can choose an image or a video. A video must be an MP4 or MOV file with H.264 or HEVC video, up to 200 MB. The launcher shows the video's first frame as a placeholder until the video draws. It plays the video muted and looping only while decorative motion runs. It keeps the current frame while paused and resumes from it.

> [!WARNING]
> A user can choose a local image. The app copies it into its Application Support folder. Do not bundle official wallpapers in public releases without explicit permission. The [Global Fan Kit terms](https://www.arknights.global/fankit/precautions) do not clearly permit redistribution inside third-party software.

## Notices

> [!WARNING]
> When the official configuration enables a notice, show its HTML as native formatted text. Show it once for each app launch. Never run notice content in a web view.

## App icon

The source icon is an Icon Composer document with three layers: structure, glass glyph, and signal. Packaging includes an asset-catalog version, which stops macOS 26 from placing a legacy ICNS on a gray backing plate.

An operator preset gives a matched pair: a Launcher icon and a Game icon from the same avatar. Dynamic Theme recolours only the Launcher icon, never the Game icon. A local image replaces one destination, and it also ends automatic preset refreshes.

Settings offers one **Choose Operator…** action for both icons, plus a **Custom icons** row with one menu for each icon.

> [!IMPORTANT]
> For **Use Default**, the Wine game process uses the original executable icon. With **Rounded Dock icon** on, the runtime draws it on the 412/512 icon grid with rounded corners. A custom game icon is published unchanged. Never patch icon resources inside `Arknights.exe`.
