import { describe, expect, it } from 'vitest'
import { alarmAsksForCode, countdown, isAlarmCode, lockedFor, secondsLeft, withAlarmSensor, type AlarmSettings, type AlarmState } from './alarm'

const settings: AlarmSettings = { sensors: ['binary_sensor.hall'], exit: 60, entry: 30, duration: 3, auto_arm: false, silent: true }
const at = Date.parse('2026-06-01T22:00:00Z')

describe('alarm', () => {
  it('counts the seconds a delay has left, and none for a state that lasts', () => {
    const arming: AlarmState = { state: 'arming', since: '2026-06-01T22:00:00+00:00', until: '2026-06-01T22:01:00+00:00' }
    expect(secondsLeft(arming, at)).toBe(60)
    expect(secondsLeft(arming, at + 59_400)).toBe(1)
    // Home Assistant is a moment late: never a negative delay
    expect(secondsLeft(arming, at + 90_000)).toBe(0)
    expect(secondsLeft({ state: 'armed', since: '2026-06-01T22:01:00+00:00' }, at)).toBeNull()
  })

  it('writes a delay as on a clock', () => {
    expect(countdown(600)).toBe('10:00')
    expect(countdown(65)).toBe('1:05')
    expect(countdown(9)).toBe('0:09')
  })

  it('asks for the code during the entry delay and once it has gone off', () => {
    const state = (name: AlarmState['state']): AlarmState => ({ state: name, since: '2026-06-01T22:00:00+00:00' })
    expect((['disarmed', 'arming', 'armed', 'pending', 'triggered'] as const).filter((s) => alarmAsksForCode(state(s)))).toEqual(['pending', 'triggered'])
  })

  it('adds and removes a sensor', () => {
    const more = withAlarmSensor(settings, 'binary_sensor.door')
    expect(more.sensors).toEqual(['binary_sensor.hall', 'binary_sensor.door'])
    expect(withAlarmSensor(more, 'binary_sensor.hall').sensors).toEqual(['binary_sensor.door'])
  })

  it('takes four to eight digits for a code', () => {
    expect(['1234', '12345678'].every(isAlarmCode)).toBe(true)
    expect(['123', '123456789', '12a4', ''].some(isAlarmCode)).toBe(false)
  })

  it('says how long the keypad stays locked', () => {
    expect(lockedFor({ locked_until: '2026-06-01T22:00:45+00:00' }, at)).toBe(45)
    expect(lockedFor({ locked_until: '2026-06-01T21:59:00+00:00' }, at)).toBe(0)
    expect(lockedFor({ locked_until: null }, at)).toBe(0)
  })
})
