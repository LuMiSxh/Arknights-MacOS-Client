---
title: License automation
description: How the project keeps the published third-party license documents complete and current
order: 45
audience: developers
---

# License automation

`scripts/licenses.py` keeps the third-party notices complete. The inventory is `docs/legal/licenses/index.toml` plus the texts in `docs/legal/licenses/`. The check compares it with `Package.resolved`, `web/package.json`, the bundled resources, `runtime.json`, and the `Licenses/index.json` of a prepared runtime.

- A `verified` entry needs a `basis`. A `runtime-reference` entry applies only when no prepared runtime supplies a license index.
- Take a license text from the package checkout, the vendored source, or `node_modules`. Otherwise copy the SPDX text and record the tag in `textOrigins`. Never mark a license `verified` without a text or project record that proves it.

## Add a dependency

1. Add the package, or vendor the source under a target.
2. Add its license text and an index entry with a `textOrigins` record.
3. Run `uv run --locked scripts/licenses.py`, then `uv run --locked scripts/licenses.py --check`.

For a new resource file, add its name to `paths` of an entry, and mark the entry `unverified` if its license is unknown.

## Publishing and the app

`just check scripts` runs `--check`. An `unverified` component is a warning, and `--strict` makes warnings errors. To merge a runtime's license index into the published page, run `uv run --locked scripts/licenses.py --runtime .build/runtime-x86` and commit the result.

`scripts/build_app.py` writes `ThirdPartyNotices.deflate` into the app for **Settings → About → Third-Party Notices**. The file is plain text in the layout of the repository's `LICENSE` file. It groups the app components by origin, and each license text follows its component. The app makes `https` addresses clickable. The repository keeps no copy.

## Generated blocks

`scripts/licenses.py` owns `<!-- licenses:begin NAME -->` markers, and `scripts/update_runtime.py` owns `<!-- runtime:begin NAME -->` markers. Each script ignores the other's. Do not edit lines between markers or put a marker inside a table.

## Strict mode

Pass `--strict-licenses` to `scripts/build_app.py` or `scripts/build_dmg.py`, or run `uv run --locked scripts/licenses.py --check --strict --runtime .build/runtime-x86`. It fails when the runtime has no `Licenses/index.json` or `NOTICE.md`, or when a component is `unverified`. The release workflow runs it, and the [release review](releases-and-updates.md#release-review) confirms the result.
