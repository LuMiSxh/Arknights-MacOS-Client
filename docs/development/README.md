---
title: Development
description: Architecture, design, testing, release, and runtime contracts for contributors
order: 30
audience: developers
---

# Development

## Guides

| Topic                            | Page                                                                                                                                                                                                                                 |
| -------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Targets, ownership, boundaries   | [Architecture](architecture/README.md#targets)                                                                                                                                                                                       |
| Install, launch, prefix, data    | [Installation](architecture/installation.md), [Launch and process lifecycle](architecture/launch-and-process-lifecycle.md), [Wine prefix](architecture/wine-prefix.md), [Data and persistence](architecture/data-and-persistence.md) |
| Remote sources, wallpaper tags   | [Communication and boundaries](architecture/communication-and-boundaries.md)                                                                                                                                                         |
| Support codes, recovery          | [Error recovery](error-recovery.md)                                                                                                                                                                                                  |
| Logs, levels, fields             | [Logging](logging.md)                                                                                                                                                                                                                |
| UI                               | [Design](design.md)                                                                                                                                                                                                                  |
| Tests                            | [Testing](testing.md)                                                                                                                                                                                                                |
| Releases, Sparkle, runtime pins  | [Releases and updates](releases-and-updates.md)                                                                                                                                                                                      |
| Licenses, wallpapers, benchmarks | [License automation](license-automation.md), [Performance comparison](performance-comparison.md)                                                                                          |

## Before handing off a change

1. Run the narrowest focused check while you iterate. Add a test only for behavior that no type, compiler check, or existing test covers.
2. Update the affected guide and add user-visible changes to `CHANGELOG.md`.
3. Run the formatter, inspect its diff, and rerun the focused check.
4. Run `just ci`. For documentation changes, also run `just check web` and the production build below.

## Documentation authoring

Every published Markdown file starts with YAML frontmatter:

```yaml
---
title: Installation architecture
description: Manifest validation and installation boundaries
order: 20
audience: developers
toc: true
---
```

`title` and `description` are required. `order` sorts the page. `hidden`, `draft`, and `toc` are booleans; `hidden` removes the page from navigation unless a parent still links it, and `draft: true` fails the production build. `audience` is `all`, `developers`, or `users`; the site validates it but does not group by it. `code` takes `XX-XXX` and needs a `domain`.

- Error code pages, the tables in `docs/help/errors/README.md`, and `docs/help/errors/registry.json` are generated from `scripts/config/support-codes.json`. Do not edit them. Each code has one page at `/help/errors/<lowercase-code>/`.
- Use `README.md` for a directory landing page; it maps to the directory route. Do not add `index.md`.
- Use relative Markdown links with the `.md` suffix. The build validates local targets and heading anchors, so update a fragment when you rename a heading. External links use only `https:` or `mailto:`.
- A moved page keeps its old URL through `web/src/lib/content/loader/redirects.ts`. Add one entry for each move.
- Use GitHub alert markers (`[!NOTE]`, `[!TIP]`, `[!IMPORTANT]`, `[!WARNING]`, `[!CAUTION]`) in blockquotes, one per point, never nested or colour-dependent: the launcher shows them as labelled text.
- Put diagrams in fenced `mermaid` blocks with short labels. The prose must explain the contract, because the launcher shows the block as text.

### Terms

Use these terms in user help. Keep one term for each concept.

- **Server**: a publisher server, such as Global, Japan, or China. User help says "server", not "region".
- **Shell**: the launcher parts that no game owns, such as updates, storage, runtime, and settings. Shell pages stay at the top of `docs/help/`.
- **`ak`**: the slug for Arknights-specific help. It lives in `docs/help/ak/`, and the website serves it at `/help/ak/`.
- **Game environment**: the Wine prefix that runs the game. On the first mention on each page, write "game environment (Wine prefix)". Then write "game environment".
- **Runtime**: the files that run the game. User help names the architecture when the choice matters.
- **Lane**: one runtime architecture and its artifact. Use this term in developer documentation only, not in user help.
- Keep developer terms out of user help, such as Wine internals and partial files. The only exception is the first mention of game environment, which adds "(Wine prefix)".

## Documentation website

The SvelteKit site in `web/` builds `docs/` and `CHANGELOG.md` into the project website. It is dark-only and uses the tokens in `web/src/lib/styles/arknights-client.css`.

- The home page shows one official Arknights Global wallpaper from `web/static/artwork/`, the only artwork the repository bundles. Show it uncropped at 16:9 and credit the artist, Hypergryph, and Yostar beside it.
- `--site-accent-fill` is the accent `WallpaperColorExtractor` derives from that wallpaper; `--site-accent-ink` is its AA-readable text variant. Update both together.
- Keep `--site-accent-ink` a literal hex. `web/scripts/postbuild.mjs` checks its contrast against `--site-bg`.
- Use the signal only for the primary download action, active navigation, and focus, with tinted fills. Keep secondary controls as quiet neutral capsules.

Use Node 24.14 or newer and the `pnpm` version in `web/package.json`. The site has no Vitest suite.

```sh
just check web
cd web
BASE_PATH=/Arknights-MacOS-Client pnpm build
```

`just check web` runs the content tests, Svelte and type checks, and Prettier; `just format web` accepts formatting. The build fails unless frontmatter, routes, links, heading anchors, canonical and social URLs, accessibility metadata, and base-path URLs are valid. For a UI or Mermaid change, also check light, dark, desktop, and mobile pages with `just dev web`.

`just ci` does not run these checks, and a documentation-only edit does not trigger Pages. Run **Actions → Publish website → Run workflow** from `main`, or let the release workflow call it. Other branches fail before deployment.

### Blog posts and fenced blocks

- Write a post as `docs/blog/YYYY-MM-DD-slug.md`. The file name date must match `date`. The URL carries only the slug, so keep it stable after publishing. The blog is not part of the documentation tree.
- A post needs `title`, `summary`, and `date`. `draft: true` hides it in production and shows it under `pnpm dev`.
- Fenced `share-chart`, `contact`, and `chart` blocks are specified by `web/src/lib/content/share-chart.ts`, `contact-callout.ts`, and `chart.ts`. The build fails on an invalid block.
- For developer notes inside a page, use `<details>` and `<summary>` with no attributes and a blank line around the Markdown. Other raw HTML is escaped.
