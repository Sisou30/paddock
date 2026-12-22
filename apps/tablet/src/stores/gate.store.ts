import { useShallow } from 'zustand/react/shallow'
import { create } from 'zustand'
import { gateEntries, toGateView, type GateHold, type GateView } from '@paddock/core'
import { config } from '../config'
import { ha } from '../ha'
import { createHold } from './hold'
import { useHass } from './hass.store'

/** "Command sent": remembered per gate with the state it was sent from, so it clears as soon as the gate moves. */
const sent = createHold<string>()

/** When each gate was last pressed (ms): what a gate without a sensor or a cover shows as "open". */
const pressedAt = create<Record<string, number>>()(() => ({}))

/** When the pedestrian opening was last asked, per gate (ms). */
const walkedAt = create<Record<string, number>>()(() => ({}))

export type GateTile = GateView & { sent: boolean }

/** Every gate of the home, with its state; `now` comes from the clock so the minutes move. */
export function useGates(now: number): GateTile[] {
  const entries = gateEntries(config.home)
  const ids = entries.flatMap((g) => [g.command, g.sensor, g.hold, g.pedestrianHold])
  const found = useHass(useShallow((s) => ids.map((id) => (id ? s.entities[id] : undefined))))
  const pressed = pressedAt()
  const walked = walkedAt()
  const holds = sent.useAll()
  // four slots per gate, in the order of `ids` (all but the command possibly undefined)
  return entries.map((cfg, k) => {
    const [command, sensor, hold, pedestrianHold] = found.slice(4 * k, 4 * k + 4)
    const view = toGateView(cfg, { command, sensor, hold, pedestrianHold, pressedAt: pressed[cfg.name] ?? null, pedestrianPressedAt: walked[cfg.name] ?? null, now })
    return { ...view, sent: holds[cfg.name] === view.state }
  })
}

export function pressGate(gate: GateTile) {
  const moving = gate.state === 'opening' || gate.state === 'closing'
  // a one-button door that moves takes the press as a stop
  // a press on a held gate would lift the hold without saying so
  if (gate.held || gate.sent || (moving && !gate.stoppable) || !gate.available) return
  // a timed gate is busy until its window ends
  if (gate.timed && gate.state === 'open') return
  sent.hold(gate.name, gate.state, 12000)
  if (gate.stoppable) {
    // a stop: the door is no longer moving, so forget the press that started it
    pressedAt.setState((s) => {
      const next = { ...s }
      delete next[gate.name]
      return next
    })
  } else {
    pressedAt.setState((s) => ({ ...s, [gate.name]: Date.now() }))
  }
  ha.call(gate.press)
}

/** One pulse on the pedestrian command; held a moment, so that a double tap does not stop the gate it started. */
export function pressPedestrian(gate: GateTile) {
  const moving = gate.state === 'opening' || gate.state === 'closing'
  if (!gate.pedestrian || !gate.available || gate.held || moving || sent.get(`${gate.name}:pedestrian`) !== undefined) return
  sent.hold(`${gate.name}:pedestrian`, gate.state, 5000)
  // the second press closes: the same pulse, and the button goes back to opening
  walkedAt.setState((s) => {
    const next = { ...s }
    if (gate.pedestrianOpen) delete next[gate.name]
    else next[gate.name] = Date.now()
    return next
  }, true)
  ha.call(gate.pedestrian)
}

export function holdGate(gate: GateTile, kind: GateHold) {
  const call = gate.holds[kind]?.on
  if (call && !gate.held) ha.call(call)
}

export function releaseGate(gate: GateTile) {
  const call = gate.held && gate.holds[gate.held]?.off
  if (call) ha.call(call)
}
