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
| `locale` | required | Language of the interface: `en` English, `fr` French, `es` Spanish, `de` German, `it` Italian, `pl` Polish, `ru` Russian, `zh` Simplified Chinese, `ja` Japanese, `sv` Swedish. Dates and numbers follow it. Before signing in, the sign-in screen uses the device's language. |
| `idleMinutes` | required | Minutes without a touch before the screensaver (tablet only). `0`: never a screensaver, the page shown stays (the clock button still opens it on demand). |
| `automations.enabled` | optional | `false`: no schedules or modes made on the wall. The Automations tab and the badges on the tiles disappear, and Home Assistant refuses to save or run any (existing ones are kept but no longer run; a time range already started still ends). Useful when Home Assistant's own automations already drive the home. The refusal in Home Assistant needs the integration 0.6.0 or later. Default: on. |
| `automations.sensors[]` | optional | `{ entity, name, icon?, on?, off? }`: two-state sensors (`binary_sensor`, `input_boolean`) a schedule can start from or have as a condition, besides the presence detectors of the lights and the "person" sensors of the cameras, which are offered on their own. `on` / `off`: its two states in words ("Open" / "Closed"). Needs the integration 0.7.0 or later. |
| `homeAfterMinutes` | optional | Minutes without a touch before going back to the Home page, panels closed (tablet only). Without it, the page shown stays. |
| `multiHome` | optional | A second home, with its own Home Assistant and its own Paddock: `name` (this home) and `others: [{ name, url }]` (the other one; only the first entry is used). `url` is the address of its Home Assistant as this device can reach it, nothing after the host: `https://cabin.example.org`. The tablet and the browser then show the home's name above the clock; touch it to switch. Declare this home in the other `paddock.yaml` too, to come back. Keep names short (12 characters). Not in the iPhone, Apple TV, Mac or desktop apps yet. Step by step: [install.md](install.md#add-a-second-home). |
| `navigation.main` | optional | The tablet's menu: the screens always in the bar, in this order (`home`, `lights`, `covers`, `heating`, `cinema`, `gaming`, `music`, `energy`, `outdoor`, `cleaning`, `cameras`, `automations`), as many as you want (with many, the tabs tighten). The others are behind ⋯; a screen opened from there shows at the end of the bar while it is open. Without it: the first 5 screens of the home. **Edit** in the ⋯ menu changes them from the tablet, for every screen of the home, and can go back to this list (Paddock integration 0.14.0 or later; 0.16.0 to go past 7 tabs on the tablet or 4 on the phone). A screen the home does not have is never shown. |
| `navigation.more` | optional | The order of the screens behind ⋯. Without it, the usual order; a screen it leaves out still comes after. |
| `navigation.hidden` | optional | Screens never shown, anywhere (the phone layout too). |
| `navigation.phone` | optional | The phone's tabs (the phone layout of the page, and the iPhone app), in this order, as many as you want: past four, the bar scrolls sideways; the other screens are behind **More**, and a screen opened from there takes the fifth place while it is open. Without it: the first 4 screens of the home. **Edit** in the More sheet changes them from a phone, for every phone of the home (Paddock integration 0.14.0 or later; 0.16.0 to go past 7 tabs on the tablet or 4 on the phone). |

## home — the home page

| Setting | | |
|---|---|---|
| `home.openings` | optional | List of `{ entity, name }` door and window contact sensors (`binary_sensor`, on = open). See [modules.md](modules.md#doors-and-windows). |
| `home.summary` | optional | Entity whose state is a sentence shown as "summary of the day". Without it, the card is not shown. |
| `home.climate.entity` | optional block | `climate` entity of the thermostat tile. |
| `home.climate.name` | | Title of the tile. |
| `home.climate.temperatureSensor` | optional | Sensor to use when the thermostat does not report the room temperature. |
| `home.gate.entity` | optional block | `cover` entity of the gate or garage door. |
| `home.gate.name` | | Title of the tile. |
| `home.gate.alertAfterMinutes` | | An alert appears when it stays open longer than this. |
| `home.gates[]` | optional list | One entry per garage door or gate, the first two on the Home page, all of them for the alerts (replaces `home.gate`, which still works as one `garage` entry). Each has `name`, `type` (`garage` or `portail`, for the icon), `command` (`cover`, `switch`, `script` or `button`: what opens it; a switch sends one pulse), `alertAfterMinutes`; optional `pedestrian`, `pedestrianSeconds`, `pedestrianSensor`, `hold`, `pedestrianHold`, `closesByItself` (see [Garage doors and gates](modules.md#garage-doors-and-gates)), `sensor` (`binary_sensor`, on = open), `openSeconds` (without a cover or a sensor: how long the tile says "open" after a press, default 60), `travelSeconds` (a door with one button for open, stop and close, with a `sensor`: how long it takes to open or close; for that long after a press the tile says it moves, and a press then stops it). |
| `home.actions[]` | optional | `{ entity, name, icon, detail?, code?, codeOn? }`: buttons among the quick actions of the Home page (a plug, a scene, a script…), before the heating buttons; four quick actions in all. `switch`, `light`, `input_boolean`, `fan` are switched on and off; `script`, `scene`, `button` are started. `code` (4 to 8 digits) is asked on a keypad before each press, on the screens `codeOn` names (`tablet`, `phone`; both without it). It keeps children away, it is not security: anyone signed in can read `paddock.yaml`. |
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
| `lighting.rows[]` | required | Layout of the page, top to bottom: `{ type: room, room: <name> }` for a row of lights, `{ type: scenes }` for the scenes row, left out when there is no scene. "Turn all off" is always in a bar at the top, and a room with two lights or more has its own "Turn off" button under its name. |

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
| `cameras.list[]` | required | `entity` (`camera`), `name`; optional `person` (binary sensor), `live: true` (refresh the picture every few seconds in the grid) and `actions`: buttons under the live picture, each `{ entity, name, icon }` (a `cover` opens or closes, a `light` / `switch` / `input_boolean` switches, a `script` / `scene` / `button` starts). Without `actions`, no buttons. |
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
`batteryState` (a sensor whose state is `charging`, `discharging` or `idle`: with it, the battery card shows which way the current runs: a band of light moves along the charge, green while it fills, coral while it empties, on the tablet and in the iPhone app; any other state is idle, no band. Without it, the direction is worked out from the last two readings of `battery`, and dropped after 10 minutes without a new reading),
`autonomy`, `selfConsumption` (live % sensors), `power` (live power drawn from the grid, in W, kW or VA: the grid card shows it instead of the last half hour's average), `gas` (cumulative gas sensor in kWh: gas meters often report a day or two late, so the gas card shows the last day known, with its date).
`consumers` (list of `{ entity, name }`, cumulative kWh sensors: a heat pump, a water heater…): one more line each on the day chart, three at most. They are already part of the total consumption, so they are details of it, not additions. Each entry of the chart's legend turns its line on or off with a tap. A fourth consumer is not drawn (`pnpm config:check` warns), and so is a sensor listed twice. What a consumer sensor must be: see [Energy consumers](modules.md#energy-consumers).
Only what is configured is shown, and the top row is shared between them: without `solar`, `autonomy` and `selfConsumption`, no gauges;
without `battery`, no battery; without `solar`, the chart only draws the consumption.

### energy.rate — the rate of the day (optional block)

For a rate whose price depends on the colour of the day (Tempo in France, for instance). A card on the Energy page,
with today's and tomorrow's colour and the days left, and alerts on the Home page.

| Setting | | |
|---|---|---|
| `energy.rate.name` | required | Title of the card, e.g. the name of the offer. |
| `energy.rate.today` | required | Sensor whose state is today's colour. |
| `energy.rate.tomorrow` | optional | Same for tomorrow (unknown until it is published). |
| `energy.rate.colours[]` | required | One entry per colour: `state` (the sensor's state, e.g. `Red`), `name` (shown name), `tone` (`blue`, `white`, `red`, `green` or `yellow`); optional: `alert` (`day`: an alert on such a day, `eve`: the day before, `both`), `left` (sensor of the days of this colour left). |

With the RTE Tempo integration, the states are `Bleu`, `Blanc` and `Rouge`.

## heating (optional block)

A screen with several rooms, a house-wide mode and buttons. The thermostat tile of the Home page (`home.climate`)
stays separate.

| Setting | | |
|---|---|---|
| `heating.zones[]` | required | One tile per room: `name`, `icon`; optional: `entity` (`climate`), `temperature` (sensor of the room's real temperature, preferred to the thermostat's), `humidity`, `setpoint` (sensor shown as the setpoint, e.g. a setpoint computed by your automations), `readOnly` (`true`: no − / + and no power button), `modes` (modes offered in the room's panel, among the thermostat's: `off`, `heat`, `cool`, `auto`, `dry`, `fan_only`, `heat_cool`; default: all; the presets the thermostat announces, such as `eco` or `boost`, are offered in the same panel), `fanModes` (fan speeds offered, in this order, with their shown name, e.g. `{ quiet: '1', low: '2' }` for a pellet stove's power; default: all, named as the thermostat names them), `home` (`true`: also on the Home page, in place of the thermostat when `home.climate` is not set, as compact tiles whose name opens the panel; at most 4 rooms next to the gate, 6 without it, the first ones when none has `home`). A room without `entity` only shows its temperature. |
| `heating.zones[].temperatures[]` | optional | Temperatures set from the room's panel: `name`, `entity` (`number` or `input_number`), `cooling` (the one used while the house cools), `when` (value of the room's `profile` sensor when this one is in use). The room may also have `profile` and `coolingProfile` (sensors naming the temperature in use), and `override`: `entity` (switch on while a setpoint is forced by hand; turning it off returns to the schedule), `remaining` (sensor of the time left), `duration` (`number` or `input_number`: how long it lasts). |
| `heating.machine` | optional | The machine heating the whole house (heat pump, boiler…), first tile of the page: `name`, `icon`, `mode` (`select` or `input_select`); optional: `labels` (shown name of each option), `stop` (the option that stops it: it becomes the power button, confirmed before stopping; write it between quotes if it is `off`), `cooling` (the option that cools), `temperature` (sensor shown large) and `temperatureName`, `readings[]` (`name`, `entity`), `error` (fault code sensor, shown unless it reports 0, none or ok), `absence` (`entity`, and optionally `from`, `to`: `datetime` or `input_datetime`; `temperature`, `coolingTemperature`: `number` or `input_number`). |
| `heating.mode` | optional | `entity` (`input_select` or `select`), `name`, `labels` (shown name of each option, e.g. `{ eco: Eco }`). |
| `heating.actions[]` | required, can be empty | `entity`, `name`, `icon`; optional: `detail`, `home` (`true`: also among the quick actions of the Home page, in the free places). An `input_boolean`, `switch` or `fan` is switched on and off; a `script`, `scene` or `button` is started with a press and never stopped from the wall (stopping a running script, such as a one-hour boost, would leave the house in the middle of what it does). |
| `heating.readings[]` | optional | `name`, `entity`, `icon`: values shown as a list (outdoor temperature, computed setpoint…). |

On a phone, heating shares the Energy tab (the selector at the top switches between them); a home with heating and no `energy` gets a Heating tab instead.

A press on the name of an adjustable room opens its panel (setpoint, mode, fan speed) when there is more to choose than on / off.

The power button only appears when the thermostat has an `off` mode; "on" sets it back to heating (`heat`), not to its last mode (an air conditioner could cool).

Keep `readOnly` (or a `setpoint`) for rooms whose setpoint your automations already set:
otherwise a setpoint changed on the wall is replaced the next time they run.
Paddock's automations (schedules and modes) cannot act on the devices of this screen.

## outdoor (optional block)

| Setting | | |
|---|---|---|
| `outdoor.pool` | optional | Pool temperature sensor. |
| `outdoor.poolName` | optional | Name of that probe on the pool card (default: "Water"). |
| `outdoor.poolProbe` | optional | `{ entity, name }`: a second water temperature, shown smaller on the pool card. |
| `outdoor.poolDevice` | optional | Big tile under the pool: `entity`, `name`, `icon`, `on` and `off` (status texts, e.g. "Filtering" / "Stopped"). Optional: `mode`, a `select` or `input_select` with two to five options (e.g. On / Auto / Off), shown as one button with several states in place of the switch; see [modules.md](modules.md). |
| `outdoor.poolDevice.boost` | optional | A `select` or `input_select` with an `off` option and durations (`2h`, `4h`…): − / + and a **Boost** button, then **Stop boost** while it runs. |
| `outdoor.poolDevice.program` | optional | A `select` or `input_select` that chooses how the pump is scheduled: a second row of choices. |
| `outdoor.poolDevice.remaining` | optional | Sensor with the minutes of filtration left (hours when its unit is `h`), shown under the name. |
| `outdoor.poolDevice.labels` | optional | Shown names of the options of `mode` and `program`, e.g. `{ auto: Auto, schedule: Schedule }`. |
| `outdoor.poolDevices[]` | optional | More tiles in the pool column, under the pump (e.g. the pool light). Same fields as `poolDevice` except the four above, one tile each. |
| `outdoor.devices[]` | required, may be empty | Same fields, one tile each. |

## cleaning (optional block)

`cleaning.robots[]`:

| Setting | | |
|---|---|---|
| `entity`, `name`, `model` | required | The `vacuum`, the panel title, the model shown under it. |
| `battery`, `error` | optional | Sensors. |
| `mode` | optional | `select` entity with the cleaning modes. |
| `modeLabels` | optional | Display name of each option of `mode`, of `kinds`, and of the fan speeds the robot reports (`quiet`, `Max+`…): without a name, Paddock shows the option as the robot gives it, translated when it is a common one. |
| `modes` | optional | Modes as a grid "what × how hard": `kinds[]` and `levels[]` (`id`, `label`, optional `icon`), `options` (`options.<kind>.<level>` = option of the select), optional `default`. |
| `kinds` | optional | `select` entity whose options are the kinds of cleaning (vacuum, mop, both), named with `modeLabels`. Without `modes`, the panel shows a row of kinds and a row of levels; the levels are the fan speeds the robot reports. |
| `currentRoom` | optional | Sensor naming the room the robot is in, shown as text. |
| `progress`, `cleanedArea` | optional | Sensors read while the robot cleans: the progress (%) and the surface cleaned (m²). |
| `alerts` | optional | Attention sensors (`binary_sensor`: dust bin full, tank missing…). Their names show on the status line while they are on. |
| `rooms[]` | optional | `{ area, name }`: Home Assistant areas the robot can clean. |
| `zones[]` | optional | `{ id, name, icon, rooms }`: areas grouped in zones. |
