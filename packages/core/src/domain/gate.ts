import type { GateConfig, GateEntryConfig } from '../config/schema'
import { isAvailable, type HassEntity, type ServiceCall } from '../ha/types'

export type GateState = 'open' | 'closed' | 'opening' | 'closing'

/** Which opening a switch keeps open. */
export type GateHold = 'full' | 'pedestrian'

/** A hold switch is often the relay a press pulses (a fraction of a second): on for this long, it is a hold. */
export const HOLD_AFTER_MS = 2000

export interface Gate {
  entity: string
  state: GateState
  available: boolean
  /** When it was opened (ms), null when not open. */
  openSince: number | null
}

export function toGate(entity: string, e?: HassEntity): Gate {
  const state = (['open', 'closed', 'opening', 'closing'].includes(e?.state ?? '') ? e!.state : 'closed') as GateState
  return { entity, state, available: isAvailable(e), openSince: state === 'open' && e ? Date.parse(e.last_changed) : null }
}

export const isMoving = (g: Gate) => g.state === 'opening' || g.state === 'closing'

export function minutesOpen(g: { openSince: number | null }, now: number): number {
  return g.openSince === null ? 0 : Math.max(0, Math.floor((now - g.openSince) / 60000))
}

/** Single-button gate: open and close send the same pulse, we pick the right service anyway. */
export function gateCall(g: Gate): ServiceCall {
  return { domain: 'cover', service: g.state === 'closed' ? 'open_cover' : 'close_cover', target: g.entity }
}

/** The gates of a home: `gates` when set, else the older `gate` as one garage door. */
export function gateEntries(home: { gate?: GateConfig; gates?: GateEntryConfig[] }): GateEntryConfig[] {
  if (home.gates?.length) return home.gates
  if (home.gate) {
    return [{ name: home.gate.name, type: 'garage', command: home.gate.entity, alertAfterMinutes: home.gate.alertAfterMinutes }]
  }
  return []
}

/** Seconds the tile says "open" after a press, when nothing else tells (no cover, no sensor). */
export const DEFAULT_OPEN_SECONDS = 60

export interface GateView {
  name: string
  type: GateEntryConfig['type']
  alertAfterMinutes: number
  available: boolean
  state: GateState
  /** When it became open (ms), null when it is not open. */
  openSince: number | null
  /** Only a press tells it: the tile says "open" for a while, and has no state to close. */
  timed: boolean
  /** Moving after a press (one-button door): a press now stops it, and the tile offers "stop". */
  stoppable: boolean
  /** The service a press sends: it opens the gate, or closes it when it is open. */
  press: ServiceCall
  /** The press that opens for someone on foot, null without one. */
  pedestrian: ServiceCall | null
  /** Opened on foot a moment ago (for `openSeconds`, nothing else tells): the button rests meanwhile. */
  pedestrianOpen: boolean
  /** Nothing to do with the main button now: open on foot, or open and closing by itself. */
  resting: boolean
  /** The same for the pedestrian button, which also rests whenever the whole gate is not closed. */
  pedestrianResting: boolean
  /** Held open by its switch, null when it is not. */
  held: GateHold | null
  /** The holds that can be used now, each with the calls that set and lift it. */
  holds: Partial<Record<GateHold, { on: ServiceCall; off: ServiceCall }>>
}

export interface GateInputs {
  /** The entities of `pedestrian` and `pedestrianSensor`. */
  pedestrian?: HassEntity
  pedestrianSensor?: HassEntity
  /** When the pedestrian opening was last asked (ms). */
  pedestrianPressedAt?: number | null
  /** The entities of `hold` and `pedestrianHold`. */
  hold?: HassEntity
  pedestrianHold?: HassEntity
  /** The entity of `command` (a cover, switch, script or button). */
  command?: HassEntity
  /** The entity of `sensor`, when the gate has one. */
  sensor?: HassEntity
  /** When the last press was sent (ms), null when none since the page opened. */
  pressedAt: number | null
  now: number
}

/**
 * What the tile shows, from what Home Assistant knows about it, in this order:
 * 1. a cover gives its own state (open, closing…); 2. else the open/closed sensor (on = open);
 * 3. else the time since the last press: open for `openSeconds`, then closed.
 */
export function toGateView(cfg: GateEntryConfig, input: GateInputs): GateView {
  const pedestrianOpen = isPedestrianOpen(cfg, input)
  const view = { ...baseView(cfg, input), pedestrianOpen }
  const holds: GateView['holds'] = {}
  let held: GateHold | null = null
  let since: number | null = null
  for (const [kind, id, entity] of [['full', cfg.hold, input.hold], ['pedestrian', cfg.pedestrianHold, input.pedestrianHold]] as const) {
    if (!id || !isAvailable(entity)) continue
    const domain = id.split('.')[0]
    holds[kind] = { on: { domain, service: 'turn_on', target: id }, off: { domain, service: 'turn_off', target: id } }
    if (!held && entity!.state === 'on' && input.now - Date.parse(entity!.last_changed) >= HOLD_AFTER_MS) {
      held = kind
      since = Date.parse(entity!.last_changed)
    }
  }
  if (held) return { ...view, holds, held, state: 'open', openSince: since, timed: false, stoppable: false, resting: true, pedestrianResting: true }
  const resting = pedestrianOpen || (!!cfg.closesByItself && view.state !== 'closed')
  return { ...view, holds, held, resting, pedestrianResting: resting || view.state !== 'closed' }
}

/** When Home Assistant last saw the pedestrian command used (ms), from any device; null when it cannot say. */
export function askedAt(e?: HassEntity): number | null {
  if (!e || !isAvailable(e)) return null
  const domain = e.entity_id.split('.')[0]
  // a script says when it last ran, a button's state is its last press, a switch changes when pulsed
  const stamp = domain === 'script' ? e.attributes.last_triggered : domain === 'button' ? e.state : e.last_changed
  const at = typeof stamp === 'string' ? Date.parse(stamp) : NaN
  return Number.isNaN(at) ? null : at
}

/** The sensor when it answers; else open for a while after the last time the opening was asked. */
function isPedestrianOpen(cfg: GateEntryConfig, input: GateInputs): boolean {
  if (!cfg.pedestrian) return false
  if (cfg.pedestrianSensor && input.pedestrianSensor && isAvailable(input.pedestrianSensor)) return input.pedestrianSensor.state === 'on'
  const asked = [input.pedestrianPressedAt ?? null, askedAt(input.pedestrian)].filter((t): t is number => t !== null)
  return asked.length > 0 && input.now - Math.max(...asked) < (cfg.pedestrianSeconds ?? cfg.openSeconds ?? DEFAULT_OPEN_SECONDS) * 1000
}

function baseView(cfg: GateEntryConfig, input: GateInputs): Omit<GateView, 'held' | 'holds' | 'pedestrianOpen' | 'resting' | 'pedestrianResting'> {
  const base = { name: cfg.name, type: cfg.type, alertAfterMinutes: cfg.alertAfterMinutes, timed: false, stoppable: false, pedestrian: cfg.pedestrian ? gatePress({ ...cfg, command: cfg.pedestrian }, 'closed') : null }
  const press = (state: GateState) => gatePress(cfg, state)

  if (cfg.command.startsWith('cover.')) {
    const gate = toGate(cfg.command, input.command)
    return { ...base, available: gate.available, state: gate.state, openSince: gate.openSince, press: press(gate.state) }
  }

  if (cfg.sensor) {
    const open = input.sensor?.state === 'on'
    // one button, and a travel time: for that long after a press the door is moving, and a press stops it
    const moving = cfg.travelSeconds !== undefined && input.pressedAt !== null && input.now - input.pressedAt < cfg.travelSeconds * 1000
    const state: GateState = moving ? (open ? 'closing' : 'opening') : open ? 'open' : 'closed'
    return {
      ...base,
      available: isAvailable(input.sensor),
      state,
      openSince: !moving && open && input.sensor ? Date.parse(input.sensor.last_changed) : null,
      stoppable: moving,
      press: press(open ? 'open' : 'closed'),
    }
  }

  const windowMs = (cfg.openSeconds ?? DEFAULT_OPEN_SECONDS) * 1000
  const open = input.pressedAt !== null && input.now - input.pressedAt < windowMs
  const state: GateState = open ? 'open' : 'closed'
  return {
    ...base,
    available: isAvailable(input.command),
    state,
    openSince: open ? input.pressedAt : null,
    timed: true,
    press: press(state),
  }
}

/** The service a press sends, by the kind of entity `command` is. */
export function gatePress(cfg: GateEntryConfig, state: GateState): ServiceCall {
  const target = cfg.command
  const domain = target.split('.')[0]
  if (domain === 'cover') return { domain: 'cover', service: state === 'closed' ? 'open_cover' : 'close_cover', target }
  if (domain === 'script') return { domain: 'script', service: 'turn_on', target }
  if (domain === 'button') return { domain: 'button', service: 'press', target }
  // a switch: one press. A monostable switch (a remote button) sends one pulse on turn_on.
  return { domain: 'switch', service: 'turn_on', target }
}
