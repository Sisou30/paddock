import { dateCall, machinePowerCall, modeCall, numberCall, type HeatingMachineConfig, type Machine } from '@paddock/core'
import { ha } from '../ha'
import { createHold } from './hold'

/** What was just pressed, shown until Home Assistant reports it. */
const held = createHold<number | boolean | string>()
const sendTimers: Record<string, ReturnType<typeof setTimeout>> = {}

/** The last mode the machine ran in: the power button starts it again in that one. */
const LAST = 'paddock.machine.last'
export const lastMode = () => {
  try {
    return localStorage.getItem(LAST)
  } catch {
    return null
  }
}
export const remember = (mode: string) => {
  try {
    localStorage.setItem(LAST, mode)
  } catch {
    // private browsing: the first mode is used
  }
}

export const machine = {
  useHeld: () => held.useAll(),
  setMode(cfg: HeatingMachineConfig, option: string) {
    held.hold(`mode:${cfg.mode}`, option, 4000)
    remember(option)
    ha.call(modeCall(cfg.mode, option))
  },
  power(cfg: HeatingMachineConfig, state: Machine) {
    if (!state.off && state.mode) remember(state.mode)
    const call = machinePowerCall(cfg, state, lastMode())
    if (!call) return
    held.hold(`mode:${cfg.mode}`, call.data!.option as string, 4000)
    ha.call(call)
  },
  /** − / + of a number setting: shown at once, sent 0.6 s after the last press. */
  setNumber(entity: string, value: number) {
    held.hold(`number:${entity}`, value, 4000)
    clearTimeout(sendTimers[entity])
    sendTimers[entity] = setTimeout(() => ha.call(numberCall(entity, value)), 600)
  },
  setDate(entity: string, value: string) {
    // the field keeps what is being typed; only a complete, plausible date is sent
    held.hold(`date:${entity}`, value, 8000)
    const call = Number(value.slice(0, 4)) >= 2000 ? dateCall(entity, value) : null
    if (call) ha.call(call)
  },
  turn(entity: string, on: boolean) {
    held.hold(`switch:${entity}`, on, 4000)
    ha.call({ domain: 'homeassistant', service: on ? 'turn_on' : 'turn_off', target: entity })
  },
}
