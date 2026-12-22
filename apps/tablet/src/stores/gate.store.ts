import { useShallow } from 'zustand/react/shallow'
import { create } from 'zustand'
import { gateEntries, toGateView, type GateView } from '@paddock/core'
import { config } from '../config'
import { ha } from '../ha'
import { createHold } from './hold'
import { useHass } from './hass.store'

/** "Command sent": remembered per gate with the state it was sent from, so it clears as soon as the gate moves. */
const sent = createHold<string>()

/** When each gate was last pressed (ms): what a gate without a sensor or a cover shows as "open". */
const pressedAt = create<Record<string, number>>()(() => ({}))

export type GateTile = GateView & { sent: boolean }

/** Every gate of the home, with its state; `now` comes from the clock so the minutes move. */
export function useGates(now: number): GateTile[] {
  const entries = gateEntries(config.home)
  const ids = entries.flatMap((g) => [g.command, g.sensor])
  const found = useHass(useShallow((s) => ids.map((id) => (id ? s.entities[id] : undefined))))
  const pressed = pressedAt()
  const holds = sent.useAll()
  // two slots per gate, in the order of `ids`: its command, then its sensor (possibly undefined)
  return entries.map((cfg, k) => {
    const command = found[2 * k]
    const sensor = found[2 * k + 1]
    const view = toGateView(cfg, { command, sensor, pressedAt: pressed[cfg.name] ?? null, now })
    return { ...view, sent: holds[cfg.name] === view.state }
  })
}

export function pressGate(gate: GateTile) {
  const moving = gate.state === 'opening' || gate.state === 'closing'
  // a one-button door that moves takes the press as a stop
  if (gate.sent || (moving && !gate.stoppable) || !gate.available) return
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
  if (!gate.pedestrian || !gate.available || moving || sent.get(`${gate.name}:pedestrian`) !== undefined) return
  sent.hold(`${gate.name}:pedestrian`, gate.state, 5000)
  ha.call(gate.pedestrian)
}
