---
title: Wallpaper tagging and search
description: Curating searchable metadata for official wallpaper presets
order: 70
audience: developers
---

# Wallpaper tagging and search

The Artwork gallery searches official titles and the curated operator, faction, event, and
collaboration tags in
[`WallpaperTags.json`](../../Sources/ArknightsCore/Resources/WallpaperTags.json). Search is case-
and diacritic-insensitive, every term must match the title or a tag, and a query that exactly names
a tag matches that tag alone. The gallery also groups wallpapers as Story, Commemorative,
Celebration, or Holiday from their titles; this needs no manifest entry.

## Finding untagged wallpapers

The `wallpaper-tag-scan` workflow runs monthly and on manual dispatch. It compares the Global
Fankit gallery with the bundled manifest and the open `wallpaper-tagging` issues, then handles all
new wallpapers of one run together:

1. It asks Gemini to suggest tags, using Google Search grounding for operators, factions, events,
   and occasions.
2. It writes the tags to `WallpaperTags.json` on a `chore/wallpaper-tags-<date>-<suffix>` branch.
3. It opens one issue and one pull request, both labelled `automated` and `wallpaper-tagging`;
   merging the pull request closes the issue.

A maintainer reviews the pull request. **Known tags** exist in the manifest or the Global operator
list. **New tags (verify)** do not match a known name, so check each one before you merge. A
wallpaper without suggested tags stays out of the manifest under **Needs manual tags**, and the
next monthly run lists it again.

Run the scan locally. It writes nothing to GitHub, git, or the manifest.

```sh
uv run --locked scripts/scan_untagged_wallpapers.py --dry-run
```

`--dry-run` prints the pull request body and suggests tags only when `GEMINI_API_KEY` is set. To
measure suggestion quality, the evaluation scores the N highest-numbered tagged wallpapers and
prints precision and recall, leaving those entries out of the prompt vocabulary.

```sh
GEMINI_API_KEY=<key> uv run --locked scripts/scan_untagged_wallpapers.py --evaluate 10
```

To change a suggested tag, edit the `global-<id>` entry in `WallpaperTags.json` on the pull request
branch, then merge. After the merge into `main`, launchers download the manifest when the Artwork
gallery next opens after a launch, so no launcher release is needed. The bundled copy is the
offline fallback.

## Repository setup

A repository administrator completes these steps once.

1. Add the repository secret `GEMINI_API_KEY`.
2. Open **Settings > Actions > General** and allow GitHub Actions to create and approve pull
   requests.

Pull requests that the default `GITHUB_TOKEN` opens do not start other workflows, so the scan
dispatches the CI workflow on the tagging branch itself.

## Manifest

Keep the file at this path, because released launchers fetch it from `main` here.

```json
{
  "schemaVersion": 1,
  "tags": {
    "global-4431": ["amiya", "closer", "anniversary"]
  }
}
```

Changing the manifest shape requires a schema-version bump and a matching decoder change.
