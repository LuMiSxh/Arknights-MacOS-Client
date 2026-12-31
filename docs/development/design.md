---
title: Design
description: Interface and interaction principles for the native macOS launcher
order: 20
---

# Design

The launcher must feel like a current macOS app first, and an Arknights launcher second.

[`AGENTS.md`](https://github.com/LuMiSxh/Arknights-MacOS-Client/blob/main/AGENTS.md) holds the rules for theme roles, tokens, glass, motion, and copy tone. `just check scripts` rejects new raw design values in views. This page adds the choices and reasons that the code does not show.

## Controls

| Need | Use |
| --- | --- |
| One of up to three short options | `AdaptiveSegmentedControl` |
| One of more, or longer, options | `GlassMenuPicker` |
| Several commands, or several values at once | `GlassActionMenu` |
| A button that opens a browser, Finder, Mail, or System Settings | `ExternalLinkButton` |
| A small web link below other text | `QuietLink` |
| Why the whole page is locked | `SettingsLockBanner`, above the first panel |
| Why one panel or row is blocked | `SettingsFootnote`, or the row detail |
| A denied macOS permission | `SettingsStatusRow`, below the feature that needs it |
| A failed operation | `InlineFailureView`, below the step or row that failed |

- A row has at most two buttons. Move more actions into a menu.
- No action depends on hover or a gesture alone.
- Hide a setting while its parent is off. When something else blocks it, disable it and say what the user can do. `LauncherActivity.lockReason` has that text for a running activity.
- Keep an unavailable saved choice in its menu, and mark it. Without it, the menu shows an empty title.
- Show a failure once, where it occurred. Home adds only **Needs attention** and **Show Details**.
- Ask for a macOS permission only when the user turns on or uses a feature that needs it.

## Tones

| Action | Tone |
| --- | --- |
| The main operation | Accent |
| Any other safe action, such as clearing a cache | Neutral |
| A risky change that the user can undo | Warning, with a confirmation |
| Removal of data or an installation, or a sign-out | Danger, with a confirmation |

- Danger actions sit in `DangerZonePanel`, last on the page. **Runtime choice** is there too, because a wrong choice can stop the game from starting.
- A confirmation is titled `<Verb> <object>?`, and **Cancel** is its default. It names what changes, such as the server, the runtime, or the game environment.

## Wording

- These rules apply to new copy. `AGENTS.md` freezes existing copy, and some of it breaks them.
- Use sentence case for subtitles, panel headers, row labels, setup questions, and dialog titles. None of them ends with a period.
- Use Title Case for buttons and menu items. Feature names such as **Battery Saver** keep their capitals everywhere.
- Start a button title with a verb. Add "…" only when the button opens something that asks for input or confirmation.
- Name a switch after its feature. Its detail says what On does.
- A row detail explains an effect that the label does not make obvious. Never put a restart, a permission, or data loss only in a tooltip.
- Use developer terms, such as Wine or DXMT, only where the user selects or inspects that technology.
- A setup question uses the label of its Settings row.
- Let text wrap, because translations can be longer than English. Never truncate the name of an operation or an error.

## Colour, type, and motion

- Neutral surfaces, borders, and shadows never take the accent hue.
- Use ink or text roles for text and symbols. Fill roles can lose their contrast in light mode.
- Apply `.launcherTheme(accent:)` again on each sheet, and where the colour scheme changes. A sheet that inherits the theme looks inactive.
- Put a scrim behind text on artwork, not a blurred shape.
- A nested radius equals the outer radius minus the padding, with a 4 pt minimum.
- Use regular and medium weights, and semibold only for rare emphasis. Never mark a selection by weight.
- Titles of Settings pages, setup pages, and the launcher's own dialogs use the bundled Oswald Medium. Characters that Oswald lacks, such as CJK, use the medium system fallback. In a Chinese interface, `PageTitle` draws Chinese characters in Glow Sans SC Condensed Bold, and the semibold system font draws any character outside that subset. macOS draws alert and confirmation titles. Everything else uses the system font.
- Only the digits inside a large playtime value have tighter tracking. Units and other scripts keep the default.
- Animate with `.launcherAnimation(_:value:)`, which applies Reduce Motion itself.
- New artwork melts in over the old one: the old picture blurs, and the new one appears out of the blur. The old one stays opaque until the end. Nothing scales or moves.
- A server switch morphs the old wordmark into the new one, once. At startup and with Reduce Motion, the wordmark only fades. The server name appears in its place only after loading the logo failed.
- Text or a page that changes in place uses `ContentSwap`: the old content fades out, then the new one fades in. Two texts never read as one. A setup page also travels a few points in the direction of **Continue** or **Back**, and a Settings page in the direction of the selection.
- Do not disable content that fades out. Disabled controls turn gray, and a disabled scroll view hides its scroll bar, which moves the page.
- Setup and the **Launcher Update** window fade over Home. Home takes no input until they are gone.
- A HUD pill clips its details to its edge while it grows or shrinks. At rest, focus rings may reach past the edge.
- A long song title scrolls only while the music plays.
- A downloaded gallery picture fades in. A cached one appears at once.
- Springs bounce at most 0.15. A hovered control changes its surface or opacity, never its scale or position.
- Use the `.replace` symbol effect, never `.magic`.

## Setup and Home

- Every setup default works. Setup asks only what the first launch needs, and leaves the rest to Settings.
- The artwork fills the Home window. Do not add a title strip.
- Home has one primary action. It shows no message after an install, and no status while game environments refresh in the background.
- Home ignores **Appearance**, because the artwork sits behind every control.
- On Home, Return and Space never start **Play** or a download from an unrelated control.

## Checking a UI change

Run `just preview --state=NAME --page=NAME` to open a simulated launcher state on a Settings page. Run `just preview --list` to print the state and page names. Without `--state`, the preview starts ready. To change states while it runs, open **Settings** and choose **Developer**.

1. Check the `install`, `ready`, `downloading`, and `failure` states, with the recovery action of the failure.
2. Repeat in light and dark appearance, and with long text from `just preview --lang pseudo`.
3. Repeat with the keyboard only, VoiceOver, Reduce Motion, Reduce Transparency, and Increase Contrast.

## Artwork, notices, and icons

- Do not bundle official wallpapers. The [Global Fan Kit terms](https://www.arknights.global/fankit/precautions) limit them to private social accounts and forbid transfer to third parties.
- Each publisher's launcher service returns one current image. Do not build a carousel from old CDN URLs.
- Show publisher notices as native text, never in a web view.
- **Dynamic Theme** recolours the launcher icon, never the game icon.
- Never patch the icon in `Arknights.exe`. The runtime sets the game icon.
- `just icon` builds the app icon as an asset catalog, because macOS 26 puts an ICNS-only icon on a grey plate.
