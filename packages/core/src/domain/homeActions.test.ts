import { describe, expect, it } from 'vitest'
import { validateConfig } from '../config/validate'
import { actionCode, codeAsked } from './homeActions'

describe('quick actions with a code', () => {
  it('reads the code as digits, written as a number or a string', () => {
    expect(actionCode({ code: 2361 })).toBe('2361')
    expect(actionCode({ code: '0042' })).toBe('0042')
    expect(actionCode({})).toBeNull()
    expect(actionCode({ code: '12' })).toBeNull()
  })

  it('asks for it only where codeOn says', () => {
    const tv = { code: 2361, codeOn: ['tablet' as const] }
    expect(codeAsked(tv, 'tablet')).toBe(true)
    expect(codeAsked(tv, 'phone')).toBe(false)
    expect(codeAsked({ code: 2361 }, 'phone')).toBe(true)
    expect(codeAsked({}, 'tablet')).toBe(false)
  })

  it('refuses a code that is not 4 to 8 digits', () => {
    const home = (code: unknown) => ({
      locale: 'en', idleMinutes: 0, covers: [], lighting: { rows: [], lights: [], scenes: [] }, people: [], calendars: [], sidebar: { indoor: [] },
      home: { alerts: { batteries: [], batteryLow: 10 }, actions: [{ entity: 'switch.tv', name: 'TV', icon: 'tv', code }] },
    })
    expect(validateConfig(home(2361)).filter((p) => p.level === 'error')).toEqual([])
    expect(validateConfig(home('12a4')).some((p) => p.path === 'home.actions[0].code')).toBe(true)
  })
})
