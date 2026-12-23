---
title: Display and performance
description: Rendering, window size, resolution, frame rate, cursor, and Battery Saver
order: 42
---

# Display and performance

Change how the game looks and how hard it works your Mac. All settings apply at the next launch.

## Display

Open **Settings → Game → Display**.

- **Game display** chooses the display the game opens on. The row appears when more than one display is connected. **Primary display** follows the display with the menu bar. The game also opens there when your chosen display is disconnected.
- **Display mode** chooses **Fullscreen**, **Windowed**, or **Borderless window**.
- **Window size** uses the "Looks like" sizes of **System Settings → Displays**. **Fill screen** fills the usable screen area and keeps the title bar visible. **Compact** picks a smaller 16:9 window. The menu also lists exact sizes and **Custom…**.
- **Resolution** sets the fullscreen resolution. **Native** matches the display pixel for pixel, with the menu bar. Lower resolutions scale to fill the screen and look grainy on larger or differently shaped displays.
- **Cursor** chooses **macOS** or **Game**. **macOS** shows the macOS cursor, which follows the mouse without delay. It needs runtime support.

**Rendering** sets how the game reaches a Retina display. It has no effect on other displays.

| Choice       | Behavior                                                                                                                   |
| ------------ | -------------------------------------------------------------------------------------------------------------------------- |
| **Retina**   | Draws every display pixel. Sharpest. Needs the most GPU time.                                                              |
| **MetalFX**  | Draws one pixel per macOS point, then upscales each frame 2×. Softer text. A runtime without MetalFX uses **Standard**.    |
| **Standard** | Draws one pixel per macOS point. macOS stretches the window. Blurry on Retina displays. Uses the least GPU time.           |

### Let the launcher set the game resolution

**Override in-game display settings** is on by default. Keep it on. The launcher then converts the window size into the game resolution, so the picture stays sharp.

When it is off, the display settings of Arknights decide. They count drawn pixels. With **Retina** rendering on a 2× display, a 2560×1440 game resolution opens a 1280×720 window.

## Performance

Open **Settings → Game → Performance**.

- **Frame rate limit** caps the frames per second the game draws: **30 FPS**, **60 FPS**, or **120 FPS**. Set the in-game frame rate to 120 FPS. The launcher can only lower the frame rate.
- **Game Mode** asks macOS to prioritize the game. It needs the full Xcode app from the App Store. Without Xcode, the setting is unavailable.
- **Metal Performance HUD** shows the frame rate and GPU load in the game.

These settings apply only while **Override in-game display settings** is on.

## Save battery

Turn on **Battery Saver mode** in **Settings → Game → Battery Saver**. It does this:

- Turns off **Game Mode**.
- Caps the frame rate at **Battery Saver frame rate limit** (**30 FPS** or **60 FPS**) or **Frame rate limit**, whichever is lower.
- Changes **Rendering** from **Retina** to **MetalFX** or **Standard**. This applies only while **Override in-game display settings** is on.

If **Override in-game display settings** is off, only **Battery Saver frame rate limit** applies.

For measurements and what else affects load, see [Performance](../../performance.md).
