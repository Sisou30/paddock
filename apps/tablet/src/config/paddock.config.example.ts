import type { PaddockConfig } from '@paddock/core'

/**
 * Example configuration (fictional home): what the app shows before it is signed in,
 * and the source of paddock.example.yaml (`pnpm config:export --example`).
 * Your own home goes in paddock.yaml, in Home Assistant — never in this repository.
 */
export const config: PaddockConfig = {
  locale: 'en',

  // a second home, with its own Home Assistant; remove the block when there is only one
  multiHome: { name: 'Home', others: [{ name: 'Cabin', url: 'https://cabin.example.org' }] },

  idleMinutes: 2,
  // Schedules and modes made on the wall; `enabled: false` turns them off (tab, badges, and in Home Assistant)
  automations: {
    enabled: true,
    // Sensors that schedules can start from or ask about, besides the presence detectors of the lights
    // and the "person" sensors of the cameras, which are offered on their own
    sensors: [{ entity: 'binary_sensor.front_door', name: 'Front door', icon: 'door_front', on: 'Open', off: 'Closed' }],
  },
  // Back to the Home page after 3 minutes without a touch
  homeAfterMinutes: 3,
  // The tablet's menu: these screens always in the bar, the others behind ⋯; the phone's four tabs, the others behind Plus
  // (both can also be changed from the screens themselves)
  navigation: { main: ['home', 'lights', 'covers', 'cameras', 'automations'], phone: ['home', 'lights', 'cameras', 'automations'] },
  home: {
    summary: 'input_text.daily_summary',
    climate: { entity: 'climate.office', name: 'Office heating' },
    // Up to two on the home page. A cover gives its own state; a switch, a script or a button needs a sensor
    // (on = open), or the tile says "open" for `openSeconds` after a press.
    gates: [
      { name: 'Garage door', type: 'garage', command: 'cover.garage_door', alertAfterMinutes: 10 },
      { name: 'Gate', type: 'portail', command: 'script.open_gate', pedestrian: 'script.open_gate_pedestrian', pedestrianSeconds: 30, closesByItself: true, pedestrianSensor: 'binary_sensor.gate_pedestrian_contact', hold: 'switch.gate_hold', pedestrianHold: 'switch.gate_pedestrian_hold', sensor: 'binary_sensor.gate_contact', alertAfterMinutes: 2 },
    ],
    cinema: {
      toggle: 'input_boolean.cinema_mode',
      dimLights: ['living', 'tv'],
      screen: { down: 'script.screen_down', up: 'script.screen_up' },
      projector: { on: 'script.projector_on', off: 'script.projector_off' },
      amplifier: 'switch.amplifier',
      player: { name: 'Living room', media: 'media_player.apple_tv', remote: 'remote.apple_tv' },
    },
    // Quick actions of the Home page: a plug the children must not turn on asks for a code, on the tablet only
    actions: [{ entity: 'switch.tv_plug', name: 'TV', icon: 'tv', detail: 'Living room', code: '1234', codeOn: ['tablet'] }],
    openings: [
      { entity: 'binary_sensor.front_door', name: 'Front door' },
      { entity: 'binary_sensor.kitchen_window', name: 'Kitchen' },
    ],
    alerts: {
      batteries: ['sensor.door_sensor_battery'],
      batteryLow: 10,
    },
  },
  covers: [
    { id: 'living', entity: 'cover.living_room', name: 'Window', group: 'Living room' },
    { id: 'skylight', entity: 'cover.living_room_skylight', name: 'Skylight', group: 'Living room', window: true },
    { id: 'bedroom', entity: 'cover.bedroom', name: 'Window', group: 'Bedroom' },
  ],
  movies: {
    server: 'http://homeassistant.local:8098',
    playScript: 'script.plex_play',
    tvs: [{ media: 'media_player.apple_tv', remote: 'remote.apple_tv', name: 'Living room', plexKeyword: 'living', where: 'in the living room', remoteTitle: 'Living room Apple TV' }],
  },
  music: {
    player: 'media_player.living_room',
    speakers: [{ entity: 'media_player.living_room', name: 'Living room' }, { entity: 'media_player.kitchen', name: 'Kitchen', icon: 'round_speaker' }],
    playlist: 'Favourites',
  },
  energy: {
    battery: 'sensor.battery_energy',
    batteryCapacityKwh: 10,
    batteryState: 'sensor.battery_state',
    solar: 'sensor.solar_energy',
    grid: 'sensor.grid_import_energy',
    green: 'sensor.solar_self_consumed_energy',
    discharge: 'sensor.battery_discharge_energy',
    charge: 'sensor.battery_charge_energy',
    // Live grid power from the meter (W, kW or VA)
    power: 'sensor.grid_power',
    // Gas meter, cumulative kWh (it often reports a day or two late)
    gas: 'sensor.gas_energy',
    // Details of the consumption, one line each on the day chart (cumulative kWh sensors)
    consumers: [
      { entity: 'sensor.heat_pump_energy', name: 'Heat pump' },
      { entity: 'sensor.water_heater_energy', name: 'Water heater' },
    ],
    // A rate with coloured days: the colours are the states of the sensors, named as you like
    rate: {
      name: 'Day rate',
      today: 'sensor.rate_today',
      tomorrow: 'sensor.rate_tomorrow',
      colours: [
        { state: 'Blue', name: 'Blue day', tone: 'blue', left: 'sensor.rate_blue_days_left' },
        { state: 'White', name: 'White day', tone: 'white', alert: 'eve', left: 'sensor.rate_white_days_left' },
        { state: 'Red', name: 'Red day', tone: 'red', alert: 'both', left: 'sensor.rate_red_days_left' },
      ],
    },
  },
  outdoor: {
    pool: 'sensor.pool_temperature',
    poolName: 'Pool',
    poolProbe: { entity: 'sensor.pool_plant_room_temperature', name: 'Plant room' },
    poolDevice: {
      entity: 'switch.pool_pump',
      name: 'Pump',
      icon: 'valve',
      on: 'Filtering',
      off: 'Stopped',
      mode: 'input_select.pool_pump_mode',
      // optional: a boost, how the pump is scheduled, the minutes left, and the names of the options
      boost: 'select.pool_pump_boost',
      program: 'select.pool_pump_program',
      remaining: 'sensor.pool_pump_remaining',
      labels: { auto: 'Auto', schedule: 'Schedule', thermostatic: 'By temperature' },
    },
    poolDevices: [{ entity: 'switch.pool_light', name: 'Pool light', icon: 'lightbulb', on: 'On', off: 'Off' }],
    devices: [{ entity: 'switch.garden_lights', name: 'Garden lights', icon: 'park', on: 'On', off: 'Off' }],
  },
  heating: {
    zones: [
      // The stove's own probe sits next to it: the room's sensor is shown instead, and its setpoint is left to Home Assistant
      { name: 'Living room', icon: 'fireplace', entity: 'climate.stove', temperature: 'sensor.living_room_temperature', readOnly: true },
      {
        name: 'Office',
        icon: 'desk',
        entity: 'climate.office',
        temperature: 'sensor.office_temperature',
        humidity: 'sensor.office_humidity',
        // An air conditioner: a press on the tile opens its modes and fan speeds
        modes: ['off', 'heat', 'cool', 'fan_only'],
        fanModes: { low: 'Low', medium: 'Medium', high: 'High' },
      },
      {
        name: 'Bedroom',
        icon: 'bed',
        entity: 'climate.bedroom_radiator',
        // Optional: temperatures set from the room's panel; `when` marks the one the profile sensor names
        temperatures: [
          { name: 'Comfort', entity: 'number.bedroom_comfort', cooling: 'number.bedroom_comfort_cooling', when: 'comfort' },
          { name: 'Eco', entity: 'number.bedroom_eco', cooling: 'number.bedroom_eco_cooling', when: 'eco' },
        ],
        profile: 'sensor.bedroom_profile',
        coolingProfile: 'sensor.bedroom_cooling_profile',
        override: { entity: 'switch.bedroom_override', remaining: 'sensor.bedroom_override_left', duration: 'number.bedroom_override_duration' },
      },
      { name: 'Attic', icon: 'roofing', temperature: 'sensor.attic_temperature' },
    ],
    // Optional: the machine heating the house, with its own tile
    machine: {
      name: 'Heat pump',
      icon: 'heat_pump',
      mode: 'select.heat_pump_mode',
      labels: { heating: 'Heat', cooling: 'Cool' },
      stop: 'stop',
      cooling: 'cooling',
      temperature: 'sensor.outdoor_temperature',
      temperatureName: 'Outdoor',
      readings: [
        { name: 'Today', entity: 'sensor.heat_pump_energy_today' },
        { name: 'Cost', entity: 'sensor.heat_pump_cost_today' },
      ],
      error: 'sensor.heat_pump_error_code',
      absence: {
        entity: 'switch.heat_pump_absence',
        from: 'datetime.heat_pump_absence_from',
        to: 'datetime.heat_pump_absence_to',
        temperature: 'number.heat_pump_absence_temperature',
        coolingTemperature: 'number.heat_pump_absence_cooling_temperature',
      },
    },
    mode: { entity: 'input_select.heating_mode', name: 'Mode', labels: { comfort: 'Comfort', eco: 'Eco', away: 'Away' } },
    actions: [
      { entity: 'input_boolean.airing_bedroom', name: 'Airing the bedroom', icon: 'window', home: true },
      { entity: 'script.bedroom_boost', name: 'Bedroom boost', icon: 'bolt', detail: 'One hour' },
    ],
    readings: [
      { name: 'Outdoor', entity: 'sensor.outdoor_temperature', icon: 'thermostat' },
      { name: 'Stove setpoint', entity: 'sensor.stove_setpoint', icon: 'fireplace' },
    ],
  },
  cleaning: {
    robots: [
      {
        entity: 'vacuum.robot',
        name: 'House',
        model: 'Robot vacuum',
        mode: 'select.robot_cleaning_mode',
        // Optional: show the modes as "what × intensity" (option names come from your select entity)
        modes: {
          kinds: [
            { id: 'vac', label: 'Vacuum', icon: 'mode_fan' },
            { id: 'mop', label: 'Mop', icon: 'water_drop' },
            { id: 'both', label: 'Both', icon: 'auto_awesome' },
          ],
          levels: [
            { id: 'normal', label: 'Normal', icon: 'adjust' },
            { id: 'deep', label: 'Deep', icon: 'local_fire_department' },
          ],
          options: {
            vac: { normal: 'Vacuum', deep: 'Vacuum Deep' },
            mop: { normal: 'Mop', deep: 'Mop Deep' },
            both: { normal: 'Vacuum And Mop', deep: 'Vacuum And Mop Deep' },
          },
          default: { kind: 'both', level: 'normal' },
        },
        rooms: [
          { area: 'living_room', name: 'Living room' },
          { area: 'kitchen', name: 'Kitchen' },
          { area: 'bedroom', name: 'Bedroom' },
          { area: 'bathroom', name: 'Bathroom' },
        ],
        // Optional: group the rooms (handy when there are many)
        zones: [
          { id: 'living', name: 'Living areas', icon: 'weekend', rooms: ['living_room', 'kitchen'] },
          { id: 'night', name: 'Night', icon: 'bed', rooms: ['bedroom', 'bathroom'] },
        ],
      },
      // A robot without the grid: its levels are the fan speeds it reports; `kinds` (optional) is its
      // cleaning-kind select, labelled by modeLabels; `currentRoom` (optional) shows the room it is in.
      {
        entity: 'vacuum.upstairs_robot',
        name: 'Upstairs',
        model: 'Robot vacuum',
        kinds: 'select.upstairs_robot_cleaning_mode',
        modeLabels: { vacuum: 'Vacuum', vac_and_mop: 'Vacuum and mop', mop: 'Mop' },
        currentRoom: 'sensor.upstairs_robot_current_room',
        progress: 'sensor.upstairs_robot_progress',
        cleanedArea: 'sensor.upstairs_robot_cleaned_area',
        alerts: ['binary_sensor.upstairs_robot_dust_bin_full'],
      },
    ],
  },
  // Game console: PlayStation Network integration (game, account) + optional power switch (e.g. the ps5-mqtt add-on)
  gaming: {
    name: 'PS5',
    console: 'media_player.playstation_5',
    account: {
      status: 'sensor.my_psn_id_online_status',
      lastOnline: 'sensor.my_psn_id_last_online',
      nowPlaying: 'sensor.my_psn_id_now_playing',
      trophyLevel: 'sensor.my_psn_id_trophy_level',
      onlineId: 'sensor.my_psn_id_online_id',
      avatar: 'image.my_psn_id_avatar',
    },
    power: 'switch.ps5_power',
    // Sound of the wall tablet while a trailer plays (Fully Kiosk media player), muted again after
    trailerSound: { player: 'media_player.wall_tablet', volume: 50, restore: 0 },
  },
  cameras: {
    list: [
      { entity: 'camera.front_door', name: 'Front door', person: 'binary_sensor.front_door_person' },
      { entity: 'camera.garden', name: 'Garden', actions: [{ entity: 'cover.garden_gate', name: 'Gate', icon: 'garage_door' }, { entity: 'light.garden', name: 'Light', icon: 'lightbulb' }] },
    ],
    doorbell: { event: 'event.front_door_ring', camera: 'camera.front_door' },
    // Where the detections are recorded (here by the Anker eufy Home Security integration): fills the Events tab
    eventsRoot: 'media-source://media_source/local/eufy_home_security',
  },
  lighting: {
    rows: [{ type: 'room', room: 'Living room' }, { type: 'room', room: 'Office' }, { type: 'scenes' }, { type: 'room', room: 'Other' }],
    lights: [
      { id: 'living', entity: 'light.living_room', name: 'Living room', room: 'Living room', icon: 'light' },
      { id: 'tv', entity: 'light.tv', name: 'TV backlight', room: 'Living room', icon: 'tv' },
      { id: 'desk', entity: 'light.desk', name: 'Desk lamp', room: 'Office', icon: 'table_lamp' },
      { id: 'shelf', entity: 'light.shelf', name: 'Shelf', room: 'Office', icon: 'wb_iridescent' },
      { id: 'pantry', entity: 'switch.pantry_light', name: 'Pantry', room: 'Other', icon: 'lightbulb', presence: 'binary_sensor.pantry_occupancy' },
    ],
    scenes: [
      { id: 'relax', entity: 'scene.relax', name: 'Relax', icon: 'wb_twilight' },
      { id: 'focus', entity: 'scene.focus', name: 'Focus', icon: 'landscape' },
    ],
  },
  people: [
    { name: 'Alex', entity: 'person.alex', avatar: 'photo' },
    { name: 'Sam', entity: 'person.sam' },
  ],
  calendars: [{ entity: 'calendar.family', name: 'Family' }],
  sidebar: {
    weather: 'weather.home',
    sun: 'sun.sun',
    outdoorTemperature: 'sensor.outdoor_temperature',
    outdoorHumidity: 'sensor.outdoor_humidity',
    indoor: [
      { label: 'House', icon: 'home', tone: 'accent', temperature: 'sensor.living_room_temperature', humidity: 'sensor.living_room_humidity' },
      { label: 'Office', icon: 'desk', tone: 'blue', temperature: 'sensor.office_temperature', humidity: 'sensor.office_humidity' },
    ],
    pool: 'sensor.pool_temperature',
  },
}
