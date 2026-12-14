# Website redesign: remaining work

This file lists what the Astro site in `web/` still misses and the decisions
that bind it.

## 1. Before merge

- Verify the deploy contract on the new build: static output under
  `BASE_PATH=/Arknights-MacOS-Client`, `appcast.xml` at the site root (the
  workflow copies it in after the build), deploy only from `main`, release
  workflow, or manual run.
- Re-check the redirect map against the live site's URLs. Every published
  URL must keep working.

## 2. Waiting on the artwork

- Final palette and accents. `--color-accent` is neutral graphite in code;
  the old placeholder was `#477acc`. Arknights `#18D1FF` and Endfield
  `#FFD21F` are placeholders too. Colors stay unchanged until the artwork
  lands.
- The seam angle. The site reads it from one CSS variable.
- The artwork backdrop: a fixed, blurred, low-opacity backdrop behind every
  page, drifting at about a tenth of the scroll speed. Use CSS scroll-driven
  animations with a static `@supports` fallback, frozen under
  `prefers-reduced-motion`. No backdrop ships before the artwork.
- Regenerate the OG cards over the new hero artwork and check a few by eye.

## 3. With the 1.1.0 client release

Not before it; never document unreachable features.

- Enable Endfield's entry in `src/lib/games.ts` (minimums: M1 or later,
  16 GB memory) and its install link.
- Link the `/help/ef/` pages from the Endfield entry.
- Add the problem-report Game field.
- Changelog: render the `### Launcher / Arknights / Endfield` grouping beside
  the existing `Added/Changed/Fixed` categories.
- Endfield support-code prefixes: show them once
  `scripts/config/support-codes.json` ships them. If that file gains a
  per-game field, replace the hand-kept Games map on `/games/`.

## 4. Small follow-ups

- The 1.0.0 changelog heading links to a tag that no longer exists (the build
  was yanked). Mark it `[YANKED]` in `CHANGELOG.md` and skip the link for
  yanked versions.
- OG card titles render only Inter's latin subset. A title with other
  characters would show boxes; none do today.
- Breakpoints 760, 1050, and 1150 px are one-off values. Fold them into the
  tokens if a page needs them again.

## Open questions

1. Product name: "Arknights Client" now hosts two games. Product decision.
2. Whether `/games/` later hosts per-game announcements (the client's feed
   gains a game field at 1.1.0).

## Decisions

- Stack: Astro 7 static output, Svelte 5 islands, Tailwind 4 through Vite,
  `astro check` and Prettier. Zero JavaScript except the search dialog,
  charts, Mermaid, and the content enhancer.
- Dependencies, each with a reason: `lucide-astro` (zero-JS icons),
  `@sindresorhus/slugify` (identical output on every route segment),
  Pagefind (replaced 288 lines of search code; trade: no typo tolerance),
  `satori` and `@fontsource/inter` as build-only dev dependencies for OG
  cards (CI has no system fonts). No component library; dialogs use native
  `<dialog>`.
- Validation stays hand-written (`frontmatter.ts`, `links.ts`,
  `fenced-yaml.ts`, `share-chart.ts`, `contact-callout.ts`) for exact
  build-fail messages.
- The sitemap lists the hidden error-code pages, as the old site did.
- `max-image-preview:none` stays, for artwork rights.
- The home page shows no renderer, runtime-patch, or Wine terms. The release
  card shows version, date, and a changelog link only.
- Dark-only. Accents never tint neutral surfaces. One accent per control.
  Motion is short, has no bounce, and respects `prefers-reduced-motion`.
