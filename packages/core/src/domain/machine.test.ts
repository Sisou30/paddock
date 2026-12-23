import { describe, expect, it } from 'vitest'
import type { HassEntity } from '../ha/types'
import { activeTemperature, dateCall, faultCode, heatingLayout, localInput, machinePowerCall, numberCall, readingDigits, steppedNumber, toMachine, toNumberSetting, toOverride } from './machine'

const entity = (entity_id: string, state: string, attributes: Record<string, unknown> = {}) => ({ entity_id, state, attributes }) as unknown as HassEntity

const cfg = { name: 'Heat pump', icon: 'heat_pump', mode: 'select.pump_mode', stop: 'stop', cooling: 'cooling' }
const mode = (state: string) => entity('select.pump_mode', state, { options: ['stop', 'heating', 'cooling'] })

describe('the machine that heats the house', () => {
  it('offers its modes without the one that stops it: that one is the power button', () => {
    const m = toMachine(cfg, mode('heating'))
    expect(m.modes).toEqual(['heating', 'cooling'])
    expect(m.off).toBe(false)
    expect(m.switchable).toBe(true)
    expect(m.cooling).toBe(false)
  })

  it('says when it is stopped and when it cools', () => {
    expect(toMachine(cfg, mode('stop')).off).toBe(true)
    expect(toMachine(cfg, mode('cooling')).cooling).toBe(true)
  })

  it('has no power button without a stopping option', () => {
    expect(toMachine({ ...cfg, stop: undefined }, mode('heating')).switchable).toBe(false)
  })

  it('stops with the stopping option and starts again in the last mode used', () => {
    expect(machinePowerCall(cfg, toMachine(cfg, mode('cooling')), 'cooling')?.data).toEqual({ option: 'stop' })
    expect(machinePowerCall(cfg, toMachine(cfg, mode('stop')), 'cooling')?.data).toEqual({ option: 'cooling' })
    // nothing remembered, or a mode that no longer exists: the first one
    expect(machinePowerCall(cfg, toMachine(cfg, mode('stop')), 'gone')?.data).toEqual({ option: 'heating' })
  })

  it('does nothing while Home Assistant does not answer', () => {
    expect(machinePowerCall(cfg, toMachine(cfg, mode('unavailable')), null)).toBeNull()
  })
})

describe('faults', () => {
  it('shows a code only when there is one', () => {
    for (const none of ['0', 'none', 'OK', 'No error', 'unknown', 'unavailable', '']) expect(faultCode(entity('sensor.e', none))).toBeNull()
    expect(faultCode(entity('sensor.e', '12'))).toBe('12')
    expect(faultCode(undefined)).toBeNull()
  })
})

describe('temperatures of a room', () => {
  const temperatures = [
    { name: 'Comfort', entity: 'number.comfort', cooling: 'number.comfort_cool', when: 'comfort' },
    { name: 'Eco', entity: 'number.eco', when: 'eco' },
  ]
  it('takes the cooling setting while the house cools, when there is one', () => {
    expect(activeTemperature(temperatures[0], true)).toBe('number.comfort_cool')
    expect(activeTemperature(temperatures[0], false)).toBe('number.comfort')
    expect(activeTemperature(temperatures[1], true)).toBe('number.eco')
  })

  it('reads a number setting and steps it within its limits', () => {
    const n = toNumberSetting(entity('number.comfort', '20.0', { min: 19, max: 20.5, step: 0.5 }))
    expect(n.value).toBe(20)
    expect(steppedNumber(n, 1)).toBe(20.5)
    expect(steppedNumber({ ...n, value: 20.5 }, 1)).toBeNull()
    expect(numberCall('number.comfort', 20.5)).toEqual({ domain: 'number', service: 'set_value', target: 'number.comfort', data: { value: 20.5 } })
    expect(numberCall('input_number.eco', 18).domain).toBe('input_number')
  })
})

describe('a setpoint forced by hand', () => {
  it('is active while its switch is on, with the time left', () => {
    const o = toOverride(entity('switch.override', 'on'), entity('sensor.left', '2', { unit_of_measurement: 'h' }))
    expect(o).toEqual({ active: true, left: '2 h' })
    expect(toOverride(entity('switch.override', 'off'), undefined)).toEqual({ active: false, left: null })
  })
})

describe('absence dates', () => {
  it('reads both kinds of date entity into a date field', () => {
    expect(localInput(entity('input_datetime.from', '2026-12-23 18:00:00'))).toBe('2026-12-23T18:00')
    const iso = new Date(2026, 11, 28, 17, 0).toISOString()
    expect(localInput(entity('datetime.to', iso))).toBe('2026-12-28T17:00')
    expect(localInput(entity('datetime.to', 'unknown'))).toBe('')
  })

  it('writes a date with the service of its entity', () => {
    expect(dateCall('input_datetime.from', '2026-12-23T18:00')).toEqual({ domain: 'input_datetime', service: 'set_datetime', target: 'input_datetime.from', data: { datetime: '2026-12-23 18:00:00' } })
    expect(dateCall('datetime.to', '2026-12-28T17:00')?.data).toEqual({ datetime: new Date(2026, 11, 28, 17, 0).toISOString() })
    expect(dateCall('datetime.to', '')).toBeNull()
  })
})

describe('readings', () => {
  it('keeps the cents of an amount of money', () => {
    expect(readingDigits('EUR', 1.081)).toEqual({ digits: 2, unit: '€' })
    expect(readingDigits('kWh', 5)).toEqual({ digits: 0, unit: 'kWh' })
    expect(readingDigits('°C', 6.25)).toEqual({ digits: 1, unit: '°C' })
    // a temperature keeps its decimal even when it is round
    expect(readingDigits('°C', 20)).toEqual({ digits: 1, unit: '°C' })
  })
})

describe('the cards of the Heating page', () => {
  it('are tall with one or two of them, or three on one line', () => {
    expect(heatingLayout(2, false, true)).toEqual({ three: false, large: true })
    expect(heatingLayout(1, true, true)).toEqual({ three: false, large: true })
    expect(heatingLayout(2, true, false)).toEqual({ three: true, large: true })
  })
  it('are small as soon as they take two lines', () => {
    // buttons or readings on the right: no room for three side by side
    expect(heatingLayout(2, true, true)).toEqual({ three: false, large: false })
    expect(heatingLayout(3, false, false)).toEqual({ three: false, large: false })
    expect(heatingLayout(4, true, false)).toEqual({ three: false, large: false })
  })
})
