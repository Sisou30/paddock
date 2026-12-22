# Paddock

**A wall-tablet interface for Home Assistant** — lights, shutters, heating, cameras, music, cinema, energy,
schedules and modes — that also runs on a phone, and as a desktop app on Mac, Windows and Linux.

[![Discord](https://img.shields.io/badge/Discord-Join%20the%20community-5865F2?logo=discord&logoColor=white)](https://discord.gg/ydygF4gdGg) [![Pull requests](https://img.shields.io/github/issues-pr/paduction/paddock?label=Pull%20requests&logo=github)](https://github.com/paduction/paddock/pulls) [![Issues](https://img.shields.io/github/issues/paduction/paddock?label=Issues&logo=github)](https://github.com/paduction/paddock/issues)

[Lire en français](README.fr.md)

![The home page](docs/images/home-dark.png)

| | |
|---|---|
| ![Lighting](docs/images/lights-dark.png) | ![Shutters](docs/images/covers-dark.png) |
| ![Music](docs/images/music-dark.png) | ![Films](docs/images/cinema-dark.png) |
| ![Energy](docs/images/energy-dark.png) | ![Cleaning](docs/images/cleaning-dark.png) |
| ![Schedules and modes](docs/images/automations-dark.png) | ![The home page, light theme](docs/images/home-light.png) |

<sub>A fictional home. The film posters, album covers, titles and artists are invented for the demo.</sub>

- **Your home stays yours.** The app contains nothing about your house. Everything specific (entities, rooms, keys)
  lives in one file, `paddock.yaml`, inside your Home Assistant, and is only given to signed-in devices.
- **Only what you have.** A screen you do not configure (games, music, energy, cameras…) is simply not shown.
- **Schedules and modes, made on the wall.** "Leaving", "Good night", the pool pump from 6 to 8, the shutters at sunset:
  created and edited in the interface, run by Home Assistant.
- **In nine languages.** English, French, Spanish, German, Italian, Polish, Russian, Chinese and Japanese
  ([help with the translations](CONTRIBUTING.md#translations)).
- **The design file is open too.** Variables for colours, spacing, radii and motion, 117 components and 66 screens:
  [Paddock on Figma](https://www.figma.com/community/file/1707764094286027560/paddock-home-assistant-wall-tablet-ui-kit-design-system) (on Figma Community, free to duplicate).

## Install in four steps

You need a working Home Assistant, plus [Node 22+](https://nodejs.org) and [pnpm](https://pnpm.io) on your computer.

```bash
git clone https://github.com/paduction/paddock && cd paddock
pnpm install
cp tools/deploy.example.env tools/deploy.local.env   # then fill it in (Home Assistant address, token, SSH)

pnpm discover --draft   # 1. reads your Home Assistant and writes a first paddock.yaml
                        # 2. edit paddock.yaml: keep what you want on the wall
pnpm config:check       # 3. checks it (settings, and that every entity exists)
pnpm run deploy         # 4. builds and copies everything to Home Assistant
```

Then, in Home Assistant: restart once, add the **Paddock** integration (Settings → Devices & services),
and open `http://<your-home-assistant>:8123/local/paddock.html` on the tablet.

The full walk-through, including an install without SSH, is in **[docs/en/install.md](docs/en/install.md)**.

### With an AI assistant

The repository is written to be driven by a coding assistant. With [Claude Code](https://claude.com/claude-code):

```
/paddock-setup
```

It asks a few questions, runs the commands above for you, writes `paddock.yaml` from your real entities and
checks it. Other assistants read [AGENTS.md](AGENTS.md), which explains the repository and the same procedure.

## Documentation

| | English | Français |
|---|---|---|
| Install | [install.md](docs/en/install.md) | [install.md](docs/fr/install.md) |
| Every setting of `paddock.yaml` | [configuration.md](docs/en/configuration.md) | [configuration.md](docs/fr/configuration.md) |
| What each screen needs | [modules.md](docs/en/modules.md) | [modules.md](docs/fr/modules.md) |
| Schedules and modes | [automations.md](docs/en/automations.md) | [automations.md](docs/fr/automations.md) |
| The alarm | [alarm.md](docs/en/alarm.md) | [alarm.md](docs/fr/alarm.md) |
| Notifications on your phones | [notifications.md](docs/en/notifications.md) | [notifications.md](docs/fr/notifications.md) |
| Setting up the tablet | [tablet.md](docs/en/tablet.md) | [tablet.md](docs/fr/tablet.md) |
| On a phone | [phone.md](docs/en/phone.md) | [phone.md](docs/fr/phone.md) |
| Accounts, security, access from outside | [security.md](docs/en/security.md) | [security.md](docs/fr/security.md) |

## Desktop app (Mac, Windows, Linux)

The same interface in a window on your computer: `apps/desktop` is a small [Tauri](https://tauri.app) shell (Rust)
around the tablet build. At first launch it asks for your Home Assistant address, a username and a password,
then reads the same `paddock.yaml` as the tablet.

```bash
pnpm desktop:dev     # the window, with live reload
pnpm desktop:build   # installer in apps/desktop/src-tauri/target/release/bundle
```

You need [Rust](https://rustup.rs) and, on Linux, the WebKitGTK libraries
(`libwebkit2gtk-4.1-dev libgtk-3-dev librsvg2-dev libayatana-appindicator3-dev`).
There is no installer to download: you build the app on your own computer, for the system you are on,
from your copy of the code. It is built and used every day on macOS, and its Linux packages (deb, rpm, AppImage) build.
Windows has not been tried yet: if you build it there, an issue telling how it went is welcome.

What differs from the tablet: links open in your browser, F11 switches to full screen,
the window remembers its size, and there is no screensaver.

## Working on the code

```bash
pnpm dev          # http://localhost:5173 — asks for your Home Assistant address, then to sign in
pnpm test         # rules of the home (Vitest)
pnpm typecheck
pnpm build        # apps/tablet/dist
```

```
packages/
  core/     no React — Home Assistant connection (ha/), rules of the home (domain/), shape of paddock.yaml (config/)
  ui/       no Home Assistant — touch components, design tokens, fonts. Props in, events out.
apps/
  tablet/   the app: stores (controllers), widgets (store + ui), pages, i18n (9 languages)
  desktop/  the same app in a desktop window (Tauri shell, no interface code of its own)
custom_components/paddock/   Home Assistant integration: serves paddock.yaml to signed-in devices
server/plex-info/            optional: read-only view of a Plex library for the Films screen
tools/                       discover, config:check, deploy
```

The rule that keeps it readable: a component in `ui` never knows Home Assistant exists,
and a rule in `core/domain` never knows React exists.

| Layer | Example | Depends on |
|---|---|---|
| Domain rule | `core/src/domain/lights.ts` — what is a lit light, which service to call | nothing |
| Controller | `tablet/src/stores/lights.store.ts` — state + allowed actions | core |
| Component | `ui/src/components/LightTile` — drawing and gestures | nothing |
| Widget | `tablet/src/widgets/LightWidget.tsx` — connects one light to one tile | all of the above |

More in [AGENTS.md](AGENTS.md), which is as useful to people as to assistants.
To propose a change: [CONTRIBUTING.md](CONTRIBUTING.md). To report a security problem: [SECURITY.md](SECURITY.md).

## Community

- **[Discord](https://discord.gg/ydygF4gdGg)**: the official Paddock server, in English. Help in #help, ideas in #ideas, photos of your wall in #show-your-wall, and every new release in #announcements.
- **[Pull requests](https://github.com/paduction/paddock/pulls)**: open ones and past ones. Read [CONTRIBUTING.md](CONTRIBUTING.md) first; every merged pull request is thanked, and earns the Contributor role on Discord.
- **[Issues](https://github.com/paduction/paddock/issues)**: bugs that are sure, so they are not lost. Questions go to Discord.
- Security problems: [SECURITY.md](SECURITY.md), never in public.

## Credits

- Icons: [Material Symbols Rounded](https://fonts.google.com/icons) — Apache 2.0
- Typeface: [Manrope](https://fonts.google.com/specimen/Manrope) — SIL Open Font License
- Desktop shell: [Tauri](https://tauri.app) — MIT / Apache 2.0
- Home Assistant connection: [home-assistant-js-websocket](https://github.com/home-assistant/home-assistant-js-websocket) — Apache 2.0
- Game details: [RAWG](https://rawg.io) (your own free key), Wikipedia and Wikidata

Paddock is an independent project, not affiliated with Home Assistant, Plex, Sony or Apple. MIT licence.
