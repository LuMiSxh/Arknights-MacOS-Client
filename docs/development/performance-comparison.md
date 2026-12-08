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

## What to measure

Record CPU time, system CPU, and background CPU as percent of one core, GPU utilization as percent, and resident memory in MiB. Resident memory counts shared pages, so it is not a private footprint. Record display and window size in pixels, points, and bounds, because they decide comparability. Record startup time in seconds, disk use in GiB, energy in watts, the thermal limit as percent, and crashes per hour. Record frame time and the 1% low separately; the harness measures neither. Use one scene, resolution, display mode, and duration for both options: a stage with autodeploy or the base screen is better than a menu.

## Fair test rules

1. Use one Mac with the power adapter connected, Low Power Mode off, and other apps closed. Record the model, chip, memory, macOS version, and power source.
2. Set the same drawn pixel count, render scale, frame limit, and window bounds. Record whether each option draws every pixel.
3. Restart the game and warm up for at least 60 seconds before each run.
4. Run an A/A control first: two runs of one option give the noise floor. Keep two runs per option and add a third when the A/A difference is close to the difference between the options.
5. Keep the scene identical. Do not move the camera or open menus during a run.
6. Record the client, runtime, PlayCover, and PlayTools versions. Store raw samples, not only a summary.

## Launcher settings to pin

Set these values before you measure, and record them in the manifest note. Each one changes the result: a different display mode or frame cap changes frame pacing, and MSYNC and ESYNC take different wait paths.

| Setting                           | Baseline value | Note                                                                               |
| --------------------------------- | -------------- | ---------------------------------------------------------------------------------- |
| Display mode                      | Windowed       | Both clients use the same window; no fullscreen or compositor difference.           |
| Window size                       | 1280 × 800     | 16:10 points, which both clients count the same way.                                |
| Rendering                         | Retina         | Draws every backing pixel; PlayCover needs resolution scaler 2 for the same result. |
| Drawn pixels                      | 2560 × 1600    | Read it in **Render resolution**; this is what makes two runs comparable.           |
| Override in-game display settings | On             | Off leaves size to the game, which the iOS client cannot match.                     |
| Wine sync                         | MSYNC          | ESYNC can change frame pacing.                                                     |
| Metal Performance HUD             | Off            | The overlay adds work; use it only to cross-check the frame rate by eye.            |
| Frame rate limit                  | 120 FPS        | A cap changes frame pacing. Keep 120 FPS for the baseline.                          |

**Settings → Game → Display → Render resolution** shows the pixels the game draws. With Retina on a 2× display it is twice the window size in each direction, so compare that value with PlayCover's window points × scaler. The **Frame rate limit** segmented control in the **Performance** panel offers **30 FPS**, **60 FPS**, and **120 FPS**, and applies on the next launch. The window size alone does not make two runs comparable.

Three settings have no equal on the other side. Note them, but do not match them:

- **Cursor.** **macOS** uses a hardware cursor that needs runtime support, so record the runtime version. **Game** keeps the game's own cursor.
- **Game Mode.** The launcher calls Apple's `gamepolicyctl`, which PlayCover does not use. macOS can still enable Game Mode for a fullscreen app on its own; record the menu bar state.
- **MetalFX.** PlayCover renders natively and has no upscaling option.

### PlayCover equivalents

PlayCover has no **Rendering** menu. Its resolution scaler sets the backing scale the game sees, so it is the same control.

| Arknights Client | PlayCover             | Drawn pixels      |
| ---------------- | --------------------- | ----------------- |
| Retina           | Resolution scaler `2` | window points × 2 |
| Standard         | Resolution scaler `1` | window points × 1 |
| MetalFX          | No equivalent         | window points × 1 |

Set **Resolution** to **Custom**. **Auto** uses the whole display frame, so the scaler multiplies the screen and not the window, and the run is not comparable.

PlayCover scales the configured window by 0.77 on this Mac (`UINSLastUsedWindowScaleFactor`), so the **1080p** preset with **16:10** opens at 1330 × 831 points and draws 2660 × 1662 pixels. The client draws 2560 × 1600, a difference of 3.9 percent per axis. Record it; do not compensate with a custom size, because the factor is a saved value and can change.

## Variants worth measuring

After the baseline, three runs answer the questions users ask: **Retina at native fullscreen** (the pixel ceiling), **Retina, MetalFX, and Standard at one drawn size** (image quality against GPU cost), and **MSYNC against ESYNC** (frame pacing and CPU time).

## Harness

`just benchmark sample` samples the process tree once per second. It records CPU, GPU, memory, thermal limit, power source, system CPU, background CPU, and the top background processes. It stores display pixels, display points, window bounds, and the foreground app in `manifest.json`, and writes JSON and CSV files under `.build/benchmarks/`.

```sh
just benchmark sample client-ls5-60s --seconds 60 --target arknights-client --note "LS-5 autodeploy 2x, 1280x800 Retina, 2560x1600 drawn, 120 FPS"
just benchmark sample playcover-ls5-60s --seconds 60 --target playcover --note "LS-5 autodeploy 2x, 1080p 16:10, 1330x831 scaler 2, 120 FPS"
just benchmark compare .build/benchmarks/client-ls5-60s-... .build/benchmarks/playcover-ls5-60s-...
```

Wine reports Windows paths as process names, so the client patterns match a suffix such as `Arknights.exe`. Check `process_count` in `summary.json`: a client run that reports 2 processes measured the runtime wrapper only, not the game.

GPU utilization is system-wide, not per process. CPU percent uses 100 percent for one core, so a 10-core Mac can show up to 1000 percent.

## Frame time and energy

Use `metalperftrace` on macOS 27 or newer. The runtime repository has `just frametime-record CASE SECONDS`; record at least 60 seconds, three times, and report the median, the 95th percentile, and the 1% low. Do not compare average FPS alone.

`powermetrics` gives CPU and GPU power and needs root:

```sh
sudo powermetrics --samplers cpu_power,gpu_power -i 1000 -n 60
```

Run it for the same window as the harness, and record `pmset -g therm` before and after.

## Confounders

- Rosetta 2 translation cost changes with the instruction mix. DXMT is not a native Metal renderer, so shader translation, state changes, and synchronization add cost.
- PlayCover injects PlayTools into the game process, which costs little compared with translation.
- The iOS and Windows clients are different builds that can differ in texture resolution, effects, and frame pacing.
- The iOS client can pause when it is not frontmost while the Wine client keeps running, so never compare a paused app with a running app.
- Anti-cheat behavior differs; a bypass can change behavior and cost.
- Thermal throttling and memory pressure can hide a difference. Run both options in the same order or randomize it, and record free memory and swap.
- The baseline window is one fixed size. Most players use fullscreen or another size, so the result describes a controlled comparison, not a typical setup.
- The test display is 6016 × 3384. macOS composites that desktop while the game runs in a window, so system CPU, background CPU, and GPU include work that is not the game. Compare two clients on one display, never absolute values across displays.

## Report

Report the metrics above for Arknights Client and PlayCover, with a Delta column against the baseline. Add the machine, macOS version, client versions, scene, resolution, render scale, frame limit, window bounds, foreground app, top background processes, and run count.

## Charts

`just benchmark export BASELINE CANDIDATE --output OUTPUT [--extra EXTRA] [--extra-label LABEL]` writes a website dataset, and the optional third run lands in the same chart. Call `scripts/benchmark.py export` directly when two runs share a target, because the labels must differ:

```sh
uv run --locked scripts/benchmark.py export BASE CAND --output web/static/benchmarks/comparison.json \
  --baseline-label "Arknights Client (Retina)" --candidate-label "Arknights Client (MetalFX)" \
  --extra PLAYCOVER --extra-label "PlayCover"
```

Put the output under `web/static/benchmarks/` and add a `chart` block to [Performance](../performance.md) with the dataset path; [Documentation website](README.md#documentation-website) lists the spec keys. The chart plots the sample index, so all runs share one x axis, and the first run is the reference.

The runtime, Wine, and DXMT change often. Re-run the baseline after an update, and do not compare a new client build against an old dataset, because the runtime moves with it.

## References

- [Game runtime](../help/runtime.md)
- [Testing architecture](testing.md)
- [DXMT](https://github.com/3Shain/dxmt)
- [PlayCover](https://github.com/PlayCover/PlayCover)
- [PlayTools](https://github.com/PlayCover/PlayTools)
- [Apple Rosetta](https://support.apple.com/102527)
