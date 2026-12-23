import { create } from 'zustand'
import { alarmAsksForCode, type Alarm, type AlarmSettings } from '@paddock/core'
import { automationsEnabled } from '../config'
import { ha } from '../ha'
import { useUi } from './ui.store'

interface AlarmStore {
  alarm: Alarm | null
  /** unsupported: the Paddock integration in Home Assistant is from before the alarm (or missing) */
  status: 'loading' | 'ready' | 'unsupported'
  /** The settings are open (over any page) */
  editing: boolean
  /** The keypad is open to disarm (asked from the card; the entry delay and the alarm open their own window) */
  disarming: boolean
  /** `since` of the alert the person closed: that window stays closed until the alarm changes state */
  dismissed: string | null
  /** Names of what was open when Arm was pressed: the window that asks whether to arm anyway */
  leftOpen: string[]
  /** Why Home Assistant last refused to arm */
  refused: string
}

/** The alarm kept by the Paddock integration: every screen of the home sees the same one, live. */
export const useAlarm = create<AlarmStore>()(() => ({ alarm: null, status: 'loading', editing: false, disarming: false, dismissed: null, leftOpen: [], refused: '' }))

let subscribed = false
ha.onStatus(async (status) => {
  // the alarm is part of the automations: turned off with them in paddock.yaml
  if (status !== 'live' || subscribed || !automationsEnabled()) return
  subscribed = true
  try {
    await ha.subscribe<Alarm>({ type: 'paddock/alarm/subscribe' }, (alarm) => {
      const before = useAlarm.getState().alarm
      useAlarm.setState({ alarm, status: 'ready' })
      // a detection wakes the wall: out of the screensaver, with the window that asks for the code
      if (alarmAsksForCode(alarm.state) && before?.state.since !== alarm.state.since) useUi.setState({ saver: false, lastTouch: Date.now() })
      if (alarm.state.state === 'disarmed') useAlarm.setState({ disarming: false })
    })
  } catch (error) {
    console.warn('[paddock] alarm', error)
    subscribed = false
    useAlarm.setState({ status: 'unsupported' })
  }
})

/** Sends a command; resolves to null, or to the reason Home Assistant refused (code, locked, sensors, armed…). */
async function ask(message: Record<string, unknown>): Promise<string | null> {
  try {
    await ha.command(message)
    return null
  } catch (error) {
    return (error as { message?: string }).message || 'unknown'
  }
}

export async function armAlarm(): Promise<void> {
  useAlarm.setState({ leftOpen: [], refused: '' })
  useAlarm.setState({ refused: (await ask({ type: 'paddock/alarm/arm' })) ?? '' })
}
export const askToArm = (leftOpen: string[]) => useAlarm.setState({ leftOpen })
export const closeArmQuestion = () => useAlarm.setState({ leftOpen: [] })
export const disarmAlarm = (code?: string) => ask({ type: 'paddock/alarm/disarm', code: code ?? null })
export const saveAlarm = (settings: AlarmSettings) => ask({ type: 'paddock/alarm/save', settings })
/** A test message to the phones chosen, before saving them. */
export const testAlarmNotify = (notify: string[]) => ask({ type: 'paddock/alarm/test_notify', notify })
/** Sets the code (`code` empty: no code any more); the one in place is asked first. */
export const setAlarmCode = (code: string, current?: string) => ask({ type: 'paddock/alarm/set_code', code, current: current ?? null })

export const openAlarmSettings = () => useAlarm.setState({ editing: true })
export const closeAlarmSettings = () => useAlarm.setState({ editing: false })
export const openDisarm = () => useAlarm.setState({ disarming: true })
export const closeDisarm = () => useAlarm.setState({ disarming: false })
/** Closes the window of the current alert; it comes back when the alarm changes state. */
export const dismissAlert = () => useAlarm.setState((s) => ({ dismissed: s.alarm?.state.since ?? null }))
