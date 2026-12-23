import type { PaddockConfig } from '../config/schema'

/**
 * Automations: schedules ("pool pump from 6 to 8") and modes ("Leaving": a button that sets several devices).
 * A schedule can carry conditions ("at sunset, only if nobody is home"): all of them, or one of them
 * (`match`), must hold when it fires.
 * Sensors declared in paddock.yaml (a presence detector, a person seen by a camera) can start a schedule
 * or be one of its conditions.
 * They are kept and run by the Paddock integration in Home Assistant; the interface only edits them.
 * The same shapes are checked on that side in custom_components/paddock/automations_model.py: change both.
 */

/** 0 = Monday … 6 = Sunday */
export type Weekday = 0 | 1 | 2 | 3 | 4 | 5 | 6

export type Trigger =
  /** A button in the interface */
  | { type: 'manual' }
  /** At `at` ("06:00"); with `end`, what was switched on is switched off then */
  | { type: 'time'; at: string; end?: string; days?: Weekday[] }
  /** `offset` minutes after (negative: before) sunrise or sunset */
  | { type: 'sun'; event: 'sunrise' | 'sunset'; offset: number; days?: Weekday[] }
  /** The last person leaves home / the first person comes back */
  | { type: 'presence'; event: 'everyone_left' | 'someone_arrived'; days?: Weekday[] }
  /** A sensor of paddock.yaml turns on (it detects) or off; with `for`, once it has stayed so for that many minutes */
  | { type: 'sensor'; entity: string; event: 'on' | 'off'; for?: number; days?: Weekday[] }

/** What a condition can ask of a device: lights and switches are on or off, shutters and the gate open or closed. */
export type DeviceState = 'on' | 'off' | 'open' | 'closed'

/** What has to be true when the trigger fires, or nothing happens. At most one of each kind, except devices and sensors. */
export type Condition =
  /** Counted over the people of paddock.yaml */
  | { type: 'presence'; state: 'nobody_home' | 'someone_home' }
  /** The sun above or below the horizon */
  | { type: 'sun'; state: 'day' | 'night' }
  /** From `after` to `before` ("22:00" to "06:00" goes through midnight) */
  | { type: 'time'; after: string; before: string }
  /** A device of paddock.yaml in a given state; one condition per device */
  | { type: 'device'; entity: string; state: DeviceState }
  /** A sensor of paddock.yaml on (it detects) or off; one condition per sensor */
  | { type: 'sensor'; entity: string; state: 'on' | 'off' }

export type ConditionKind = Condition['type']
/** The kinds an automation has at most once. */
export type SingleConditionKind = Exclude<ConditionKind, 'device' | 'sensor'>
export type DeviceCondition = Extract<Condition, { type: 'device' }>
export type SensorCondition = Extract<Condition, { type: 'sensor' }>

export type ActionKind = 'on' | 'off' | 'open' | 'close' | 'position' | 'brightness' | 'scene' | 'heat' | 'auto'

export interface AutomationAction {
  entity: string
  do: ActionKind
  /** Shutter position in % (do: position), brightness of a light in % (do: brightness), or the temperature asked of the heating in °C (do: heat) */
  value?: number
  /** Preset asked of the heating (do: heat): "comfort", "eco"… Absent = the one it has. */
  preset?: string
}

/** What an automation sets on a device, besides the device itself. */
export type ActionChoice = Omit<AutomationAction, 'entity'>

/** Temperatures an automation may ask of the heating (°C); the editor keeps to what the thermostat accepts. */
export const HEAT_RANGE = { min: 5, max: 35, step: 0.5 }

export interface Automation {
  /** Given by Home Assistant when first saved */
  id?: string
  name: string
  icon: string
  enabled: boolean
  trigger: Trigger
  /** What must hold when the trigger fires; never on a mode. Absent = none. */
  conditions?: Condition[]
  /** 'any': one condition holding is enough. Absent or 'all': every one of them. */
  match?: 'all' | 'any'
  actions: AutomationAction[]
  /** Turn the lights and switches it turns on off after this many minutes; null or absent: never. */
  offAfter?: number | null
  /** ISO time of the last run */
  last_run?: string
}

/** A device an automation can act on, with the choices offered for it. */
export interface AutomatableDevice {
  entity: string
  name: string
  /** Room or family, for grouping in the editor */
  group: string
  icon: string
  kind: 'light' | 'switch' | 'cover' | 'scene' | 'gate' | 'climate'
  choices: ActionKind[]
}

/** A sensor automations may listen to or ask about: on = it detects, off = it does not. */
export interface AutomationSensor {
  entity: string
  name: string
  icon: string
  /** Its two states in words ("Open" / "Closed" for a door); absent = the interface's own ("Detected" / "Nothing") */
  on?: string
  off?: string
}

/** Minutes offered for "once it has stayed so for…" (0 = at once), and the most the integration accepts. */
export const SENSOR_DELAYS = [0, 1, 5, 15, 30] as const
export const MAX_SENSOR_DELAY = 120

/**
 * Sensors of the configuration that automations may use: those listed for them (`automations.sensors`),
 * the presence detectors shown on the light tiles, and the "person" sensors of the cameras.
 * Nothing else: a screen cannot make an automation watch a sensor paddock.yaml does not name.
 * `names` builds the names of those that have none of their own, from the light (or its room) or the camera.
 */
export function automationSensors(config: PaddockConfig, names: { presence: (place: string) => string; person: (camera: string) => string }): AutomationSensor[] {
  const out: AutomationSensor[] = []
  for (const s of config.automations?.sensors ?? []) out.push({ entity: s.entity, name: s.name, icon: s.icon ?? 'sensors', on: s.on, off: s.off })
  for (const light of config.lighting.lights) {
    if (!light.presence) continue
    // named after its light, or after the room when several lights of that room share it
    const shared = config.lighting.lights.filter((other) => other.presence === light.presence).length > 1
    out.push({ entity: light.presence, name: names.presence(shared ? light.room : light.name), icon: 'sensor_occupied' })
  }
  for (const camera of config.cameras?.list ?? []) if (camera.person) out.push({ entity: camera.person, name: names.person(camera.name), icon: 'directions_walk' })
  const seen = new Set<string>()
  // the first mention wins: a sensor named in automations.sensors keeps that name
  return out.filter((s) => !seen.has(s.entity) && seen.add(s.entity))
}

/** Shutter positions offered in the editor, besides open and closed. */
export const COVER_POSITIONS = [20, 50] as const

/** "Turn off after" choices offered in the editor, in minutes (besides never). */
export const OFF_AFTER_CHOICES = [1, 5, 15, 30] as const
/** Brightness (%) an automation may ask of a light that can dim; the editor steps by `step`, from `start`. */
export const BRIGHTNESS_RANGE = { min: 5, max: 100, step: 5, start: 50 }

/**
 * Devices of the configuration that automations may use: the heating, lights, shutters, scenes, outdoor devices, the amplifier.
 * A gate or garage door can be closed, never opened: nothing opens the house on its own. Only a cover can be
 * closed (one pulse of a switch, a script or a button would open it), the same rule as `allowed_entities` in the integration.
 * `groups` names the families that have no room of their own.
 */
export function automatableDevices(
  config: PaddockConfig,
  groups: { heating: string; scenes: string; outdoor: string; cinema: string; gate: string },
  /** Can this light entity be set to a brightness? Home Assistant knows; by default, any `light.` entity can. */
  canDim: (entity: string) => boolean = (entity) => entity.startsWith('light.'),
): AutomatableDevice[] {
  const out: AutomatableDevice[] = []
  const climate = config.home.climate
  // what "auto" means, and whether it takes a temperature or a preset, is the thermostat's: the editor asks it
  if (climate?.entity.startsWith('climate.')) out.push({ entity: climate.entity, name: climate.name, group: groups.heating, icon: 'thermostat', kind: 'climate', choices: ['heat', 'auto', 'off'] })
  for (const light of config.lighting.lights) {
    const dimmable = light.dimmable !== false && canDim(light.entity)
    out.push({ entity: light.entity, name: light.name, group: light.room, icon: light.icon, kind: 'light', choices: dimmable ? ['on', 'brightness', 'off'] : ['on', 'off'] })
  }
  for (const cover of config.covers) out.push({ entity: cover.entity, name: cover.name, group: cover.group, icon: 'blinds', kind: 'cover', choices: ['open', 'position', 'close'] })
  for (const scene of config.lighting.scenes) out.push({ entity: scene.entity, name: scene.name, group: groups.scenes, icon: scene.icon, kind: 'scene', choices: ['scene'] })
  const outdoor = [...(config.outdoor?.poolDevice ? [config.outdoor.poolDevice] : []), ...(config.outdoor?.poolDevices ?? []), ...(config.outdoor?.devices ?? [])]
  // a tile that only reads a state (a pump with its own mode) cannot be switched on or off
  for (const device of outdoor.filter((d) => !/^(binary_)?sensor\./.test(d.entity))) out.push({ entity: device.entity, name: device.name, group: groups.outdoor, icon: device.icon, kind: 'switch', choices: ['on', 'off'] })
  const cinema = config.home.cinema
  if (cinema) out.push({ entity: cinema.amplifier, name: groups.cinema, group: groups.cinema, icon: 'speaker', kind: 'switch', choices: ['on', 'off'] })
  // every gate command leaves the other families: it can only be closed, and only a cover can be
  const gates = [...(config.home.gate ? [{ entity: config.home.gate.entity, name: config.home.gate.name }] : []), ...(config.home.gates ?? []).map((g) => ({ entity: g.command, name: g.name }))]
  const gateEntities = new Set(gates.map((g) => g.entity))
  const seen = new Set<string>()
  const unique = out.filter((d) => !gateEntities.has(d.entity) && !seen.has(d.entity) && seen.add(d.entity))
  for (const gate of gates) {
    if (gate.entity.startsWith('cover.') && !seen.has(gate.entity)) {
      seen.add(gate.entity)
      unique.push({ entity: gate.entity, name: gate.name, group: groups.gate, icon: 'garage_home', kind: 'gate', choices: ['close'] })
    }
  }
  return unique
}

/** A new automation, ready for the editor. */
export function newAutomation(kind: 'mode' | 'schedule'): Automation {
  return kind === 'mode'
    ? { name: '', icon: 'bolt', enabled: true, trigger: { type: 'manual' }, actions: [] }
    : { name: '', icon: 'schedule', enabled: true, trigger: { type: 'time', at: '07:00' }, actions: [] }
}

/** Modes are run by hand; everything else runs by itself. */
export const isMode = (a: Automation) => a.trigger.type === 'manual'

/** Sets, changes or removes (do: null) what an automation does with one device. */
export function withAction(a: Automation, entity: string, action: ActionChoice | null): Automation {
  const others = a.actions.filter((x) => x.entity !== entity)
  if (!action) return { ...a, actions: others }
  const next: AutomationAction = { entity, do: action.do }
  if (action.value !== undefined && (action.do === 'position' || action.do === 'brightness' || action.do === 'heat')) next.value = action.value
  if (action.preset && action.do === 'heat') next.preset = action.preset
  return { ...a, actions: [...others, next] }
}

/** A temperature the heating can be asked for: on the half degree, within what automations accept. */
export const heatTemperature = (value: number, min = HEAT_RANGE.min, max = HEAT_RANGE.max) =>
  Math.max(Math.max(min, HEAT_RANGE.min), Math.min(Math.min(max, HEAT_RANGE.max), Math.round(value / HEAT_RANGE.step) * HEAT_RANGE.step))

export const actionFor = (a: Automation, entity: string) => a.actions.find((x) => x.entity === entity) ?? null

/** Same choice in the editor? (a position is one choice per value) */
export const sameAction = (a: AutomationAction | null, kind: ActionKind, value?: number) =>
  !!a && a.do === kind && ((kind !== 'position' && kind !== 'brightness') || a.value === value)

export function withDay(trigger: Trigger, day: Weekday): Trigger {
  if (trigger.type === 'manual') return trigger
  const days = trigger.days ?? []
  const next = days.includes(day) ? days.filter((d) => d !== day) : [...days, day].sort()
  // all seven = every day = no restriction
  return { ...trigger, days: next.length === 7 || next.length === 0 ? undefined : next }
}

/** The whole week when no day is chosen. */
export const activeDays = (trigger: Trigger): Weekday[] => (trigger.type === 'manual' ? [] : trigger.days?.length ? trigger.days : [0, 1, 2, 3, 4, 5, 6])

const CONDITION_KINDS: ConditionKind[] = ['presence', 'sun', 'time', 'device', 'sensor']
/** The kinds there can be several of: one per device, one per sensor. */
const MANY: ConditionKind[] = ['device', 'sensor']

/** Devices a single automation may look at, and as many sensors. */
export const MAX_DEVICE_CONDITIONS = 8
export const MAX_SENSOR_CONDITIONS = 8

/**
 * Conditions that make sense with a trigger: none for a button, and never the trigger's own kind
 * ("when everyone has left, if nobody is home" says nothing; "at 7, between 6 and 8" neither).
 * Devices and sensors always do: a schedule started by one sensor can ask about another.
 */
export const conditionKinds = (trigger: Trigger): ConditionKind[] =>
  trigger.type === 'manual' ? [] : CONDITION_KINDS.filter((kind) => MANY.includes(kind) || kind !== trigger.type)

export const conditionOf = <K extends SingleConditionKind>(a: Automation, kind: K) => (a.conditions?.find((c) => c.type === kind) as Extract<Condition, { type: K }> | undefined) ?? null

const inOrder = (conditions: Condition[]) => [...conditions].sort((x, y) => CONDITION_KINDS.indexOf(x.type) - CONDITION_KINDS.indexOf(y.type))

/** Sets, changes or removes (null) the condition of one kind; they stay in the same order whatever the order of the presses. */
export function withCondition(a: Automation, kind: SingleConditionKind, condition: Condition | null): Automation {
  return { ...a, conditions: inOrder([...(a.conditions ?? []).filter((c) => c.type !== kind), ...(condition ? [condition] : [])]) }
}

/** States a condition can ask of a device; none for a scene, which has no state. */
// the heating is "on" in any mode but off
export const conditionStates = (device: AutomatableDevice): DeviceState[] => (device.kind === 'scene' ? [] : device.kind === 'cover' || device.kind === 'gate' ? ['open', 'closed'] : ['on', 'off'])

export const deviceConditions = (a: Automation) => (a.conditions ?? []).filter((c): c is DeviceCondition => c.type === 'device')

export const deviceConditionFor = (a: Automation, entity: string) => deviceConditions(a).find((c) => c.entity === entity) ?? null

/** Sets, changes or removes (null) what an automation asks of one device. */
export function withDeviceCondition(a: Automation, entity: string, state: DeviceState | null): Automation {
  const kept = (a.conditions ?? []).map((c) => (c.type === 'device' && c.entity === entity ? null : c))
  const at = kept.indexOf(null)
  const next: Condition | null = state ? { type: 'device', entity, state } : null
  // a changed state stays where it was, a new device goes last
  const list = at >= 0 ? kept.map((c, index) => (index === at ? next : c)) : [...kept, next]
  return { ...a, conditions: inOrder(list.filter((c): c is Condition => c !== null)) }
}

export const sensorConditions = (a: Automation) => (a.conditions ?? []).filter((c): c is SensorCondition => c.type === 'sensor')

export const sensorConditionFor = (a: Automation, entity: string) => sensorConditions(a).find((c) => c.entity === entity) ?? null

/** Sets, changes or removes (null) what an automation asks of one sensor. */
export function withSensorCondition(a: Automation, entity: string, state: 'on' | 'off' | null): Automation {
  const kept = (a.conditions ?? []).map((c) => (c.type === 'sensor' && c.entity === entity ? null : c))
  const at = kept.indexOf(null)
  const next: Condition | null = state ? { type: 'sensor', entity, state } : null
  const list = at >= 0 ? kept.map((c, index) => (index === at ? next : c)) : [...kept, next]
  return { ...a, conditions: inOrder(list.filter((c): c is Condition => c !== null)) }
}

/** All of them, or one is enough; only means something from two conditions on. */
export const matchOf = (a: Automation): 'all' | 'any' => (a.match === 'any' && (a.conditions?.length ?? 0) >= 2 ? 'any' : 'all')

/** Changes when it runs; conditions the new trigger has no use for go away. */
export function withTrigger(a: Automation, trigger: Trigger): Automation {
  const kinds = conditionKinds(trigger)
  return { ...a, trigger, conditions: (a.conditions ?? []).filter((c) => kinds.includes(c.type)) }
}

export type AutomationProblem = 'name' | 'actions' | 'time' | 'end' | 'sensor' | 'condition' | 'conditions'

const CLOCK = /^([01]\d|2[0-3]):[0-5]\d$/

/** What stops an automation from being saved (the integration checks again). */
export function automationProblems(a: Automation): AutomationProblem[] {
  const out: AutomationProblem[] = []
  if (!a.name.trim()) out.push('name')
  if (!a.actions.length) out.push('actions')
  if (a.trigger.type === 'time') {
    if (!CLOCK.test(a.trigger.at)) out.push('time')
    if (a.trigger.end !== undefined && (!CLOCK.test(a.trigger.end) || a.trigger.end === a.trigger.at)) out.push('end')
  }
  if (a.trigger.type === 'sensor' && !a.trigger.entity) out.push('sensor')
  const between = conditionOf(a, 'time')
  if (between && (!CLOCK.test(between.after) || !CLOCK.test(between.before) || between.after === between.before)) out.push('condition')
  if (deviceConditions(a).length > MAX_DEVICE_CONDITIONS || sensorConditions(a).length > MAX_SENSOR_CONDITIONS) out.push('conditions')
  return out
}

/** Automations that do something with this device. */
export const automationsFor = (list: Automation[], entity: string) => list.filter((a) => a.actions.some((x) => x.entity === entity))

/** Modes first, then by time of day, then the others; same order on every screen. */
export function sortAutomations(list: Automation[]): Automation[] {
  const rank = (a: Automation) => (a.trigger.type === 'manual' ? '0' : a.trigger.type === 'time' ? `1${a.trigger.at}` : a.trigger.type === 'sun' ? `2${a.trigger.event}` : a.trigger.type === 'presence' ? '3' : '4')
  return [...list].sort((a, b) => rank(a).localeCompare(rank(b)) || a.name.localeCompare(b.name))
}
