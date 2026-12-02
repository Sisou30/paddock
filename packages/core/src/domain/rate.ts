import type { RateColourConfig, RateConfig } from '../config/schema'
import { isAvailable, numericState, type HassEntities } from '../ha/types'

export interface RateDays {
  /** Today's colour; null when the sensor is unavailable or reports a state no colour has. */
  today: RateColourConfig | null
  /** Tomorrow's; null until it is published (or without a `tomorrow` sensor). */
  tomorrow: RateColourConfig | null
  /** Days of each colour left in the season, for the colours that have a `left` sensor. */
  left: { colour: RateColourConfig; days: number }[]
}

/** The colour whose state the sensor reports (case and spaces do not matter). */
export function rateColour(cfg: RateConfig, state: string | undefined): RateColourConfig | null {
  const wanted = state?.trim().toLowerCase()
  if (!wanted) return null
  return cfg.colours.find((c) => c.state.trim().toLowerCase() === wanted) ?? null
}

export function rateDays(entities: HassEntities, cfg: RateConfig): RateDays {
  const state = (id: string | undefined) => {
    const e = id ? entities[id] : undefined
    return isAvailable(e) ? e.state : undefined
  }
  const left: RateDays['left'] = []
  for (const colour of cfg.colours) {
    const n = numericState(colour.left ? entities[colour.left] : undefined)
    if (n !== null) left.push({ colour, days: Math.round(n) })
  }
  return { today: rateColour(cfg, state(cfg.today)), tomorrow: rateColour(cfg, state(cfg.tomorrow)), left }
}

/** Alerts asked for by the colours: on the day (`day`), the day before (`eve`), or both. */
export function rateAlerts(days: Pick<RateDays, 'today' | 'tomorrow'>): { day: 'today' | 'tomorrow'; colour: RateColourConfig }[] {
  const out: { day: 'today' | 'tomorrow'; colour: RateColourConfig }[] = []
  if (days.today && (days.today.alert === 'day' || days.today.alert === 'both')) out.push({ day: 'today', colour: days.today })
  if (days.tomorrow && (days.tomorrow.alert === 'eve' || days.tomorrow.alert === 'both')) out.push({ day: 'tomorrow', colour: days.tomorrow })
  return out
}
