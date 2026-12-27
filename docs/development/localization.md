---
title: Localization
description: String catalogs, translation workbooks, the pseudo-language, and text that stays English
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

1. Run `just l10n export ja`. It writes a workbook with a guide and a glossary to `.build/l10n/`.
2. Send the workbook to the translator, who needs neither Git nor Xcode.
3. Run `just l10n import ja FILE` with the finished workbook. It changes nothing when a placeholder or a key does not match.
4. Run `just l10n check`. `just l10n status` shows the coverage of each language.
5. Look at the result with `just preview --lang ja`.

Text without a translation appears in English. One translated text in `Localizable` or `InfoPlist` is enough to list a language, so commit a language only when it is ready for users.

`crowdin.yml` maps the catalogs for Crowdin. No command or workflow uses it.

## Pseudo-language

`just preview --lang pseudo` shows the text of `Localizable` longer, with accents, and in brackets. Text that stays plain English is not in that catalog. Text that is cut off needs a more flexible layout.

Development builds also list the pseudo-language in the settings. Releases do not contain it.

## Text that stays English

- Log details. See [Logging](logging.md).
- The Discord status, except the server name.
- Text that only development builds show.
- The website, `docs/`, and `CHANGELOG.md`.
