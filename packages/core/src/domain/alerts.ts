import type { AlertsConfig } from '../config/schema'
import type { RateColourConfig } from '../config/schema'
import { numericState, type HassEntities } from '../ha/types'

export type Alert =
  | { kind: 'gate-open'; name: string; minutes: number }
  | { kind: 'offline'; name: string }
  | { kind: 'fault'; name: string; code: string }
  | { kind: 'battery'; name: string; percent: number }
  | { kind: 'vigilance'; level: string; risks: string[] }
  | { kind: 'rain'; minutes: number; text: string }
  | { kind: 'person'; camera: string }
  | { kind: 'doorbell' }
  /** Doors and windows left open with nobody home. */
  | { kind: 'openings'; names: string[] }
  /** A colour of the rate of the day that asked for an alert (`energy.rate`). */
  | { kind: 'rate'; day: 'today' | 'tomorrow'; name: string; tone: RateColourConfig['tone'] }

export interface AlertInputs {
  entities: HassEntities
  config: AlertsConfig
  /** Names of offline lights / covers / gates. */
  offline: string[]
  /** Each gate: minutes open (null when closed) and the minutes after which it alerts. */
  gates?: { name: string; openMinutes: number | null; alertAfter: number }[]
  /** Someone rang in the last 2 minutes */
  ringing?: boolean
  /** Names of the doors and windows open while nobody is home (see `openingsStatus`). */
  openings?: string[]
  /** Rate-of-day colours that ask for an alert (see `rateAlerts`) */
  rate?: { day: 'today' | 'tomorrow'; colour: RateColourConfig }[]
  /** What heats the house reports a fault. */
  fault?: { name: string; code: string } | null
}

/** Everything worth a glance, most urgent first. */
export function buildAlerts({ entities, config, offline, gates, ringing, rate, fault, openings }: AlertInputs): Alert[] {
  const urgent: Alert[] = ringing ? [{ kind: 'doorbell' }] : []
  const rest: Alert[] = []

  for (const cam of config.people ?? []) if (entities[cam.sensor]?.state === 'on') urgent.push({ kind: 'person', camera: cam.name })

  if (openings?.length) urgent.push({ kind: 'openings', names: openings })

  const vig = config.vigilance ? entities[config.vigilance] : undefined
  if (vig && ['Jaune', 'Orange', 'Rouge'].includes(vig.state)) {
    const risks = Object.entries(vig.attributes)
      .filter(([k, v]) => v === vig.state && !['attribution', 'friendly_name', 'icon'].includes(k))
      .map(([k]) => k.replace(/-/g, ' ').toLowerCase())
    urgent.push({ kind: 'vigilance', level: vig.state.toLowerCase(), risks })
  }

  if (fault) urgent.push({ kind: 'fault', ...fault })

  for (const r of rate ?? []) urgent.push({ kind: 'rate', day: r.day, name: r.colour.name, tone: r.colour.tone })

  for (const name of offline) rest.push({ kind: 'offline', name })

  for (const id of config.batteries) {
    const v = numericState(entities[id])
    if (v !== null && v < config.batteryLow) {
      const name = String(entities[id]?.attributes.friendly_name ?? id).replace(/\s*Batterie$/i, '')
      rest.push({ kind: 'battery', name, percent: Math.round(v) })
    }
  }

  const rain = config.nextRain ? entities[config.nextRain]?.attributes['1_hour_forecast'] : undefined
  if (rain) {
    const wet = Object.entries(rain as Record<string, string>)
      .map(([k, v]) => [parseInt(k), v] as const)
      .sort((a, b) => a[0] - b[0])
      .find(([, v]) => !/sec/i.test(v))
    if (wet) rest.push({ kind: 'rain', minutes: wet[0], text: wet[1] })
  }

  const gate: Alert[] = (gates ?? []).flatMap((g): Alert[] =>
    g.openMinutes !== null && g.openMinutes >= g.alertAfter ? [{ kind: 'gate-open', name: g.name, minutes: g.openMinutes }] : [],
  )
  return [...gate, ...urgent, ...rest]
}
