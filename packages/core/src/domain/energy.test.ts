import { describe, expect, it } from 'vitest'
import { batteryFlow, batteryFlowFromState, batteryLevel, chartPaths, lastDay, livePower, sourceBands, type EnergyDay } from './energy'

describe('energy', () => {
  it('reads the direction the battery sensor gives, and nothing from a sensor that has no answer', () => {
    expect(batteryFlowFromState('charging')).toBe('charging')
    expect(batteryFlowFromState('discharging')).toBe('discharging')
    expect(batteryFlowFromState('idle')).toBe('idle')
    expect(batteryFlowFromState('standby')).toBe('idle')
    expect(batteryFlowFromState('unavailable')).toBeUndefined()
    expect(batteryFlowFromState(undefined)).toBeUndefined()
  })

  it('tells a battery that fills from one that empties, and ignores a change too small to be a flow', () => {
    expect(batteryFlow(undefined, 4)).toBe('idle')
    expect(batteryFlow(4, 4.5)).toBe('charging')
    expect(batteryFlow(4.5, 4)).toBe('discharging')
    expect(batteryFlow(4, 4.01)).toBe('idle')
  })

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

describe('consumers on the chart', () => {
  const slots = (values: Record<number, number>) => Array.from({ length: 48 }, (_, i) => values[i] ?? 0)
  const day: EnergyDay = {
    solar: slots({}),
    grid: slots({}),
    consumption: slots({ 24: 2 }),
    autonomy: null,
    selfConsumption: null,
    consumers: { 'sensor.heat_pump': slots({ 24: 1 }), 'sensor.boiler': slots({ 24: 0.25 }) },
  }
  const noon = new Date(2026, 4, 16, 12, 40)

  it('draws one line per consumer, with its kW at each half hour', () => {
    const chart = chartPaths(day, noon, 470, 200)
    expect(chart.consumers.map((c) => c.entity)).toEqual(['sensor.heat_pump', 'sensor.boiler'])
    expect(chart.consumers[0].kw[24]).toBe(2)
    expect(chart.consumers[1].kw[24]).toBe(0.5)
    expect(chart.consumers[0].path.startsWith('M0.0 200.0')).toBe(true)
  })

  it('has no consumer line without consumers in the settings', () => {
    expect(chartPaths({ ...day, consumers: undefined }, noon, 470, 200).consumers).toEqual([])
  })

  it('takes the scale from the lines that are drawn', () => {
    expect(chartPaths(day, noon, 470, 200).maxKw).toBe(4)
    expect(chartPaths(day, noon, 470, 200, new Set(['consumption'])).maxKw).toBe(2)
    expect(chartPaths(day, noon, 470, 200, new Set(['consumption', 'sensor.heat_pump'])).maxKw).toBe(1)
  })
})

describe('live grid power', () => {
  it('shows watts as kW and volt-amperes as kVA', () => {
    expect(livePower(1840, 'W')).toEqual({ value: 1.84, unit: 'kW' })
    expect(livePower(2827, 'VA')).toEqual({ value: 2.827, unit: 'kVA' })
    expect(livePower(0.9, 'kW')).toEqual({ value: 0.9, unit: 'kW' })
  })

  it('has nothing to show without a reading', () => {
    expect(livePower(null, 'W')).toBeNull()
  })
})

describe('gas', () => {
  it('shows the newest day with gas used, since the meter reports late', () => {
    const points = [
      { start: Date.parse('2026-11-24T00:00:00'), change: 31.2 },
      { start: Date.parse('2026-11-25T00:00:00'), change: 28.4 },
      { start: Date.parse('2026-11-26T00:00:00'), change: 0 },
      { start: Date.parse('2026-11-27T00:00:00'), change: null },
    ]
    expect(lastDay(points)).toEqual({ kwh: 28.4, start: Date.parse('2026-11-25T00:00:00') })
  })

  it('knows nothing without data', () => {
    expect(lastDay(undefined)).toBeNull()
    expect(lastDay([{ start: '2026-11-25T00:00:00Z', change: 0 }])).toBeNull()
  })
})

describe('sources on the chart', () => {
  const slots = (values: Record<number, number>) => Array.from({ length: 48 }, (_, i) => values[i] ?? 0)
  const day: EnergyDay = {
    solar: slots({ 1: 1 }),
    grid: slots({ 1: 0.25 }),
    consumption: slots({ 1: 1 }),
    autonomy: null,
    selfConsumption: null,
    green: slots({ 1: 0.5 }),
    discharge: slots({ 1: 0.25 }),
    charge: slots({ 1: 0.5 }),
  }
  const noon = new Date(2026, 4, 16, 0, 40)

  it('stacks the sun, the battery and the grid up to the consumption, and the charge above the sun', () => {
    const bands = sourceBands(day, noon, 47, 100, 2)
    expect(bands.map((b) => [b.id, b.kwh])).toEqual([['toBattery', 0.5], ['sun', 0.5], ['fromBattery', 0.25], ['grid', 0.25]])
    const tops = Object.fromEntries(bands.map((b) => [b.id, b.path.split(' L')[1]]))
    expect(tops).toEqual({ toBattery: '1.0 0.0', sun: '1.0 50.0', fromBattery: '1.0 25.0', grid: '1.0 0.0' })
  })

  it('leaves out what the home has no sensor for', () => {
    const bands = sourceBands({ ...day, discharge: undefined, charge: undefined }, noon, 47, 100, 2)
    expect(bands.map((b) => b.id)).toEqual(['sun', 'grid'])
    expect(sourceBands(null, noon, 47, 100, 2)).toEqual([])
  })
})
