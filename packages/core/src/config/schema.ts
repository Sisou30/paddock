import type { Locale } from './locales'
/**
 * Paddock configuration: which Home Assistant entities appear where. This is the shape of paddock.yaml.
 * Kept as plain data so a future visual editor can read and write it.
 * When a field changes here, change validate.ts (the same shape, checked at startup) and configuration.md in docs/en and docs/fr.
 */

export interface LightConfig {
  id: string
  /** A `light.` entity, or a `switch.` / `input_boolean.` for a lamp on a plain relay (shown as a simple switch). */
  entity: string
  name: string
  room: string
  /** Material Symbols name, e.g. 'table_lamp'. */
  icon: string
  /** Optional occupancy sensor shown as "· presence" on the tile. */
  presence?: string
  /**
   * `false`: a simple switch on the wall, even for a lamp that could dim.
   * Without it, Paddock looks at what Home Assistant says the lamp can do.
   */
  dimmable?: boolean
}

export interface SceneConfig {
  id: string
  entity: string
  name: string
  icon: string
}

/** One row of the Lighting page: a room of lights, or the scenes. */
export type LightingRow = { type: 'room'; room: string } | { type: 'scenes' }

export interface PersonConfig {
  name: string
  entity: string
  /** 'initials' (the default): the letter. 'photo': the person's Home Assistant picture, when there is one. */
  avatar?: 'photo' | 'initials'
}

export interface CalendarConfig {
  entity: string
  name: string
  /** Where it comes from, shown in the agenda details (e.g. "iCloud") */
  source?: string
  /** Initials of the people concerned by every event of this calendar ('' = none). */
  people?: string
}

export interface IndoorSensorConfig {
  label: string
  icon: string
  tone: 'accent' | 'blue'
  temperature: string
  humidity?: string
}

export interface CoverConfig {
  id: string
  entity: string
  name: string
  group: string
  /** A window that opens (roof window…): only moved from its own tile, never by "open / close all". */
  window?: boolean
}

export interface ClimateConfig {
  entity: string
  name: string
  /** Used when the thermostat does not report its own current temperature. */
  temperatureSensor?: string
}

/** A garage door or a gate, as one tile on the home page. Older homes use `home.gate`, read as one `garage` entry. */
export interface GateConfig {
  /** The garage door (a cover, as before). */
  entity: string
  name: string
  /** Show an alert when open longer than this (minutes). */
  alertAfterMinutes: number
}

export interface GateEntryConfig {
  /** Shown on the tile: "{name} closed", "{name} open". */
  name: string
  /** Chooses the icon: `garage` for a garage door, `portail` for a gate. */
  type: 'garage' | 'portail'
  /**
   * What opens and closes it: a cover, a switch (one press sends one pulse), a script or a button.
   * A cover also tells whether it is open; the others need a `sensor`, or Paddock shows "open" for `openSeconds`.
   */
  command: string
  /** A gate that can open for someone on foot: a switch, a script or a button. Adds a second button to the tile. */
  pedestrian?: string
  /** How long the pedestrian opening lasts before closing by itself (seconds, default `openSeconds`). */
  pedestrianSeconds?: number
  /** Optional open/closed sensor of the pedestrian opening (on = open): real state instead of an estimate. */
  pedestrianSensor?: string
  /** A switch that keeps the gate open for as long as it is on: the tile gets a padlock. */
  hold?: string
  /** The same for the pedestrian opening. */
  pedestrianHold?: string
  /** It closes by itself a while after opening: its buttons rest until it is closed again. */
  closesByItself?: boolean
  /** Optional open/closed sensor (on = open), e.g. a contact sensor on the door. */
  sensor?: string
  /** Without a sensor and for a non-cover: how long the tile says "open" after a press (seconds, default 60). */
  openSeconds?: number
  /**
   * A door with ONE button for open, stop and close (a press while it moves stops it): how long it takes to
   * open or close completely. With a `sensor`, Paddock shows it moving for this long after a press; a press
   * during that time stops it. Without it, no stop button.
   */
  travelSeconds?: number
  /** Show an alert when open longer than this (minutes). */
  alertAfterMinutes: number
}

export interface CinemaConfig {
  /** input_boolean that runs your "cinema mode" automations. */
  toggle: string
  /** Lights that must be off (ids from lighting.lights). */
  dimLights: string[]
  screen: { down: string; up: string }
  projector: { on: string; off: string }
  amplifier: string
  /** Light tile shown on the cinema page (id from lighting.lights). */
  light?: string
  /** TV / Apple TV of the room: now playing card and remote. */
  player?: { name: string; media: string; remote: string }
}

/** A door or window contact sensor (on = open). Its device class says which of the two it is. */
export interface OpeningConfig {
  entity: string
  /** Shown in the list: the room is usually enough. */
  name: string
}

export interface AlertsConfig {
  batteries: string[]
  batteryLow: number
  /** Météo-France vigilance sensor (Jaune / Orange / Rouge). */
  vigilance?: string
  /** Météo-France next rain sensor (1_hour_forecast attribute). */
  nextRain?: string
  /** Person sensors; defaults to the cameras' person sensors */
  people?: { name: string; sensor: string }[]
}

export interface TvConfig {
  media: string
  remote: string
  name: string
  /** Word that identifies this TV's Plex player (passed to the play script). */
  plexKeyword: string
  /** "au cinéma", "in the living room" — used in "Open Plex …". */
  where: string
  /** Remote title, e.g. "Apple TV du cinéma". */
  remoteTitle: string
}

export interface MoviesConfig {
  /** plex-info service (see server/plex-info). */
  server: string
  /** Script that opens the movie in Plex on the chosen TV. */
  playScript: string
  tvs: TvConfig[]
}

export interface SpeakerConfig {
  /** Music Assistant player */
  entity: string
  name: string
  /** Players grouped with it before playing (e.g. the second HomePod of a stereo pair). */
  members?: string[]
  /**
   * What it looks like on the Music screen: a Material Symbols name (`speaker`, `speaker_group`, `tv`…)
   * or one of Paddock's own: `round_speaker`, `round_speaker_pair`.
   * Without it: two speakers when `members` is set, one otherwise.
   */
  icon?: string
}

export interface MusicConfig {
  /** Default player (Music Assistant). */
  player: string
  speakers: SpeakerConfig[]
  /** Playlist shown in the queue. */
  playlist?: string
}

/** One colour (or level) of a rate with coloured days. */
export interface RateColourConfig {
  /** The sensor's state for this colour, as Home Assistant reports it, e.g. "Rouge" or "RED". */
  state: string
  /** Shown name, e.g. "Red day". */
  name: string
  /** Colour of the swatch. */
  tone: 'blue' | 'white' | 'red' | 'green' | 'yellow'
  /** An alert on the Home page: on such a day (`day`), the day before (`eve`), or both. */
  alert?: 'day' | 'eve' | 'both'
  /** Sensor counting the days of this colour left in the season. */
  left?: string
}

/** A rate whose price depends on the colour of the day (for instance Tempo in France). */
export interface RateConfig {
  /** Title of the card, e.g. the name of the offer. */
  name: string
  /** Sensor whose state is today's colour (one of `colours[].state`). */
  today: string
  /** Same for tomorrow, often published during the day: unknown until then. */
  tomorrow?: string
  colours: RateColourConfig[]
}

export interface EnergyConfig {
  /** Live rates (%) used until today's statistics are loaded */
  autonomy?: string
  selfConsumption?: string
  /** Battery level in kWh */
  battery?: string
  /** Capacity in kWh; omit for a virtual battery (no %) */
  batteryCapacityKwh?: number
  /** Shown under the battery when there is no capacity, e.g. "Virtual battery" */
  batteryNote?: string
  /**
   * For a battery without capacity: the kWh at which its card looks full (the level is drawn in its background).
   * Default 100.
   */
  batteryScaleKwh?: number
  /**
   * Optional: a sensor that gives the battery's direction itself (its state reads charging, discharging or idle).
   * The battery card uses it; without it, the card works the direction out from two readings of the level.
   */
  batteryState?: string
  /** Cumulative energy sensors (kWh) */
  solar?: string
  grid?: string
  green?: string
  discharge?: string
  charge?: string
  /** Live power drawn from the grid (a sensor in W, kW or VA): the grid card shows it instead of the last half hour's average. */
  power?: string
  /** Cumulative gas sensor (kWh). Gas meters often report a day or two late: the last day known is shown, with its date. */
  gas?: string
  /** Rate of the day: today's and tomorrow's colour on the Energy page, alerts on the Home page. */
  rate?: RateConfig
  /**
   * Things that use energy (a heat pump, a water heater…): one extra line each on the day chart, from a cumulative
   * kWh sensor. Already part of the total consumption, so the lines are details of it, not additions. Three at most are drawn.
   */
  consumers?: EnergyConsumerConfig[]
}

/** A line of the Energy page's day chart. */
export interface EnergyConsumerConfig {
  /** Cumulative energy sensor (kWh) */
  entity: string
  /** Name in the legend of the chart */
  name: string
}

export interface DeviceConfig {
  entity: string
  name: string
  icon: string
  /** Status texts, e.g. "Filtering" / "Stopped" */
  on: string
  off: string
  /**
   * A `select` or `input_select` with two to five options (e.g. On / Auto / Off): the tile then shows them as one
   * button with several states, in place of its switch. What each state does is set up in Home Assistant.
   */
  mode?: string
}

/** The pool pump: a device tile that can also offer a boost, the way it is scheduled and the time left. All optional. */
export interface PoolPumpConfig extends DeviceConfig {
  /** A `select` with an "off" option and durations (2h, 4h…): the tile gets − / + and a Boost button */
  boost?: string
  /** A `select` or `input_select` that chooses how the pump is scheduled: shown as a second row of choices */
  program?: string
  /** Sensor with the minutes of filtration left (or hours, when its unit is h) */
  remaining?: string
  /** Shown names of the options of `mode` and `program`, e.g. { auto: Auto, schedule: Schedule } */
  labels?: Record<string, string>
}

export interface OutdoorConfig {
  /** Pool water temperature */
  pool?: string
  /** Name of that probe on the pool card (default: "Water") */
  poolName?: string
  /** A second water temperature (another probe), shown smaller on the pool card */
  poolProbe?: { entity: string; name: string }
  /** Big tile under the pool (pump) */
  poolDevice?: PoolPumpConfig
  /** More tiles in the pool column, under the pump (e.g. the pool light) */
  poolDevices?: DeviceConfig[]
  devices: DeviceConfig[]
}

/**
 * Cleaning modes as two choices: what (vacuum, mop, both) and how hard (quick, normal…).
 * `options[kind][level]` is the matching option of the select entity; a missing pair is not offered.
 */
/** Game console (PlayStation Network integration + optional power switch, e.g. ps5-mqtt). */
export interface GamingConfig {
  /** Column title */
  name: string
  /** Console media player from the PlayStation Network integration (game title and artwork) */
  console: string
  account?: {
    /** sensor: online status (online, away, offline…) */
    status?: string
    /** sensor: last online */
    lastOnline?: string
    /** sensor: now playing (its history gives the last game played) */
    nowPlaying?: string
    /** sensor: trophy level */
    trophyLevel?: string
    /** sensor: online ID */
    onlineId?: string
    /** image: avatar */
    avatar?: string
    /** binary_sensor: PlayStation Plus */
    plus?: string
    /** sensors: progress to the next trophy level (%) and trophy counts */
    nextLevel?: string
    platinum?: string
    gold?: string
    silver?: string
    bronze?: string
  }
  /** switch: on = awake, off = rest mode (ps5-mqtt) */
  power?: string
  /** Free personal key from rawg.io (developer, publisher, genres, Metacritic score). Keep it in the private config. */
  rawgKey?: string
  /**
   * Sound of the wall tablet while a trailer plays: its media player (Fully Kiosk) is set to `volume` %
   * when a trailer opens and back to `restore` % (default 0) when it closes. Only on the Android tablet.
   */
  trailerSound?: { player: string; volume?: number; restore?: number }
  /** Wikipedia language for the game description (default: the interface language) */
  wikipedia?: string
}

export interface RobotModesConfig {
  kinds: { id: string; label: string; icon?: string }[]
  levels: { id: string; label: string; icon?: string }[]
  options: Record<string, Record<string, string>>
  /** Mode preselected for the next run (defaults to the robot's current mode) */
  default?: { kind: string; level: string }
}

export interface RobotConfig {
  entity: string
  /** Panel title (room) and robot model */
  name: string
  model: string
  battery?: string
  /** select entity with the cleaning modes */
  mode?: string
  /** Modes as a "what × intensity" grid. Without it, a button cycles through the modes. */
  modes?: RobotModesConfig
  /** Display names of the modes (button without grid) */
  modeLabels?: Record<string, string>
  /** Sensor reporting error codes */
  error?: string
  /** Rooms for vacuum.clean_area (HA areas linked to the robot's rooms) */
  rooms?: { area: string; name: string }[]
  /** Rooms grouped in zones (area ids): the panel then shows the zones, rooms on demand */
  zones?: { id: string; name: string; icon: string; rooms: string[] }[]
  /**
   * Optional select entity whose options are the cleaning kinds (vacuum, vacuum and mop, mop…), labelled
   * with `modeLabels`. Without a `modes` grid, the panel shows a row of these kinds and a row of levels.
   * The levels themselves come from the robot (its fan speeds, labelled with `modeLabels` too): nothing to declare.
   */
  kinds?: string
  /** Optional sensor naming the room the robot is in: shown as text only. */
  currentRoom?: string
  /** Optional sensor: the progress of the cleaning under way (a percentage). Shown while the robot cleans. */
  progress?: string
  /** Optional sensor: the surface cleaned so far, in m². Shown while the robot cleans. */
  cleanedArea?: string
  /** Optional binary sensors that ask for attention (dust bin full, tank missing…): their names show while they are on. */
  alerts?: string[]
}

export interface CameraConfig {
  entity: string
  name: string
  /** binary_sensor "person detected" */
  person?: string
  /** Refresh the snapshot every few seconds in the grid */
  live?: boolean
  /** Buttons shown under the live picture of this camera (a gate, a light…). None: no buttons. */
  actions?: CameraActionConfig[]
}

/** A button of a camera's live view. */
export interface CameraActionConfig {
  /**
   * cover (gate, shutter): opens when closed, closes when open.
   * light, switch, input_boolean, fan: switched on and off.
   * script, scene, button: started with a press.
   */
  entity: string
  name: string
  icon: string
}

export interface CamerasConfig {
  list: CameraConfig[]
  doorbell?: { event: string; camera: string }
  /** select entities of the security system; the first one is read, all are set */
  security?: string[]
  /**
   * Media folder of Home Assistant holding the recorded detections, one folder per camera
   * (`<camera>/<YYYY-MM-DD>_<HH-MM-SS>_<camera>_<kind>.jpg|png|mp4`), e.g.
   * `media-source://media_source/local/eufy_home_security`. Without it the Events tab stays empty.
   */
  eventsRoot?: string
}

export interface AutomationsConfig {
  /**
   * false: no schedules or modes made on the wall. The Automations tab and the badges on the tiles disappear,
   * and Home Assistant refuses to save or run any (useful when Home Assistant's own automations already drive the home).
   * A time range already started when it is turned off still ends, so what it switched on does not stay on.
   * On when absent.
   */
  enabled?: boolean
  /**
   * Sensors that schedules may start from or ask about, besides the presence detectors of the lights and the
   * "person" sensors of the cameras, which are offered on their own. `on` / `off`: its two states in words
   * ("Open" / "Closed" for a door).
   */
  sensors?: { entity: string; name: string; icon?: string; on?: string; off?: string }[]
}

/** One room of the Heating page. */
export interface HeatingZoneConfig {
  name: string
  /** Material Symbols name, e.g. 'fireplace', 'bed', 'desk'. */
  icon: string
  /** climate entity of the room. Omit for a room that only has a temperature sensor. */
  entity?: string
  /** Sensor giving the room's real temperature; wins over the thermostat's own (a heater's probe is often wrong). */
  temperature?: string
  humidity?: string
  /**
   * Sensor whose value is shown as the setpoint instead of the thermostat's, e.g. a setpoint computed by
   * your automations. The zone is then read-only.
   */
  setpoint?: string
  /** true: shows the setpoint without − / + nor power button, when your automations set it. */
  readOnly?: boolean
  /**
   * Modes offered in the room's panel (a press on the tile opens it), among the thermostat's own
   * (off, heat, cool, auto, dry, fan_only, heat_cool). Default: all of them.
   */
  modes?: string[]
  /**
   * Fan speeds offered in the panel, in this order, with their shown names, e.g. `{ quiet: '1', low: '2' }`
   * (a pellet stove's power). Default: all the thermostat's fan modes, as it names them.
   */
  fanModes?: Record<string, string>
  /**
   * true: also on the Home page, in place of the thermostat when `home.climate` is not set (up to 4 rooms).
   * When no room says so, the first rooms are shown.
   */
  home?: boolean
  /** Temperatures you can set from the room's panel (comfort, eco, night…). */
  temperatures?: HeatingTemperatureConfig[]
  /** Sensor naming the temperature in use now (e.g. `comfort`): compared with each temperature's `when`. */
  profile?: string
  /** The same while cooling, when your installation has a second sensor for it. */
  coolingProfile?: string
  /**
   * A setpoint forced by hand: `entity` is the switch that is on while it lasts (turning it off returns to
   * the schedule), `remaining` a sensor giving the time left, `duration` the number setting how long it
   * lasts. The panel only shows it while it is on.
   */
  override?: { entity: string; remaining?: string; duration?: string }
}

/** A button among the quick actions of the Home page (`home.actions`): a plug, a scene, a script… */
export interface HomeActionConfig {
  /** switch, light, input_boolean, fan…: switched on and off; script, scene, button: started with a press. */
  entity: string
  name: string
  icon: string
  /** Line under the name, e.g. "Living room TV". */
  detail?: string
  /**
   * 4 to 8 digits asked before each press: a lock for children, not security (it is in paddock.yaml, which every
   * signed-in account can read).
   */
  code?: string | number
  /** Where the code is asked (`tablet`, `phone`); without it, on both. */
  codeOn?: ('tablet' | 'phone')[]
}

/** A button of the Heating page. */
export interface HeatingActionConfig {
  /**
   * input_boolean, switch, fan…: switched on and off.
   * script, scene, button: started with a press, never stopped from the wall.
   */
  entity: string
  name: string
  icon: string
  /** Line under the name, e.g. "Radiator off, fan stopped". */
  detail?: string
  /** true: also among the quick actions of the Home page. */
  home?: boolean
}

/** One temperature setting of a room. */
export interface HeatingTemperatureConfig {
  /** Shown name: "Comfort", "Eco"… */
  name: string
  /** number or input_number holding it. */
  entity: string
  /** The one used while the house cools (see `machine.cooling`). */
  cooling?: string
  /** Value of the room's `profile` sensor when this temperature is the one in use. */
  when?: string
}

/** The machine that heats the whole house (heat pump, boiler…): its own tile, first on the Heating page. */
export interface HeatingMachineConfig {
  name: string
  /** Material Symbols name, e.g. 'heat_pump', 'water_heater'. */
  icon: string
  /** select or input_select of what it does (heating, cooling, stopped…). */
  mode: string
  /** Shown name of each option, e.g. `{ heating: 'Heat', cooling: 'Cool' }`. */
  labels?: Record<string, string>
  /** The option that stops it: it becomes the power button. Without it, there is no power button. */
  stop?: string
  /** The option that cools: the rooms then show their cooling temperatures. */
  cooling?: string
  /** Sensor shown large on the tile (the outdoor temperature…). */
  temperature?: string
  /** What that number is: "Outdoor". */
  temperatureName?: string
  /** Values shown with it (today's consumption, cost, pressure…). */
  readings?: { name: string; entity: string; icon?: string }[]
  /** Fault code sensor, shown only when it reports a fault (anything but 0, none, ok). */
  error?: string
  /**
   * Absence: `entity` switches it on; `from` and `to` are date entities, `temperature` (and
   * `coolingTemperature`) what is kept meanwhile.
   */
  absence?: { entity: string; from?: string; to?: string; temperature?: string; coolingTemperature?: string }
}

export interface HeatingConfig {
  /** Rooms, one tile each, in this order. */
  zones: HeatingZoneConfig[]
  /** The machine heating the whole house, if you want a tile for it. */
  machine?: HeatingMachineConfig
  /** input_select or select of a house-wide mode (comfort, eco, away…), shown as a row of choices. */
  mode?: { entity: string; name: string; labels?: Record<string, string> }
  /** Buttons: airing a room, a boost, "going upstairs"… Can be empty. */
  actions: HeatingActionConfig[]
  /** Values shown as a list (outdoor temperature, a computed setpoint…). */
  readings?: { name: string; entity: string; icon?: string }[]
}

/** The tablet's menu (see domain/navigation.ts); every list is optional, screen ids as in the menu (home, lights…). */
export interface NavigationConfig {
  /** Always in the bar, in this order. */
  main?: string[]
  /** Behind ⋯, in this order; without it, every other screen of the home, in the usual order. */
  more?: string[]
  /** Never shown, anywhere (the phone layout too). */
  hidden?: string[]
  /** The phone's bar (the phone layout of the page, the iPhone app): 4 tabs, the others behind Plus. */
  phone?: string[]
}

export interface OtherHomeConfig {
  /** Its name, as shown on screen. Keep it short: 12 characters or so. */
  name: string
  /** The address of its Home Assistant, reachable from here: `https://cabin.example.org`, nothing after the host. */
  url: string
}

/** A second home, each with its own Home Assistant and Paddock. */
export interface MultiHomeConfig {
  /** The name of this home. */
  name: string
  /** The other home. Only the first entry is used. */
  others: OtherHomeConfig[]
}

export interface PaddockConfig {
  /** Language of the interface: en, fr, es, de, it, pl, ru, zh (Simplified Chinese) or ja. */
  locale: Locale
  /** Minutes without a touch before the screensaver; 0 = no screensaver. */
  idleMinutes: number
  /** Schedules and modes made on the wall; on when absent. */
  automations?: AutomationsConfig
  /** Minutes without a touch before going back to the Home page (tablet only); absent = stays on the page shown. */
  homeAfterMinutes?: number
  /** A second home to switch to; absent = no switcher anywhere. */
  multiHome?: MultiHomeConfig
  /** The tablet's menu: the screens always in the bar, the others behind ⋯. */
  navigation?: NavigationConfig
  home: {
    summary?: string
    climate?: ClimateConfig
    gate?: GateConfig
    /** Up to two are shown on the home page; all of them raise the alerts. Replaces `gate` when set. */
    gates?: GateEntryConfig[]
    cinema?: CinemaConfig
    /**
   * Doors and windows to keep an eye on. Something open shows at the top of the screen; with nobody home it is an
   * alert. Nothing is shown when everything is closed.
   */
  openings?: OpeningConfig[]
  alerts: AlertsConfig
    /** Buttons among the quick actions of the Home page (a plug, a scene…), before the heating ones; four places in all. */
    actions?: HomeActionConfig[]
  }
  covers: CoverConfig[]
  movies?: MoviesConfig
  /** Game console, shown on the cinema page instead of the player column */
  gaming?: GamingConfig
  music?: MusicConfig
  energy?: EnergyConfig
  outdoor?: OutdoorConfig
  /** Heating page: several rooms, a house-wide mode and heating buttons. */
  heating?: HeatingConfig
  cleaning?: { robots: RobotConfig[] }
  cameras?: CamerasConfig
  lighting: {
    rows: LightingRow[]
    lights: LightConfig[]
    scenes: SceneConfig[]
  }
  people: PersonConfig[]
  calendars: CalendarConfig[]
  sidebar: {
    weather?: string
    sun?: string
    outdoorTemperature?: string
    outdoorHumidity?: string
    indoor: IndoorSensorConfig[]
    pool?: string
  }
}
