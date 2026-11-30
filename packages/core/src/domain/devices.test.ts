import { describe, expect, it } from 'vitest'
import type { HassEntity } from '../ha/types'
import { deviceMode, deviceModeCall, deviceModeIcon } from './devices'

const select = (state: string, options: unknown) => ({ entity_id: 'input_select.pump', state, attributes: { options }, last_changed: '', last_updated: '' }) as HassEntity

describe('devices with several states', () => {
  it('offers the options of the entity, in its order and words', () => {
    expect(deviceMode(select('Auto', ['Marche', 'Auto', 'Arrêt']))).toEqual({ options: ['Marche', 'Auto', 'Arrêt'], current: 'Auto' })
  })

  it('has no current state while the entity is unavailable', () => {
    expect(deviceMode(select('unavailable', ['On', 'Auto', 'Off']))?.current).toBeNull()
  })

  it('is not a button without a choice, or with a long list', () => {
    expect(deviceMode(undefined)).toBeNull()
    expect(deviceMode(select('a', ['a']))).toBeNull()
    expect(deviceMode(select('a', ['a', 'b', 'c', 'd', 'e', 'f']))).toBeNull()
    expect(deviceMode(select('a', 'not a list'))).toBeNull()
  })

  it('writes the choice back with the service of the entity', () => {
    expect(deviceModeCall('input_select.pump', 'Auto')).toEqual({ domain: 'input_select', service: 'select_option', target: 'input_select.pump', data: { option: 'Auto' } })
    expect(deviceModeCall('select.pump_mode', 'on').domain).toBe('select')
  })

  it('knows a pictogram for the usual words, in English and French', () => {
    expect(deviceModeIcon('Auto')).toBe('schedule')
    expect(deviceModeIcon('Marche')).toBe('play_arrow')
    expect(deviceModeIcon(' arrêt ')).toBe('power_settings_new')
    expect(deviceModeIcon('Hivernage')).toBeUndefined()
  })
})
