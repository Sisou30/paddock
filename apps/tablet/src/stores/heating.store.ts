import { useShallow } from 'zustand/react/shallow'
import {
  actionCall,
  fanModeCall,
  hvacModeCall, presetCall,
  modeCall,
  steppedSetpoint,
  temperatureCall,
  toAction,
  toMode,
  toZone,
  zonePowerCall,
  type HassEntity,
  type HeatingAction,
  type HeatingActionConfig,
  type HeatingMode,
  type HeatingZone,
  type HeatingZoneConfig,
} from '@paddock/core'
import { ha } from '../ha'
import { createHold } from './hold'
import { useEntity, useHass } from './hass.store'

/** What was just pressed, shown until Home Assistant reports it (setpoints, power, mode, buttons). */
const held = createHold<number | boolean | string>()
const sendTimers: Record<string, ReturnType<typeof setTimeout>> = {}

/** The rooms of the Heating page, with the user's pending changes applied. */
export function useHeatingZones(zones: HeatingZoneConfig[]): HeatingZone[] {
  const ids = zones.flatMap((z) => [z.entity, z.temperature, z.humidity, z.setpoint])
  const found = useHass(useShallow((s) => ids.map((id) => (id ? s.entities[id] : undefined))))
  const holds = held.useAll()
  return zones.map((cfg, i) => {
    const [climate, temperature, humidity, setpoint] = found.slice(i * 4, i * 4 + 4) as (HassEntity | undefined)[]
    const zone = toZone(cfg, { climate, temperature, humidity, setpoint })
    const target = cfg.entity ? (holds[`target:${cfg.entity}`] as number | undefined) : undefined
    const mode = cfg.entity ? (holds[`hvac:${cfg.entity}`] as string | undefined) : undefined
    const fan = cfg.entity ? (holds[`fan:${cfg.entity}`] as string | undefined) : undefined
    const preset = cfg.entity ? (holds[`preset:${cfg.entity}`] as string | undefined) : undefined
    // a mode chosen in the panel also says whether it is on
    const off = cfg.entity ? ((holds[`off:${cfg.entity}`] as boolean | undefined) ?? (mode !== undefined ? mode === 'off' : undefined)) : undefined
    return {
      ...zone,
      target: target ?? zone.target,
      off: off ?? zone.off,
      heating: (off ?? zone.off) ? false : zone.heating,
      mode: mode ?? zone.mode,
      fanMode: fan ?? zone.fanMode,
      preset: preset ?? zone.preset,
    }
  })
}

export function useHeatingActions(actions: HeatingActionConfig[]): HeatingAction[] {
  const found = useHass(useShallow((s) => actions.map((a) => s.entities[a.entity])))
  const holds = held.useAll()
  return actions.map((cfg, i) => {
    const action = toAction(cfg, found[i])
    const active = holds[`action:${cfg.entity}`] as boolean | undefined
    return { ...action, active: active ?? action.active }
  })
}

export function useHeatingMode(entity: string | undefined): HeatingMode | null {
  const mode = toMode(useEntity(entity))
  const value = held.useValue(`mode:${entity}`) as string | undefined
  if (!entity) return null
  return { ...mode, value: value ?? mode.value }
}

/** Shown for a moment after a script or button was started ("Started"). */
export const useStarted = (entity: string) => held.useValue(`started:${entity}`) === true

export const heating = {
  /** − / + : the tile follows at once, Home Assistant gets the value 0.6 s after the last press. */
  step(cfg: HeatingZoneConfig, zone: HeatingZone, direction: 1 | -1) {
    const target = steppedSetpoint(zone, direction)
    if (!cfg.entity || target === null) return
    const entity = cfg.entity
    held.hold(`target:${entity}`, target, 4000)
    clearTimeout(sendTimers[entity])
    sendTimers[entity] = setTimeout(() => ha.call(temperatureCall(entity, target)), 600)
  },
  power(cfg: HeatingZoneConfig, zone: HeatingZone) {
    if (!cfg.entity || !zone.switchable) return
    held.hold(`off:${cfg.entity}`, !zone.off, 4000)
    ha.call(zonePowerCall(cfg.entity, zone.off, ha.entities[cfg.entity]?.attributes.hvac_modes))
  },
  /** Mode chosen in the room's panel (heat, cool, off…). */
  setMode(cfg: HeatingZoneConfig, zone: HeatingZone, mode: string) {
    if (!cfg.entity || !zone.controllable || mode === zone.mode) return
    held.hold(`hvac:${cfg.entity}`, mode, 4000)
    ha.call(hvacModeCall(cfg.entity, mode))
  },
  /** Fan speed (a pellet stove's power). */
  setPreset(cfg: HeatingZoneConfig, zone: HeatingZone, preset: string) {
    if (!cfg.entity || !zone.controllable || preset === zone.preset) return
    held.hold(`preset:${cfg.entity}`, preset, 5000)
    ha.call(presetCall(cfg.entity, preset))
  },
  setFan(cfg: HeatingZoneConfig, zone: HeatingZone, fan: string) {
    if (!cfg.entity || !zone.controllable || fan === zone.fanMode) return
    held.hold(`fan:${cfg.entity}`, fan, 4000)
    ha.call(fanModeCall(cfg.entity, fan))
  },
  press(cfg: HeatingActionConfig, action: HeatingAction) {
    const call = actionCall(cfg, action)
    if (!call) return
    if (action.kind === 'toggle') held.hold(`action:${cfg.entity}`, !action.active, 2500)
    else held.hold(`started:${cfg.entity}`, true, 1800)
    ha.call(call)
  },
  select(entity: string, option: string) {
    held.hold(`mode:${entity}`, option, 4000)
    ha.call(modeCall(entity, option))
  },
}
