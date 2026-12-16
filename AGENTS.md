# Paddock — guide for AI assistants (and people in a hurry)

Paddock is an interface for Home Assistant, made for a wall tablet, that also runs as a desktop app.
This file tells you how the repository works, what you may and may not do, and how to help someone install it.

Two kinds of requests come up:

- **"Set Paddock up for my home"** → follow [Setting up a home](#setting-up-a-home). You edit `paddock.yaml`, not the code.
- **"Change or add something in Paddock"** → follow [Changing the code](#changing-the-code).

## Rules that always apply

1. **Nothing about a real home goes into a tracked file.** Entity ids, room names, people's names, addresses,
   tokens and keys live in git-ignored files only: `paddock.yaml`, `tools/deploy.local.env`, anything named
   `*.local.*`, `.env`. The example configuration uses a fictional home with neutral names; keep it that way.
   `pnpm check:private` refuses the shapes it can recognise (tokens, keys, private addresses, e-mail addresses,
   those files added by force) in CI and before a push; names and entity ids it cannot tell from other words.
2. **Never print, log, commit or copy a secret.** That means `HA_TOKEN`, the Plex token, the RAWG key.
   Do not `cat` the files that hold them; check that a value is set with `grep -c`, not by displaying it.
   In `paddock.yaml`, a secret is written `!secret name` and its value goes in Home Assistant's `secrets.yaml`.
3. **Ask before acting on the home.** Reading from Home Assistant (`pnpm discover`, `pnpm config:check`) is always
   fine. Deploying, restarting Home Assistant, or calling a service that moves something (a gate, a shutter,
   a heater) needs the person's explicit yes. Never test a setting by operating a real device.
4. **Do not invent entity ids.** Use the ones `pnpm discover` found. If something is missing, say so and ask.
5. **English for code, comments and commit messages.** Interface texts exist in every language of `LOCALES`, always all of them
   (`pnpm check:i18n` refuses a missing one).

## Map

```
packages/core/               no React, no browser UI
  src/ha/                    the Home Assistant connection (WebSocket), credentials, signing in (signin.ts)
  src/domain/                rules of the home: entity state → what to show, action → which service to call. Tested.
  src/config/schema.ts       the shape of paddock.yaml (TypeScript interfaces, each field commented)
  src/config/locales.ts      the languages of the interface (LOCALES) and how a device's language is matched
  src/config/validate.ts     the same shape as a runtime check (errors and warnings with their path)
packages/ui/                 no Home Assistant: touch components, props in, events out
  src/components/<Name>/     <Name>.tsx + <Name>.module.css
  src/tokens/tokens.css      design tokens (--pd-*), dark and light themes
apps/tablet/                 the app
  src/main.tsx               sign in → fetch paddock.yaml from Home Assistant → load the screens (start.tsx)
  src/config/                the live configuration object + the example (fictional home)
  src/stores/*.store.ts      controllers: read entities, apply domain rules, expose actions (Zustand)
  src/widgets/*Widget.tsx    one store connected to one ui component
  src/pages/*Page.tsx        a screen: layout of widgets
  src/shell/                 sidebar, tabs (tabs.ts hides unconfigured screens), setup screen
  src/phone/                 the phone layout: its shell (header, five tabs, selectors) and its home page
  src/i18n/locales/*.json    every text of the interface, one file per language; en.json defines the keys
  src/i18n/index.ts          t(), plural forms, dates and numbers in the chosen language
  src/desktop.ts             the only file that knows about the desktop shell
apps/apple/                  native apps in Swift (SwiftUI): iPhone with its widgets and notification extension, Apple TV, Mac.
                             They read paddock.yaml like the tablet: Shared/PaddockConfig.swift (its shape), HomeConfig.swift (what they use)
apps/desktop/                Tauri shell (Rust): a window around the tablet build, three commands, no UI code
custom_components/paddock/   Home Assistant integration (Python): serves paddock.yaml to signed-in devices,
                             the paddock.assign_account service, the automations (schedules and modes) and the alarm:
                             automations_model.py = the rules (no Home Assistant import), automations.py = storage, timers, websocket;
                             alarm_model.py and alarm.py, cut the same way; the phones: push.py (iPhones of the
                             Paddock app, through the relay), notices_model.py and notices.py (doorbell, person, gate, battery); navigation.py (the tablet's menu chosen on a screen)
tests/                       tests of the integration inside a test Home Assistant (pytest)
server/push-relay/           the push relay (Cloudflare Worker, one file): Apple's key, encrypted notifications to iPhones
server/plex-info/            optional service (Python, Docker): read-only view of a Plex library for the Films screen
tools/                       discover.ts, config-check.ts, config-export.ts, check-private.ts, deploy.sh
docs/en, docs/fr             user documentation, same pages in both languages
paddock.example.yaml         generated from the example configuration: pnpm config:export --example
```

The layering rule: `ui` never imports `core`'s Home Assistant code and never knows an entity id;
`core/domain` never imports React. A widget is the only place where the two meet.

## How the configuration travels

1. The person writes `paddock.yaml` and it is copied next to Home Assistant's `configuration.yaml`.
2. The integration answers the WebSocket command `paddock/config` with that file (secrets resolved),
   to any signed-in user. The static app itself contains no private data.
3. At startup the app signs in, fetches the configuration, validates it (`validateConfig`), and only then loads
   the screens. Invalid configuration → the setup screen lists the problems. The last good configuration is cached
   on the device for power cuts.

## Commands

| Command | What it does | Touches the home? |
|---|---|---|
| `pnpm install` | Installs dependencies. | no |
| `pnpm discover` | Lists the entities Paddock can use → `paddock.discovery.local.md` / `.json`. | reads |
| `pnpm discover --draft` | Also writes a first `paddock.yaml` (or `paddock.draft.local.yaml` if one exists). | reads |
| `pnpm config:check [file]` | Validates the configuration; with `HA_URL`/`HA_TOKEN`, checks every entity exists. Exit 1 on problems. | reads |
| `pnpm config:check --example` | Validates the example configuration. | no |
| `pnpm config:export --example` | Regenerates `paddock.example.yaml` from `paddock.config.example.ts`. | no |
| `pnpm dev` | The app at http://localhost:5173 with live reload. | signs in |
| `pnpm typecheck` / `pnpm test` / `pnpm build` | TypeScript, Vitest, production build. | no |
| `pnpm check:private` | Refuses tracked files that hold what looks like a token, a key, a home address, an e-mail. | no |
| `pnpm check:i18n` | Checks every language against English: same keys, same placeholders, the plural forms each language needs. | no |
| `pytest` | Tests of the integration (`pip install pytest-homeassistant-custom-component` first). | no |
| `pnpm run deploy` | Builds, checks `paddock.yaml`, copies app + integration + `paddock.yaml` over SSH. | **writes — ask first** |
| `pnpm desktop:dev` / `pnpm desktop:build` | Desktop app (needs Rust). | no |

`HA_URL`, `HA_TOKEN` and the SSH settings come from the environment or from `tools/deploy.local.env`
(template: `tools/deploy.example.env`).

## Setting up a home

The detailed, conversational version of this procedure is the skill `.claude/skills/paddock-setup/SKILL.md`.
In short:

1. `pnpm install`. Make sure `tools/deploy.local.env` exists; if not, copy the example and ask the person to fill
   in `HA_URL` and `HA_TOKEN` themselves (do not ask them to paste the token into the chat).
2. `pnpm discover --draft`, then read `paddock.discovery.local.json`.
3. Ask what they want on the wall: which rooms and lights, which optional screens. Do not include everything
   Home Assistant has; a wall tablet shows the dozen things used every day.
4. Edit `paddock.yaml`. `docs/en/configuration.md` describes every setting, `docs/en/modules.md` what each
   optional screen needs, `paddock.example.yaml` shows a complete file.
5. `pnpm config:check` until it reports 0 errors and 0 missing entities. Explain remaining warnings.
6. With the person's agreement: `pnpm run deploy`, or give them the manual steps of `docs/en/install.md`.
7. Tell them what is left to do by hand: restart Home Assistant, add the Paddock integration, open the address
   on the tablet, create a non-administrator account (`docs/en/security.md`), set the tablet up (`docs/en/tablet.md`).

## Changing the code

The step-by-step version is the skill `.claude/skills/paddock-develop/SKILL.md`. The essentials:

- **A new setting** changes four places together: `schema.ts` (interface + comment), `validate.ts` (same shape),
  `paddock.config.example.ts` (fictional value), `docs/en/configuration.md` and `docs/fr/configuration.md`.
  Then `pnpm config:export --example`.
  The Apple apps have their own copy of the shape, `apps/apple/Shared/PaddockConfig.swift`: add the setting there too.
  `config:export --example` also writes the example as JSON for their test, which fails on a setting the Swift model does not read.
- **A new behaviour** starts as a pure function in `core/src/domain/` with a test next to it, then a store,
  then a widget. Presentation goes in `packages/ui` with no knowledge of Home Assistant.
- **A new text** is added to `apps/tablet/src/i18n/locales/en.json` first, then to every other file of that folder, at the same
  place (`pnpm check:i18n` checks the keys, their order, the placeholders and the plural forms). No hard-coded text in components.
  A count is written `{n}` and, when a word changes with it, as plural forms: `{ "one": "{n} light", "other": "{n} lights" }`.
  Each language has its own forms (Polish and Russian: `one`, `few`, `many`, `other`; Chinese and Japanese: a plain string), and
  a language may need them where English does not ("{n} days"). A text you cannot translate well is still added, in your best
  attempt, and said in the pull request so a native speaker can check it.
- **A new language** is a new `locales/<code>.json` (copy `en.json`), its code in `LOCALES` and its names in `locales.ts`,
  the integration's `custom_components/paddock/translations/<code>.json`, the alarm's phone messages (`MESSAGES` in
  `custom_components/paddock/alarm_model.py`), and a line in both `configuration.md`.
  A script that Manrope does not cover (it has Latin, Greek and Cyrillic) needs a system font stack in `packages/ui/src/styles.css`,
  as Chinese and Japanese have.
- **Styling** uses the tokens (`var(--pd-…)`) and CSS Modules. No inline colours, no new font.
- **Animated backgrounds** (a fire while heating, the water line of the pool) are `packages/ui/src/components/Ambience`.
  The wall tablet is slow: the water only moves by `transform` and `opacity`, each on its own element; the fire, whose
  outline has to change, is painted on a small canvas thirty times a second. A new background is driven by a prop
  of the tile (`heating`, `pumping`), never by an entity, and rests under `data-pd-still` and with reduced motion.
- **Two layouts, one set of pages.** A narrow screen held upright gets the phone layout (`Stage` decides and sets
  `data-pd-layout="phone"`; `?layout=phone` forces it). The pages, widgets and stores are the same: what differs is
  written at the end of each CSS module, under the comment "Phone layout", as `:global([data-pd-layout='phone']) .x`.
  On a phone the page scrolls, so anything dragged uses `touch-action: pan-y` and must not act on a mere touch;
  every window becomes a sheet rising from the bottom (`Sheet`). Check a new tile or window at 393 px wide.
- **Signing in** is a name and a password on Paddock's own screen (`shell/SetupScreen.tsx`, steps in
  `core/src/ha/signin.ts`); what stays on the device is a long-lived token named after it, never the password.
  Home Assistant only answers those requests to a page it serves: the desktop app sends them through its shell
  (`sign_in_post`), and from any other address the browser goes to Home Assistant's own page and comes back.
  `HA_URL=http://… pnpm dev` passes Home Assistant's addresses on, so the form can be tried from the dev server.
- **Mouse and keyboard** matter in the desktop app and in a browser, never on the wall: hover and the focus ring are
  two rules at the end of `packages/ui/src/styles.css` (pointer devices only), a window that closes takes
  `useEscape(onClose)`, and what is dragged with a finger gets `tabIndex` and keys (see `LightTile`).
- **Optional screens stay optional.** Code must work when an optional block of the configuration is absent.
- **The integration** is the only Python that runs in Home Assistant. It reads YAML 1.1, where the keys `on`
  and `off` become booleans: `_named_keys` restores them. Keep that in mind for any new setting name.
  The tools read and write `paddock.yaml` the same way (`tools/lib/ha.ts`): always go through `readYaml` / `writeYaml`.
- **Automations** have their shapes in two places that must agree: `core/src/domain/automations.ts` (interface)
  and `custom_components/paddock/automations_model.py` (what Home Assistant accepts and runs). A websocket command
  never uses the field `id`: it is the number of the message itself. An automation only acts on the devices,
  and only listens to the sensors, that `paddock.yaml` already names (`allowed_entities`, `allowed_sensors`):
  a new trigger or condition keeps to that list.
- **The alarm** follows the same split and the same two places (`core/src/domain/alarm.ts`, `alarm_model.py`). Its code
  never leaves Home Assistant: only a salted hash is kept, and no command returns it. What can weaken an armed alarm
  (its settings) is refused until it is disarmed. It arms by itself only when every person of `paddock.yaml` is
  known to be outside the chosen zone (`whereabouts`, `may_arm`): someone Home Assistant cannot place may be at home.
- **Notifications to phones** (users' guide: `docs/en/notifications.md`). One way out for all of them,
  `async_tell` in `push.py`: a phone is a `mobile_app_…` service (the Home Assistant app) or `paddock_<id>` (an iPhone
  of the Paddock app). Such an iPhone registers itself (`paddock/push/register`: the relay's device and key, and its
  own AES-256 key); `seal` encrypts every notification for it, the relay (`server/push-relay/worker.js`) passes an
  opaque blob to Apple, the app's Notification Service Extension (`PushPhone.open`) decrypts it and adds the camera
  picture. A payload has the shape of a `notify.mobile_app_…` call (`title`, `message`, `data.tag`, `data.push`
  interruption level, `data.camera` / `data.entity_id`); the same one goes to both kinds of phone.
  A new kind of notification: its words in `MESSAGES` of `notices_model.py` (every language, same blanks), its key in
  `KINDS`, what in `paddock.yaml` allows it (`available`), what it listens to in `notices.py` (a kind that can repeat
  gets a quiet time), the tablet's `notices.kind.<kind>` in every locale, `PaddockNotices.kindName` in Swift, a line in
  both `notifications.md` and `alarm.md`, and a test in `tests/test_notices.py`.
  Limits: 30 an hour per phone in `async_tell` (the alarm's tag gets through), 20 a minute per phone in the relay.
  Never in the repository, a log or a reply: the Apple key (`.p8`), `RELAY_SECRET`, a phone's `key` or `secret`.
  The relay's secrets are Cloudflare **Secrets**, never plain variables (`npx wrangler secret put`).
- Before finishing: `pnpm check:private && pnpm check:i18n && pnpm typecheck && pnpm test && pnpm build && pnpm config:check --example`, and `pytest` when the integration changed.
  An address in a document or a test is one of the examples listed at the top of `tools/check-private.ts`.

## Things that are easy to get wrong

- `paddock.yaml` at the repository root is the person's real home. It is git-ignored: never `git add -f` it,
  never paste its content into an issue, a commit message or a tracked file.
- The tablet caches the app aggressively; it is always opened through `/local/paddock.html` (`loader.html`),
  which adds a unique address on every load. Do not link to `index.html` directly.
- A change in `custom_components/paddock` only takes effect after Home Assistant restarts.
- Several screens depend on specific integrations (Music Assistant, PlayStation Network, Eufy-style security
  selects, Météo-France sensors, Fully Kiosk). `docs/en/modules.md` is the reference; do not assume they exist.
- The **Events tab of the Cameras screen** is empty until `cameras.eventsRoot` names the media folder where detections
  are saved (with the Anker eufy Home Security integration: `media-source://media_source/local/eufy_home_security`).
  `pnpm discover` lists entities, not media folders, so the draft never contains it: add it by hand when the home has
  such a folder. Layout and troubleshooting: "Camera events" in `docs/en/modules.md`.
- `apps/desktop` must stay a thin shell. Interface changes go in `apps/tablet` and `packages/ui`,
  and desktop differences are decided with `isDesktop` from `apps/tablet/src/desktop.ts`.
