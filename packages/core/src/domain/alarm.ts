import { isAvailable, type HassEntities, type HassEntity } from '../ha/types'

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
  /** Armed by itself when the last person of paddock.yaml has left `zone` */
  auto_arm: boolean
  /** Disarmed by itself when the first person of paddock.yaml comes into `zone` (only with auto_arm, and only an alarm armed by itself) */
  auto_disarm: boolean
  /** A zone of Home Assistant, drawn on its map (zone.home by default): inside it nobody arms the alarm */
  zone: string
  /** Only the people Home Assistant can place count; by default someone it cannot place keeps it from arming */
  ignore_untracked: boolean
  /** A trial: it goes through its states and writes its history, and makes no noise */
  silent: boolean
  /** Phones of the Home Assistant app told about a detection, the alarm, arming by itself (`notify.mobile_app_…` services) */
  notify?: string[]
}

/** A phone of the Home Assistant app the alarm can tell. */
export interface AlarmNotifier {
  service: string
  name: string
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
  /**
   * A state it entered, or: ended (the alarm stopped by itself), wrong_code, auto (armed by itself),
   * auto_blocked (everyone placed had left the zone, but someone could not be placed: it did not arm)
   */
  what: AlarmStatus | 'ended' | 'wrong_code' | 'auto' | 'auto_disarm' | 'auto_blocked'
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
  /** The phones it can tell; absent with an integration older than 0.12.0 */
  notifiers?: AlarmNotifier[]
}

/** Adds the phone to those told, or removes it. */
export function withAlarmNotifier(settings: AlarmSettings, service: string): AlarmSettings {
  const notify = settings.notify ?? []
  return { ...settings, notify: notify.includes(service) ? notify.filter((s) => s !== service) : [...notify, service] }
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

// ---------- where people are, with respect to the zone (the same rules as alarm_model.whereabouts) ----------

export type Whereabouts = 'inside' | 'outside' | 'unknown'

const num = (value: unknown) => (typeof value === 'number' && Number.isFinite(value) ? value : null)

function circle(zone: HassEntity | undefined): [number, number, number] | null {
  const a = zone?.attributes ?? {}
  const lat = num(a.latitude)
  const lon = num(a.longitude)
  const radius = num(a.radius)
  return lat !== null && lon !== null && radius !== null ? [lat, lon, radius] : null
}

/** Metres between two points of the globe. */
export function distanceMeters(lat1: number, lon1: number, lat2: number, lon2: number): number {
  const rad = (d: number) => (d * Math.PI) / 180
  const a = Math.sin(rad(lat2 - lat1) / 2) ** 2 + Math.cos(rad(lat1)) * Math.cos(rad(lat2)) * Math.sin(rad(lon2 - lon1) / 2) ** 2
  return 2 * 6_371_000 * Math.asin(Math.sqrt(a))
}

/**
 * Where a person is with respect to the chosen zone. With a position (a phone's GPS), the distance decides, its
 * accuracy counting towards inside; without one, the zone Home Assistant names (the smallest one the person is in,
 * so "home" inside a wider zone is inside). No tracker, "unknown", "unavailable": unknown.
 */
export function whereabouts(person: HassEntity | undefined, zoneId: string, entities: HassEntities): Whereabouts {
  if (!person || !isAvailable(person) || person.state === 'unknown' || person.state === '') return 'unknown'
  const zone = circle(entities[zoneId])
  if (!zone) return 'unknown'
  const [lat, lon, radius] = zone
  const plat = num(person.attributes.latitude)
  const plon = num(person.attributes.longitude)
  if (plat !== null && plon !== null) {
    const accuracy = Math.min(num(person.attributes.gps_accuracy) ?? 0, radius)
    return distanceMeters(lat, lon, plat, plon) - accuracy <= radius ? 'inside' : 'outside'
  }
  if (person.state === 'not_home') return 'outside'
  const named = Object.values(entities).find(
    (e) =>
      e.entity_id.startsWith('zone.') &&
      ((person.state === 'home' && e.entity_id === 'zone.home') || String(e.attributes.friendly_name ?? '').toLowerCase() === person.state.toLowerCase()),
  )
  if (!named) return 'outside'
  if (named.entity_id === zoneId) return 'inside'
  const small = circle(named)
  return small && distanceMeters(lat, lon, small[0], small[1]) <= radius ? 'inside' : 'outside'
}

/** Can the alarm arm by itself now? null when it can; else why not. */
export function mayArm(places: Whereabouts[], ignoreUntracked: boolean): 'inside' | 'unknown' | 'nobody' | null {
  if (places.includes('inside')) return 'inside'
  if (places.includes('unknown') && !ignoreUntracked) return 'unknown'
  if (!places.includes('outside')) return 'nobody'
  return null
}

/** The device classes of a contact on something that opens (`OPENING_CLASSES` in alarm_model.py). */
const OPENING_CLASSES = ['door', 'window', 'garage_door', 'opening']

/**
 * Among the sensors of the alarm, the doors and windows open now. The alarm only reacts to a change, so one left
 * open would not set it off: whoever arms it is told first.
 */
export function openForAlarm(sensors: string[], entities: HassEntities): string[] {
  return sensors.filter((id) => entities[id]?.state === 'on' && OPENING_CLASSES.includes(String(entities[id]?.attributes.device_class)))
}
