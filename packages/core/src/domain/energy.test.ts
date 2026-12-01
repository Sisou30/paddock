import { describe, expect, it } from 'vitest'
import { batteryLevel, chartPaths, type EnergyDay } from './energy'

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

  it('gives the points of the chart one by one, up to the current half hour', () => {
    const slots = (values: Record<number, number>) => Array.from({ length: 48 }, (_, i) => values[i] ?? 0)
    const day: EnergyDay = { solar: slots({ 24: 1 }), grid: slots({}), consumption: slots({ 24: 0.5, 25: 0.25 }), autonomy: null, selfConsumption: null }
    const chart = chartPaths(day, new Date(2026, 4, 16, 12, 40), 470, 200)
    // 12:40 is in the half hour that starts at 12:30: nothing is drawn after it
    expect(chart.points).toHaveLength(26)
    expect(chart.maxKw).toBe(2)
    expect(chart.points[24]).toEqual({ x: 240, minutes: 720, production: 2, consumption: 1, yProduction: 0, yConsumption: 100 })
    expect(chart.points[25]).toMatchObject({ x: 250, minutes: 750, production: 0, consumption: 0.5, yConsumption: 150 })
    // the points are those of the lines
    expect(chart.production).toContain('L240.0 0.0')
    expect(chart.consumption.endsWith('L250.0 150.0')).toBe(true)
  })
})
