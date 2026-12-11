import { create } from 'zustand'
import { useShallow } from 'zustand/react/shallow'
import { currentRoomText, readingText, robotAlerts, robotKindCall, robotKinds, robotLevelCall, robotLevels, toggleZone, fixChoice, modeChoiceOf, modeOptionOf, robotDockCall, robotModeCall, robotPauseCall, robotSetModeCall, robotStartCall, toRobot, type ModeChoice, type Robot, type RobotConfig } from '@paddock/core'
import { ha } from '../ha'
import { hasMessage, t } from '../i18n'
import { useHass } from './hass.store'
import { createHold } from './hold'

/** Rooms ticked for the next run, per robot entity. */
export const useRoomSelection = create<Record<string, string[]>>()(() => ({}))
const modeHeld = createHold<string>()
/** Mode chosen for the next run, per robot entity (until it starts). */
const useNextMode = create<Record<string, ModeChoice>>()(() => ({}))

/** While the robot works, the picker shows (and changes) its current mode. */
const isBusy = (r: Robot) => ['cleaning', 'paused', 'returning'].includes(r.state)

/** Generic robots (no `modes` grid): the kind and the level prepared for the next run, per robot entity. */
const useNextGeneric = create<Record<string, { kind?: string; level?: string }>>()(() => ({}))

export interface GenericPicker {
  kinds: { id: string; label: string }[]
  levels: { id: string; label: string }[]
  kind: string | null
  level: string | null
  /** The room the robot is in, when the robot says it. */
  room: string | null
}

/**
 * What a robot without a `modes` grid offers: its kinds (from `kinds`, when declared) and its levels (its own fan
 * speeds). Shows the prepared choice while idle, the robot's own while it works.
 */
/** Readings and attention sensors of a robot, as text; each part is null when not configured or unknown. */
export interface RobotReadings {
  progress: string | null
  area: string | null
  alerts: string[]
}

export function useRobotReadings(cfg: RobotConfig): RobotReadings {
  const ids = cfg.alerts ?? []
  // Two selections: a list built inside a selector is never "the same" twice, which would re-render forever.
  const [progress, area] = useHass(useShallow((s) => [cfg.progress ? s.entities[cfg.progress] : undefined, cfg.cleanedArea ? s.entities[cfg.cleanedArea] : undefined]))
  const alerts = useHass(useShallow((s) => ids.map((id) => s.entities[id])))
  return { progress: readingText(progress), area: readingText(area), alerts: robotAlerts(alerts) }
}

export function useGenericPicker(cfg: RobotConfig, r: Robot): GenericPicker {
  const [vacuum, kindsEntity, roomEntity] = useHass(useShallow((s) => [s.entities[cfg.entity], cfg.kinds ? s.entities[cfg.kinds] : undefined, cfg.currentRoom ? s.entities[cfg.currentRoom] : undefined]))
  const next = useNextGeneric((s) => s[cfg.entity])
  const busy = isBusy(r)
  const levels = robotLevels(vacuum).map((id) => {
    // brands spell the same speed differently ("Max+", "Smart Mode", "quiet"): one key for all of them
    const key = `robot.fan.${id.toLowerCase().replace(/\+/g, '_plus').replace(/[^a-z0-9]+/g, '_').replace(/^_|_$/g, '')}`
    return { id, label: cfg.modeLabels?.[id] ?? (hasMessage(key) ? t(key) : id) }
  })
  const kinds = robotKinds(cfg, kindsEntity)
  const currentLevel = typeof vacuum?.attributes.fan_speed === 'string' ? vacuum.attributes.fan_speed : null
  const currentKind = kindsEntity && kindsEntity.state !== 'unavailable' ? kindsEntity.state : null
  return {
    kinds,
    levels,
    kind: busy ? currentKind : (next?.kind ?? currentKind),
    level: busy ? currentLevel : (next?.level ?? currentLevel),
    room: currentRoomText(roomEntity),
  }
}

/** Mode shown in the picker: the robot's own while it works, otherwise the one prepared for the next run. */
export function useModeChoice(cfg: RobotConfig, r: Robot): ModeChoice | null {
  const next = useNextMode((s) => s[cfg.entity])
  const grid = cfg.modes
  if (!grid) return null
  const current = modeChoiceOf(grid, r.mode)
  if (isBusy(r)) return current
  return fixChoice(grid, next ?? grid.default ?? current ?? { kind: grid.kinds[0].id, level: grid.levels[0].id }, r.modes)
}

export function useRobot(cfg: RobotConfig): Robot {
  const [e, battery, mode, error] = useHass(useShallow((s) => [s.entities[cfg.entity], cfg.battery ? s.entities[cfg.battery] : undefined, cfg.mode ? s.entities[cfg.mode] : undefined, cfg.error ? s.entities[cfg.error] : undefined]))
  const heldMode = modeHeld.useValue(cfg.entity)
  const robot = toRobot(cfg, e, battery, mode, error)
  return heldMode ? { ...robot, mode: heldMode } : robot
}

export const robots = {
  toggleRoom(cfg: RobotConfig, area: string) {
    useRoomSelection.setState((s) => {
      const current = s[cfg.entity] ?? []
      return { [cfg.entity]: current.includes(area) ? current.filter((a) => a !== area) : [...current, area] }
    })
  },
  toggleZone(cfg: RobotConfig, zone: string) {
    const rooms = cfg.zones?.find((z) => z.id === zone)?.rooms ?? []
    useRoomSelection.setState((s) => ({ [cfg.entity]: toggleZone(rooms, s[cfg.entity] ?? []) }))
  },
  clearRooms: (cfg: RobotConfig) => useRoomSelection.setState({ [cfg.entity]: [] }),
  /** Sets the prepared mode first when it differs from the robot's, then starts. The next run goes back to the default mode. */
  async start(cfg: RobotConfig, r: Robot, choice: ModeChoice | null) {
    const rooms = useRoomSelection.getState()[cfg.entity] ?? []
    if (rooms.length) robots.clearRooms(cfg)
    const option = cfg.mode && cfg.modes && choice && !isBusy(r) ? modeOptionOf(cfg.modes, choice, r.modes) : null
    if (cfg.mode && option && option !== r.mode) {
      modeHeld.hold(cfg.entity, option, 4000)
      if (!(await ha.call(robotSetModeCall(cfg.mode, option)))) return
    }
    const prepared = useNextGeneric.getState()[cfg.entity]
    if (!cfg.modes && prepared) {
      const entities = useHass.getState().entities
      const kindNow = cfg.kinds ? entities[cfg.kinds]?.state : undefined
      const levelNow = entities[cfg.entity]?.attributes.fan_speed
      if (cfg.kinds && prepared.kind && prepared.kind !== kindNow && !(await ha.call(robotKindCall(cfg.kinds, prepared.kind)))) return
      if (prepared.level && prepared.level !== levelNow && !(await ha.call(robotLevelCall(cfg, prepared.level)))) return
      useNextGeneric.setState((s) => {
        const { [cfg.entity]: _, ...rest } = s
        return rest
      }, true)
    }
    useNextMode.setState((s) => {
      const { [cfg.entity]: _, ...rest } = s
      return rest
    }, true)
    ha.call(robotStartCall(cfg, rooms))
  },
  /** Generic picker change: prepared for the next run, or sent at once while the robot works. */
  setGeneric(cfg: RobotConfig, r: Robot, change: { kind?: string; level?: string }) {
    if (!isBusy(r)) return useNextGeneric.setState((s) => ({ [cfg.entity]: { ...s[cfg.entity], ...change } }))
    if (change.kind && cfg.kinds) ha.call(robotKindCall(cfg.kinds, change.kind))
    if (change.level) ha.call(robotLevelCall(cfg, change.level))
  },
  /** Picker change: prepared for the next run, or sent at once while the robot works. */
  setMode(cfg: RobotConfig, r: Robot, choice: ModeChoice) {
    if (!cfg.mode || !cfg.modes) return
    const fixed = fixChoice(cfg.modes, choice, r.modes)
    if (!isBusy(r)) return useNextMode.setState({ [cfg.entity]: fixed })
    const option = modeOptionOf(cfg.modes, fixed, r.modes)
    if (!option || option === r.mode) return
    modeHeld.hold(cfg.entity, option, 4000)
    ha.call(robotSetModeCall(cfg.mode, option))
  },
  pause: (cfg: RobotConfig, r: Robot) => ha.call(robotPauseCall(cfg, r)),
  dock: (cfg: RobotConfig) => ha.call(robotDockCall(cfg)),
  nextMode(cfg: RobotConfig, r: Robot) {
    const call = robotModeCall(cfg, r)
    if (!call) return
    modeHeld.hold(cfg.entity, String(call.data!.option), 4000)
    ha.call(call)
  },
}
