import { describe, expect, it } from 'vitest'
import { currentRoomText, readingText, robotAlerts, fixChoice, modeChoiceOf, modeOptionOf, robotKinds, robotLevelCall, robotLevels, selectedZone, toggleZone, toRobot, zoneState } from './cleaning'
import type { RobotModesConfig } from '../config/schema'
import type { HassEntity } from '../ha/types'

const grid: RobotModesConfig = {
  kinds: [{ id: 'vac', label: 'Vac' }, { id: 'mop', label: 'Mop' }, { id: 'both', label: 'Both' }],
  levels: [{ id: 'quick', label: 'Quick' }, { id: 'normal', label: 'Normal' }, { id: 'deep', label: 'Deep' }, { id: 'quiet', label: 'Quiet' }],
  options: {
    vac: { quick: 'Quick Vac', normal: 'Auto Vac', deep: 'Deep Clean Vac', quiet: 'Quiet Vac' },
    mop: { quick: 'Quick Mop', normal: 'Auto Mop', deep: 'Deep Clean Mop' },
    both: { quick: 'Quick Vac And Mop', normal: 'Auto Vac And Mop', deep: 'Deep Clean Vac And Mop', quiet: 'Quiet Vac And Mop' },
  },
  default: { kind: 'both', level: 'normal' },
}

describe('robot mode grid', () => {
  it('maps options both ways', () => {
    expect(modeChoiceOf(grid, 'Deep Clean Mop')).toEqual({ kind: 'mop', level: 'deep' })
    expect(modeOptionOf(grid, { kind: 'both', level: 'normal' })).toBe('Auto Vac And Mop')
    expect(modeChoiceOf(grid, 'Turbo')).toBeNull()
  })
  it('falls back to a level that exists', () => {
    expect(fixChoice(grid, { kind: 'mop', level: 'quiet' })).toEqual({ kind: 'mop', level: 'normal' })
    expect(fixChoice(grid, { kind: 'vac', level: 'quiet' })).toEqual({ kind: 'vac', level: 'quiet' })
  })
  it('ignores options the robot does not offer', () => {
    expect(modeOptionOf(grid, { kind: 'vac', level: 'quiet' }, ['Auto Vac'])).toBeNull()
    expect(fixChoice(grid, { kind: 'vac', level: 'quiet' }, ['Auto Vac'])).toEqual({ kind: 'vac', level: 'normal' })
  })
})

describe('robot zones', () => {
  const bedrooms = ['a', 'b', 'c']
  it('tells how much of a zone is selected', () => {
    expect(zoneState(bedrooms, [])).toBe('off')
    expect(zoneState(bedrooms, ['a', 'x'])).toBe('partial')
    expect(zoneState(bedrooms, ['c', 'b', 'a'])).toBe('on')
  })
  it('selects a whole zone, then clears it', () => {
    expect(toggleZone(bedrooms, ['x', 'a'])).toEqual(['x', 'a', 'b', 'c'])
    expect(toggleZone(bedrooms, ['x', 'a', 'b', 'c'])).toEqual(['x'])
  })
  it('finds the zone matching the selection', () => {
    const zones = [{ id: 'z', rooms: bedrooms }]
    expect(selectedZone(zones, ['b', 'c', 'a'])?.id).toBe('z')
    expect(selectedZone(zones, ['a', 'b'])).toBeNull()
  })
})

describe('robot error', () => {
  const robot = { entity: 'vacuum.robot', name: 'Robot', model: 'M' }
  const sensor = (state: string) => ({ entity_id: 'sensor.err', state, attributes: {}, last_changed: '', last_updated: '' }) as HassEntity

  it('"none" is no error', () => {
    expect(toRobot(robot, undefined, undefined, undefined, sensor('none')).error).toBeNull()
  })

  it('a real error code is reported', () => {
    expect(toRobot(robot, undefined, undefined, undefined, sensor('bumper_stuck')).error).toBe('bumper_stuck')
  })
})

describe('generic robot: levels, kinds, grid', () => {
  const vacuum = (attributes: Record<string, unknown>) => ({ entity_id: 'vacuum.robot', state: 'docked', attributes, last_changed: '', last_updated: '' }) as unknown as HassEntity
  const cfg = { entity: 'vacuum.robot', name: 'Robot', model: 'Robot', kinds: 'select.robot_mode', modeLabels: { vac_and_mop: 'Vacuum and mop' } }

  it('levels are the fan speeds the robot reports', () => {
    expect(robotLevels(vacuum({ fan_speed_list: ['quiet', 'balanced', 'turbo'] }))).toEqual(['quiet', 'balanced', 'turbo'])
  })

  it('"off" is not a level: the robot does not clean with it', () => {
    expect(robotLevels(vacuum({ fan_speed_list: ['quiet', 'off', 'max'] }))).toEqual(['quiet', 'max'])
  })

  it('no fan speeds, no levels', () => {
    expect(robotLevels(vacuum({}))).toEqual([])
    expect(robotLevels(undefined)).toEqual([])
  })

  it('sets the level with the vacuum platform service', () => {
    expect(robotLevelCall(cfg, 'turbo')).toEqual({ domain: 'vacuum', service: 'set_fan_speed', target: 'vacuum.robot', data: { fan_speed: 'turbo' } })
  })

  it('kinds come from the selector options, labelled from modeLabels', () => {
    const kinds = vacuum({ options: ['vacuum', 'vac_and_mop'] })
    expect(robotKinds(cfg, kinds)).toEqual([
      { id: 'vacuum', label: 'vacuum' },
      { id: 'vac_and_mop', label: 'Vacuum and mop' },
    ])
  })

  it('no kinds declared, no kinds shown, even if the selector exists', () => {
    expect(robotKinds({ ...cfg, kinds: undefined }, vacuum({ options: ['vacuum'] }))).toEqual([])
  })

  it('an attention sensor is named while it is on, and only then', () => {
    const dust = { entity_id: 'binary_sensor.dust', state: 'on', attributes: { friendly_name: 'Dust bin full' } } as unknown as HassEntity
    const tank = { entity_id: 'binary_sensor.tank', state: 'off', attributes: { friendly_name: 'Tank' } } as unknown as HassEntity
    expect(robotAlerts([dust, tank, undefined])).toEqual(['Dust bin full'])
  })

  it('a reading carries its unit, and nothing when unknown', () => {
    expect(readingText({ entity_id: 'sensor.p', state: '42', attributes: { unit_of_measurement: '%' } } as unknown as HassEntity)).toBe('42 %')
    expect(readingText({ entity_id: 'sensor.p', state: 'unknown', attributes: {} } as unknown as HassEntity)).toBeNull()
  })

  it('the current room is text, and nothing when the sensor says unknown', () => {
    expect(currentRoomText({ entity_id: 'sensor.room', state: 'Kitchen' } as HassEntity)).toBe('Kitchen')
    expect(currentRoomText({ entity_id: 'sensor.room', state: 'unknown' } as HassEntity)).toBeNull()
    expect(currentRoomText(undefined)).toBeNull()
  })
})
