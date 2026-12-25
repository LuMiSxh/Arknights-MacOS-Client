# Website

Static Astro 7 site with Svelte 5 islands and Tailwind. It builds `docs/` and `CHANGELOG.md`. The root `AGENTS.md` also applies. Artwork, accent, content, and deployment rules are in `docs/development/README.md#documentation-website`.

## Checks

```sh
just check web
cd web && BASE_PATH=/Arknights-MacOS-Client pnpm build
```

- `just ci` runs neither of them. Check a layout change at desktop width and at 390 px with `just web`.
- Ask before you add a dependency. It needs a license entry (`docs/development/license-automation.md#add-a-dependency`). `just check scripts` verifies the entry, `just check web` does not.
- Do not add Vitest. Content tests use `node --test` and run in `just check web`.

## Layout and components

- Section backgrounds span the viewport. Grids, tables, and strips use the full width, and prose stays at about 70 characters per line.
- Every page stays usable at 390 px: one column, collapsed navigation, no horizontal scrolling.
- Style with Tailwind utilities from the `@theme` tokens in `src/styles/theme.css`. Add to `@layer components` only what utilities cannot express, such as styles for child elements.
- Use the sizes, line heights, and radii that `theme.css` defines, not one-off values. Set `font-display` only on titles, section headings, error codes, and server names, always in weight 500.
- Use the grey text roles (`text-ink-2`, `text-ink-3`) only for minor details: breadcrumbs, dates, captions, and group labels. Show rank with size and weight.
- Tables, FAQ rows, and lists of facts stand open on the page with hairlines between the rows. A block that needs a surface, such as code, an alert, a chart, or a diagram, uses the `panel` utility. Do not give one block its own fill or radius.
- Use `.astro` for static markup and `.svelte` only for hydrated islands. A component used twice or more owns its markup and scoped CSS. Keep a class global only when rendered Markdown or another file also uses it (`.table-frame`, `.capsule`).
- Import icons by name from `lucide-astro` with `stroke-width={1.5}`, 12 to 17 px to fit the text. Do not use text glyphs or emoji as icons.
- Dialogs use the native `<dialog>` element.

## Copy

This section also applies to new UI copy in the launcher. Use the terms in `docs/development/README.md#terms`.

Write like the independent developer of a free Mac tool who explains it to players. Keep the dry, clear tone of IINA, Prism Launcher, or Whisky, and be open about requirements and caveats.

- State what the app does, what it requires, and how it works. Do not sell it.
- No marketing words: seamless, effortless, blazing-fast, ultimate, powerful, intuitive, streamlined, tailored, robust, next-level, game-changing, elevate, unleash, unlock, empower, revolutionize, supercharge, delve, foster, reimagined, immersive, gaming experience, unified hub.
- No stock patterns: "It's not just X, it's Y", "Say goodbye to X", "Whether you're X or Y", "Ready to X?", "Take X to the next level", colon headlines ("Speed: Redefined"), three-part punchlines ("Fast. Native. Free."), slogans ("One launcher, six servers"), rhetorical questions, or emoji.
- A heading names its section, as in a manual: "Servers and publishers", not "Choose your realm"; "Help and troubleshooting", not "Need help?". Questions are fine only as FAQ entries.
- Translate internal terms: "the shell" is "the launcher", "the primary action" is "the Play button", a "lane" is "the runtime", and "owns its setup" is "keeps its own files and settings".
- Do not personify the app: "The launcher starts when you open it", not "The launcher wakes up".
- On the home and servers pages, use a technical term only when players need it to choose or install: macOS version, runtime architecture, Rosetta 2, MetalFX. Renderer names such as DXMT, runtime patches, Wine internals, and process names stay on `/performance/` and the help pages that own them.

Example:

- Bad: "The shell handles updates, the runtime, and the rest."
- Good: "Choose your server and press Play. The launcher manages game updates and the Windows runtime in the background."
