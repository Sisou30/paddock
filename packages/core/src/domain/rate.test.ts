import { describe, expect, it } from 'vitest'
import { buildAlerts } from './alerts'
import { rateAlerts, rateColour, rateDays } from './rate'
import type { RateConfig } from '../config/schema'
import type { HassEntities, HassEntity } from '../ha/types'

const entity = (entity_id: string, state: string) => ({ entity_id, state, attributes: {}, last_changed: '', last_updated: '' }) as HassEntity
const entities = (...list: HassEntity[]): HassEntities => Object.fromEntries(list.map((e) => [e.entity_id, e]))

const rate: RateConfig = {
  name: 'Day rate',
  today: 'sensor.rate_today',
  tomorrow: 'sensor.rate_tomorrow',
  colours: [
    { state: 'Blue', name: 'Blue day', tone: 'blue', left: 'sensor.blue_left' },
    { state: 'White', name: 'White day', tone: 'white', alert: 'eve' },
    { state: 'Red', name: 'Red day', tone: 'red', alert: 'both', left: 'sensor.red_left' },
  ],
}

describe('rate of the day', () => {
  it('finds the colour of a state, whatever its case', () => {
    expect(rateColour(rate, 'red')?.name).toBe('Red day')
    expect(rateColour(rate, ' WHITE ')?.name).toBe('White day')
  })

  it('does not know a state no colour has, nor an unavailable sensor', () => {
    expect(rateColour(rate, 'unknown')).toBeNull()
    expect(rateDays(entities(entity('sensor.rate_today', 'unavailable')), rate).today).toBeNull()
  })

  it('gives today, tomorrow and the days left', () => {
    const days = rateDays(
      entities(entity('sensor.rate_today', 'White'), entity('sensor.rate_tomorrow', 'not yet'), entity('sensor.blue_left', '140'), entity('sensor.red_left', '18')),
      rate,
    )
    expect(days.today?.name).toBe('White day')
    expect(days.tomorrow).toBeNull()
    expect(days.left.map((l) => [l.colour.state, l.days])).toEqual([
      ['Blue', 140],
      ['Red', 18],
    ])
  })

  it('alerts on the day or the day before, as each colour asks', () => {
    const red = rate.colours[2]
    const white = rate.colours[1]
    expect(rateAlerts({ today: red, tomorrow: white })).toEqual([
      { day: 'today', colour: red },
      { day: 'tomorrow', colour: white },
    ])
    expect(rateAlerts({ today: white, tomorrow: rate.colours[0] })).toEqual([])
  })

  it('puts the rate alerts with the urgent ones on the Home page', () => {
    const base = { entities: {}, config: { batteries: [], batteryLow: 20 }, offline: ['Lamp'], gateOpenMinutes: null, gateAlertAfter: 10 }
    const alerts = buildAlerts({ ...base, rate: rateAlerts({ today: null, tomorrow: rate.colours[2] }) })
    expect(alerts[0]).toEqual({ kind: 'rate', day: 'tomorrow', name: 'Red day', tone: 'red' })
    expect(alerts[1]).toEqual({ kind: 'offline', name: 'Lamp' })
  })
})
