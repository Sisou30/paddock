# Contributing to Paddock

Thank you for looking. Paddock is a personal project opened for others to use and adapt: issues, ideas and pull
requests are welcome, and answered when time allows.

## Before you start

Questions, ideas or help: the [Paddock Discord](https://discord.gg/ydygF4gdGg) (in English). Bugs that are sure still go to GitHub Issues.

- **A question about your own install** (an entity that does not show, a screen that stays hidden): read
  [docs/en/install.md](docs/en/install.md) and [docs/en/modules.md](docs/en/modules.md), run `pnpm config:check`,
  then open an issue with what the check printed.
- **A bug**: open an issue with the steps, what you expected and what happened.
- **A larger change** (a new screen, a new setting): open an issue first, so we agree on the shape before you write it.

## Never share your home

`paddock.yaml`, `tools/deploy.local.env` and anything named `*.local.*` describe your real home and hold your keys.
They are git-ignored on purpose. Do not paste them into an issue or a pull request: replace entity ids, names,
addresses and tokens with invented ones.

`pnpm check:private` reads every tracked file and refuses what looks private: a token, a key, an address of a home
network, an e-mail address, a folder of your computer, or one of the files above added by force. It runs on every
pull request, and before every push once you turn the hook on (worth doing right after cloning):

```bash
git config core.hooksPath .githooks
```

It only knows shapes. The name of a room, of a person or of an entity looks like any other word: read your diff too.

## Working on the code

[AGENTS.md](AGENTS.md) is the guide, for people as much as for assistants: the map of the repository, the layering
rule (`ui` never knows Home Assistant, `core/domain` never knows React), and what a new setting or a new text must touch.

Before you open a pull request:

```bash
pnpm check:private && pnpm check:i18n && pnpm typecheck && pnpm test && pnpm build && pnpm config:check --example
pytest          # only when custom_components/paddock changed
```

- Code, comments and commit messages are in English. Interface texts exist in every language, always all of them (see below).
- The example configuration stays a fictional home with neutral names.
- Styling uses the tokens (`var(--pd-…)`) and CSS Modules.
- One subject per pull request, with a message that says why.

## Translations

The interface speaks English, French, Spanish, German, Italian, Polish, Russian, Simplified Chinese and Japanese.
Each language is one file, `apps/tablet/src/i18n/locales/<code>.json`, with the same keys as `en.json`, in the same order.
The French and English texts are written by the author; the others were translated with an AI and **are waiting for
native speakers to read them**. A correction is welcome as a pull request that only touches that file:

- Keep every `{placeholder}` as it is: `{n}`, `{name}`, `{time}`… are filled in by the app.
- A text with plural forms (`{ "one": …, "other": … }`) needs the forms of your language: Polish and Russian
  `one`, `few`, `many`, `other`; Chinese and Japanese a plain string. You may give plural forms to a text that is a plain
  string in English, as long as `{n}` is in it.
- Space is short on a wall tablet: a label on a button or a tab should not be much longer than the English one.
- `pnpm check:i18n` tells you what is missing or wrong. To see the result, `pnpm dev` and set the browser's language
  (or `locale:` in `paddock.yaml`).

A new language is welcome too: [AGENTS.md](AGENTS.md#changing-the-code) lists the five places it touches.

## Licence

By contributing you agree that your contribution is published under the [MIT licence](LICENSE).
