import { describe, expect, it } from 'vitest'
import { batteryLevel } from './energy'

describe('energy', () => {
  it('draws the battery against its capacity when it has one', () => {
    expect(batteryLevel(5, { batteryCapacityKwh: 10 })).toBe(50)
    expect(batteryLevel(14, { batteryCapacityKwh: 10 })).toBe(100)
  })

  it('draws a battery without capacity against 100 kWh, or the scale of paddock.yaml', () => {
    expect(batteryLevel(25, {})).toBe(25)
    expect(batteryLevel(25, { batteryScaleKwh: 50 })).toBe(50)
    expect(batteryLevel(-3, {})).toBe(0)
  })
})
