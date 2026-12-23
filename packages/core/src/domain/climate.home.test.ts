import { describe, expect, it } from 'vitest'
import type { HassEntity } from '../ha/types'
import { buildAlerts } from './alerts'
import { isCooling, isHeating, thermostatModes, toThermostat } from './climate'
import { homeNotice } from './machine'

const climate = (state: string, attributes: object) => toThermostat({ entity_id: 'climate.living_room', state, attributes } as unknown as HassEntity)

describe('the thermostat tile', () => {
  it('offers the modes the thermostat has, and no other', () => {
    expect(thermostatModes(climate('heat', { hvac_modes: ['off', 'heat'] }))).toEqual(['heat', 'off'])
    expect(thermostatModes(climate('cool', { hvac_modes: ['off', 'cool', 'fan_only'] }))).toEqual(['cool', 'off'])
  })
  it('keeps the usual buttons while the thermostat has not said', () => {
    expect(thermostatModes(climate('unavailable', {}))).toEqual(['heat', 'off', 'auto'])
  })
  it('does not call cooling a room heating', () => {
    const warm = climate('cool', { current_temperature: 27, temperature: 24 })
    expect(isHeating(climate('cool', { current_temperature: 20, temperature: 24 }))).toBe(false)
    expect(isCooling(warm)).toBe(true)
  })
  it('shows the absence of the house before a forced setpoint', () => {
    expect(homeNotice(true, true)).toBe('absence')
    expect(homeNotice(false, true)).toBe('override')
    expect(homeNotice(false, false)).toBeNull()
  })
  it('raises the fault of what heats the house', () => {
    const alerts = buildAlerts({ entities: {}, config: { batteries: [], batteryLow: 15 }, offline: [], fault: { name: 'Heat pump', code: '12' } })
    expect(alerts).toEqual([{ kind: 'fault', name: 'Heat pump', code: '12' }])
  })
})
