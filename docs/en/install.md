# Installing Paddock

Paddock has three parts:

| Part | Where it goes | What it does |
|---|---|---|
| The app | `/config/www/paddock/` in Home Assistant | The interface the tablet opens. Contains nothing about your home. |
| The integration | `/config/custom_components/paddock/` | Gives `paddock.yaml` to devices that are signed in. |
| `paddock.yaml` | `/config/paddock.yaml`, next to `configuration.yaml` | Your home: which entities appear where. |

You need a working Home Assistant, and on your computer [Node 22 or newer](https://nodejs.org) and [pnpm](https://pnpm.io).

```bash
git clone https://github.com/paduction/paddock && cd paddock
pnpm install
```

## 1. Give the tools access to Home Assistant

```bash
cp tools/deploy.example.env tools/deploy.local.env
```

Fill in `tools/deploy.local.env` (it is git-ignored):

- `HA_URL` and `HA_TOKEN` — used by `pnpm discover` and `pnpm config:check`, which only read.
  Create the token in Home Assistant: your profile (bottom left) → **Security** → **Long-lived access tokens**.
- `HA_HOST`, `HA_PORT`, `HA_KEY` — used by `pnpm run deploy` to copy files over SSH.
  Install the **Terminal & SSH** app in Home Assistant and put your public key in its configuration.
  No SSH? Skip these and use the manual install below.

## 2. Write paddock.yaml

Let Paddock look at what you have:

```bash
pnpm discover --draft
```

This writes:

- `paddock.yaml` — a first version built from your lights, shutters, people, calendars, cameras…
- `paddock.discovery.local.md` — every entity Paddock can use, sorted by setting, with names and areas.

Now edit `paddock.yaml`: remove what you do not want on the wall, rename, choose icons
(names from [Material Symbols](https://fonts.google.com/icons), e.g. `table_lamp`).
The cinema, films, games, energy and outdoor screens are not guessed: copy those parts from
`paddock.example.yaml` and replace the entity ids, using the discovery file to find them.

Every setting is described in [configuration.md](configuration.md); what each screen needs in Home Assistant
is in [modules.md](modules.md).

Check your work as often as you like:

```bash
pnpm config:check
```

It reports missing or mistyped settings, and entities that do not exist in your Home Assistant.

A key or password never goes in `paddock.yaml` itself: write `!secret some_name` and put the value in
Home Assistant's `secrets.yaml`.

## 3. Copy everything to Home Assistant

### With the deploy script

```bash
pnpm run deploy
```

It builds the app, checks `paddock.yaml`, then copies the app, the integration and `paddock.yaml`.

### By hand (Samba, File editor, Studio Code Server…)

```bash
pnpm build
```

Then copy:

- everything in `apps/tablet/dist/` except `loader.html` (the page, `assets/`, the icons, `manifest.webmanifest`) → `/config/www/paddock/`
- `apps/tablet/dist/loader.html` → `/config/www/paddock.html`
- `custom_components/paddock/` → `/config/custom_components/paddock/`
- `paddock.yaml` → `/config/paddock.yaml`

The integration alone can also be installed with [HACS](https://hacs.xyz): add
`https://github.com/paduction/paddock` as a custom repository of type *Integration*.

## 4. Turn the integration on

1. Restart Home Assistant (needed once, and after each update of the integration).
2. **Settings → Devices & services → Add integration → Paddock**. There is nothing to fill in.

## 5. Open it

On the tablet, open `http://<your-home-assistant>:8123/local/paddock.html`.
Paddock asks you to sign in, once: the username and password of a Home Assistant account (and the two-factor code
if the account has one). The password is not kept: Paddock has a token created in the name of this device, which
shows in the profile of the account. You can also paste a long-lived token ("Use an access token").
Use an account that is **not** an administrator: see [security.md](security.md).

Then set the tablet up as a wall display: [tablet.md](tablet.md).

## Add a second home

A holiday house or a second flat, with its own Home Assistant. The tablet and the browser then switch from one home
to the other and say when something happens in the other one. It is optional: with one home nothing changes.
The iPhone, Apple TV, Mac and desktop apps do not do it yet.

1. **Install Paddock there** as described above, with its own `paddock.yaml`.
2. **Make each home reachable from the other** with Nabu Casa, a VPN or a reverse proxy — never a forwarded port
   (see [security.md](security.md#access-from-outside-your-home)). Use `https` for both: a page opened with `https`
   cannot connect to an `http` home, so it has no dot and no doorbell there, only the switch.
3. **Declare each home in the other.** In the `paddock.yaml` of the first:

   ```yaml
   multiHome:
     name: Home                            # this home
     others:
       - name: Cabin                       # the other one
         url: https://cabin.example.org    # its Home Assistant, nothing after the address
   ```

   and in the `paddock.yaml` of the second, the other way round. Run `pnpm config:check`, deploy or copy the file,
   and reload the page.
4. **Switch**: touch the home's name (above the clock; the title of the home page on a phone), then the other name.
   The first time, sign in there. A wall tablet left on the other home comes back by itself after 5 minutes without a touch.
5. **Turn the dot on**: touch the name, then **Connect to …**. The other home's Paddock opens: sign in there, then
   touch **Allow**. You are sent back with the dot on. Once on each screen: that sign-in also serves your visits.

A kiosk browser limited to certain addresses (Fully Kiosk's URL whitelist) must allow the second one.

| Dot next to the name | What it says about the other home |
|---|---|
| none | Nothing to see. |
| red | Its alarm is ringing. |
| yellow | Something to look at: a door or window open with nobody there, a gate left open, a person seen, a ring at the door. After a person or a ring it stays until you go and see. |
| grey | No news: it does not answer, or this screen is not signed in there. |

**Its doorbell** (`cameras.doorbell` of the other home) takes the screen like yours, under the name of that home, with
the buttons of the camera. A ring at your own door comes first. The live picture uses WebRTC; where that does not get
through, the picture is refreshed every two seconds. The screen must be open: a wall tablet gets no notification.

## Later

- **Changing a setting**: edit `paddock.yaml`, run `pnpm config:check`, then `pnpm run deploy` (or copy the file).
  Reload the page on the tablet. Home Assistant does not need a restart for `paddock.yaml`.
- **Updating Paddock**: `git pull`, `pnpm install`, `pnpm run deploy`. Restart Home Assistant if `custom_components/paddock` changed.
- **Seeing the setup screen again**: add `#settings` to the address.

## When something is wrong

| What you see | What to do |
|---|---|
| "Home Assistant has no settings for Paddock" | The integration is not added, or `/config/paddock.yaml` is missing. |
| "paddock.yaml has mistakes" followed by a list | Fix the listed settings; `pnpm config:check` shows the same list. |
| "The access of this device was refused" | Its token was deleted in Home Assistant: sign in again. |
| "Home Assistant refuses this sign-in" | Too many attempts (Home Assistant blocks the device for a while), or an account limited to the local network used from outside. |
| A tile stays empty or grey | Its entity id is wrong or the device is offline: `pnpm config:check`. |
| A tab is missing | That screen is not configured in `paddock.yaml`: see [modules.md](modules.md). |
