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
| Remote sources, announcements    | [Communication and boundaries](architecture/communication-and-boundaries.md)                                                                                                                                                         |
| Support codes, recovery          | [Error recovery](error-recovery.md)                                                                                                                                                                                                  |
| Logs, levels, fields             | [Logging](logging.md)                                                                                                                                                                                                                |
| UI                               | [Design](design.md)                                                                                                                                                                                                                  |
| Tests                            | [Testing](testing.md)                                                                                                                                                                                                                |
| Releases, Sparkle, runtime pins  | [Releases and updates](releases-and-updates.md)                                                                                                                                                                                      |
| Licenses, wallpapers, benchmarks | [License automation](license-automation.md), [Wallpaper tagging](wallpaper-tagging.md), [Performance comparison](performance-comparison.md)                                                                                          |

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
- **Game**: an Arknights or Endfield title that the launcher installs and starts. User help names the game when the choice matters.
- **Shell**: the launcher parts that no game owns, such as updates, storage, runtime, and settings. Shell pages stay at the top of `docs/help/`.
- **`ak` and `ef`**: the game slugs for Arknights and Endfield. Game-only help lives in `docs/help/ak/` and `docs/help/ef/`, and the website serves it at `/help/ak/` and `/help/ef/`. `ef` stays empty until Endfield ships.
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

### Blog posts

Write each post as `docs/blog/YYYY-MM-DD-slug.md`. The date in the file name must match `date`. The blog is not part of the documentation tree.

Frontmatter: `title` and `summary` are required; `date` is a real `YYYY-MM-DD`; `draft: true` hides the post in production but shows it under `pnpm dev`. The URL is `/blog/<slug>/`, with the slug taken from the file name and kept stable after publishing. The listing is `/blog/`.

### Fenced blocks

A `share-chart` block shows relative sizes and takes YAML or JSON:

````markdown
```share-chart
title: Chip family
items:
  - label: M1
    share: 0.31
  - label: M2
    share: 0.27
```
````

- `title` is required. `type` is `bar` (default) or `pie`; a `pie` draws a donut with a legend.
- `items` is a non-empty list of `label` and `share`. A `share` runs from 0 to 1; for a pie the shares add up to 0.98–1.02. The build fails otherwise.
- The chart shows rounded percentages; screen readers hear coarse wording such as "about a third". Bars keep their order, and colours repeat after seven items, the seventh being neutral grey.
- Quote a value that contains a colon, such as `"Chip family: TODO"`.

A `contact` block adds a contact callout:

````markdown
```contact
title: Help test the Taiwan server
text: We look for a volunteer who plays on the Taiwan server.
topic: testing
```
````

- `title` and `text` are required. `topic` is `testing` or `translation`; the button adds `?topic=<Topic>` with a capitalized value to fill the hidden field. Add a topic in `contactTopics` in `web/src/lib/site.ts`.
- The button opens the contact form from `contactFormUrl` in a new tab. Do not write the URL in the block, and add no other keys.

A `chart` block shows benchmark data as JSON:

````markdown
```chart
{
  "src": "/benchmarks/comparison.json",
  "metric": "cpu_percent",
  "title": "CPU use",
  "unit": "% of one core",
  "caption": "Lower is better."
}
```
````

- `src` is required and starts with `/`; `//` fails the build. `mode` is `timeseries`, `summary`, or `stats`. `metric` is a name from `CHART_METRICS` in `web/src/lib/content/chart.ts`.
- `title`, `unit`, and `caption` are optional text. `height` is an optional positive number.

To add developer notes, use `<details>` and `<summary>` with no attributes and a blank line around the Markdown inside. Other raw HTML is escaped.
