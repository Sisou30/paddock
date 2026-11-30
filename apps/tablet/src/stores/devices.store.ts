import { useShallow } from 'zustand/react/shallow'
import { deviceMode, deviceModeCall, type DeviceConfig, type DeviceMode } from '@paddock/core'
import { ha } from '../ha'
import { useHass } from './hass.store'
import { createHold } from './hold'

const held = createHold<boolean>()
const heldMode = createHold<string>()

/** On/off state of simple devices (switches, plugs), with the pending change applied. */
export function useDevices(devices: DeviceConfig[]): boolean[] {
  const states = useHass(useShallow((s) => devices.map((d) => s.entities[d.entity]?.state === 'on')))
  const overrides = held.useAll()
  return devices.map((d, i) => (overrides[d.entity] as boolean | undefined) ?? states[i])
}

export function toggleDevice(device: DeviceConfig, on: boolean) {
  held.hold(device.entity, !on, 2500)
  ha.call({ domain: 'homeassistant', service: on ? 'turn_off' : 'turn_on', target: device.entity })
}

/** The states of the devices that have several (see `mode` in paddock.yaml), null for the others; the pending choice shows at once. */
export function useDeviceModes(devices: DeviceConfig[]): Array<DeviceMode | null> {
  const entities = useHass(useShallow((s) => devices.map((d) => (d.mode ? s.entities[d.mode] : undefined))))
  const overrides = heldMode.useAll()
  return devices.map((d, i) => {
    const mode = d.mode ? deviceMode(entities[i]) : null
    const pending = d.mode ? (overrides[d.mode] as string | undefined) : undefined
    return mode && pending ? { ...mode, current: pending } : mode
  })
}

export function setDeviceMode(device: DeviceConfig, option: string) {
  if (!device.mode) return
  heldMode.hold(device.mode, option, 2500)
  ha.call(deviceModeCall(device.mode, option))
}
