---
title: Performance
description: "Arknights Client performance on Mac: how much CPU, GPU, and memory the game needs, a benchmark comparison with PlayCover, and settings that improve it."
order: 15
---

# Performance

Arknights Client runs the PC version of Arknights, which is made for Windows. Your Mac translates it while you play. It therefore needs more CPU, GPU, and memory than the mobile version in PlayCover.

How much more depends on the runtime. On macOS 26.5 and later, the launcher uses the ARM64 runtime. On older versions, it uses the x86_64 runtime, which needs more CPU and GPU. See [macOS support](help/runtime.md#macos-support).

## Comparison with PlayCover

The project played the same stage with each option on a Mac with an M4 chip and 16 GB of memory. The CPU column shows how many of the 10 CPU cores were busy on average. Lower is better in every column.

| Option                                            | CPU       | GPU  | Memory |
| ------------------------------------------------- | --------- | ---- | ------ |
| PlayCover                                         | 0.5 cores | 28 % | 1.5 GB |
| Arknights Client, ARM64 runtime                   | 0.9 cores | 38 % | 2.5 GB |
| Arknights Client, x86_64 runtime                  | 1.5 cores | 74 % | 1.8 GB |
| Arknights Client, x86_64 runtime with **MetalFX** | 1.3 cores | 45 % | 1.8 GB |

The ARM64 runtime comes closest to PlayCover. In the main menu, both need about the same CPU and GPU.

These numbers show how hard the Mac works, not how smoothly the game runs. Yours will differ with your Mac, the window size, and the scene.

### PC and mobile version

|                    | Arknights Client (PC version)                          | PlayCover (mobile version) |
| ------------------ | ------------------------------------------------------ | -------------------------- |
| Artwork            | Higher resolution                                      | Lower resolution           |
| Display            | You choose the resolution, window mode, and frame rate | Follows the device screen  |
| Mouse and keyboard | Work directly, with shortcuts for common actions       | The mouse emulates touch   |
| Disk space         | About 30 GB                                            | About 3.3 GB for the app   |

## Improve performance

If your Mac gets hot or the game stutters, try these steps in order. Changes to game settings apply at the next launch.

1. **Update macOS to 26.5 or later.** The launcher then uses the ARM64 runtime. In the test, it needed about 40 % less CPU and about half the GPU of the x86_64 runtime.
2. **Set Rendering to MetalFX.** On a Retina display, the game then draws a quarter of the pixels, and MetalFX scales the picture up. Text looks softer. In the test with the x86_64 runtime, GPU use fell from 74 % to 45 %.
3. **Lower the frame rate.** Set **Frame rate limit** to **60 FPS** or **30 FPS**.
4. **Draw fewer pixels.** Choose a smaller **Window size**, or a lower **Resolution** in fullscreen.
5. **Close other apps.** The game asks for 8 GB of memory. On a Mac with 8 GB, it shares that memory with macOS and every open app.
6. **Keep Low Power Mode off.** It slows the Mac down. macOS can turn it on when the Mac runs on battery.
7. **Let a hot Mac cool down.** Heat slows the Mac down too. A Mac without a fan, such as the MacBook Neo, gets warm in long sessions.

[Display and performance](help/ak/display.md) explains these game settings and **Battery Saver mode**.

## Why the PC version needs more

- **CPU:** The PC version is made for Intel and AMD processors. The ARM64 runtime translates it with FEX, and the x86_64 runtime translates it with Rosetta 2. The x86_64 runtime also has to translate Wine, the software that stands in for Windows. That is why it needs the most CPU.
- **GPU:** The game draws with Direct3D 11, the graphics system of Windows. DXMT translates each frame for Metal, the graphics system of macOS.
- **Memory:** The PC version loads larger artwork. It does this on a Windows PC too. The ARM64 runtime adds some memory of its own.

PlayCover needs none of this, because the mobile version is made for Apple chips.

## How the test was done

- **Mac:** Apple M4, 10 CPU cores, 16 GB of memory.
- **Scenes:** Stage LS-5 with auto-deploy for about 60 seconds, and the main menu for 30 seconds.
- **Window:** 1280 × 800 for Arknights Client and 1330 × 831 for PlayCover. Without **MetalFX**, both drew about the same number of pixels.
- **Frame rate limit:** 60 FPS. The **MetalFX** run used 120 FPS.
- **Dates:** PlayCover and the x86_64 runtime on 23 October 2026 with macOS 27.0.1. The ARM64 runtime on 12 November 2026 with macOS 27.2.1.

> [!NOTE]
> The ARM64 run used a newer version of DXMT. Part of its lead over the x86_64 runtime can come from that update. The Mac also showed its desktop on a 6K display, so part of each GPU value is not the game.

The charts show the load over time. In the CPU charts, 100 % means one busy core, so this Mac can reach 1000 %.

```chart
{
  "src": "/benchmarks/comparison.json",
  "metric": "cpu_percent",
  "title": "CPU use in LS-5",
  "unit": "% of one core",
  "caption": "Lower is better. 100 % is one CPU core."
}
```

```chart
{
  "src": "/benchmarks/comparison.json",
  "metric": "gpu_device_percent",
  "title": "GPU use in LS-5",
  "unit": "%",
  "caption": "Lower is better. The value covers the whole Mac, not only the game."
}
```

```chart
{
  "src": "/benchmarks/main-menu.json",
  "metric": "cpu_percent",
  "title": "CPU use in the main menu",
  "unit": "% of one core",
  "caption": "Lower is better. 100 % is one CPU core."
}
```

[Performance comparison with PlayCover](development/performance-comparison.md) describes the measurement method.

## Report a performance problem

If the game stutters, overheats, or uses too much memory, choose **Settings → Help → Report a Problem…**. Add the scene, display settings, macOS version, chip, and memory size. See [Help](help/README.md).
