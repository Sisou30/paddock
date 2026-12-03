import type { LightConfig, LightingRow } from '../config/schema'
import { isAvailable, type HassEntity, type ServiceCall } from '../ha/types'

/** What the UI needs to know about a light — nothing more. */
export interface Light extends LightConfig {
  on: boolean
  available: boolean
  /** Last known brightness, 1–100 %. Kept while the light is off so it comes back at the same level. */
  brightness: number
  /** False for what can only be switched: a `switch.` entity, a lamp without brightness, or `dimmable: false`. */
  dimmable: boolean
  /** Occupancy sensor of the room is on. */
  occupied: boolean
}

const domainOf = (entity: string) => entity.split('.')[0]

/**
 * Can its brightness be set? Not when paddock.yaml says `dimmable: false`, not for a switch,
 * and not for a lamp Home Assistant only knows as on/off.
 */
function canDim(cfg: LightConfig, entity: HassEntity | undefined): boolean {
  if (cfg.dimmable === false || domainOf(cfg.entity) !== 'light') return false
  return supportsBrightness(entity)
}

/** Does this light report that it can be set to a brightness? Unknown (no state yet) counts as yes. */
export function supportsBrightness(entity: HassEntity | undefined): boolean {
  const modes = entity?.attributes.supported_color_modes as string[] | undefined
  return !modes?.length || modes.some((mode) => mode !== 'onoff')
}

/** Raw Home Assistant entity → clean Light. `previous` keeps the brightness memory. */
export function toLight(cfg: LightConfig, entity: HassEntity | undefined, previous?: Light, presence?: HassEntity): Light {
  const raw = entity?.attributes.brightness as number | undefined
  return {
    ...cfg,
    on: entity?.state === 'on',
    available: isAvailable(entity),
    brightness: raw ? Math.max(1, Math.round(raw / 2.55)) : (previous?.brightness ?? 100),
    dimmable: canDim(cfg, entity),
    occupied: presence?.state === 'on',
  }
}

/** Level shown on the tile: 0 when off or offline. */
export function displayedLevel(light: Light): number {
  return light.on && light.available ? light.brightness : 0
}

export function isLit(light: Light): boolean {
  return light.on && light.available
}

export function countLit(lights: Light[]): number {
  return lights.filter(isLit).length
}

/** Rows of the Lighting page, in the configured order. */
export function lightingRows(rows: LightingRow[], lights: Light[]) {
  return rows.map((row) =>
    row.type === 'room' ? { ...row, lights: lights.filter((l) => l.room === row.room) } : { ...row, lights: [] },
  )
}

/* ---- Actions: we only DESCRIBE what to send, the store sends it ---- */

export function toggleCall(light: Light): ServiceCall {
  return { domain: domainOf(light.entity), service: 'toggle', target: light.entity }
}

/** 0 % turns the light off; anything else sets the brightness (1–100 %), or just turns on what cannot dim. */
export function brightnessCall(light: Light, percent: number): ServiceCall {
  const domain = domainOf(light.entity)
  if (percent <= 0) return { domain, service: 'turn_off', target: light.entity }
  if (!light.dimmable) return { domain, service: 'turn_on', target: light.entity }
  return { domain, service: 'turn_on', target: light.entity, data: { brightness_pct: Math.max(1, Math.min(100, Math.round(percent))) } }
}

export function allOffCall(lights: Light[]): ServiceCall | null {
  const lit = lights.filter(isLit).map((l) => l.entity)
  if (!lit.length) return null
  // lamps and switches together: Home Assistant's own service turns off both kinds
  return { domain: lit.every((entity) => domainOf(entity) === 'light') ? 'light' : 'homeassistant', service: 'turn_off', target: lit }
}

export function sceneCall(entity: string): ServiceCall {
  return { domain: 'scene', service: 'turn_on', target: entity }
}
