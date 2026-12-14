# AGENTS.md — web

The project website: a static Astro 7 site with Svelte 5 islands. It builds
`docs/` and `CHANGELOG.md`. Build, check, and content rules are in
`docs/development/README.md#documentation-website`.

`PLAN.md` holds the remaining work and the recorded decisions.

## Layout rules

- Full-bleed layout. Section backgrounds span the viewport edge to edge;
  grids, tables, and strips use the full width.
- Prose blocks cap at about 70 characters. The launcher window mock caps at
  1280px and centers.
- The hero fills the viewport height below the top bar.
- Everything stays usable at 390px: grids collapse to one column, the top
  navigation collapses, no horizontal scrolling.

## Components and icons

- Styling is Tailwind-first: tokens in the `@theme` block of
  `src/styles/global.css` generate the utilities; pages use them inline.
  Add to `@layer components` only a pattern repeated with child-element
  styling utilities cannot express. Keep landmark classes (`hero`,
  `game-card`, `compare`) in markup as test hooks.
- Components live in `src/components/`: `.astro` for static markup, `.svelte`
  only for hydrated islands. A component used twice or more owns its markup
  and scoped CSS; keep a class global only when rendered Markdown or another
  file also uses it (`.panel`, `.table-frame`).
- Icons come from the `lucide-astro` dependency: 16px, 1.5 stroke, imported
  per icon. Do not use text glyphs or emoji as icons in the real site.
- Website dependencies get no license records; the license automation
  covers the app only.
- Search is Pagefind: the build runs `pagefind --site dist`, and the dialog
  island calls the headless `/pagefind/` API. Do not port the old
  client-side matcher or the `search-index.json` route.
- No new UI dependency without a recorded decision in `PLAN.md`. Dialogs
  use the native `<dialog>` element.

### COPYWRITING & TONE RULES (ARKNIGHTS CLIENT)

**Persona & Tone:**
Write like an independent, pragmatic macOS open-source developer explaining a free utility to players. Use the dry, clear, no-nonsense tone of respected Mac open-source tools (like IINA, Prism Launcher, or Whisky). Be transparent about requirements and caveats.

**1. Concrete Facts Over Marketing Hype:**

- State plainly what the app does, what it requires (macOS versions, runtimes, storage), and how it works.
- Never try to "sell" the app. It is a free community launcher, not a VC-funded SaaS product.
- Strip out vague marketing adjectives and adverbs: _seamless, effortless, blazing-fast, ultimate, powerful, intuitive, streamlined, tailored, robust, next-level, game-changing_.

**2. Anti-AI & Anti-SaaS Blacklist (Strict):**
Never use these words, clichés, or structural patterns:

- Banned buzzwords: _elevate, unleash, unlock, empower, revolutionize, supercharge, delve, foster, reimagined, immersive, gaming experience, unified hub_.
- Banned AI tropes:
    - _"It's not just [X], it's [Y]"_
    - _"Say goodbye to [X]"_
    - _"Whether you're a [X] or a [Y]"_
    - _"Ready to [verb]?"_ / _"Take [X] to the next level"_
    - Colon headlines (e.g., _"Two Games: One Home"_ or _"Speed: Redefined"_).
    - Three-item punchline lists (e.g., _"Fast. Native. Free."_).
    - Rhetorical opener questions (e.g., _"Tired of clunky workarounds?"_).
    - Emojis anywhere in headings, pills, or lists.

**3. No Internal "Spec-Speak" or UI Jargon:**
Do not copy terminology from `design.md` or internal architecture docs directly into user-facing copy. Translate UI/code concepts into plain English for players:

- Avoid _"the shell"_ → write _"the launcher"_ or _"the app"_.
- Avoid _"the primary action"_ → write _"the Play button"_ or _"the main button"_.
- Avoid _"owns its setup"_ → write _"keeps its own files and settings"_.
- Avoid abstract UI personification (e.g., _"A second game joins later"_ → _"You can add the second game anytime in Settings"_).

**4. Style Examples (Few-Shot):**

- **Bad (SaaS Slop):** "Unleash the power of Apple silicon and seamlessly elevate your Arknights experience with one unified launcher."
- **Bad (Spec-Speak):** "Home shows one game at a time. The artwork, the primary action, and the server picker follow the active game."
- **Good (Target Tone):** "Switch between Arknights and Endfield right from the home screen. The background, server picker, and Play button update for whichever game is selected."

- **Bad (Spec-Speak):** "The shell handles updates, the runtime, and the rest."
- **Good (Target Tone):** "Pick a game, choose your server, and hit Play. The launcher manages game updates and the Windows runtime in the background."

**5. No Slogans, Taglines, or "Clever" Headings (Anti-Corny Rule):**
Treat section headings (`<h2>`, `<h3>`) like headings in a technical README, manual, or macOS app preferences—never like ad copy or a pitch deck.

- NO symmetric catchphrases or slogan formulas (e.g., _"One X, two Y"_, _"Less X, more Y"_, _"Built for X, ready for Y"_, _"Two games, one home"_).
- NO conversational hooks (e.g., _"Need help?"_, _"Ready to play?"_, _"Why Arknights Client?"_).
- Use plain, descriptive nouns or straightforward labels that simply name what is in the section.
    - Bad: _"One launcher, two games"_ → Good: _"Switching games"_ or _"How the launcher is structured"_
    - Bad: _"Choose your game"_ → Good: _"Supported games"_ or _"Games"_
    - Bad: _"Need help?"_ → Good: _"Help and troubleshooting"_ or _"Documentation"_

**6. Technical Vocabulary Outside `/development/`:**
User-facing pages speak player-level language: server, game, update channel, download size, macOS version, and "runtime" with its architecture only where the choice matters (as the runtime strip does).

- Keep renderer and upscaler names (DXMT, Vulkan, MetalFX, FSR3), runtime patches, Wine internals, and process names on `/performance/` and the per-game help pages that already own them.
- Never introduce a technical term on the home or games page that the launcher's own Settings does not show to players.
- One footnote-level technology mention on the requirements section is the ceiling, matching the current site.
