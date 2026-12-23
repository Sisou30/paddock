/**
 * The machine that heats (or cools) the whole house — heat pump, boiler… — and what the Heating page
 * adds to a room: temperature settings, a setpoint forced by hand, absence dates.
 */
import type { HeatingMachineConfig, HeatingTemperatureConfig } from '../config/schema'
import { isAvailable, numericState, type HassEntity, type ServiceCall } from '../ha/types'
import { modeCall, toMode } from './heating'

export interface Machine {
  available: boolean
  mode: string | null
  /** The modes it runs in: every option but the stopping one. */
  modes: string[]
  off: boolean
  cooling: boolean
  /** A power button is offered: there is a stopping option. */
  switchable: boolean
}

export function toMachine(cfg: HeatingMachineConfig, entity: HassEntity | undefined): Machine {
  const { available, value, options } = toMode(entity)
  return {
    available,
    mode: value,
    modes: options.filter((o) => o !== cfg.stop),
    off: !!cfg.stop && value === cfg.stop,
    cooling: !!cfg.cooling && value === cfg.cooling,
    switchable: !!cfg.stop && options.includes(cfg.stop),
  }
}

/** Power button: stops the machine, or starts it again in the last mode it ran in. */
export function machinePowerCall(cfg: HeatingMachineConfig, machine: Machine, last: string | null): ServiceCall | null {
  if (!machine.available || !machine.switchable) return null
  if (!machine.off) return modeCall(cfg.mode, cfg.stop!)
  const next = last && machine.modes.includes(last) ? last : machine.modes[0]
  return next ? modeCall(cfg.mode, next) : null
}

const NO_FAULT = ['', '0', 'none', 'no error', 'ok']

/** The fault code of a sensor, null when all is well (or nothing is known). */
export function faultCode(entity: HassEntity | undefined): string | null {
  if (!isAvailable(entity) || entity!.state === 'unknown') return null
  return NO_FAULT.includes(entity!.state.trim().toLowerCase()) ? null : entity!.state
}

/** The entity a temperature setting acts on: the cooling one while the house cools, when there is one. */
export const activeTemperature = (cfg: HeatingTemperatureConfig, cooling: boolean): string => (cooling && cfg.cooling ? cfg.cooling : cfg.entity)

export interface NumberSetting {
  available: boolean
  value: number | null
  min: number
  max: number
  step: number
}

export function toNumberSetting(entity: HassEntity | undefined): NumberSetting {
  const a = entity?.attributes ?? {}
  return {
    available: isAvailable(entity),
    value: numericState(entity),
    min: typeof a.min === 'number' ? a.min : 5,
    max: typeof a.max === 'number' ? a.max : 35,
    step: typeof a.step === 'number' && a.step > 0 ? a.step : 0.5,
  }
}

/** One step up or down, within the limits; null when it cannot move. */
export function steppedNumber(n: NumberSetting, direction: 1 | -1): number | null {
  if (!n.available || n.value === null) return null
  const next = Math.max(n.min, Math.min(n.max, Number((n.value + direction * n.step).toFixed(2))))
  return next === n.value ? null : next
}

export const numberCall = (entity: string, value: number): ServiceCall => ({
  domain: entity.startsWith('input_number.') ? 'input_number' : 'number',
  service: 'set_value',
  target: entity,
  data: { value },
})

export interface Override {
  active: boolean
  /** Time left, with its unit ("2 h"), null when unknown. */
  left: string | null
}

export function toOverride(entity: HassEntity | undefined, remaining: HassEntity | undefined): Override {
  const n = numericState(remaining)
  const unit = remaining?.attributes.unit_of_measurement as string | undefined
  return { active: entity?.state === 'on', left: n === null ? null : `${n}${unit ? ` ${unit}` : ''}` }
}

const two = (n: number) => String(n).padStart(2, '0')

/** The value of a date entity as a date-and-time field reads it ("2026-12-23T18:00"), '' without a date. */
export function localInput(entity: HassEntity | undefined): string {
  if (!entity || !isAvailable(entity) || entity.state === 'unknown') return ''
  // input_datetime gives local time; datetime gives an instant with its offset
  if (entity.entity_id.startsWith('input_datetime.')) return entity.state.replace(' ', 'T').slice(0, 16)
  const d = new Date(entity.state)
  if (Number.isNaN(d.getTime())) return ''
  return `${d.getFullYear()}-${two(d.getMonth() + 1)}-${two(d.getDate())}T${two(d.getHours())}:${two(d.getMinutes())}`
}

export function dateCall(entity: string, value: string): ServiceCall | null {
  if (!value) return null
  if (entity.startsWith('input_datetime.')) return { domain: 'input_datetime', service: 'set_datetime', target: entity, data: { datetime: `${value.replace('T', ' ')}:00` } }
  return { domain: 'datetime', service: 'set_value', target: entity, data: { datetime: new Date(value).toISOString() } }
}

const CURRENCIES: Record<string, string> = { '€': '€', EUR: '€', $: '$', USD: '$', '£': '£', GBP: '£', CHF: 'CHF' }

/** How a reading is written: an amount of money keeps its cents, a whole number has no decimal. */
export function readingDigits(unit: string | undefined, value: number): { digits: number; unit: string | undefined } {
  const money = unit ? CURRENCIES[unit] : undefined
  if (money) return { digits: 2, unit: money }
  return { digits: Number.isInteger(value) && !unit?.startsWith('°') ? 0 : 1, unit }
}

/**
 * The cards of the Heating page (the rooms, and the machine's): three stay on one line unless the
 * right column takes its place; tall cards only while they all fit on one line of the page.
 */
export function heatingLayout(rooms: number, machine: boolean, column: boolean): { three: boolean; large: boolean } {
  const cards = rooms + (machine ? 1 : 0)
  const three = machine && cards === 3 && !column
  return { three, large: cards <= 2 || three }
}

/** The one line the Home page adds under the thermostat: the absence of the house covers a forced setpoint. */
export const homeNotice = (absent: boolean, forced: boolean): 'absence' | 'override' | null => (absent ? 'absence' : forced ? 'override' : null)
