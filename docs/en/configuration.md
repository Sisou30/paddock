# paddock.yaml, setting by setting

`paddock.yaml` sits next to `configuration.yaml` in Home Assistant. A complete example is
[paddock.example.yaml](../../paddock.example.yaml). `pnpm config:check` verifies your file.

- **Entity ids** are written as in Home Assistant: `light.living_room`. `pnpm discover` lists yours.
- **Icons** are [Material Symbols](https://fonts.google.com/icons) names: `table_lamp`, `blinds`, `valve`.
- **Secrets**: `rawgKey: !secret paddock_rawg_key`, with the value in Home Assistant's `secrets.yaml`.
- **Texts that are just `on`, `off`, `yes` or `no`** must be quoted (`on: "On"`): Home Assistant reads the bare words as true / false. `pnpm config:check` catches it.
- Settings marked *optional* can be left out. Leaving out a whole optional block hides its screen.

## General

| Setting | | |
|---|---|---|
| `locale` | required | `en` or `fr`: language of the interface. |
| `idleMinutes` | required | Minutes without a touch before the screensaver (tablet only). `0`: never a screensaver, the page shown stays (the clock button still opens it on demand). |
| `automations.enabled` | optional | `false`: no schedules or modes made on the wall. The Automations tab and the badges on the tiles disappear, and Home Assistant refuses to save or run any (existing ones are kept but no longer run; a time range already started still ends). Useful when Home Assistant's own automations already drive the home. The refusal in Home Assistant needs the integration 0.6.0 or later. Default: on. |
| `automations.sensors[]` | optional | `{ entity, name, icon?, on?, off? }`: two-state sensors (`binary_sensor`, `input_boolean`) a schedule can start from or have as a condition, besides the presence detectors of the lights and the "person" sensors of the cameras, which are offered on their own. `on` / `off`: its two states in words ("Open" / "Closed"). Needs the integration 0.7.0 or later. |
| `homeAfterMinutes` | optional | Minutes without a touch before going back to the Home page, panels closed (tablet only). Without it, the page shown stays. |

## home — the home page

| Setting | | |
|---|---|---|
| `home.summary` | optional | Entity whose state is a sentence shown as "summary of the day". Without it, the card is not shown. |
| `home.climate.entity` | optional block | `climate` entity of the thermostat tile. |
| `home.climate.name` | | Title of the tile. |
| `home.climate.temperatureSensor` | optional | Sensor to use when the thermostat does not report the room temperature. |
| `home.gate.entity` | optional block | `cover` entity of the gate or garage door. |
| `home.gate.name` | | Title of the tile. |
| `home.gate.alertAfterMinutes` | | An alert appears when it stays open longer than this. |
| `home.alerts.batteries` | required | List of battery sensors (%). May be empty: `[]`. |
| `home.alerts.batteryLow` | required | Level (%) under which a battery is reported. |
| `home.alerts.vigilance`, `nextRain` | optional | Météo-France sensors. |
| `home.alerts.people` | optional | List of `{ name, sensor }` person sensors for the "person detected" alert. Defaults to the cameras' person sensors. |

### home.cinema — cinema mode (optional block)

| Setting | | |
|---|---|---|
| `toggle` | required | `input_boolean` that your own automations watch to run the cinema mode. |
| `dimLights` | required | Ids (from `lighting.lights`) of the lights that must be off. |
| `screen.down`, `screen.up` | required | Scripts that move the projection screen. |
| `projector.on`, `projector.off` | required | Scripts that switch the projector. |
| `amplifier` | required | Switch (or any entity that turns on and off) of the amplifier. |
| `light` | optional | Id (from `lighting.lights`) of a light shown on the cinema page. |
| `player` | optional | `{ name, media, remote }`: the room's TV (media player and remote) for the "now playing" card and the remote. |

## lighting

| Setting | | |
|---|---|---|
| `lighting.lights[]` | required, can be empty | `id` (short, unique), `entity`, `name`, `room`, `icon`; optional `presence` (occupancy sensor shown on the tile) and `dimmable: false` (a plain switch, even for a lamp that could dim). `entity` is a `light`, or a `switch` / `input_boolean` for a lamp on a plain relay: the tile is then a switch, without a percentage. A `light` Home Assistant can only turn on and off is recognised by itself. Without lights or scenes, the Lighting screen is hidden. |
| `lighting.scenes[]` | required, may be empty | `id`, `entity` (`scene`), `name`, `icon`. |
| `lighting.rows[]` | required | Layout of the page, top to bottom: `{ type: room, room: <name> }` for a row of lights, `{ type: scenes }` for the scenes and "all off" row. |

## covers — shutters

`covers[]`: `id`, `entity` (`cover`), `name`, `group` (shutters with the same group are shown and moved together). Optional: `window: true` for a window that opens (roof window…): only its own tile moves it, never "Open all / Close all" nor "Close the shutters".

## people, calendars, sidebar

| Setting | | |
|---|---|---|
| `people[]` | required, may be empty | `name`, `entity` (`person`); optional `avatar`: `initials` (the default: the first letter of the name) or `photo` (the person's Home Assistant picture, when there is one; the letter otherwise). |
| `calendars[]` | required, may be empty | `entity` (`calendar`), `name`; optional `source` (e.g. "iCloud") and `people` (initials shown on every event). |
| `sidebar.weather` | optional | `weather` entity. |
| `sidebar.sun` | optional | Usually `sun.sun`. |
| `sidebar.outdoorTemperature`, `outdoorHumidity` | optional | Sensors that replace the weather entity's values. |
| `sidebar.indoor[]` | required, may be empty | Up to two rooms: `label`, `icon`, `tone` (`accent` or `blue`), `temperature`, optional `humidity`. |
| `sidebar.pool` | optional | Pool temperature sensor. |

## cameras (optional block)

| Setting | | |
|---|---|---|
| `cameras.list[]` | required | `entity` (`camera`), `name`; optional `person` (binary sensor) and `live: true` (refresh the picture every few seconds in the grid). |
| `cameras.doorbell` | optional | `{ event, camera }`: the `event` entity that fires `ring`, and the camera to show. |
| `cameras.security` | optional | `select` entities with the options `Home`, `Away`, `Disarmed`. The first is read, all are set together. |
| `cameras.eventsRoot` | optional | Media folder of Home Assistant where detections are recorded, for instance `media-source://media_source/local/eufy_home_security` with the Anker eufy Home Security integration. Without it the *Events* tab of the Cameras screen stays empty. Expected layout and troubleshooting: [modules.md](modules.md#things-that-are-specific). |

## music (optional block) — needs Music Assistant

| Setting | | |
|---|---|---|
| `music.player` | required | Default Music Assistant player. |
| `music.speakers[]` | required | `entity`, `name`; optional `members` (players grouped with it, e.g. the second speaker of a stereo pair) and `icon` (what it looks like: a [Material Symbols](https://fonts.google.com/icons) name such as `speaker`, `speaker_group`, `tv`, or Paddock's own `round_speaker`, `round_speaker_pair`). |
| `music.playlist` | optional | Name of the playlist shown in the queue. |

## movies (optional block) — needs plex-info, see modules.md

| Setting | | |
|---|---|---|
| `movies.server` | required | Address of the plex-info service, e.g. `http://192.168.1.20:8098`. |
| `movies.playScript` | required | Script that opens a film on a TV. |
| `movies.tvs[]` | required | `media`, `remote`, `name`, `plexKeyword` (word in the name of that TV's Plex player), `where` ("in the living room"), `remoteTitle`. |

## gaming (optional block) — needs the PlayStation Network integration

| Setting | | |
|---|---|---|
| `gaming.name` | required | Title of the column, e.g. `PS5`. |
| `gaming.console` | required | The console's `media_player`. |
| `gaming.account` | optional | Sensors of the account: `status`, `lastOnline`, `nowPlaying`, `trophyLevel`, `onlineId`, `avatar` (image), `plus` (binary sensor), `nextLevel`, `platinum`, `gold`, `silver`, `bronze`. |
| `gaming.power` | optional | Switch: on = awake, off = rest mode. |
| `gaming.rawgKey` | optional | Your RAWG key, as `!secret …`. Without it, only the Wikipedia description is shown. |
| `gaming.wikipedia` | optional | Wikipedia language for descriptions (defaults to `locale`). |
| `gaming.trailerSound` | optional | `{ player, volume, restore }`: tablet volume while a trailer plays, and after. |

## energy (optional block)

All optional: `solar`, `grid`, `green`, `charge`, `discharge` (cumulative kWh sensors), `battery` (kWh),
`batteryCapacityKwh` (number; leave out for a virtual battery), `batteryNote` (text shown instead),
`batteryScaleKwh` (without a capacity: the kWh at which the card looks full, its background drawing the level; default 100),
`autonomy`, `selfConsumption` (live % sensors), `power` (live power drawn from the grid, in W, kW or VA: the grid card shows it instead of the last half hour's average), `gas` (cumulative gas sensor in kWh: gas meters often report a day or two late, so the gas card shows the last day known, with its date).
Only what is configured is shown, and the top row is shared between them: without `solar`, `autonomy` and `selfConsumption`, no gauges;
without `battery`, no battery; without `solar`, the chart only draws the consumption.

## outdoor (optional block)

| Setting | | |
|---|---|---|
| `outdoor.pool` | optional | Pool temperature sensor. |
| `outdoor.poolDevice` | optional | Big tile under the pool: `entity`, `name`, `icon`, `on` and `off` (status texts, e.g. "Filtering" / "Stopped"). Optional: `mode`, a `select` or `input_select` with two to five options (e.g. On / Auto / Off), shown as one button with several states in place of the switch; see [modules.md](modules.md). |
| `outdoor.devices[]` | required, may be empty | Same fields, one tile each. |

## cleaning (optional block)

`cleaning.robots[]`:

| Setting | | |
|---|---|---|
| `entity`, `name`, `model` | required | The `vacuum`, the panel title, the model shown under it. |
| `battery`, `error` | optional | Sensors. |
| `mode` | optional | `select` entity with the cleaning modes. |
| `modeLabels` | optional | Display name of each option of `mode`. |
| `modes` | optional | Modes as a grid "what × how hard": `kinds[]` and `levels[]` (`id`, `label`, optional `icon`), `options` (`options.<kind>.<level>` = option of the select), optional `default`. |
| `rooms[]` | optional | `{ area, name }`: Home Assistant areas the robot can clean. |
| `zones[]` | optional | `{ id, name, icon, rooms }`: areas grouped in zones. |
