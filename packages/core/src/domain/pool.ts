import type { HassEntity, ServiceCall } from '../ha/types'

/** The boost of a pool pump: a select whose options are "off" and durations. */
export interface PoolBoost {
  /** The option that stops it */
  stop: string
  durations: string[]
  /** The duration running now, null when stopped */
  running: string | null
}

const STOP = /^(off|none|stop|aucun|arr[eê]t|0)$/i

export function poolBoost(entity: HassEntity | undefined): PoolBoost | null {
  const options = entity?.attributes.options as unknown
  if (!entity || !Array.isArray(options)) return null
  const list = options.map(String)
  const stop = list.find((o) => STOP.test(o))
  const durations = list.filter((o) => o !== stop)
  if (stop === undefined || !durations.length) return null
  return { stop, durations, running: durations.includes(entity.state) ? entity.state : null }
}

/** The name of an option: the one of paddock.yaml (any case: YAML 1.1 turns On / Off keys into "on" / "off"), else its own, "8h" spaced. */
export function optionLabel(labels: Record<string, string> | undefined, option: string): string {
  const own = Object.entries(labels ?? {}).find(([key]) => key.toLowerCase() === option.toLowerCase())
  return own ? own[1] : option.replace(/^(\d+)h$/, '$1 h')
}

/** Minutes left according to a sensor (in minutes, or hours when its unit says so); null when there is nothing left to show. */
export function poolRemainingMinutes(entity: HassEntity | undefined): number | null {
  const value = Number(entity?.state)
  const minutes = entity?.attributes.unit_of_measurement === 'h' ? value * 60 : value
  return Number.isFinite(minutes) && minutes >= 1 ? Math.round(minutes) : null
}

/** "42 min", "2 h", "7 h 42". */
export function durationText(minutes: number): string {
  const hours = Math.floor(minutes / 60)
  const rest = minutes % 60
  if (!hours) return `${rest} min`
  return rest ? `${hours} h ${String(rest).padStart(2, '0')}` : `${hours} h`
}
