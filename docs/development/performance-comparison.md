---
title: Performance comparison with PlayCover
description: Measure CPU, GPU, memory, and frame time for the Windows client and an iOS client
order: 25
audience: developers
---

# Performance comparison with PlayCover

This page defines the measurement method. The user-facing summary is in [Performance](../performance.md).

> [!IMPORTANT]
> Both sides must draw the same number of pixels at the same frame rate. A run that breaks this rule is not comparable, whatever the numbers say.

## Fair test rules

1. Use one Mac on the power adapter with Low Power Mode off and other apps closed. Record the model, chip, memory, and macOS version.
2. Pin display mode, window size, rendering, drawn pixels, **Override in-game display settings**, Wine sync, frame rate limit, and the Metal Performance HUD. Each one changes frame pacing or work. **Settings → Game → Display → Render resolution** shows the drawn pixels.
3. Use one scene for both options. A stage with autodeploy is better than a menu. Do not move the camera or open menus during a run.
4. Restart the game and warm up for 60 seconds before each run.
5. Run an A/A control first. Two runs of one option give the noise floor. Keep two runs per option, and add a third when the A/A difference is close to the difference between options.
6. Record the client, runtime, PlayCover, and PlayTools versions. Store raw samples, not only a summary.

The baseline is windowed 1280 × 800 with Retina (2560 × 1600 drawn), **Override in-game display settings** on, MSYNC, 120 FPS, and the HUD off.

Three settings have no equal on the other side. Note them and do not match them: the **Cursor** option, Game Mode (the launcher calls `gamepolicyctl`, but macOS can enable it on its own), and MetalFX, which PlayCover lacks.

## PlayCover equivalents

PlayCover's resolution scaler sets the backing scale, so it matches **Rendering**: Retina is scaler `2`, Standard is scaler `1`, and MetalFX has no equivalent. Set **Resolution** to **Custom**. **Auto** uses the whole display frame, so the scaler multiplies the screen and not the window.

PlayCover scales the configured window by a saved factor (`UINSLastUsedWindowScaleFactor`), so its drawn size can differ slightly from the client's. Record the difference. Do not compensate with a custom size, because the factor can change.

## Harness

`just benchmark sample` samples the process tree once per second into `.build/benchmarks/`. `just benchmark compare` and `scripts/benchmark.py export` produce the report and the website dataset; run them with `--help`.

- Wine reports Windows paths as process names. A client run with `process_count` 2 measured the runtime wrapper only, not the game.
- GPU utilization is system-wide, not per process. CPU percent counts 100 for one core.
- Frame time needs `metalperftrace` on macOS 27 or newer. Use the runtime repository's `just frametime-record`, and report the median, 95th percentile, and 1% low, never average FPS alone.
- Power needs `sudo powermetrics --samplers cpu_power,gpu_power`. Run it for the same window as the harness.
- Re-run the baseline after any runtime update, and never compare a new client build against an old dataset.

## Confounders

- Rosetta 2 translation cost varies with the instruction mix, and DXMT is not a native Metal renderer, so shader translation and synchronization add cost.
- The iOS and Windows clients are different builds that can differ in textures, effects, and frame pacing.
- The iOS client can pause when it is not frontmost while the Wine client keeps running. Never compare a paused app with a running app.
- Anti-cheat behavior differs, and a bypass can change cost.
- Thermal throttling and memory pressure can hide a difference. Alternate the run order, and record free memory and swap.
- A large display adds compositing work to system CPU, background CPU, and GPU that is not the game. Compare two clients on one display, never absolute values across displays.
- A fixed window size is a controlled comparison, not a typical setup.
