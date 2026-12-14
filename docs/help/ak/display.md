---
title: Display and performance
description: Rendering, window size, resolution, frame rate, cursor, and Battery Saver
order: 42
---

# Display and performance

## Display

Change these settings in **Settings → Game → Display**. They apply at the next launch.

**Game display** chooses the display the game opens on. The row appears when more than one display is connected. **Primary display** follows the display with the menu bar, and the game opens there if the chosen display is disconnected.

**Rendering** sets how the game reaches a Retina display. It has no effect on other displays.

| Choice       | Behavior                                                                                                                                         |
| ------------ | ------------------------------------------------------------------------------------------------------------------------------------------------ |
| **Retina**   | Draws every display pixel. Sharpest. Needs the most GPU time.                                                                                    |
| **MetalFX**  | Draws one pixel per macOS point. The runtime upscales each frame 2× with MetalFX spatial scaling. Softer text. A runtime without MetalFX uses Standard. |
| **Standard** | Draws one pixel per macOS point. macOS stretches the window. Blurry on Retina displays.                                                          |

**Window size** uses the "Looks like" sizes of **System Settings → Displays**. **Fill screen** fills the usable screen area with the title bar visible. **Compact** picks a smaller 16:9 window. The menu also lists exact sizes.

**Resolution** sets the fullscreen resolution. **Native** matches the display pixel for pixel, with the menu bar. Setup picks it, and it follows display changes. The list also holds the sizes of the official client and sizes between 4K and native.

Lower resolutions scale to fill the screen. They look grainy on larger or differently shaped displays. Sizes larger than the display are hidden.

**Cursor** set to **macOS** shows the macOS cursor instead of the PRTS cursor. The cursor then follows the mouse without delay. It needs runtime support. The launcher sends this choice to the runtime at every launch.

**Override in-game display settings** is on by default. Keep it on: the launcher converts the window size into the game resolution, so the picture stays sharp. When it is off, the display settings of Arknights decide. They count drawn pixels. Example: with Retina rendering on a 2× display, 2560×1440 opens a 1280×720 window.

## Performance

**Frame rate limit** in **Settings → Game → Performance** caps the frames per second the game draws. Choose **30 FPS**, **60 FPS**, or **120 FPS**.

Set the in-game frame rate to 120 FPS. The launcher can only lower the frame rate, so a lower in-game setting caps the game below your choice.

**Frame rate limit**, **Game Mode**, and **Metal Performance HUD** apply only when **Override in-game display settings** is on. **Game Mode** is optional and needs the full Xcode app. Without Xcode, the setting is greyed out.

## Battery Saver

Turn on **Battery Saver mode** in **Settings → Game → Battery Saver**. It turns off **Game Mode** and uses the lower of **Battery Saver frame rate limit** (**30 FPS** or **60 FPS**) and **Frame rate limit**. If **Override in-game display settings** is off, only **Battery Saver frame rate limit** applies.

If **Override in-game display settings** is on, it also changes **Rendering** from **Retina** to **MetalFX** or **Standard**. Changes apply at the next launch.
