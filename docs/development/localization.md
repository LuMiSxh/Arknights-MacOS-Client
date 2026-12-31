---
title: Localization
description: String catalogs, Crowdin translations, the pseudo-language, and text that stays English
order: 22
audience: developers
---

# Localization

The launcher takes its text from the string catalogs in `Resources/Localization/`. English is the source language.

| Catalog           | Content                                                      | Source                                                           |
| ----------------- | ------------------------------------------------------------ | ---------------------------------------------------------------- |
| `Localizable`     | Interface text                                               | The Swift sources, through `just l10n extract`                   |
| `SupportArticles` | Recovery text of the support codes                           | `scripts/config/support-codes.toml`, through `just l10n extract` |
| `InfoPlist`       | App name, copyright, and permission text that macOS displays | Edited by hand                                                   |

The app build compiles the catalogs. **Settings → General → Language** lists each compiled language, so a new language needs no code change.

## Add or change text

1. Write the English text in the view. [`AGENTS.md`](https://github.com/LuMiSxh/Arknights-MacOS-Client/blob/main/AGENTS.md) says how it reaches the catalogs and what stays out of them.
2. Run `just l10n extract`. It takes the text from the Swift compiler.
3. Run `just l10n check`. Neither `just ci` nor the CI workflow runs it.
4. Put the changed catalogs in the same change.

A plain `String` never reaches the catalogs, and no check reports it. Use the [pseudo-language](#pseudo-language) to find such text.

In `Localizable`, the English text is usually the key. When the same English text has different meanings in different places, give the separate meaning an explicit key with `defaultValue:` and a `comment:` so translators can translate each one independently. A changed text is a new key without translations, so existing text is frozen. In `SupportArticles`, the key does not contain the English text. A changed text there keeps its translations and marks them for review.

## Translate

Translators work in the open [Crowdin project](https://crowdin.com/project/arknights-macos-client). They need neither Git nor Xcode.

`crowdin.yml` maps the three catalogs for Crowdin's GitHub integration. Crowdin sends translations as the pull request "New Crowdin updates" from the `l10n` branch to `main`.

Review that pull request as a maintainer:

1. Run `just l10n check` to validate the catalogs.
2. Run `just l10n status` to see the coverage of each language.
3. Run `just preview --lang ja` to look at the result in that language.

Text without a translation appears in English. One translated text in `Localizable` or `InfoPlist` is enough to list a language. Merge a language only when it is ready for users.

## Pseudo-language

`just preview --lang pseudo` shows the text of `Localizable` longer, with accents, and in brackets. Text that stays plain English is not in that catalog. Text that is cut off needs a more flexible layout.

Development builds also list the pseudo-language in the settings. Releases do not contain it.

## Text that stays English

- Log details. See [Logging](logging.md).
- The Discord status, except the server name.
- Text that only development builds show.
- The website, `docs/`, and `CHANGELOG.md`.
