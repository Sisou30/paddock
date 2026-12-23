import { describe, expect, it } from 'vitest'
import { durationText, optionLabel, poolBoost, poolRemainingMinutes } from './pool'
import type { HassEntity, ServiceCall } from '../ha/types'

const entity = (state: string, attributes: Record<string, unknown> = {}) => ({ entity_id: 'select.x', state, attributes }) as unknown as HassEntity
const boost = (state: string) => entity(state, { options: ['off', '2h', '4h', '8h'] })

describe('poolBoost', () => {
  it('offers every duration and remembers which option stops the boost', () => {
    expect(poolBoost(boost('off'))).toEqual({ stop: 'off', durations: ['2h', '4h', '8h'], running: null })
  })
  it('says which duration is running', () => {
    expect(poolBoost(boost('4h'))?.running).toBe('4h')
  })
  it('is not offered without an option that stops it', () => {
    expect(poolBoost(entity('2h', { options: ['2h', '4h'] }))).toBeNull()
  })
  it('is not offered without options', () => {
    expect(poolBoost(undefined)).toBeNull()
  })
})

describe('optionLabel', () => {
  it('uses the name given in paddock.yaml, whatever its case (Home Assistant reads On: and Off: as booleans)', () => {
    expect(optionLabel({ on: 'Marche' }, 'On')).toBe('Marche')
  })
  it('spaces a number of hours and keeps anything else as it is', () => {
    expect(optionLabel(undefined, '8h')).toBe('8 h')
    expect(optionLabel(undefined, 'Auto')).toBe('Auto')
  })
})

describe('poolRemainingMinutes', () => {
  it('reads a positive number of minutes', () => {
    expect(poolRemainingMinutes(entity('462'))).toBe(462)
  })
  it('shows nothing at zero or when unknown', () => {
    expect(poolRemainingMinutes(entity('0'))).toBeNull()
    expect(poolRemainingMinutes(entity('unavailable'))).toBeNull()
  })
  it('converts a sensor given in hours', () => {
    expect(poolRemainingMinutes(entity('1.5', { unit_of_measurement: 'h' }))).toBe(90)
  })
})

describe('durationText', () => {
  it('writes minutes, then hours and minutes', () => {
    expect(durationText(42)).toBe('42 min')
    expect(durationText(462)).toBe('7 h 42')
    expect(durationText(120)).toBe('2 h')
    expect(durationText(125)).toBe('2 h 05')
  })
})
