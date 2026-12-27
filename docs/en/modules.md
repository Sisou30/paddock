# What each screen needs

A screen appears when its part of `paddock.yaml` is filled in. Home and Shutters are always there, Lighting as soon as there is a light or a scene;
the others are optional. This page says what each one expects from Home Assistant.

| Screen | Setting | Needs in Home Assistant |
|---|---|---|
| Home | `home`, `sidebar`, `people`, `calendars` | People, calendars, a weather entity, temperature sensors. All optional except `home.alerts`. |
| Lighting | `lighting` | `light` entities and, if you want, `scene` entities. |
| Shutters | `covers` | `cover` entities. |
| Cinema | `home.cinema` | An `input_boolean` that starts your own "cinema mode" automations, four `script`s (screen down / up, projector on / off), an amplifier switch. |
| Films | `movies` | A Plex server, the small **plex-info** service of this repository, and a script that opens a film on a TV. See below. |
| Games | `gaming` | The **PlayStation Network** integration. Optional: a power switch (e.g. [ps5-mqtt](https://github.com/FunkeyFlo/ps5-mqtt)) and a free [RAWG](https://rawg.io/apidocs) key for game details. |
| Music | `music` | **[Music Assistant](https://www.music-assistant.io)** and its Home Assistant integration. The players listed must be Music Assistant players. |
| Heating | `heating` | `climate` entities, temperature sensors and, if you like, an `input_select` for the mode and `input_boolean` / `script` entities for the buttons. |
| Energy | `energy` | Cumulative energy sensors in kWh (solar, grid, battery). Optional `consumers` (a heat pump, a water heater…): each sensor needs a `state_class` so Home Assistant keeps its statistics: see below. |
| Outdoor | `outdoor` | Switches (pool pump, garden lights…) and a pool temperature sensor. |
| Cleaning | `cleaning` | `vacuum` entities. Room cleaning uses `vacuum.clean_area`, so the robot's rooms must be linked to Home Assistant areas. Any robot works without a `modes` grid: its intensities are the fan speeds it reports, and `kinds` (its cleaning-kind select) is optional: see [Robots without a mode grid](#robots-without-a-mode-grid). |
| Cameras | `cameras` | `camera` entities. Optional: person sensors, a doorbell `event` entity, security mode selects, the folder of recorded events (without it the *Events* tab stays empty: see below). |
| Automations | — | The Paddock integration 0.4.0 or later. Uses the devices already in `paddock.yaml`: see [automations.md](automations.md). |

## Garage doors and gates

`home.gates` puts one tile per door or gate on the Home page (the first two). Only `name`, `type`, `command` and
`alertAfterMinutes` are required; every other setting is optional and adds one thing.

```yaml
home:
  gates:
    # a garage door you close yourself, with a contact sensor
    - name: Garage
      type: garage
      command: switch.garage_door            # one pulse opens, stops or closes
      sensor: binary_sensor.garage_contact   # on = open
      travelSeconds: 20                      # while it moves, a press stops it
      alertAfterMinutes: 10
    # a gate that closes by itself, with an opening on foot and a way to keep it open
    - name: Gate
      type: portail
      command: cover.gate
      closesByItself: true
      openSeconds: 80                        # how long it stays open
      pedestrian: script.open_gate_on_foot
      hold: switch.gate_hold                 # open for as long as it is on
      pedestrianHold: switch.gate_foot_hold
      alertAfterMinutes: 2
```

| You want | Setting |
|---|---|
| A button for someone on foot | `pedestrian` (a switch, script or button) |
| It stays open on foot for another time than the whole gate | `pedestrianSeconds` |
| The real state of the opening on foot | `pedestrianSensor` (on = open); without it Paddock estimates it from the last time Home Assistant saw the command, so a remote control is not seen |
| A padlock that keeps it open | `hold`, `pedestrianHold`: a `switch` or `input_boolean` that holds the gate while on |
| No press while it closes by itself | `closesByItself: true` |

What the buttons do:

- **Open on foot:** both buttons wait. The pedestrian button is also off whenever the gate is not closed.
- **Closing by itself** (`closesByItself`): both wait until the gate is closed. A door you close yourself keeps "Close".
- **Held:** the tile turns coral and both buttons are off; the padlock lifts the hold. On a tile with a padlock, coral
  means held and nothing else.

The padlock asks before holding. A switch that a press only pulses is not taken for a hold: it must stay on for two
seconds. **Try the hold once in front of the gate**, to check that your motor stays open and what it does when released.

## Doors and windows

`home.openings` lists the contact sensors to keep an eye on:

```yaml
home:
  openings:
    - { entity: binary_sensor.front_door, name: Front door }
    - { entity: binary_sensor.kitchen_window, name: Kitchen }
```

- **Everything closed:** nothing is shown.
- **Something open:** a discreet indicator appears in the top bar. A tap lists every door and window.
- **Open with nobody home:** the alert banner of the Home page names them instead. "Nobody home" means that every
  person of `people` is known to be away; someone who cannot be located may be at home. The banner is on the screens;
  no notification is sent to the phones.
- **A sensor that does not answer** (flat battery, out of range) is shown as offline in the alert banner: it is never
  counted as closed.

Windows are the sensors whose device class is `window`; every other one is listed with the doors. The device class can
be changed in Home Assistant, in the entity's settings ("Show as"). `pnpm discover` lists the sensors it finds.
The iPhone app shows the same; the Mac and Apple TV apps do not.

## Things that are specific

**Camera security modes.** `cameras.security` lists `select` entities whose options are exactly
`Home`, `Away` and `Disarmed` — what the Eufy integration provides. Another alarm system needs a template
`select` with those three options, or leave the setting out: the cameras still work.

**Doorbell.** `cameras.doorbell.event` is an `event` entity that fires `ring`. When it rings, the tablet
shows the doorbell camera full screen.

**Talking through a camera or a doorbell** (iPhone app only, not the tablet yet). The live view shows a
microphone when the camera accepts speech. It needs the Anker eufy Home Security integration, a camera it
supports for talkback, a live picture and the microphone permission of the iPhone. There is nothing to add to
`paddock.yaml`. The device decides how it works, as in the eufy app: *hold to talk* (the camera's sound is cut
meanwhile, 60 seconds at most) or a *conversation* started and stopped by a tap. The conversation mode has not
been tried on a device yet.

**Camera groups** (several places, or many cameras). Give each camera a `group` and the Cameras screen offers one
filter per group, above the live pictures and the events. Groups appear in the order of the list, and so do the
cameras inside them: move the lines to change either. `defaultGroup` names the one shown first, each time the screen is
opened; only its pictures are then fetched. Without it every camera is shown, and without any `group` there is no
filter at all.

```yaml
cameras:
  defaultGroup: House
  list:
    - entity: camera.front_door
      name: Front door
      group: House
    - entity: camera.cabin_gate
      name: Gate
      group: Cabin
```

A filter changes what is shown only: the security modes (`cameras.security`) still set every camera they list. An
event folder follows the group of the camera whose name or entity it carries; one that matches no camera is under
*All* only. The iPhone app has the same filters; the Mac and Apple TV apps show every camera.

**Camera events.** The *Events* tab of the Cameras screen shows the detections of the last seven days, camera by
camera: the picture, and the video when there is one. Paddock records nothing itself: it reads a media folder of
Home Assistant, the one `cameras.eventsRoot` names. **Without that setting the tab stays empty** ("No event in the last 7 days"),
even though the cameras work.

With the **Anker eufy Home Security** integration the files are already there, only the setting is missing:

1. In Home Assistant open **Media → My media**: a folder `eufy_home_security` must be there, with one folder per
   camera. The integration puts every detection picture in it.
2. In `paddock.yaml`, add the `eventsRoot` line to the `cameras` block, then deploy again:

   ```yaml
   cameras:
     eventsRoot: media-source://media_source/local/eufy_home_security
     list:
       - …
   ```

3. Reload Paddock: the tab fills up, with a filter per camera.

If the tab stays empty:

| What you see | Likely cause |
|---|---|
| No `eufy_home_security` folder in *My media* | The eufy integration's option **Event history (days)** is 0 (nothing is kept), or Home Assistant runs in a container with no `/media` directory mounted (Home Assistant raises a repair for it). |
| The folder is there, the tab is empty | `cameras.eventsRoot` is missing or misspelt in the `paddock.yaml` Home Assistant serves (the one next to `configuration.yaml`), or nothing was detected for seven days. |
| Pictures, never a video | The eufy integration's option **Save event videos** is off (its default). |
| The media folder is not called `local` | Your `configuration.yaml` declares its own `media_dirs`: replace `local` with the name you gave there. |

For another source than eufy (a script, another integration), Paddock expects this layout, one folder per camera:

```
<folder>/<camera>/<YYYY-MM-DD>_<HH-MM-SS>_<camera>_<kind>.jpg     (or .png, .mp4)
```

`<kind>` gives the event its title: `person`, `motion`, `pet`, `vehicle`, `ring`, `crying`, `sound`, `event`;
any other word is shown as it is. Files of one camera less than a minute apart make one event (its picture and
its video). `live` pictures are not events: they only illustrate a video that has no picture.

**Weather alerts.** `home.alerts.vigilance` and `nextRain` expect the sensors of the **Météo-France**
integration. Elsewhere, leave them out.

**Daily summary.** `home.summary` is an `input_text` (or any entity whose state is a sentence) that your own
automation fills, for example with an AI summary of the day. Paddock only displays it.

**A pump with several states.** `outdoor.poolDevice.mode` (and `mode` on any tile of `outdoor.devices`) is a
`select` or an `input_select` with two to five options, for instance a helper created in Home Assistant with
*On*, *Auto*, *Off*. Paddock shows the options as one button, in their own words, and writes the chosen one back;
it does not decide what they do. An automation of yours does: in *Auto* the pump follows its schedule, *On* and
*Off* force it. The tile keeps showing whether the pump runs from `entity`.

**A pool pump with its own controller.** Many pool boxes give Home Assistant the state of the filtration as a
sensor, and its controls as selects. Use the sensor as `entity` and the selects as settings:

```yaml
outdoor:
  poolDevice:
    entity: binary_sensor.pool_filtration   # whether the pump really runs
    name: Filtration
    icon: valve
    'on': Running
    'off': Stopped
    mode: select.pool_filtration_mode       # required when entity is a sensor: a sensor cannot be switched
    boost: select.pool_filtration_boost     # options: off, 2h, 4h…
    program: select.pool_filtration_program
    remaining: sensor.pool_filtration_remaining_time
    labels: { 'on': Run, 'off': Stop, schedule: Schedule }
```

The hours of the box's own schedule stay in the maker's app. A tile whose `entity` is a sensor is not offered to
Paddock's schedules and modes; if one of them drove the pump's former switch, set it up again or delete it.

The labels are matched whatever their case. All these settings are optional. On the iPhone app the tile stays
short: the mode is a row of choices, the schedule and the boost are two menus, and choosing a duration starts the
boost. Scheduling the `poolDevices` tiles needs the Paddock integration 0.17.0 or later (restart Home Assistant
after updating it).

**Trailer sound.** `gaming.trailerSound` raises the tablet's volume while a game trailer plays and puts it
back afterwards. It needs the **Fully Kiosk Browser** integration (the tablet's `media_player`). Some tablets
stutter when a video plays with sound; in that case leave it out.

## Energy consumers

`energy.consumers` draws one more line per heat pump, water heater, car charger… on the Energy page's day chart.
Each one needs a sensor Home Assistant keeps **long-term statistics** for, because the chart reads them (the same
way the solar and grid lines do):

- `device_class: energy`, unit `kWh` (or Wh, MWh);
- `state_class: total` or `total_increasing` (a cumulative counter, not a power in W);
- a `sensor` entity. Without a `state_class`, Home Assistant records no statistics and the line stays flat.

Where to get one: the energy sensor of a smart plug or a heat pump's integration; or, from a power sensor in W,
the **Integral** helper (*Settings → Devices & services → Helpers → Integral sensor*, unit kWh) which gives a cumulative one.
To check: *Developer tools → Statistics* lists the sensors that have statistics; yours must appear there.

Three consumers are drawn at most (one colour each); a fourth is ignored and `pnpm config:check` says so, as it does
for a sensor listed twice. The lines are details of the total consumption, not additions to it.

The Energy screen of the Paddock iPhone app draws the same lines on its day chart; a tap on a name in the legend hides
or shows its line.

## Where the energy comes from

A **Sources** button on the day chart colours, under the consumption line, where the energy was taken from, and what
went into the battery above it; the legend then gives today's totals. It is off until pressed, and each device
remembers the choice. The button shows when the home has a `green`, `discharge` or `charge` sensor: there is nothing
to set.

| Area | Colour | Sensor |
|---|---|---|
| Direct sun | yellow | `green` (solar used on the spot) |
| From the battery | coral, as on the battery card | `discharge` |
| From the grid | blue | `grid` |
| Into the battery | green, as on the battery card | `charge` |

A sensor you do not have leaves its area out, so a home with panels and no battery sees sun and grid. It works for a
physical battery and for a virtual one. While it is on, the consumer lines start turned off (a tap on their name in the
legend shows them). On the tablet, in a browser and in the iPhone app.

## Heating: rooms and the machine heating the house

The Heating page has one tile per room (`heating.zones`) and, if you want, one for the machine that heats
the whole house: heat pump, boiler, air-to-water system (`heating.machine`). Everything is optional: add what your
installation has, and the rest does not appear.

```yaml
heating:
  machine:
    name: Heat pump
    icon: heat_pump
    mode: select.heat_pump_mode          # what it does
    labels: { heating: Heat, cooling: Cool }
    stop: stop                           # this option is the power button
    cooling: cooling                     # rooms then show their cooling temperatures
    temperature: sensor.outdoor_temperature
    temperatureName: Outdoor
    readings:
      - { name: Today, entity: sensor.heat_pump_energy_today }
    error: sensor.heat_pump_error_code
    absence:
      entity: switch.heat_pump_absence
      from: datetime.heat_pump_absence_from
      to: datetime.heat_pump_absence_to
      temperature: number.heat_pump_absence_temperature
  zones:
    - name: Living room
      icon: thermostat
      entity: climate.living_room
      temperatures:
        - { name: Comfort, entity: number.living_room_comfort, when: comfort }
        - { name: Eco, entity: number.living_room_eco, when: eco }
      profile: sensor.living_room_profile
      override: { entity: switch.living_room_override, remaining: sensor.living_room_override_left, duration: number.living_room_override_duration }
  actions: []
```

**Finding the entities.** `pnpm discover` does not sort these out yet: in Home Assistant, open
Settings → Devices, then your heating system, and read its list of entities. The values of `stop`, `cooling` and
`when` are the states as Home Assistant gives them (Developer tools → States), not their translated names.
An option called `off` or `on` must be written between quotes.

**What to know**

- One machine per home. A second one can only be shown as a room or in `heating.mode`.
- A change of mode acts on the whole house at once. Only stopping asks for a confirmation.
- The power button starts the machine again in the last mode this screen saw it in; a screen that never saw
  it running starts the first option that is not `stop`.
- The room's "Mode" buttons are the thermostat's own. Many systems only offer the side the machine is on
  (off and heat, or off and cool).
- Paddock does not check that the return date is after the departure: your integration decides.
- Three cards (the machine and two rooms) stay on one line when the right column is empty (`mode`, `actions`,
  `readings`); otherwise they take two lines.
- The iPhone and Mac apps show the machine, the temperatures and the override too. So does the Apple TV, where
  absence dates can only be read (its remote has no date picker).

**On the Home page.** The thermostat tile (`home.climate`) offers the modes the thermostat has. When its entity
is also one of `heating.zones`, it adds, without any other setting:

- the temperature in use beside the setpoint (`temperatures`, `profile`);
- a line with the time left and the way back to the schedule while a setpoint is forced (`override`).

With a `machine`, the same line says the house is away (`absence`; it takes the place of the override and opens
the machine's window), and a fault (`error`) joins the alerts at the top of the page.

The iPhone app's Home does the same. How long a forced setpoint lasts (`override.duration`) is set from the room's
panel on the Heating page, not from the Home page.

## Robots without a mode grid

Most robot vacuums in Home Assistant work with only `entity` and `name`. What Paddock shows comes from the robot itself:

- **Intensity**: the fan speeds the robot reports. Check them in *Developer tools → States*: open your `vacuum.…`
  and read its `fan_speed_list` attribute. Without that attribute there is no intensity row (the robot still starts,
  pauses and docks). The speeds are sent with Home Assistant's own `vacuum.set_fan_speed`, so any integration that
  supports it works. `off` is never offered.
- **Cleaning kind** (vacuum, mop, both…): not standard, each brand names it differently. If the robot has a `select`
  entity for it, put it in `kinds`, and name its options with `modeLabels` (otherwise the options show as they are).
  Without `kinds`, there is no row of kinds.
- **Extras**, each one optional: `currentRoom` (a sensor naming the room), `progress` and `cleanedArea` (shown while it cleans),
  `alerts` (`binary_sensor` entities, such as "dust bin full": their names show, with a ⚠, while they are on).

A choice made while the robot rests is prepared and sent when you press start; while it works, it is sent at once.
If you wrote a `modes` grid, it is used as before and `kinds` is ignored.

## iPhone widgets

The Paddock iPhone app has two widgets with four buttons each: **Commandes maison** (home screen) and **Voiture**
(also in CarPlay). Their texts are in French, as the rest of the app. There is nothing to add to `paddock.yaml`: the
buttons are offered from what it already names.

To choose them, hold the widget, then **Edit Widget**, and pick each of the four buttons:

- gates and garage doors;
- each light, and turning them all off;
- each shutter, and opening or closing them all;
- the pool pump and the outdoor devices that can be switched (a pump only read by a sensor cannot);
- cinema, music;
- surveillance, away and home;
- the Paddock alarm, **shown only**: disarmed, armed, going off. A press opens the app, where it is armed and disarmed.
  It needs the Paddock integration 0.19.0 or later, and an alarm with at least one sensor.

A button left unchosen takes something your home has, so there is no dead button. You can add the same widget several
times with different buttons.

- **Turning surveillance off** (the surveillance button and the home button) asks to unlock the iPhone.
- **A gate or garage button acts at once**, even with the iPhone locked, so that it works from the car. Put one on a
  widget only if that suits you.
- The widgets read the settings the app last received: after changing `paddock.yaml`, open the app once.
- After updating from a version with a fixed list of buttons, choose the buttons of your widgets again.

A third widget, **Sonnette**, shows the last picture of the doorbell when one is configured.

## Films: plex-info and the play script

The Films screen reads your Plex library through a small service, so that your Plex token never reaches the tablet.

1. On a machine that is always on (the one running Plex is fine), with Docker:

   ```bash
   cd server/plex-info
   cp .env.example .env      # put PLEX_URL and PLEX_TOKEN in it
   docker compose up -d
   ```

   Check it: `http://<that-machine>:8098/health` answers `{"ok": true, "token": true, "plex": true}`.

2. Add a script to Home Assistant that opens a film on a TV. An example for Apple TV is in
   [docs/examples/plex_play_script.yaml](../examples/plex_play_script.yaml). Paddock calls it with
   `title`, `library`, `resume`, `tv` (the media player) and `room` (the TV's `plexKeyword`).

3. Fill in `movies` in `paddock.yaml`:

   ```yaml
   movies:
     server: http://192.168.1.20:8098
     playScript: script.paddock_plex_play
     tvs:
       - media: media_player.apple_tv
         remote: remote.apple_tv
         name: Living room
         plexKeyword: living
         where: in the living room
         remoteTitle: Living room Apple TV
   ```

The service is read-only and has no password: keep it on your home network, never on the internet.
