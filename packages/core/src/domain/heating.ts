import type { HeatingActionConfig, HeatingZoneConfig } from '../config/schema'
import { isAvailable, numericState, type HassEntity, type ServiceCall } from '../ha/types'
import { isHeating, toThermostat } from './climate'

/** One room of the Heating page. */
export interface HeatingZone {
  available: boolean
  /** Room temperature: the configured sensor first (a heater's own probe is often wrong), else the thermostat's. */
  current: number | null
  humidity: number | null
  /** Setpoint shown: the configured setpoint sensor, else the thermostat's; null when there is none. */
  target: number | null
  /** The thermostat is off (or there is no thermostat). */
  off: boolean
  heating: boolean
  /** The wall may act on the thermostat: one is set, and the configuration does not keep it read-only. */
  controllable: boolean
  /** − / + are offered: controllable, and the thermostat reports a numeric setpoint. */
  adjustable: boolean
  /**
   * The power button: controllable, and the thermostat has an "off" mode (some only have auto / heat).
   * It does not need a setpoint: some report none while off, others are driven by presets only.
   */
  switchable: boolean
  step: number
  min: number
  max: number
  /** hvac mode now (heat, cool, off…), '' without a thermostat */
  mode: string
  /** Modes offered in the panel: the thermostat's, kept to the configured ones */
  modes: string[]
  fanMode: string | null
  /** Fan speeds offered in the panel, in the configured order */
  fanModes: string[]
  preset: string | null
  /** Presets offered in the panel, as the thermostat announces them (eco, boost…) */
  presets: string[]
}

/** What the setpoint of a zone may be moved to: the thermostat's limits and step. */
const SETPOINT = { min: 5, max: 30, step: 0.5 }

export function toZone(
  cfg: HeatingZoneConfig,
  entities: { climate?: HassEntity; temperature?: HassEntity; humidity?: HassEntity; setpoint?: HassEntity },
): HeatingZone {
  const { climate, temperature, humidity, setpoint } = entities
  const a = climate?.attributes ?? {}
  const own = climate ? toThermostat(climate) : null
  const current = numericState(temperature) ?? own?.current ?? null
  const off = !climate || climate.state === 'off'
  const target = numericState(setpoint) ?? (climate && typeof a.temperature === 'number' ? a.temperature : null)
  const controllable = !!cfg.entity && !cfg.readOnly && !cfg.setpoint
  const adjustable = controllable && typeof a.temperature === 'number'
  // with the room's own temperature: hvac_action when the thermostat reports it, else below the setpoint in heat mode
  const heating =
    !!own && isAvailable(climate) && !off && (own.action ? own.action === 'heating' : climate!.state === 'heat' && isHeating({ ...own, current, target: target ?? own.target }))
  const ownModes: string[] = Array.isArray(a.hvac_modes) ? a.hvac_modes.filter((m: unknown): m is string => typeof m === 'string') : []
  const ownFans: string[] = Array.isArray(a.fan_modes) ? a.fan_modes.filter((m: unknown): m is string => typeof m === 'string') : []
  return {
    available: cfg.entity ? isAvailable(climate) : isAvailable(temperature),
    current,
    humidity: numericState(humidity),
    target,
    off,
    heating,
    controllable,
    adjustable,
    switchable: controllable && Array.isArray(a.hvac_modes) && a.hvac_modes.includes('off'),
    step: typeof a.target_temp_step === 'number' && a.target_temp_step > 0 ? a.target_temp_step : SETPOINT.step,
    min: typeof a.min_temp === 'number' ? a.min_temp : SETPOINT.min,
    max: typeof a.max_temp === 'number' ? a.max_temp : SETPOINT.max,
    mode: climate && isAvailable(climate) ? climate.state : '',
    modes: cfg.modes ? ownModes.filter((m) => cfg.modes!.includes(m)) : ownModes,
    fanMode: typeof a.fan_mode === 'string' ? a.fan_mode : null,
    fanModes: cfg.fanModes ? Object.keys(cfg.fanModes).filter((m) => ownFans.includes(m)) : ownFans,
    preset: own?.preset ?? null,
    presets: own?.presets ?? [],
  }
}

/** The setpoint one step up or down, kept within the thermostat's limits; null when it cannot move. */
export function steppedSetpoint(zone: HeatingZone, direction: 1 | -1): number | null {
  if (!zone.adjustable || zone.target === null) return null
  const next = Math.round((zone.target + direction * zone.step) / zone.step) * zone.step
  const clamped = Math.max(zone.min, Math.min(zone.max, Number(next.toFixed(2))))
  return clamped === zone.target ? null : clamped
}

/** The room's panel is worth opening: something to choose beyond on / off and the setpoint. */
export const hasZonePanel = (zone: HeatingZone) => zone.controllable && (zone.modes.filter((m) => m !== 'off').length > 1 || zone.fanModes.length > 1 || zone.presets.length > 1)

export const fanModeCall = (entity: string, fan_mode: string): ServiceCall => ({ domain: 'climate', service: 'set_fan_mode', target: entity, data: { fan_mode } })

/**
 * Power button of a zone. On means heating: an air conditioner turned back on in its last mode could cool.
 * A thermostat without a "heat" mode is turned on in its own last mode.
 */
export function zonePowerCall(entity: string, off: boolean, hvacModes: unknown = []): ServiceCall {
  if (!off) return { domain: 'climate', service: 'turn_off', target: entity }
  if (Array.isArray(hvacModes) && hvacModes.includes('heat')) return { domain: 'climate', service: 'set_hvac_mode', target: entity, data: { hvac_mode: 'heat' } }
  return { domain: 'climate', service: 'turn_on', target: entity }
}

// ---------- actions (buttons of the Heating page) ----------

/**
 * toggle: switched on and off (input_boolean, switch, fan…).
 * run: started, never stopped from the wall (script, scene, button): stopping a script half-way
 * would leave the house in the middle of what it does (a boost that never ends).
 */
export type HeatingActionKind = 'toggle' | 'run'

const RUN_DOMAINS = ['script', 'scene', 'button', 'input_button']

export const actionKind = (entity: string): HeatingActionKind => (RUN_DOMAINS.includes(entity.split('.')[0]) ? 'run' : 'toggle')

export interface HeatingAction {
  kind: HeatingActionKind
  available: boolean
  /** toggle: on · run: running now (a script that waits, e.g. a one-hour boost) */
  active: boolean
}

export function toAction(cfg: HeatingActionConfig, entity: HassEntity | undefined): HeatingAction {
  const kind = actionKind(cfg.entity)
  return { kind, available: isAvailable(entity), active: entity?.state === 'on' }
}

/** What a press does; null when there is nothing to do (a script already running is not started twice). */
export function actionCall(cfg: HeatingActionConfig, action: HeatingAction): ServiceCall | null {
  const domain = cfg.entity.split('.')[0]
  if (action.kind === 'toggle') return { domain: 'homeassistant', service: action.active ? 'turn_off' : 'turn_on', target: cfg.entity }
  if (action.active) return null
  if (domain === 'button' || domain === 'input_button') return { domain, service: 'press', target: cfg.entity }
  return { domain, service: 'turn_on', target: cfg.entity }
}

// ---------- mode (input_select / select) ----------

export interface HeatingMode {
  available: boolean
  value: string | null
  options: string[]
}

export function toMode(entity: HassEntity | undefined): HeatingMode {
  const options = entity?.attributes?.options
  return {
    available: isAvailable(entity),
    value: isAvailable(entity) ? (entity!.state ?? null) : null,
    options: Array.isArray(options) ? options.filter((o): o is string => typeof o === 'string') : [],
  }
}

export function modeCall(entity: string, option: string): ServiceCall {
  const domain = entity.split('.')[0] === 'select' ? 'select' : 'input_select'
  return { domain, service: 'select_option', target: entity, data: { option } }
}
