import { describe, expect, it } from 'vitest'
import type { PaddockConfig } from '../config/schema'
import {
  actionFor,
  activeDays,
  automatableDevices,
  heatTemperature,
  automationSensors,
  automationsFor,
  automationProblems,
  conditionKinds,
  conditionOf,
  conditionStates,
  deviceConditionFor,
  deviceConditions,
  matchOf,
  sensorConditionFor,
  sensorConditions,
  MAX_DEVICE_CONDITIONS,
  isMode,
  newAutomation,
  sameAction,
  sortAutomations,
  withAction,
  withCondition,
  withDay,
  withDeviceCondition,
  withSensorCondition,
  withTrigger,
  type Automation,
} from './automations'

const config = {
  home: { gate: { entity: 'cover.garage_door', name: 'Garage door', alertAfterMinutes: 10 }, cinema: { amplifier: 'switch.amplifier' }, alerts: { batteries: [], batteryLow: 10 } },
  covers: [{ id: 'living', entity: 'cover.living_room', name: 'Window', group: 'Living room' }],
  lighting: {
    rows: [],
    lights: [{ id: 'desk', entity: 'light.desk', name: 'Desk lamp', room: 'Office', icon: 'table_lamp' }],
    scenes: [{ id: 'relax', entity: 'scene.relax', name: 'Relax', icon: 'wb_twilight' }],
  },
  outdoor: { poolDevice: { entity: 'switch.pool_pump', name: 'Pump', icon: 'valve', on: 'Filtering', off: 'Stopped' }, devices: [] },
} as unknown as PaddockConfig
const groups = { heating: 'Heating', scenes: 'Scenes', outdoor: 'Outdoor', cinema: 'Amplifier', gate: 'Entrance' }

describe('automatableDevices', () => {
  it('leaves out a pool pump whose tile only reads a sensor: it cannot be switched', () => {
    const own = { ...config, outdoor: { poolDevice: { entity: 'binary_sensor.filtration', name: 'Pump', icon: 'valve', on: 'On', off: 'Off', mode: 'select.mode' }, devices: [] } } as PaddockConfig
    expect(automatableDevices(own, groups).map((d) => d.entity)).not.toContain('binary_sensor.filtration')
  })

  const devices = automatableDevices(config, groups)

  it('offers lights, shutters, scenes, outdoor devices and the amplifier', () => {
    expect(devices.map((d) => [d.entity, d.kind, d.group])).toEqual([
      ['light.desk', 'light', 'Office'],
      ['cover.living_room', 'cover', 'Living room'],
      ['scene.relax', 'scene', 'Scenes'],
      ['switch.pool_pump', 'switch', 'Outdoor'],
      ['switch.amplifier', 'switch', 'Amplifier'],
      ['cover.garage_door', 'gate', 'Entrance'],
    ])
  })

  it('lets an automation close the gate, never open it', () => {
    expect(devices.find((d) => d.kind === 'gate')?.choices).toEqual(['close'])
  })

  it('offers every gate of home.gates that is a cover, to close only; a switch, a script or a button never', () => {
    const gates = {
      ...config,
      home: {
        ...config.home,
        gate: undefined,
        gates: [
          { name: 'Garage', type: 'garage', command: 'cover.garage_door' },
          { name: 'Gate', type: 'portail', command: 'switch.gate_pulse' },
          { name: 'Side gate', type: 'portail', command: 'cover.side_gate' },
        ],
      },
      // listed as a plain device too: the gate rule wins
      outdoor: { devices: [{ entity: 'switch.gate_pulse', name: 'Gate pulse', icon: 'valve' }] },
    } as unknown as PaddockConfig
    const offered = automatableDevices(gates, groups)
    expect(offered.filter((d) => d.kind === 'gate').map((d) => [d.entity, d.choices])).toEqual([
      ['cover.garage_door', ['close']],
      ['cover.side_gate', ['close']],
    ])
    expect(offered.some((d) => d.entity === 'switch.gate_pulse')).toBe(false)
  })

  it('offers the heating of the home first, to heat, leave to its own programme or switch off', () => {
    const heated = { ...config, home: { ...config.home, climate: { entity: 'climate.office', name: 'Office heating' } } } as PaddockConfig
    const [first, second] = automatableDevices(heated, groups)
    expect(first).toEqual({ entity: 'climate.office', name: 'Office heating', group: 'Heating', icon: 'thermostat', kind: 'climate', choices: ['heat', 'auto', 'off'] })
    expect(second.entity).toBe('light.desk')
    // asked "on?" like a light: on in any mode but off
    expect(conditionStates(first)).toEqual(['on', 'off'])
    // a thermostat that is not a climate entity is left out
    const other = { ...config, home: { ...config.home, climate: { entity: 'switch.heater', name: 'Heater' } } } as PaddockConfig
    expect(automatableDevices(other, groups).some((d) => d.kind === 'climate')).toBe(false)
  })

  it('offers a brightness to a light that can dim, not to one that is only on or off', () => {
    const lights = { ...config, lighting: { ...config.lighting, lights: [{ ...config.lighting.lights[0] }, { ...config.lighting.lights[0], entity: 'light.hall', dimmable: false }] } } as PaddockConfig
    const [dimmable, switched] = automatableDevices(lights, groups)
    expect(dimmable.choices).toEqual(['on', 'brightness', 'off'])
    expect(switched.choices).toEqual(['on', 'off'])
    // Home Assistant says a lamp is on/off only: no brightness there either
    const reported = automatableDevices(lights, groups, (entity) => entity !== 'light.desk')
    expect(reported[0].choices).toEqual(['on', 'off'])
  })
})

describe('brightness', () => {
  it('keeps the percentage and tells the levels apart', () => {
    const a = withAction(newAutomation('mode'), 'light.desk', { do: 'brightness', value: 50 })
    expect(actionFor(a, 'light.desk')).toEqual({ entity: 'light.desk', do: 'brightness', value: 50 })
    expect(sameAction(actionFor(a, 'light.desk'), 'brightness', 50)).toBe(true)
    expect(sameAction(actionFor(a, 'light.desk'), 'brightness', 75)).toBe(false)
  })
})

describe('editing', () => {
  const leaving: Automation = { ...newAutomation('mode'), name: 'Leaving' }

  it('starts a mode as a button and a schedule at a time', () => {
    expect(isMode(newAutomation('mode'))).toBe(true)
    expect(newAutomation('schedule').trigger).toEqual({ type: 'time', at: '07:00' })
  })

  it('sets, changes and removes what happens to a device', () => {
    const closed = withAction(leaving, 'cover.living_room', { do: 'close' })
    const ajar = withAction(closed, 'cover.living_room', { do: 'position', value: 20 })
    expect(ajar.actions).toEqual([{ entity: 'cover.living_room', do: 'position', value: 20 }])
    expect(sameAction(actionFor(ajar, 'cover.living_room'), 'position', 20)).toBe(true)
    expect(sameAction(actionFor(ajar, 'cover.living_room'), 'position', 50)).toBe(false)
    expect(withAction(ajar, 'cover.living_room', null).actions).toEqual([])
  })

  it('asks the heating for a preset or a temperature, only when it heats', () => {
    const comfort = withAction(leaving, 'climate.office', { do: 'heat', preset: 'comfort' })
    expect(comfort.actions).toEqual([{ entity: 'climate.office', do: 'heat', preset: 'comfort' }])
    expect(withAction(comfort, 'climate.office', { do: 'heat', value: 20.5 }).actions).toEqual([{ entity: 'climate.office', do: 'heat', value: 20.5 }])
    // switched off or left to its programme, it is asked nothing more
    expect(withAction(comfort, 'climate.office', { do: 'off', preset: 'comfort', value: 20 }).actions).toEqual([{ entity: 'climate.office', do: 'off' }])
    expect(withAction(comfort, 'climate.office', { do: 'auto', value: 20 }).actions).toEqual([{ entity: 'climate.office', do: 'auto' }])
    // on the half degree, within what the thermostat and the automations accept
    expect(heatTemperature(20.3)).toBe(20.5)
    expect(heatTemperature(40, 7, 30)).toBe(30)
    expect(heatTemperature(2, 7, 30)).toBe(7)
    expect(heatTemperature(2)).toBe(5)
  })

  it('treats no day and all seven days as every day', () => {
    let trigger = newAutomation('schedule').trigger
    expect(activeDays(trigger)).toHaveLength(7)
    trigger = withDay(trigger, 5)
    expect(activeDays(trigger)).toEqual([5])
    for (const d of [0, 1, 2, 3, 4, 6] as const) trigger = withDay(trigger, d)
    expect(trigger).toEqual({ type: 'time', at: '07:00', days: undefined })
  })

  it('says what is missing before saving', () => {
    expect(automationProblems(newAutomation('mode'))).toEqual(['name', 'actions'])
    const pump: Automation = { ...withAction({ ...newAutomation('schedule'), name: 'Pump' }, 'switch.pool_pump', { do: 'on' }) }
    expect(automationProblems(pump)).toEqual([])
    expect(automationProblems({ ...pump, trigger: { type: 'time', at: '06:00', end: '06:00' } })).toEqual(['end'])
  })
})

describe('automationsFor', () => {
  it('finds the automations that drive a device', () => {
    const pump: Automation = { name: 'Pump', icon: 'valve', enabled: true, trigger: { type: 'time', at: '06:00' }, actions: [{ entity: 'switch.pool_pump', do: 'on' }] }
    const leaving: Automation = { name: 'Leaving', icon: 'logout', enabled: true, trigger: { type: 'manual' }, actions: [{ entity: 'cover.living_room', do: 'close' }] }
    expect(automationsFor([pump, leaving], 'switch.pool_pump')).toEqual([pump])
    expect(automationsFor([pump, leaving], 'light.desk')).toEqual([])
  })
})

describe('sortAutomations', () => {
  it('puts modes first, then schedules by time of day', () => {
    const at = (name: string, trigger: Automation['trigger']): Automation => ({ name, icon: 'bolt', enabled: true, trigger, actions: [] })
    const sorted = sortAutomations([
      at('Evening', { type: 'sun', event: 'sunset', offset: 0 }),
      at('Pump', { type: 'time', at: '06:00' }),
      at('Leaving', { type: 'manual' }),
      at('Night', { type: 'time', at: '23:00' }),
      at('Away', { type: 'presence', event: 'everyone_left' }),
    ])
    expect(sorted.map((a) => a.name)).toEqual(['Leaving', 'Pump', 'Night', 'Evening', 'Away'])
  })
})

describe('conditions', () => {
  const evening: Automation = { ...newAutomation('schedule'), name: 'Evening', trigger: { type: 'sun', event: 'sunset', offset: 0 }, actions: [{ entity: 'light.desk', do: 'on' }] }

  it('offers every kind but the one of the trigger, and none for a button', () => {
    expect(conditionKinds(evening.trigger)).toEqual(['presence', 'time', 'device', 'sensor'])
    expect(conditionKinds({ type: 'time', at: '07:00' })).toEqual(['presence', 'sun', 'device', 'sensor'])
    expect(conditionKinds({ type: 'presence', event: 'someone_arrived' })).toEqual(['sun', 'time', 'device', 'sensor'])
    // a schedule started by one sensor can ask about another
    expect(conditionKinds({ type: 'sensor', entity: 'binary_sensor.hall', event: 'on' })).toEqual(['presence', 'sun', 'time', 'device', 'sensor'])
    expect(conditionKinds({ type: 'manual' })).toEqual([])
  })

  it('keeps one condition of each kind, in the same order', () => {
    let a = withCondition(evening, 'time', { type: 'time', after: '17:00', before: '23:00' })
    a = withCondition(a, 'presence', { type: 'presence', state: 'someone_home' })
    a = withCondition(a, 'presence', { type: 'presence', state: 'nobody_home' })
    expect(a.conditions).toEqual([
      { type: 'presence', state: 'nobody_home' },
      { type: 'time', after: '17:00', before: '23:00' },
    ])
    expect(conditionOf(a, 'presence')?.state).toBe('nobody_home')
    expect(conditionOf(withCondition(a, 'presence', null), 'presence')).toBeNull()
    expect(conditionOf(evening, 'time')).toBeNull()
  })

  it('drops what a new trigger has no use for', () => {
    const a = withCondition(withCondition(evening, 'presence', { type: 'presence', state: 'nobody_home' }), 'time', { type: 'time', after: '17:00', before: '23:00' })
    expect(withTrigger(a, { type: 'presence', event: 'everyone_left' }).conditions).toEqual([{ type: 'time', after: '17:00', before: '23:00' }])
    expect(withTrigger(a, { type: 'manual' }).conditions).toEqual([])
  })

  it('refuses a window that is not one', () => {
    expect(automationProblems(withCondition(evening, 'time', { type: 'time', after: '22:00', before: '06:00' }))).toEqual([])
    expect(automationProblems(withCondition(evening, 'time', { type: 'time', after: '22:00', before: '22:00' }))).toEqual(['condition'])
    expect(automationProblems(withCondition(evening, 'time', { type: 'time', after: '', before: '06:00' }))).toEqual(['condition'])
  })

  it('asks lights and switches to be on or off, shutters and the gate to be open or closed, scenes nothing', () => {
    const states = Object.fromEntries(automatableDevices(config, groups).map((d) => [d.entity, conditionStates(d)]))
    expect(states).toEqual({
      'light.desk': ['on', 'off'],
      'cover.living_room': ['open', 'closed'],
      'scene.relax': [],
      'switch.pool_pump': ['on', 'off'],
      'switch.amplifier': ['on', 'off'],
      'cover.garage_door': ['open', 'closed'],
    })
  })

  it('keeps one condition per device, after the others', () => {
    let a = withDeviceCondition(evening, 'cover.garage_door', 'open')
    a = withDeviceCondition(a, 'light.desk', 'on')
    a = withCondition(a, 'presence', { type: 'presence', state: 'nobody_home' })
    a = withDeviceCondition(a, 'cover.garage_door', 'closed')
    expect(a.conditions).toEqual([
      { type: 'presence', state: 'nobody_home' },
      { type: 'device', entity: 'cover.garage_door', state: 'closed' },
      { type: 'device', entity: 'light.desk', state: 'on' },
    ])
    expect(deviceConditionFor(a, 'light.desk')?.state).toBe('on')
    expect(deviceConditions(withDeviceCondition(a, 'light.desk', null)).map((c) => c.entity)).toEqual(['cover.garage_door'])
    // a button has no conditions at all
    expect(withTrigger(a, { type: 'manual' }).conditions).toEqual([])
  })

  it('refuses more devices than an automation may look at', () => {
    let a = evening
    for (let n = 0; n <= MAX_DEVICE_CONDITIONS; n++) a = withDeviceCondition(a, `light.lamp_${n}`, 'on')
    expect(automationProblems(a)).toEqual(['conditions'])
    expect(automationProblems(withDeviceCondition(a, 'light.lamp_0', null))).toEqual([])
  })

  it('needs two conditions before "one is enough" means anything', () => {
    const one = withCondition({ ...evening, match: 'any' }, 'presence', { type: 'presence', state: 'nobody_home' })
    expect(matchOf(one)).toBe('all')
    expect(matchOf(withDeviceCondition(one, 'light.desk', 'off'))).toBe('any')
    expect(matchOf(withDeviceCondition(evening, 'light.desk', 'off'))).toBe('all')
  })
})

describe('sensors', () => {
  const home = {
    ...config,
    automations: { sensors: [{ entity: 'binary_sensor.front_door', name: 'Front door', on: 'Open', off: 'Closed' }, { entity: 'binary_sensor.office_presence', name: 'Office detector' }] },
    lighting: {
      rows: [],
      scenes: [],
      lights: [
        { id: 'desk', entity: 'light.desk', name: 'Desk lamp', room: 'Office', icon: 'table_lamp', presence: 'binary_sensor.office_presence' },
        { id: 'shelf', entity: 'light.shelf', name: 'Shelf', room: 'Office', icon: 'light', presence: 'binary_sensor.office_presence' },
        { id: 'hall', entity: 'light.hall', name: 'Hall', room: 'Hall', icon: 'light', presence: 'binary_sensor.hall_presence' },
        { id: 'pantry', entity: 'light.pantry', name: 'Pantry', room: 'Other', icon: 'light', presence: 'binary_sensor.pantry_presence' },
        { id: 'k1', entity: 'light.kitchen_1', name: 'Worktop', room: 'Kitchen', icon: 'light', presence: 'binary_sensor.kitchen_presence' },
        { id: 'k2', entity: 'light.kitchen_2', name: 'Table', room: 'Kitchen', icon: 'light', presence: 'binary_sensor.kitchen_presence' },
      ],
    },
    cameras: { list: [{ entity: 'camera.door', name: 'Doorbell', person: 'binary_sensor.door_person' }, { entity: 'camera.garden', name: 'Garden' }] },
  } as unknown as PaddockConfig
  const names = { presence: (place: string) => `Presence ${place}`, person: (camera: string) => `Person ${camera}` }

  it('offers the sensors paddock.yaml names, each once: listed ones under their own name, a detector after its light, or its room when shared', () => {
    expect(automationSensors(home, names).map((s) => [s.entity, s.name, s.on])).toEqual([
      ['binary_sensor.front_door', 'Front door', 'Open'],
      ['binary_sensor.office_presence', 'Office detector', undefined],
      ['binary_sensor.hall_presence', 'Presence Hall', undefined],
      ['binary_sensor.pantry_presence', 'Presence Pantry', undefined],
      ['binary_sensor.kitchen_presence', 'Presence Kitchen', undefined],
      ['binary_sensor.door_person', 'Person Doorbell', undefined],
    ])
    expect(automationSensors(config, names)).toEqual([])
  })

  const someone: Automation = { ...newAutomation('schedule'), name: 'Someone in', trigger: { type: 'sensor', entity: 'binary_sensor.hall_presence', event: 'on' }, actions: [{ entity: 'light.desk', do: 'on' }] }

  it('needs a sensor to start from one', () => {
    expect(automationProblems(someone)).toEqual([])
    expect(automationProblems({ ...someone, trigger: { type: 'sensor', entity: '', event: 'on' } })).toEqual(['sensor'])
  })

  it('keeps one condition per sensor, after the devices', () => {
    let a = withSensorCondition(someone, 'binary_sensor.door_person', 'on')
    a = withDeviceCondition(a, 'light.desk', 'off')
    a = withSensorCondition(a, 'binary_sensor.front_door', 'off')
    a = withSensorCondition(a, 'binary_sensor.door_person', 'off')
    expect(a.conditions).toEqual([
      { type: 'device', entity: 'light.desk', state: 'off' },
      { type: 'sensor', entity: 'binary_sensor.door_person', state: 'off' },
      { type: 'sensor', entity: 'binary_sensor.front_door', state: 'off' },
    ])
    expect(sensorConditionFor(a, 'binary_sensor.front_door')?.state).toBe('off')
    expect(sensorConditions(withSensorCondition(a, 'binary_sensor.front_door', null)).map((c) => c.entity)).toEqual(['binary_sensor.door_person'])
    // they stay when the trigger changes, and go with a button
    expect(sensorConditions(withTrigger(a, { type: 'time', at: '07:00' })).length).toBe(2)
    expect(withTrigger(a, { type: 'manual' }).conditions).toEqual([])
  })

  it('sorts what starts from a sensor after the rest', () => {
    const pump: Automation = { ...newAutomation('schedule'), name: 'Pump', actions: [] }
    const away: Automation = { ...newAutomation('schedule'), name: 'Away', trigger: { type: 'presence', event: 'everyone_left' }, actions: [] }
    expect(sortAutomations([someone, away, pump]).map((a) => a.name)).toEqual(['Pump', 'Away', 'Someone in'])
  })
})
