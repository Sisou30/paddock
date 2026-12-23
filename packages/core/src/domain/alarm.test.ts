import { describe, expect, it } from 'vitest'
import type { HassEntities, HassEntity } from '../ha/types'
import { alarmAsksForCode, countdown, isAlarmCode, lockedFor, mayArm, secondsLeft, whereabouts, withAlarmSensor, type AlarmSettings, type AlarmState, openForAlarm } from './alarm'

const settings: AlarmSettings = { sensors: ['binary_sensor.hall'], exit: 60, entry: 30, duration: 3, auto_arm: false, auto_disarm: false, zone: 'zone.home', ignore_untracked: false, silent: true }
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

  describe('whereabouts', () => {
    const entity = (entity_id: string, state: string, attributes: Record<string, unknown> = {}) =>
      ({ entity_id, state, attributes, last_changed: '', last_updated: '' }) as unknown as HassEntity
    // a home zone of 100 m, a wider one of 500 m around it, an office 5 km away
    const zones: HassEntities = {
      'zone.home': entity('zone.home', '1', { latitude: 45, longitude: 5, radius: 100, friendly_name: 'Home' }),
      'zone.street': entity('zone.street', '0', { latitude: 45, longitude: 5, radius: 500, friendly_name: 'Street' }),
      'zone.office': entity('zone.office', '0', { latitude: 45.045, longitude: 5, radius: 100, friendly_name: 'Office' }),
    }
    const north = (metres: number) => 45 + metres / 111_195

    it('places a phone by its distance, its accuracy counting towards inside', () => {
      const at = (metres: number, accuracy = 10) => entity('person.alex', 'not_home', { latitude: north(metres), longitude: 5, gps_accuracy: accuracy })
      expect(whereabouts(at(300), 'zone.street', zones)).toBe('inside')
      expect(whereabouts(at(300), 'zone.home', zones)).toBe('outside')
      expect(whereabouts(at(560, 80), 'zone.street', zones)).toBe('inside')
      expect(whereabouts(at(700), 'zone.street', zones)).toBe('outside')
    })

    it('places a tracker without a position by the zone Home Assistant names', () => {
      expect(whereabouts(entity('person.alex', 'home'), 'zone.home', zones)).toBe('inside')
      // "home" is the smallest zone: it lies within the wider one
      expect(whereabouts(entity('person.alex', 'home'), 'zone.street', zones)).toBe('inside')
      expect(whereabouts(entity('person.alex', 'Office'), 'zone.street', zones)).toBe('outside')
      expect(whereabouts(entity('person.alex', 'not_home'), 'zone.street', zones)).toBe('outside')
    })

    it('cannot place someone without a tracker, nor anyone when the zone is gone', () => {
      expect(whereabouts(entity('person.sam', 'unknown'), 'zone.home', zones)).toBe('unknown')
      expect(whereabouts(undefined, 'zone.home', zones)).toBe('unknown')
      expect(whereabouts(entity('person.alex', 'home'), 'zone.deleted', zones)).toBe('unknown')
    })

    it('arms by itself only when nobody is inside, and by default only when everyone is placed', () => {
      expect(mayArm(['outside', 'outside'], false)).toBeNull()
      expect(mayArm(['outside', 'inside'], true)).toBe('inside')
      expect(mayArm(['outside', 'unknown'], false)).toBe('unknown')
      expect(mayArm(['outside', 'unknown'], true)).toBeNull()
      expect(mayArm(['unknown'], true)).toBe('nobody')
    })
  })
})

describe('arming with something open', () => {
  const e = (state: string, device_class: string) => ({ state, attributes: { device_class } }) as never

  it('names the open doors and windows among the sensors of the alarm, not the detectors', () => {
    const entities = { 'binary_sensor.kitchen': e('on', 'window'), 'binary_sensor.front': e('off', 'door'), 'binary_sensor.hall': e('on', 'motion'), 'binary_sensor.other': e('on', 'door') }
    expect(openForAlarm(['binary_sensor.kitchen', 'binary_sensor.front', 'binary_sensor.hall'], entities)).toEqual(['binary_sensor.kitchen'])
  })
})
