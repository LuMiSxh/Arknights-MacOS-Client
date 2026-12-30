---
title: Third-party notices
description: Licenses, runtime components, and notices for Arknights Client
order: 20
---

# Third-party notices

> [!IMPORTANT]
> The app bundle does not contain a runtime. Arknights Client downloads a prebuilt compatibility runtime for your Mac. The app embeds small MPL-2.0 compatibility wrappers built from `RuntimeSupport/`. It does not distribute the Vuplex SDK or the upstream game files.

The app bundles one compact file with the notices of its own components. This website publishes the same content. The [License texts](license-texts.md) page holds the full text of every named license. The [Source code](source-code.md) page describes how to get the source.

[`runtime.json`](../../scripts/config/runtime.json) is the source of truth for each runtime archive. It pins one archive per architecture, with its exact version, archive hash, size, and component sources. Each source link below points to the component commit recorded there. This page is an inventory. It does not relicense a component or decide whether a redistribution is permitted. Read the verbatim texts and the upstream notices for that.

## Runtime components

<!-- runtime:begin components -->
| Runtime | Component | Version or revision | License | Exact provenance source |
| --- | --- | --- | --- | --- |
| x86 | WineCX / Wine | 11.17, `a54b8240683e92bf4c15cb1ba6bf92a9539bd768` | LGPL-2.1-or-later | [dappermint/winecx commit](https://github.com/dappermint/winecx/tree/a54b8240683e92bf4c15cb1ba6bf92a9539bd768) |
| x86 | DXMT | 0.80-438-g0060b56, `0060b56d03e841f345dd6c261342b43a8cf8ad4a` | LGPL-2.1-or-later | [3Shain/dxmt commit](https://github.com/3Shain/dxmt/tree/0060b56d03e841f345dd6c261342b43a8cf8ad4a) |
| x86 | MoltenVK | 1.4.2, `db66022459ffb663aa2b50f6b018bc2e124f5edf` | Apache-2.0 | [KhronosGroup/MoltenVK commit](https://github.com/KhronosGroup/MoltenVK/tree/db66022459ffb663aa2b50f6b018bc2e124f5edf) |
| arm | WineCX / Wine | 11.22, `9f8c4ae4d35c7ff4153267aba9618c026f5f5583` | LGPL-2.1-or-later | [wine/wine commit](https://gitlab.winehq.org/wine/wine/-/tree/9f8c4ae4d35c7ff4153267aba9618c026f5f5583) |
| arm | DXMT | 0.80-438-g0060b56, `0060b56d03e841f345dd6c261342b43a8cf8ad4a` | LGPL-2.1-or-later | [3Shain/dxmt commit](https://github.com/3Shain/dxmt/tree/0060b56d03e841f345dd6c261342b43a8cf8ad4a) |
<!-- runtime:end components -->

The x86_64 runtime contains WineCX, DXMT, and MoltenVK. The ARM64 runtime contains Wine, FEX, Mesa, DXMT, DXVK, GStreamer, and FFmpeg.

The runtime archive is the authoritative record of its own components, build inputs, and notices.

## Runtime build provenance

<!-- runtime:begin build -->
The client pins one runtime archive per architecture. The launcher downloads the archive for your Mac; the app bundle does not contain a runtime. Each archive carries its own build provenance, license texts, and notices. The client does not generate a runtime closure inventory.

| Runtime | Release | Archive SHA-256 | Archive size |
| --- | --- | --- | --- |
| x86 | [v1.1.0-rc3](https://github.com/LuMiSxh/Arknights-MacOS-Runtime/releases/tag/v1.1.0-rc3) | `6d0a47a72024d849e9cc4a75407745dc8d1aa15a6f829c39310ae0363816dd91` | 58367076 bytes |
| arm | [v1.1.0-rc3](https://github.com/LuMiSxh/Arknights-MacOS-Runtime/releases/tag/v1.1.0-rc3) | `fbc4b0a6384e352ad1d1faa5f9449babe20fdc32cc31f739df63d7ce965404e0` | 123962660 bytes |
<!-- runtime:end build -->

> [!IMPORTANT]
> Each runtime archive contains dynamically linked libraries for text, networking, cryptography, and compression. Their own licenses continue to apply. The [redistribution inventory](https://github.com/LuMiSxh/Arknights-MacOS-Runtime/blob/main/docs/legal/redistribution.md) of the runtime lists them.

## Generated inventory

Scripts generate the lists between the marker pairs. Do not edit them by hand. [License automation](../development/license-automation.md#generated-blocks) describes the markers.

<!-- licenses:begin launcher -->
## Launcher components

These components ship inside the app. `Not yet verified` means that the project has not confirmed the license of the component.

| Component | Version | License | Status | Text |
| --- | --- | --- | --- | --- |
| [Sparkle](https://github.com/sparkle-project/Sparkle/tree/2.9.6) (with bundled bsdiff, sais-lite, ed25519, and signature-verifier notices) | 2.9.6 | `MIT` | Verified | [`sparkle.txt`](licenses/sparkle.txt) |
| [YouTubePlayerKit](https://github.com/SvenTiigi/YouTubePlayerKit/tree/2.0.5) | 2.0.5 | `MIT` | Verified | [`youtubeplayerkit.txt`](licenses/youtubeplayerkit.txt) |
| [Application icon](https://github.com/LuMiSxh/Arknights-MacOS-Client/tree/main/Resources) (commissioned artwork by [Yuri ne](https://x.com/0yuri__ne0), all rights reserved; `just icon` generates it from `Resources/AppIcon.icon`) | project | `LicenseRef-Commissioned-Artwork` | Verified | None |
| [Wallpaper tag data](https://github.com/LuMiSxh/Arknights-MacOS-Client/blob/main/Sources/ArknightsCore/Resources/WallpaperTags.json) | project | `MPL-2.0` | Verified | None |
| [App icon tint source image](https://github.com/LuMiSxh/Arknights-MacOS-Client/blob/main/Sources/ArknightsCore/Resources/AppIconTintSource.png) (commissioned artwork by [Yuri ne](https://x.com/0yuri__ne0), all rights reserved) | project | `LicenseRef-Commissioned-Artwork` | Verified | None |
| [Fallback Home artwork](https://github.com/LuMiSxh/Arknights-MacOS-Client/blob/main/Sources/ArknightsCore/Resources/FallbackArtwork.jpg) (commissioned artwork by [Yuri ne](https://x.com/0yuri__ne0), all rights reserved) | project | `LicenseRef-Commissioned-Artwork` | Verified | None |
| [Game icon background image](https://github.com/LuMiSxh/Arknights-MacOS-Client/blob/main/Sources/ArknightsCore/Resources/GameIconBackground.png) | project | `MPL-2.0` | Verified | None |
| [Operator icon frame graphic](https://github.com/LuMiSxh/Arknights-MacOS-Client/blob/main/Sources/ArknightsCore/Resources/OperatorIconFrame.svg) | project | `MPL-2.0` | Verified | None |
| [Oswald (app)](https://github.com/googlefonts/OswaldFont/tree/89795261ac9eeb9aa8cd99f43982c4e4b0e53261) | 4.103 | `OFL-1.1` | Verified | [`oswald-app.txt`](licenses/oswald-app.txt) |
| [Glow Sans SC Condensed (app)](https://github.com/welai/glow-sans/tree/715f35148a9e023568839b9740908fe1feccbd19) | 0.93 | `OFL-1.1` | Verified | [`glow-sans-app.txt`](licenses/glow-sans-app.txt) |
<!-- licenses:end launcher -->

<!-- licenses:begin website -->
## Website components

The documentation website embeds these packages. They are not part of the app. The website build also embeds the transitive dependencies of these packages. Each dependency keeps its own license.

| Component | Version | License | Status | Text |
| --- | --- | --- | --- | --- |
| [marked](https://github.com/markedjs/marked/tree/v18.2.0) | 18.2.0 | `MIT` | Verified | [`marked.txt`](licenses/marked.txt) |
| [marked-gfm-heading-id](https://github.com/markedjs/marked-gfm-heading-id/tree/v4.1.4) | 4.1.4 | `MIT` | Verified | [`marked-gfm-heading-id.txt`](licenses/marked-gfm-heading-id.txt) |
| [mermaid](https://github.com/mermaid-js/mermaid/tree/mermaid@12.3.0) | 12.3.0 | `MIT` | Verified | [`mermaid.txt`](licenses/mermaid.txt) |
| [yaml](https://github.com/eemeli/yaml/tree/v2.9.1) | 2.9.1 | `ISC` | Verified | [`yaml.txt`](licenses/yaml.txt) |
| [svelte](https://github.com/sveltejs/svelte/tree/svelte@5.60.2) | 5.60.2 | `MIT` | Verified | [`svelte.txt`](licenses/svelte.txt) |
| [astro](https://github.com/withastro/astro/tree/astro@7.5.0) | 7.5.0 | `MIT` | Verified | [`astro.txt`](licenses/astro.txt) |
| [lucide-astro](https://github.com/dzeiocom/lucide-astro/tree/0.556.0) | 0.556.0 | `MIT` | Verified | [`lucide-astro.txt`](licenses/lucide-astro.txt) |
| [uPlot](https://github.com/leeoniya/uPlot/tree/1.6.32) | 1.6.32 | `MIT` | Verified | [`uplot.txt`](licenses/uplot.txt) |
| [Oswald (website)](https://www.npmjs.com/package/@fontsource/oswald/v/5.3.1) | 5.3.1 | `OFL-1.1` | Verified | [`oswald.txt`](licenses/oswald.txt) |
| [Website hero artwork](https://github.com/LuMiSxh/Arknights-MacOS-Client/tree/main/web/public/artwork) (commissioned artwork by [Yuri ne](https://x.com/0yuri__ne0), all rights reserved) | project | `LicenseRef-Commissioned-Artwork` | Verified | None |
<!-- licenses:end website -->

<!-- licenses:begin runtime -->
## Runtime components

The launcher downloads one runtime archive for your Mac. The app bundle does not contain a runtime. Each archive lists its components and licenses in `Licenses/index.json` and carries its own `NOTICE.md`, which stay with the installed runtime. The client does not generate a runtime closure inventory.
<!-- licenses:end runtime -->

A runtime dependency can carry an additional notice. The release artifact and upstream source distributions remain authoritative for the complete notice set.

> [!WARNING]
> A component with the status `Not yet verified` has no confirmed license. A public binary release needs a verified license for every shipped component. Do not remove a notice because a component is dynamically linked.

## Included and excluded material

| Material                                   | Packaged?                   | Where it is recorded                                                                                                                                                               |
| ------------------------------------------ | --------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Native launcher                            | Yes                         | Repository source and top-level [`LICENSE`](../../LICENSE)                                                                                                                               |
| Project compatibility wrappers and bridges | Yes                         | `RuntimeSupport/` source at the matching tag; MPL-2.0 SPDX markers                                                                                                                       |
| x86_64 runtime                             | No. Downloaded on first use | [`runtime.json`](../../scripts/config/runtime.json) lane `x86` and the runtime archive notices                                                                                                          |
| ARM64 runtime                              | No. Downloaded on first use | [`runtime.json`](../../scripts/config/runtime.json) lane `arm` and the runtime archive notices                                                                                                          |
| Sparkle framework                          | Yes                         | [License text](license-texts.md#sparkle) and the Sparkle project                                                                                                                         |
| YouTubePlayerKit                           | Yes                         | [License text](license-texts.md#youtubeplayerkit)                                                                                                                                        |
| Arknights game files                       | No                          | Downloaded from first-party publisher endpoints after the user starts installation: Yostar for Global, Japan, and Korea; Gryphline for Taiwan; Hypergryph for China and China (Bilibili) |
| Wine Mono                                  | No                          | Explicitly excluded by packaging                                                                                                                                                         |
| DXVK                                       | No                          | Not part of the client or the x86_64 runtime. The ARM64 runtime contains a 32-bit `d3d9.dll` from DXVK.                                                                                  |
| Apple Game Porting Toolkit                 | No                          | Not part of the client or its runtimes                                                                                                                                                   |

> [!WARNING]
> A source link or license text is not evidence that a release bundles a dependency. Before you describe an artifact, confirm the actual app bundle and its `RUNTIME.json`, and check the notices inside the installed runtime.

## Release review

See the [release review](../development/releases-and-updates.md#release-review) for the checks before a public release.
