/**
 * The alarm of the home, as the interface sees it. It is kept and run by the Paddock integration in
 * Home Assistant: the same shapes are described in custom_components/paddock/alarm_model.py — change both.
 */

/** disarmed → arming (exit delay) → armed → pending (entry delay) → triggered → armed again. */
export type AlarmStatus = 'disarmed' | 'arming' | 'armed' | 'pending' | 'triggered'

export interface AlarmSettings {
  /** Sensors of paddock.yaml that set it off once armed (those automations can use) */
  sensors: string[]
  /** Seconds between "arm" and armed: the time to leave */
  exit: number
  /** Seconds between a detection and the alarm: the time to type the code */
  entry: number
  /** Minutes it stays set off, before it is armed again */
  duration: number
  /** Armed by itself when the last person leaves home */
  auto_arm: boolean
  /** A trial: it goes through its states and writes its history, and nothing else happens */
  silent: boolean
}

export interface AlarmState {
  state: AlarmStatus
  /** ISO time it entered this state */
  since: string
  /** ISO time this state ends by itself (arming, pending, triggered) */
  until?: string
  /** The sensor that detected something (pending, triggered) */
  sensor?: string
}

export interface AlarmLogLine {
  at: string
  /** A state it entered, or: ended (the alarm stopped by itself), wrong_code, auto (armed by itself) */
  what: AlarmStatus | 'ended' | 'wrong_code' | 'auto'
  sensor?: string
}

export interface Alarm {
  settings: AlarmSettings
  /** A code is asked to disarm. The code itself never leaves Home Assistant. */
  has_code: boolean
  state: AlarmState
  log: AlarmLogLine[]
  /** ISO time until which the keypad is refused, after too many wrong codes */
  locked_until: string | null
}

/** Delays and durations offered in the settings (the integration accepts any whole number within its limits). */
export const EXIT_DELAYS = [0, 30, 60, 120, 300, 600] as const
export const ENTRY_DELAYS = [0, 15, 30, 60] as const
export const ALARM_DURATIONS = [1, 3, 5, 10] as const

export const CODE_LENGTH = { min: 4, max: 8 }
export const isAlarmCode = (code: string) => /^\d{4,8}$/.test(code)

/** Someone has to look at it now: the entry delay is running, or it has gone off. */
export const alarmAsksForCode = (state: AlarmState) => state.state === 'pending' || state.state === 'triggered'

/** Whole seconds before the current state ends by itself; null for a state that lasts (disarmed, armed). */
export function secondsLeft(state: AlarmState, now: number): number | null {
  if (!state.until) return null
  return Math.max(0, Math.ceil((Date.parse(state.until) - now) / 1000))
}

/** "1:05", "0:09": a delay as read on a clock. */
export const countdown = (seconds: number) => `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, '0')}`

/** Adds the sensor to those that set the alarm off, or removes it. */
export function withAlarmSensor(settings: AlarmSettings, entity: string): AlarmSettings {
  const sensors = settings.sensors.includes(entity) ? settings.sensors.filter((s) => s !== entity) : [...settings.sensors, entity]
  return { ...settings, sensors }
}

/** Seconds until the keypad answers again; 0 when it is not locked. */
export const lockedFor = (alarm: Pick<Alarm, 'locked_until'>, now: number) => (alarm.locked_until ? Math.max(0, Math.ceil((Date.parse(alarm.locked_until) - now) / 1000)) : 0)
