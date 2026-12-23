import { describe, expect, it } from 'vitest'
import { nobodyHome, openingsStatus, readOpenings } from './openings'
import { toPerson } from './people'
import type { HassEntity } from '../ha/types'

const e = (state: string, device_class?: string) => ({ state, attributes: { device_class }, last_changed: '2026-01-01T00:00:00Z' }) as unknown as HassEntity
const configs = [
  { entity: 'binary_sensor.front', name: 'Front door' },
  { entity: 'binary_sensor.kitchen', name: 'Kitchen' },
  { entity: 'binary_sensor.garage', name: 'Garage' },
]
const read = (front: string, kitchen: string, garage: string) =>
  readOpenings(configs, { 'binary_sensor.front': e(front, 'door'), 'binary_sensor.kitchen': e(kitchen, 'window'), 'binary_sensor.garage': e(garage, 'garage_door') })
const person = (state: string) => toPerson({ name: 'Alex', entity: 'person.alex' }, e(state))

describe('openings', () => {
  it('sorts windows apart from every other kind of door', () => {
    expect(read('off', 'on', 'off').map((o) => [o.kind, o.state])).toEqual([['door', 'closed'], ['window', 'open'], ['door', 'closed']])
  })

  it('never calls closed a sensor that does not answer, or is missing', () => {
    expect(read('unavailable', 'off', 'off')[0].state).toBe('unknown')
    expect(readOpenings(configs, {})[0].state).toBe('unknown')
  })

  it('says nothing when everything is closed', () => {
    expect(openingsStatus(read('off', 'off', 'off'), false)).toEqual({ open: 0, alert: [], silent: [] })
  })

  it('informs while someone is home', () => {
    expect(openingsStatus(read('off', 'on', 'on'), false)).toEqual({ open: 2, alert: [], silent: [] })
  })

  it('alerts instead when nobody is home, and always names a silent sensor as offline', () => {
    expect(openingsStatus(read('off', 'on', 'off'), true)).toEqual({ open: 0, alert: ['Kitchen'], silent: [] })
    expect(openingsStatus(read('unavailable', 'on', 'off'), false)).toEqual({ open: 1, alert: [], silent: ['Front door'] })
  })

  it('holds the house for empty only when everyone is known to be away', () => {
    expect(nobodyHome([person('not_home'), person('Work')])).toBe(true)
    expect(nobodyHome([person('not_home'), person('unavailable')])).toBe(false)
    expect(nobodyHome([person('home')])).toBe(false)
    expect(nobodyHome([])).toBe(false)
  })
})
