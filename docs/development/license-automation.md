---
title: License automation
description: How the project keeps the published third-party license documents complete and current
order: 45
audience: developers
---

# License automation

`scripts/licenses.py` keeps the third-party notices complete and replaces hand-maintained lists; the
logic is in `scripts/lib/licenses.py`. The website publishes the generated documents. The inventory
is `docs/legal/licenses/index.json` plus the texts in `docs/legal/licenses/`. The check compares it
with `Package.resolved`, `web/package.json`, the bundled resources, `runtime.json`, and the
`Licenses/index.json` of a prepared runtime, which ships with runtime 0.7.0 and newer.

## Index entries

Inspect `docs/legal/licenses/index.json` for the entry shape. Keep these rules:

- `source` is an HTTPS URL, and `spdx` is an SPDX expression or `NOASSERTION`.
- A `verified` entry needs a `basis`; an `unverified` entry can list `candidates`.
- `scope` is `app`, `website`, or `runtime-reference`. A `runtime-reference` entry describes a
  pinned runtime component and applies only when no prepared runtime supplies a license index.
- `ecosystem` and `package` name a SwiftPM or npm package, and the check compares versions.

`textOrigins` records where each text came from. Take a text from the package checkout or
`node_modules`; otherwise copy the canonical SPDX text from `spdx/license-list-data` and record the
tag. Never mark a license `verified` without a text or a project record that proves it.

## Add a dependency

1. Add the package to `Package.swift` or `web/package.json`.
2. Add its license text to `docs/legal/licenses/`.
3. Add an entry to `docs/legal/licenses/index.json` and a `textOrigins` record.
4. Run `uv run --locked scripts/licenses.py` to update the generated blocks in `docs/legal/`.
5. Run `uv run --locked scripts/licenses.py --check`.

For a new resource file, add its name to `paths` of an entry, and mark the entry `unverified` if
its origin or license is unknown.

## Check and publish

`--check` fails on a wrong field, unsafe path, duplicate name, missing or mismatched version, a
missing text or origin record, or a stale generated block. `just check scripts` runs it through
`scripts/tests/test_licenses.py`. An `unverified` component is a warning; `--strict` makes warnings
errors.

`docs/legal/license-texts.md` holds every license text and is published at `/legal/license-texts/`.
Without a prepared runtime, the page lists the `runtime-reference` entries. To merge the runtime
index, run `uv run --locked scripts/licenses.py --runtime .build/runtime-x86` and commit the
result; run `--check` with the same option to find a stale page.

## Build the app

`scripts/build_app.py` calls `stage_bundle`, which writes
`Contents/Resources/ThirdPartyNotices.deflate`: a raw-deflate Markdown document with the app
components and each distinct license text once. Website-only components and the runtime are not in
the file. The app decodes it with the Compression framework for **Third-Party Notices** in
**Settings → About**, and the repository keeps no copy.
[Bundled resources](architecture/README.md#bundled-resources) lists the other bundle files.

## Generated blocks

`scripts/licenses.py` owns `<!-- licenses:begin NAME -->` and `<!-- licenses:end NAME -->`, and
`scripts/update_runtime.py` owns `<!-- runtime:begin NAME -->` and `<!-- runtime:end NAME -->` (see
[Runtime updates](releases-and-updates.md#runtime-updates)). Each script ignores the other's
markers. Do not edit lines between markers by hand or put a marker inside a table.

## Strict mode

Pass `--strict-licenses` to `scripts/build_app.py` or `scripts/build_dmg.py`. Run
`uv run --locked scripts/licenses.py --check --strict --runtime .build/runtime-x86` for the same
rules without a build. The check fails when the runtime has no `Licenses/index.json` or
`NOTICE.md`, or when an app or runtime component is `unverified`. The default build only warns. The
release workflow runs `just dmg --strict-licenses`, and the
[release review](releases-and-updates.md#release-review) confirms the result before publication.
