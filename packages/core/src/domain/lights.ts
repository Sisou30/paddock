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
  /** Can be set to a colour (Home Assistant colour modes hs, xy, rgb, rgbw, rgbww). */
  color: boolean
  /** Can be set to a white of a given temperature (colour mode color_temp). */
  whites: boolean
  /** The colour it shows, [r, g, b] 0–255, when Home Assistant reports one; null otherwise. */
  rgb: [number, number, number] | null
  /** Its white temperature in kelvin while in the color_temp mode; null otherwise. */
  kelvin: number | null
}

const COLOR_MODES = ['hs', 'xy', 'rgb', 'rgbw', 'rgbww']

/** Whites offered for a lamp that can change temperature, warmest first (kelvin). */
export const WHITE_PRESETS = [2200, 2700, 4000, 6500] as const

/** Colours offered for a colour lamp; `id` names the colour for the interface texts. */
export const COLOR_PRESETS = [
  { id: 'red', rgb: [255, 40, 30] },
  { id: 'orange', rgb: [255, 130, 20] },
  { id: 'yellow', rgb: [255, 214, 60] },
  { id: 'green', rgb: [60, 220, 90] },
  { id: 'turquoise', rgb: [40, 220, 210] },
  { id: 'blue', rgb: [40, 90, 255] },
  { id: 'purple', rgb: [150, 60, 255] },
  { id: 'pink', rgb: [255, 70, 170] },
] as const satisfies readonly { id: string; rgb: readonly [number, number, number] }[]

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

function rgbOf(value: unknown): [number, number, number] | null {
  return Array.isArray(value) && value.length === 3 && value.every((n) => typeof n === 'number') ? [value[0], value[1], value[2]] : null
}

/** Raw Home Assistant entity → clean Light. `previous` keeps the brightness memory. */
export function toLight(cfg: LightConfig, entity: HassEntity | undefined, previous?: Light, presence?: HassEntity): Light {
  const raw = entity?.attributes.brightness as number | undefined
  const isLamp = domainOf(cfg.entity) === 'light'
  const modes = (isLamp ? (entity?.attributes.supported_color_modes as string[] | undefined) : undefined) ?? []
  const mode = entity?.attributes.color_mode as string | undefined
  const kelvin = entity?.attributes.color_temp_kelvin
  return {
    ...cfg,
    on: entity?.state === 'on',
    available: isAvailable(entity),
    brightness: raw ? Math.max(1, Math.round(raw / 2.55)) : (previous?.brightness ?? 100),
    dimmable: canDim(cfg, entity),
    occupied: presence?.state === 'on',
    color: modes.some((m) => COLOR_MODES.includes(m)),
    whites: modes.includes('color_temp'),
    rgb: rgbOf(entity?.attributes.rgb_color),
    kelvin: mode === 'color_temp' && typeof kelvin === 'number' ? kelvin : null,
  }
}

/** Has more to set than on, off and brightness: what a long press opens. */
export function hasTints(light: Light): boolean {
  return light.color || light.whites
}

/** Two colours a person would call the same (each channel within 30 of 255). */
export function sameColor(a: readonly number[] | null, b: readonly number[]): boolean {
  return !!a && a.length === 3 && a.every((v, i) => Math.abs(v - b[i]) < 30)
}

/** A white preset counts as chosen when the lamp is within 250 K of it. */
export function sameWhite(kelvin: number | null, preset: number): boolean {
  return kelvin !== null && Math.abs(kelvin - preset) < 250
}

/** Fully saturated colour of a hue (0–360°), for a colour strip. */
export function hueToRgb(hue: number): [number, number, number] {
  const h = (((hue % 360) + 360) % 360) / 60
  const x = 1 - Math.abs((h % 2) - 1)
  const [r, g, b] = h < 1 ? [1, x, 0] : h < 2 ? [x, 1, 0] : h < 3 ? [0, 1, x] : h < 4 ? [0, x, 1] : h < 5 ? [x, 0, 1] : [1, 0, x]
  return [Math.round(r * 255), Math.round(g * 255), Math.round(b * 255)]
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

/** Turns the lamp on in this colour (it keeps its brightness). */
export function colorCall(light: Light, rgb: readonly number[]): ServiceCall {
  return { domain: 'light', service: 'turn_on', target: light.entity, data: { rgb_color: rgb.map((v) => Math.max(0, Math.min(255, Math.round(v)))) } }
}

/** Turns the lamp on in this white (kelvin). */
export function whiteCall(light: Light, kelvin: number): ServiceCall {
  return { domain: 'light', service: 'turn_on', target: light.entity, data: { color_temp_kelvin: Math.round(kelvin) } }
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
