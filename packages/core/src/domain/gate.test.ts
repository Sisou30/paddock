import { describe, expect, it } from 'vitest'
import { gateEntries, gatePress, toGateView } from './gate'
import type { HassEntity } from '../ha/types'

const e = (entity_id: string, state: string, last_changed = '2026-12-11T10:00:00Z') =>
  ({ entity_id, state, attributes: {}, last_changed, last_updated: last_changed }) as HassEntity

const garage = { name: 'Garage', type: 'garage' as const, command: 'switch.garage_door', sensor: 'binary_sensor.garage_contact', alertAfterMinutes: 10 }
const gate = { name: 'Portail', type: 'portail' as const, command: 'script.open_gate', openSeconds: 80, alertAfterMinutes: 2 }
const now = Date.parse('2026-12-11T10:05:00Z')

describe('gateEntries', () => {
  it('reads home.gates when it is set', () => {
    expect(gateEntries({ gates: [garage, gate] })).toEqual([garage, gate])
  })

  it('reads the older home.gate as one garage door', () => {
    expect(gateEntries({ gate: { entity: 'cover.garage', name: 'Garage', alertAfterMinutes: 10 } })).toEqual([
      { name: 'Garage', type: 'garage', command: 'cover.garage', alertAfterMinutes: 10 },
    ])
  })

  it('has no gate when none is configured', () => {
    expect(gateEntries({})).toEqual([])
  })
})

describe('the pedestrian opening', () => {
  it('is the press of its own command, whatever the gate does', () => {
    const view = toGateView({ ...gate, pedestrian: 'script.open_gate_pedestrian' }, { command: e('script.open_gate', 'off'), pressedAt: null, now })
    expect(view.pedestrian).toEqual({ domain: 'script', service: 'turn_on', target: 'script.open_gate_pedestrian' })
    expect(view.press.target).toBe('script.open_gate')
  })

  it('is absent when the gate names none', () => {
    expect(toGateView(gate, { command: e('script.open_gate', 'off'), pressedAt: null, now }).pedestrian).toBeNull()
  })
})

describe('the pedestrian button after a press', () => {
  const walk = { ...gate, pedestrian: 'script.open_gate_pedestrian' }
  const command = e('script.open_gate', 'off')

  it('rests for openSeconds, then opens again', () => {
    const at = (after: number) => toGateView(walk, { command, pedestrianPressedAt: now - after, pressedAt: null, now }).pedestrianOpen
    expect(at(40_000)).toBe(true)
    expect(at(81_000)).toBe(false)
    expect(toGateView(walk, { command, pressedAt: null, now }).pedestrianOpen).toBe(false)
  })
})

describe('the pedestrian opening seen from every device', () => {
  const walk = { ...gate, pedestrian: 'script.open_gate_pedestrian' }
  const command = e('script.open_gate', 'off')
  const open = (cfg: typeof walk & { pedestrianSeconds?: number; pedestrianSensor?: string }, extra: object, at = now) =>
    toGateView(cfg, { command, pressedAt: null, now: at, ...extra }).pedestrianOpen
  const script = (last_triggered: string) => ({ ...e('script.open_gate_pedestrian', 'off'), attributes: { last_triggered } })

  it('reads when a script was last run, whoever ran it', () => {
    expect(open(walk, { pedestrian: script('2026-12-11T10:04:30Z') })).toBe(true)
    expect(open(walk, { pedestrian: script('2026-12-11T10:00:00Z') })).toBe(false)
  })

  it('reads the state of a button, and the last change of a switch', () => {
    expect(open({ ...walk, pedestrian: 'button.walk' }, { pedestrian: e('button.walk', '2026-12-11T10:04:30Z') })).toBe(true)
    expect(open({ ...walk, pedestrian: 'switch.walk' }, { pedestrian: e('switch.walk', 'off', '2026-12-11T10:04:30Z') })).toBe(true)
  })

  it('has its own duration, else the gate one', () => {
    expect(open({ ...walk, pedestrianSeconds: 20 }, { pedestrian: script('2026-12-11T10:04:30Z') })).toBe(false)
  })

  it('believes its sensor over any estimate, and estimates when the sensor is silent', () => {
    const cfg = { ...walk, pedestrianSensor: 'binary_sensor.walk' }
    const asked = script('2026-12-11T10:04:30Z')
    expect(open(cfg, { pedestrian: asked, pedestrianSensor: e('binary_sensor.walk', 'off') })).toBe(false)
    expect(open(cfg, { pedestrianSensor: e('binary_sensor.walk', 'on') })).toBe(true)
    expect(open(cfg, { pedestrian: asked, pedestrianSensor: e('binary_sensor.walk', 'unavailable') })).toBe(true)
  })
})

describe('when the buttons of a gate rest', () => {
  const cover = { ...gate, command: 'cover.gate', pedestrian: 'script.walk' }
  const view = (cfg: object, state: string, extra: object = {}) =>
    toGateView({ ...cover, ...cfg }, { command: e('cover.gate', state), pressedAt: null, now, ...extra })

  it('both rest while a gate that closes by itself is not closed', () => {
    for (const state of ['open', 'opening', 'closing']) expect(view({ closesByItself: true }, state)).toMatchObject({ resting: true, pedestrianResting: true })
    expect(view({ closesByItself: true }, 'closed')).toMatchObject({ resting: false, pedestrianResting: false })
  })

  it('a door closed by hand keeps its button when open, but none opens it on foot then', () => {
    expect(view({}, 'open')).toMatchObject({ resting: false, pedestrianResting: true })
  })

  it('both rest while it is open on foot', () => {
    expect(view({}, 'closed', { pedestrianPressedAt: now - 10_000 })).toMatchObject({ resting: true, pedestrianResting: true })
  })
})

describe('holding a gate open', () => {
  const held = { ...gate, hold: 'switch.open_gate_relay', pedestrianHold: 'switch.walk_relay' }
  const command = e('script.open_gate', 'off')

  it('offers both holds, each switched on and off by its own entity', () => {
    const view = toGateView(held, { command, hold: e('switch.open_gate_relay', 'off'), pedestrianHold: e('switch.walk_relay', 'off'), pressedAt: null, now })
    expect(view.held).toBeNull()
    expect(view.holds.full?.on).toEqual({ domain: 'switch', service: 'turn_on', target: 'switch.open_gate_relay' })
    expect(view.holds.pedestrian?.off).toEqual({ domain: 'switch', service: 'turn_off', target: 'switch.walk_relay' })
  })

  it('is open as long as the switch is on, whatever else says', () => {
    const view = toGateView(held, { command, hold: e('switch.open_gate_relay', 'off'), pedestrianHold: e('switch.walk_relay', 'on', '2026-12-11T10:01:00Z'), pressedAt: null, now })
    expect(view).toMatchObject({ held: 'pedestrian', state: 'open', openSince: Date.parse('2026-12-11T10:01:00Z'), timed: false })
  })

  it('does not take the pulse that opens the gate for a hold', () => {
    const view = toGateView(held, { command, hold: e('switch.open_gate_relay', 'off'), pedestrianHold: e('switch.walk_relay', 'on', '2026-12-11T10:04:59.800Z'), pressedAt: null, now })
    expect(view).toMatchObject({ held: null, state: 'closed' })
  })

  it('offers no hold for a switch Home Assistant does not answer for', () => {
    const view = toGateView(held, { command, hold: e('switch.open_gate_relay', 'unavailable'), pressedAt: null, now })
    expect(view.holds).toEqual({})
  })
})

describe('toGateView: where the state comes from', () => {
  it('a cover gives its own state', () => {
    const view = toGateView({ ...garage, command: 'cover.garage' }, { command: e('cover.garage', 'opening'), pressedAt: null, now })
    expect(view.state).toBe('opening')
    expect(view.press).toEqual({ domain: 'cover', service: 'close_cover', target: 'cover.garage' })
  })

  it('a sensor says open when it is on, even for a switch that only sends a pulse', () => {
    const open = toGateView(garage, { command: e('switch.garage_door', 'off'), sensor: e('binary_sensor.garage_contact', 'on', '2026-12-11T10:02:00Z'), pressedAt: null, now })
    expect(open.state).toBe('open')
    expect(open.openSince).toBe(Date.parse('2026-12-11T10:02:00Z'))
    const closed = toGateView(garage, { command: e('switch.garage_door', 'off'), sensor: e('binary_sensor.garage_contact', 'off'), pressedAt: null, now })
    expect(closed.state).toBe('closed')
    expect(closed.openSince).toBeNull()
  })

  it('without a sensor, open for openSeconds after the press, then closed', () => {
    const pressedAt = Date.parse('2026-12-11T10:04:30Z')
    expect(toGateView(gate, { command: e('script.open_gate', 'off'), pressedAt, now: pressedAt + 40_000 }).state).toBe('open')
    expect(toGateView(gate, { command: e('script.open_gate', 'off'), pressedAt, now: pressedAt + 90_000 }).state).toBe('closed')
  })

  it('without a sensor and without a press, closed', () => {
    expect(toGateView(gate, { command: e('script.open_gate', 'off'), pressedAt: null, now }).state).toBe('closed')
  })

  it('an unavailable sensor is offline, not open', () => {
    const view = toGateView(garage, { command: e('switch.garage_door', 'off'), sensor: e('binary_sensor.garage_contact', 'unavailable'), pressedAt: null, now })
    expect(view.available).toBe(false)
  })
})

describe('gatePress: the service per kind of entity', () => {
  it('a switch sends turn_on (one pulse for a monostable switch)', () => {
    expect(gatePress(garage, 'closed')).toEqual({ domain: 'switch', service: 'turn_on', target: 'switch.garage_door' })
  })

  it('a script runs with turn_on, a button is pressed', () => {
    expect(gatePress(gate, 'closed')).toEqual({ domain: 'script', service: 'turn_on', target: 'script.open_gate' })
    expect(gatePress({ ...gate, command: 'button.gate_open' }, 'closed')).toEqual({ domain: 'button', service: 'press', target: 'button.gate_open' })
  })

  it('a cover opens when closed and closes when open', () => {
    const cover = { ...garage, command: 'cover.garage' }
    expect(gatePress(cover, 'closed').service).toBe('open_cover')
    expect(gatePress(cover, 'open').service).toBe('close_cover')
  })
})

describe('one-button door: a press moves it, a press while moving stops it', () => {
  const single = { name: 'Garage', type: 'garage' as const, command: 'switch.garage_door', sensor: 'binary_sensor.garage_contact', travelSeconds: 20, alertAfterMinutes: 10 }
  const pressedAt = Date.parse('2026-12-11T10:00:00Z')

  it('moving for travelSeconds after a press, and stoppable then', () => {
    const view = toGateView(single, { command: e('switch.garage_door', 'off'), sensor: e('binary_sensor.garage_contact', 'off'), pressedAt, now: pressedAt + 5_000 })
    expect(view.state).toBe('opening')
    expect(view.stoppable).toBe(true)
    expect(view.available).toBe(true)
  })

  it('says closing when the contact is open while it moves', () => {
    const view = toGateView(single, { command: e('switch.garage_door', 'off'), sensor: e('binary_sensor.garage_contact', 'on'), pressedAt, now: pressedAt + 5_000 })
    expect(view.state).toBe('closing')
  })

  it('is open or closed again after the travel time, and no longer stoppable', () => {
    const view = toGateView(single, { command: e('switch.garage_door', 'off'), sensor: e('binary_sensor.garage_contact', 'on'), pressedAt, now: pressedAt + 25_000 })
    expect(view.state).toBe('open')
    expect(view.stoppable).toBe(false)
  })

  it('without travelSeconds, the sensor alone tells the state, nothing is stoppable', () => {
    const plain = { ...single, travelSeconds: undefined }
    const view = toGateView(plain, { command: e('switch.garage_door', 'off'), sensor: e('binary_sensor.garage_contact', 'off'), pressedAt, now: pressedAt + 5_000 })
    expect(view.state).toBe('closed')
    expect(view.stoppable).toBe(false)
  })
})
