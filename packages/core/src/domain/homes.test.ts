import { describe, expect, it } from 'vitest'
import { canProbe, homeDot, isVisit, otherHome, switchUrl, VISIT_MS, watchedAlerts } from './homes'

const cabin = { name: 'Cabin', url: 'https://cabin.example.org' }

describe('the other home', () => {
  it('is the first of the list, with its address reduced to the origin', () => {
    const others = [{ name: 'Cabin', url: 'https://cabin.example.org/' }, { name: 'Barn', url: 'https://barn.example.org' }]
    expect(otherHome({ name: 'Home', others })).toEqual(cabin)
  })

  it('does not exist without the block, with an empty list or with an address that is not a Home Assistant', () => {
    expect(otherHome(undefined)).toBeNull()
    expect(otherHome({ name: 'Home', others: [] })).toBeNull()
    expect(otherHome({ name: 'Home', others: [{ name: 'Cabin', url: 'javascript:alert(1)' }] })).toBeNull()
  })
})

describe('switching', () => {
  it('marks the page opened from home as a visit', () => {
    expect(switchUrl(cabin, false)).toBe('https://cabin.example.org/local/paddock.html?visit=1')
    expect(isVisit('?v=12&visit=1')).toBe(true)
    expect(isVisit('?v=12')).toBe(false)
  })

  it('does not mark the way back, so the device does not bounce to the other home', () => {
    expect(switchUrl(cabin, true)).toBe('https://cabin.example.org/local/paddock.html')
  })

  it('comes back after five minutes', () => {
    expect(VISIT_MS).toBe(300_000)
  })

  it('only checks an address the page is allowed to reach', () => {
    expect(canProbe('https:', 'http://homeassistant.local:8123')).toBe(false)
    expect(canProbe('http:', 'https://cabin.example.org')).toBe(true)
    expect(canProbe('https:', 'https://cabin.example.org')).toBe(true)
  })
})

describe('the dot of the other home', () => {
  const calm = { connected: true, alarm: false, alerts: 0, unseen: false }

  it('shows nothing only when the home was checked and is calm', () => {
    expect(homeDot(calm)).toBeNull()
  })

  it('puts the alarm first, then not knowing, then what happened', () => {
    expect(homeDot({ connected: false, alarm: true, alerts: 1, unseen: true })).toBe('alarm')
    expect(homeDot({ connected: false, alarm: false, alerts: 1, unseen: false })).toBe('unreachable')
    expect(homeDot({ ...calm, unseen: true })).toBe('event')
    expect(homeDot({ ...calm, alerts: 2 })).toBe('event')
  })

  it('only counts what happens in the home, not the weather or a low battery', () => {
    expect(watchedAlerts([{ kind: 'rain', minutes: 5, text: '' }, { kind: 'battery', name: 'Door', percent: 5 }, { kind: 'person', camera: 'Porch' }, { kind: 'openings', names: ['Window'] }, { kind: 'gate-open', name: 'Gate', minutes: 20 }])).toBe(3)
  })
})
