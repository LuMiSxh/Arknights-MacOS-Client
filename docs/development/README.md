---
title: Development
description: Architecture, design, testing, release, and runtime contracts for contributors
order: 30
audience: developers
---

# Development

## Guides

- [Architecture](architecture/README.md#targets): targets, ownership, boundaries. Subpages cover [installation](architecture/installation.md), [launch and process lifecycle](architecture/launch-and-process-lifecycle.md), [Wine prefix](architecture/wine-prefix.md), [data and persistence](architecture/data-and-persistence.md), and [communication, announcements, and wallpaper tags](architecture/communication-and-boundaries.md).
- [Error recovery](error-recovery.md), [Logging](logging.md), [Design](design.md), [Testing](testing.md).
- [Releases and updates](releases-and-updates.md), [License automation](license-automation.md), [Performance comparison](performance-comparison.md).

## Before handing off a change

1. Run the narrowest focused check while you iterate.
2. Update the affected guide and add user-visible changes to `CHANGELOG.md`.
3. Run the formatter, then `just ci`. For documentation changes, also run the website checks below.

## Documentation authoring

- `title` and `description` frontmatter are required. `web/src/lib/content/frontmatter.ts` owns the other keys.
- Generated pages stay untouched: error code pages, the tables in `docs/help/errors/README.md`, and `docs/help/errors/registry.json` come from `scripts/config/support-codes.json`.
- Use `README.md` for a directory landing page, never `index.md`.
- Use relative links with the `.md` suffix. The build validates local targets and heading anchors, so fix a fragment when you rename a heading.
- Add an entry to `web/src/lib/content/loader/redirects.ts` for every moved page.
- Use GitHub alert markers in blockquotes, one per point. The launcher shows them as labelled text.
- Put diagrams in `mermaid` blocks. The prose must carry the contract, because the launcher shows the block as text.
- Fenced `share-chart`, `contact`, and `chart` blocks are specified by `web/src/lib/content/share-chart.ts`, `contact-callout.ts`, and `chart.ts`.
- A blog post is `docs/blog/YYYY-MM-DD-slug.md`. The file name date must match `date`, and the slug stays stable after publishing.

### Terms

Use these terms in user help. Keep one term for each concept.

- **Server**: a publisher server, such as Global, Japan, or China. User help says "server", not "region".
- **Game**: an Arknights or Endfield title that the launcher installs and starts. User help names the game when the choice matters.
- **Shell**: the launcher parts that no game owns, such as updates, storage, runtime, and settings. Shell pages stay at the top of `docs/help/`.
- **`ak` and `ef`**: the game slugs for Arknights and Endfield. Game-only help lives in `docs/help/ak/` and `docs/help/ef/`, and the website serves it at `/help/ak/` and `/help/ef/`.
- **Game environment**: the Wine prefix that runs the game. On the first mention on each page, write "game environment (Wine prefix)". Then write "game environment".
- **Runtime**: the files that run the game. User help names the architecture when the choice matters.
- **Lane**: one runtime architecture and its artifact. Use this term in developer documentation only, not in user help.
- Keep developer terms out of user help, such as Wine internals and partial files. The only exception is the first mention of game environment, which adds "(Wine prefix)".

## Documentation website

The static site in `web/` builds `docs/` and `CHANGELOG.md`. Layout, component, and copy rules live in `web/AGENTS.md`.

- Keep `--color-accent-ink`, `--color-ak-ink`, and `--color-ef-ink` in `web/src/styles/theme.css` as literal hex values. `web/scripts/postbuild.mjs` checks their contrast.
- `web/public/artwork/` holds the only artwork the repository bundles. Credit the artist and the publishers beside it.
- The site has no Vitest suite.

```sh
just check web
cd web
BASE_PATH=/Arknights-MacOS-Client pnpm build
```

The build fails on invalid frontmatter, routes, links, heading anchors, canonical or social URLs, and base-path URLs. For a UI or Mermaid change, also check desktop and mobile pages with `just dev web`.

`just ci` does not run these checks, and a documentation-only edit does not trigger Pages. Run **Actions → Publish website → Run workflow** from `main`, or let the release workflow call it.
