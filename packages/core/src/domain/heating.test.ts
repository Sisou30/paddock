import { describe, expect, it } from 'vitest'
import { actionCall, actionKind, fanModeCall, hasZonePanel, modeCall, steppedSetpoint, toAction, toMode, toZone, zonePowerCall } from './heating'
import type { HassEntity } from '../ha/types'

const entity = (entity_id: string, state: string, attributes: Record<string, unknown> = {}) =>
  ({ entity_id, state, attributes, last_changed: '', last_updated: '' }) as HassEntity

const stoveCfg = { name: 'Living room', icon: 'fireplace', entity: 'climate.stove', temperature: 'sensor.living_room_temperature' }
const stove = (state = 'heat', attributes: Record<string, unknown> = {}) =>
  entity('climate.stove', state, { temperature: 21, current_temperature: 24.5, min_temp: 7, max_temp: 30, ...attributes })

describe('heating zones', () => {
  it("shows the room's own sensor rather than the heater's probe", () => {
    const zone = toZone(stoveCfg, { climate: stove(), temperature: entity('sensor.living_room_temperature', '20.4') })
    expect(zone.current).toBe(20.4)
    expect(zone.target).toBe(21)
  })

  it("falls back to the thermostat's temperature when the sensor is missing", () => {
    expect(toZone(stoveCfg, { climate: stove() }).current).toBe(24.5)
  })

  it('heats when the thermostat says so, or when the room is below the setpoint', () => {
    expect(toZone(stoveCfg, { climate: stove('heat', { hvac_action: 'heating' }) }).heating).toBe(true)
    expect(toZone(stoveCfg, { climate: stove('heat', { hvac_action: 'idle' }), temperature: entity('sensor.living_room_temperature', '18') }).heating).toBe(false)
    expect(toZone(stoveCfg, { climate: stove('heat'), temperature: entity('sensor.living_room_temperature', '19') }).heating).toBe(true)
    expect(toZone(stoveCfg, { climate: stove('off'), temperature: entity('sensor.living_room_temperature', '19') }).heating).toBe(false)
  })

  it('an unavailable thermostat is neither heating nor adjustable from its state', () => {
    const zone = toZone(stoveCfg, { climate: entity('climate.stove', 'unavailable') })
    expect(zone.available).toBe(false)
    expect(zone.heating).toBe(false)
  })

  it('is read-only when the configuration says so, or when the setpoint comes from a sensor', () => {
    expect(toZone(stoveCfg, { climate: stove() }).adjustable).toBe(true)
    expect(toZone({ ...stoveCfg, readOnly: true }, { climate: stove() }).adjustable).toBe(false)
    const computed = toZone({ ...stoveCfg, setpoint: 'sensor.stove_setpoint' }, { climate: stove(), setpoint: entity('sensor.stove_setpoint', '20.5') })
    expect(computed.adjustable).toBe(false)
    expect(computed.target).toBe(20.5)
  })

  it('a room with only a sensor shows its temperature, with nothing to adjust', () => {
    const zone = toZone({ name: 'Office', icon: 'desk', temperature: 'sensor.office_temperature' }, { temperature: entity('sensor.office_temperature', '19.2') })
    expect(zone).toMatchObject({ available: true, current: 19.2, target: null, off: true, heating: false, adjustable: false })
  })

  it("steps the setpoint by the thermostat's step, within its limits", () => {
    const zone = toZone(stoveCfg, { climate: stove() })
    expect(steppedSetpoint(zone, 1)).toBe(21.5)
    expect(steppedSetpoint(zone, -1)).toBe(20.5)
    expect(steppedSetpoint(toZone(stoveCfg, { climate: stove('heat', { temperature: 30 }) }), 1)).toBeNull()
    expect(steppedSetpoint(toZone(stoveCfg, { climate: stove('heat', { target_temp_step: 1 }) }), 1)).toBe(22)
    expect(steppedSetpoint(toZone({ ...stoveCfg, readOnly: true }, { climate: stove() }), 1)).toBeNull()
  })

  it('the power button turns the thermostat on to heat, or off', () => {
    const modes = ['off', 'auto', 'cool', 'heat']
    expect(zonePowerCall('climate.office', true, modes)).toEqual({ domain: 'climate', service: 'set_hvac_mode', target: 'climate.office', data: { hvac_mode: 'heat' } })
    expect(zonePowerCall('climate.office', false, modes)).toEqual({ domain: 'climate', service: 'turn_off', target: 'climate.office' })
    expect(zonePowerCall('climate.stove', true, ['off', 'auto'])).toEqual({ domain: 'climate', service: 'turn_on', target: 'climate.stove' })
  })

  it('offers the power button only to a thermostat that can be off', () => {
    expect(toZone(stoveCfg, { climate: stove('heat', { hvac_modes: ['off', 'heat'] }) }).switchable).toBe(true)
    const noOff = toZone(stoveCfg, { climate: stove('auto', { hvac_modes: ['auto', 'heat'] }) })
    expect(noOff.adjustable).toBe(true)
    expect(noOff.switchable).toBe(false)
    expect(toZone({ ...stoveCfg, readOnly: true }, { climate: stove('heat', { hvac_modes: ['off', 'heat'] }) }).switchable).toBe(false)
  })

  it('keeps the power button of a thermostat that reports no setpoint', () => {
    // an air conditioner that drops its setpoint while off: it can still be turned back on
    const acOff = toZone(stoveCfg, { climate: stove('off', { temperature: undefined, hvac_modes: ['off', 'cool', 'heat'] }) })
    expect(acOff).toMatchObject({ off: true, target: null, adjustable: false, switchable: true })
    // a pilot-wire heater driven by presets only
    const presets = toZone(stoveCfg, { climate: stove('heat', { temperature: undefined, hvac_modes: ['off', 'heat'], preset_modes: ['comfort', 'eco', 'away'] }) })
    expect(presets).toMatchObject({ adjustable: false, switchable: true })
    // a setpoint read from a sensor keeps the room read-only
    expect(toZone({ ...stoveCfg, setpoint: 'sensor.stove_target' }, { climate: stove('heat', { hvac_modes: ['off', 'heat'] }) }).switchable).toBe(false)
  })
})

describe('room panel: modes and fan', () => {
  const ac = (state = 'cool', attributes: Record<string, unknown> = {}) =>
    entity('climate.office_ac', state, {
      temperature: 22,
      hvac_modes: ['off', 'auto', 'cool', 'dry', 'heat', 'fan_only'],
      fan_modes: ['Auto', '20%', '100%'],
      fan_mode: 'Auto',
      ...attributes,
    })
  const acCfg = { name: 'Office', icon: 'desk', entity: 'climate.office_ac' }

  it("offers the thermostat's modes, or only the configured ones", () => {
    expect(toZone(acCfg, { climate: ac() }).modes).toEqual(['off', 'auto', 'cool', 'dry', 'heat', 'fan_only'])
    expect(toZone({ ...acCfg, modes: ['off', 'heat', 'cool'] }, { climate: ac() }).modes).toEqual(['off', 'cool', 'heat'])
  })

  it('orders and filters the fan speeds as configured', () => {
    const stoveFans = entity('climate.stove', 'heat', { temperature: 21, hvac_modes: ['off', 'heat'], fan_modes: ['low', 'medium', 'high', 'middle', 'quiet'], fan_mode: 'high' })
    const zone = toZone({ ...stoveCfg, fanModes: { quiet: '1', low: '2', middle: '3', medium: '4', high: '5' } }, { climate: stoveFans })
    expect(zone.fanModes).toEqual(['quiet', 'low', 'middle', 'medium', 'high'])
    expect(zone.fanMode).toBe('high')
  })

  it('a cooling air conditioner is not heating, even below its setpoint', () => {
    expect(toZone(acCfg, { climate: ac('cool', { current_temperature: 20 }) }).heating).toBe(false)
  })

  it('opens a panel only when there is more to choose than on / off', () => {
    expect(hasZonePanel(toZone(acCfg, { climate: ac() }))).toBe(true)
    expect(hasZonePanel(toZone(stoveCfg, { climate: stove('heat', { hvac_modes: ['off', 'heat'] }) }))).toBe(false)
    expect(hasZonePanel(toZone({ ...acCfg, readOnly: true }, { climate: ac() }))).toBe(false)
    // off, without a setpoint: the panel still offers the modes to turn it back on
    expect(hasZonePanel(toZone(acCfg, { climate: ac('off', { temperature: undefined }) }))).toBe(true)
  })

  it('sets the fan speed', () => {
    expect(fanModeCall('climate.stove', 'quiet')).toEqual({ domain: 'climate', service: 'set_fan_mode', target: 'climate.stove', data: { fan_mode: 'quiet' } })
  })
})

describe('heating buttons', () => {
  const airing = { entity: 'input_boolean.airing_bedroom', name: 'Airing', icon: 'window' }
  const boost = { entity: 'script.bedroom_boost', name: 'Boost', icon: 'bolt' }

  it('switches toggles on and off', () => {
    expect(actionKind(airing.entity)).toBe('toggle')
    const off = toAction(airing, entity(airing.entity, 'off'))
    expect(actionCall(airing, off)).toEqual({ domain: 'homeassistant', service: 'turn_on', target: airing.entity })
    expect(actionCall(airing, toAction(airing, entity(airing.entity, 'on')))).toEqual({ domain: 'homeassistant', service: 'turn_off', target: airing.entity })
  })

  it('starts a script but never stops it half-way', () => {
    expect(actionKind(boost.entity)).toBe('run')
    expect(actionCall(boost, toAction(boost, entity(boost.entity, 'off')))).toEqual({ domain: 'script', service: 'turn_on', target: boost.entity })
    const running = toAction(boost, entity(boost.entity, 'on'))
    expect(running.active).toBe(true)
    expect(actionCall(boost, running)).toBeNull()
  })

  it('presses buttons and turns scenes on', () => {
    const button = { entity: 'input_button.purge', name: 'Purge', icon: 'air' }
    expect(actionCall(button, toAction(button, entity(button.entity, '2026-01-01T00:00:00')))).toEqual({ domain: 'input_button', service: 'press', target: button.entity })
    const scene = { entity: 'scene.cosy', name: 'Cosy', icon: 'fireplace' }
    expect(actionCall(scene, toAction(scene, entity(scene.entity, 'unknown')))).toEqual({ domain: 'scene', service: 'turn_on', target: scene.entity })
  })
})

describe('heating mode', () => {
  it('lists the options and selects one', () => {
    const mode = toMode(entity('input_select.heating_mode', 'eco', { options: ['comfort', 'eco', 'away'] }))
    expect(mode).toEqual({ available: true, value: 'eco', options: ['comfort', 'eco', 'away'] })
    expect(modeCall('input_select.heating_mode', 'away')).toEqual({ domain: 'input_select', service: 'select_option', target: 'input_select.heating_mode', data: { option: 'away' } })
    expect(modeCall('select.heating_mode', 'away').domain).toBe('select')
  })

  it('has no value while unavailable', () => {
    expect(toMode(entity('input_select.heating_mode', 'unavailable')).value).toBeNull()
  })
})

describe('presets in the room panel', () => {
  const climate = (preset_modes?: string[]) =>
    ({ entity_id: 'climate.bath', state: 'auto', attributes: { hvac_modes: ['auto'], preset_modes, preset_mode: preset_modes?.[0] }, last_changed: '', last_updated: '' }) as HassEntity
  const zone = (presets?: string[]) => toZone({ name: 'Bathroom', icon: 'bathtub', entity: 'climate.bath' }, { climate: climate(presets) })

  it('offers the presets the thermostat announces, with the current one', () => {
    expect(zone(['eco', 'boost'])).toMatchObject({ presets: ['eco', 'boost'], preset: 'eco' })
    expect(hasZonePanel(zone(['eco', 'boost']))).toBe(true)
  })

  it('has none for a thermostat without them', () => {
    expect(zone()).toMatchObject({ presets: [], preset: null })
    expect(hasZonePanel(zone())).toBe(false)
  })
})
