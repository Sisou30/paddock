import type { EnergyConfig } from '../config/schema'

/** Point of recorder/statistics_during_period (type "change", 5-minute period). */
export interface StatPoint {
  start: number | string
  change?: number | null
}

export interface EnergyDay {
  /** kWh per half hour, 48 slots from midnight */
  solar: number[]
  grid: number[]
  consumption: number[]
  /** Share of consumption covered by solar + battery today (%), null when not enough data */
  autonomy: number | null
  /** Share of production used at home today (%) */
  selfConsumption: number | null
  /** kWh per half hour of each consumer of `energy.consumers`, by entity */
  consumers?: Record<string, number[]>
  /** kWh per half hour, only for the sensors paddock.yaml names: solar used on the spot, out of and into the battery */
  green?: number[]
  discharge?: number[]
  charge?: number[]
}

/** A battery without capacity (a virtual one) still shows a level: against this many kWh, unless paddock.yaml says otherwise. */
export const DEFAULT_BATTERY_SCALE_KWH = 100

/** How full the battery card is drawn, 0–100: against the real capacity, else against the scale. */
export function batteryLevel(kwh: number, cfg: Pick<EnergyConfig, 'batteryCapacityKwh' | 'batteryScaleKwh'>): number {
  const full = cfg.batteryCapacityKwh || cfg.batteryScaleKwh || DEFAULT_BATTERY_SCALE_KWH
  return Math.max(0, Math.min(100, (kwh / full) * 100))
}

/** Which way the battery is moving: filling up, emptying, or not moving enough to tell. */
export type BatteryFlow = 'charging' | 'discharging' | 'idle'

/**
 * The direction a battery sensor reports in its state: "charging", "discharging", or "idle" for every other word
 * that means it is neither (idle, standby, full, off…). An empty or unknown state gives undefined: no answer.
 */
export function batteryFlowFromState(state: string | undefined): BatteryFlow | undefined {
  if (state === undefined || state === 'unknown' || state === 'unavailable' || state === '') return undefined
  if (state === 'charging') return 'charging'
  if (state === 'discharging') return 'discharging'
  return 'idle'
}

/**
 * The direction of the battery from two readings of its level (kWh): a change smaller than `tolerance`
 * is noise, not a flow. Without an earlier reading there is no direction yet.
 */
export function batteryFlow(previous: number | undefined, current: number, tolerance = 0.02): BatteryFlow {
  if (previous === undefined) return 'idle'
  const change = current - previous
  if (change > tolerance) return 'charging'
  if (change < -tolerance) return 'discharging'
  return 'idle'
}

export const SLOTS = 48
const SLOT_MS = 1800e3

const startOf = (p: StatPoint) => (typeof p.start === 'number' ? p.start : Date.parse(p.start))
const total = (a: number[]) => a.reduce((s, v) => s + v, 0)

/** Sums 5-minute statistics into half hours, and computes today's rates. */
export function energyDay(stats: Record<string, StatPoint[]>, cfg: EnergyConfig, dayStart: Date): EnergyDay {
  const slots = (id?: string) => {
    const out = new Array(SLOTS).fill(0)
    for (const p of (id && stats[id]) || []) {
      const i = Math.floor((startOf(p) - dayStart.getTime()) / SLOT_MS)
      if (i >= 0 && i < SLOTS && p.change != null) out[i] += Math.max(0, p.change)
    }
    return out
  }
  const solar = slots(cfg.solar)
  const grid = slots(cfg.grid)
  const green = slots(cfg.green)
  const discharge = slots(cfg.discharge)
  const charge = slots(cfg.charge)
  const used = total(green) + total(discharge) + total(grid)
  return {
    solar,
    grid,
    consumption: grid.map((g, i) => g + green[i] + discharge[i]),
    autonomy: used > 0.05 ? ((total(green) + total(discharge)) / used) * 100 : null,
    selfConsumption: total(solar) > 0.05 ? Math.min(100, ((total(green) + total(charge)) / total(solar)) * 100) : null,
    consumers: Object.fromEntries((cfg.consumers ?? []).map((c) => [c.entity, slots(c.entity)])),
    green: cfg.green ? green : undefined,
    discharge: cfg.discharge ? discharge : undefined,
    charge: cfg.charge ? charge : undefined,
  }
}

export const sumKwh = total

/** Index of the current half hour (at least 1, so "now" has a previous slot). */
export function currentSlot(now: Date): number {
  return Math.max(1, Math.min(SLOTS - 1, Math.floor((now.getHours() * 60 + now.getMinutes()) / 30)))
}

/** One half hour of the day chart: where its two points are drawn, and what they are worth. */
export interface ChartPoint {
  x: number
  /** Minutes since midnight at which the half hour starts */
  minutes: number
  /** kW, averaged over the half hour */
  production: number
  consumption: number
  yProduction: number
  yConsumption: number
}

/** SVG paths of the day chart (kW = kWh per half hour × 2), and its points one by one, to read a value under a finger. */
export const CHART_PRODUCTION = 'production'
export const CHART_CONSUMPTION = 'consumption'

/**
 * `hidden`: the lines the person turned off, by id (`production`, `consumption`, or the entity of a consumer).
 * The scale follows the lines that are drawn, so a small consumer is readable once the big ones are off.
 */
export function chartPaths(day: EnergyDay | null, now: Date, width: number, height: number, hidden: ReadonlySet<string> = new Set()) {
  const production = (day?.solar ?? new Array(SLOTS).fill(0)).map((v) => v * 2)
  const consumption = (day?.consumption ?? new Array(SLOTS).fill(0)).map((v) => v * 2)
  const details = Object.entries(day?.consumers ?? {}).map(([entity, kwh]) => ({ entity, kw: kwh.map((v) => v * 2) }))
  const n = currentSlot(now)
  const drawn = [
    ...(hidden.has(CHART_PRODUCTION) ? [] : production.slice(0, n + 1)),
    ...(hidden.has(CHART_CONSUMPTION) ? [] : consumption.slice(0, n + 1)),
    ...details.filter((d) => !hidden.has(d.entity)).flatMap((d) => d.kw.slice(0, n + 1)),
  ]
  const maxKw = Math.max(1, Math.ceil(Math.max(0, ...drawn)))
  const x = (i: number) => ((i / (SLOTS - 1)) * width).toFixed(1)
  const y = (v: number) => (height - (v / maxKw) * height).toFixed(1)
  let prod = ''
  let cons = ''
  const points: ChartPoint[] = []
  for (let i = 0; i <= n; i++) {
    prod += `${i ? ' L' : 'M'}${x(i)} ${y(production[i])}`
    cons += `${i ? ' L' : 'M'}${x(i)} ${y(consumption[i])}`
    points.push({ x: +x(i), minutes: i * 30, production: production[i], consumption: consumption[i], yProduction: +y(production[i]), yConsumption: +y(consumption[i]) })
  }
  const consumers = details.map((d) => {
    let path = ''
    for (let i = 0; i <= n; i++) path += `${i ? ' L' : 'M'}${x(i)} ${y(d.kw[i])}`
    return { entity: d.entity, path, kw: d.kw.slice(0, n + 1), y: d.kw.slice(0, n + 1).map((v) => +y(v)) }
  })
  return {
    points,
    consumers,
    production: prod,
    area: `${prod} L${x(n)} ${height} L0 ${height} Z`,
    consumption: cons,
    now: `M${x(n)} 0 V${height}`,
    maxKw,
    solarNow: production[n - 1] || 0,
    gridNow: day ? (day.grid[n - 1] || 0) * 2 : 0,
  }
}

export type SourceId = 'sun' | 'fromBattery' | 'grid' | 'toBattery'

/** One coloured area of the day chart, and what it adds up to today. */
export interface SourceBand {
  id: SourceId
  path: string
  kwh: number
}

/**
 * Where the consumption comes from, stacked under its line (direct sun, then battery, then grid), and what goes into
 * the battery, above the direct sun. Same box and scale as `chartPaths`. A source the home has no sensor for is left out.
 */
export function sourceBands(day: EnergyDay | null, now: Date, width: number, height: number, maxKw: number): SourceBand[] {
  if (!day) return []
  const n = currentSlot(now)
  const zero = new Array<number>(SLOTS).fill(0)
  const sun = day.green ?? zero
  const out = day.discharge ?? zero
  const add = (a: number[], b: number[]) => a.map((v, i) => v + b[i])
  const point = (i: number, kwh: number) => `${((i / (SLOTS - 1)) * width).toFixed(1)} ${(height - ((kwh * 2) / maxKw) * height).toFixed(1)}`
  const area = (low: number[], high: number[]) => {
    const up = high.slice(0, n + 1).map((v, i) => `${i ? 'L' : 'M'}${point(i, v)}`)
    const down = low.slice(0, n + 1).map((v, i) => `L${point(i, v)}`).reverse()
    return `${up.join(' ')} ${down.join(' ')} Z`
  }
  const band = (id: SourceId, part: number[], low: number[]): SourceBand => ({ id, path: area(low, add(low, part)), kwh: total(part) })
  return [
    ...(day.charge ? [band('toBattery', day.charge, sun)] : []),
    ...(day.green ? [band('sun', sun, zero)] : []),
    ...(day.discharge ? [band('fromBattery', out, sun)] : []),
    ...(total(day.grid) > 0 ? [band('grid', day.grid, add(sun, out))] : []),
  ]
}

/**
 * Live grid power for the grid card, in kW (or kVA for a meter that reports apparent power in VA).
 * null without a reading.
 */
export function livePower(value: number | null, unit: string | undefined): { value: number; unit: string } | null {
  if (value === null) return null
  if (unit === 'W') return { value: value / 1000, unit: 'kW' }
  if (unit === 'VA') return { value: value / 1000, unit: 'kVA' }
  if (unit === 'kVA') return { value, unit: 'kVA' }
  return { value, unit: 'kW' }
}

/**
 * The last day with gas used, from daily statistics ("change", one point per day). A gas meter often reports
 * a day or two late, so "today" would read 0: the newest day with something used is shown, with its date.
 */
export function lastDay(points: StatPoint[] | undefined): { kwh: number; start: number } | null {
  const days = (points ?? []).filter((p) => p.change != null && p.change > 0).sort((a, b) => startOf(b) - startOf(a))
  return days.length ? { kwh: days[0].change!, start: startOf(days[0]) } : null
}
