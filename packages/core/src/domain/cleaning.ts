import type { RobotConfig, RobotModesConfig } from '../config/schema'
import { numericState, type HassEntity, type ServiceCall } from '../ha/types'

export interface Robot {
  state: string
  battery: number | null
  /** Current cleaning mode (select entity), and the available ones */
  mode: string | null
  modes: string[]
  /** Error code reported by the robot, null when none */
  error: string | null
  canPause: boolean
}

const SUPPORT_PAUSE = 4

export function toRobot(cfg: RobotConfig, e?: HassEntity, battery?: HassEntity, mode?: HassEntity, error?: HassEntity): Robot {
  // The Roborock error sensor says "none" when all is well.
  const errorCode = error && !['none', 'no_error', 'unknown', 'unavailable', ''].includes(error.state) ? error.state : null
  return {
    state: e?.state ?? 'unavailable',
    battery: e?.attributes.battery_level ?? numericState(battery),
    mode: mode && mode.state !== 'unavailable' ? mode.state : null,
    modes: mode?.attributes.options ?? [],
    error: errorCode,
    canPause: !e || ((e.attributes.supported_features ?? 0) & SUPPORT_PAUSE) !== 0,
  }
}

/** Docked but not full: charging. */
export const isCharging = (r: Robot) => r.state === 'docked' && r.battery !== null && r.battery < 100

export function robotStartCall(cfg: RobotConfig, rooms: string[]): ServiceCall {
  if (rooms.length && cfg.rooms) {
    const order = cfg.rooms.map((r) => r.area).filter((a) => rooms.includes(a))
    return { domain: 'vacuum', service: 'clean_area', target: cfg.entity, data: { cleaning_area_id: order } }
  }
  return { domain: 'vacuum', service: 'start', target: cfg.entity }
}

export const robotPauseCall = (cfg: RobotConfig, r: Robot): ServiceCall => ({ domain: 'vacuum', service: r.canPause ? 'pause' : 'stop', target: cfg.entity })
export const robotDockCall = (cfg: RobotConfig): ServiceCall => ({ domain: 'vacuum', service: 'return_to_base', target: cfg.entity })

/** Cycles through the cleaning modes. */
export function robotModeCall(cfg: RobotConfig, r: Robot): ServiceCall | null {
  if (!cfg.mode || !r.modes.length) return null
  const next = r.modes[(r.modes.indexOf(r.mode ?? '') + 1) % r.modes.length]
  return { domain: 'select', service: 'select_option', target: cfg.mode, data: { option: next } }
}

/* ---------- Mode grid: what × intensity ---------- */

export interface ModeChoice {
  kind: string
  level: string
}

/** Select option → choice, null when the option is not in the grid. */
export function modeChoiceOf(grid: RobotModesConfig, option: string | null): ModeChoice | null {
  if (!option) return null
  for (const [kind, levels] of Object.entries(grid.options)) {
    for (const [level, value] of Object.entries(levels)) if (value === option) return { kind, level }
  }
  return null
}

/** Choice → select option, null when this pair does not exist (or the robot does not offer it). */
export function modeOptionOf(grid: RobotModesConfig, choice: ModeChoice, offered: string[] = []): string | null {
  const option = grid.options[choice.kind]?.[choice.level] ?? null
  return option && (!offered.length || offered.includes(option)) ? option : null
}

/** Keeps the choice valid: when the level does not exist for this kind, takes the default level, then the first one. */
export function fixChoice(grid: RobotModesConfig, choice: ModeChoice, offered: string[] = []): ModeChoice {
  if (modeOptionOf(grid, choice, offered)) return choice
  const levels = [grid.default?.level, ...grid.levels.map((l) => l.id)].filter((l): l is string => !!l)
  const level = levels.find((l) => modeOptionOf(grid, { kind: choice.kind, level: l }, offered))
  return level ? { kind: choice.kind, level } : choice
}

export const robotSetModeCall = (select: string, option: string): ServiceCall => ({ domain: 'select', service: 'select_option', target: select, data: { option } })

/** How much of a zone is selected. */
export function zoneState(rooms: string[], selected: string[]): 'off' | 'partial' | 'on' {
  const n = rooms.filter((r) => selected.includes(r)).length
  return n === 0 ? 'off' : n === rooms.length ? 'on' : 'partial'
}

/** Tapping a zone: selects all its rooms, or clears them when they are all selected already. */
export function toggleZone(rooms: string[], selected: string[]): string[] {
  return zoneState(rooms, selected) === 'on' ? selected.filter((r) => !rooms.includes(r)) : [...selected, ...rooms.filter((r) => !selected.includes(r))]
}

/** The zone whose rooms are exactly the selection, if any. */
export function selectedZone<Z extends { rooms: string[] }>(zones: Z[], selected: string[]): Z | null {
  return zones.find((z) => z.rooms.length === selected.length && z.rooms.every((r) => selected.includes(r))) ?? null
}

/* ---------- Generic: any robot the vacuum platform describes ---------- */

/** The levels of suction the robot offers: its `fan_speed_list`, [] when it reports none. */
export function robotLevels(e?: HassEntity): string[] {
  const list = e?.attributes.fan_speed_list
  // "off" is no suction at all, not a cleaning level.
  return Array.isArray(list) ? list.filter((x): x is string => typeof x === 'string' && x !== 'off') : []
}

/** Sets the suction level (the vacuum platform's own service). */
export const robotLevelCall = (cfg: RobotConfig, level: string): ServiceCall => ({ domain: 'vacuum', service: 'set_fan_speed', target: cfg.entity, data: { fan_speed: level } })

/** The kinds of cleaning the robot's selector offers, labelled from `modeLabels` (the id when unlabelled). */
export function robotKinds(cfg: RobotConfig, kinds?: HassEntity): { id: string; label: string }[] {
  if (!cfg.kinds || !kinds || kinds.state === 'unavailable') return []
  const options: unknown[] = Array.isArray(kinds.attributes.options) ? kinds.attributes.options : []
  return options.filter((o): o is string => typeof o === 'string').map((id) => ({ id, label: cfg.modeLabels?.[id] ?? id }))
}

/** Chooses a kind on the robot's selector. */
export const robotKindCall = (kindsEntity: string, option: string): ServiceCall => ({ domain: 'select', service: 'select_option', target: kindsEntity, data: { option } })

/** The names of the attention sensors that are on (dust bin full, tank missing…). */
export function robotAlerts(sensors: (HassEntity | undefined)[]): string[] {
  return sensors.filter((e): e is HassEntity => !!e && e.state === 'on').map((e) => String(e.attributes.friendly_name ?? e.entity_id))
}

/** A reading with its unit, as the sensor gives it (e.g. "42 %", "76.4 m²"); null when there is none. */
export function readingText(e?: HassEntity): string | null {
  if (!e || ['unknown', 'unavailable', ''].includes(e.state)) return null
  const unit = e.attributes.unit_of_measurement
  return unit ? `${e.state} ${unit}` : e.state
}

/** The room the robot is in, as text; null when the sensor says nothing useful. */
export function currentRoomText(e?: HassEntity): string | null {
  if (!e || ['unknown', 'unavailable', '', 'none'].includes(e.state)) return null
  return e.state
}
