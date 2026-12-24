import { homeAddress } from '../config/address'
import type { MultiHomeConfig, PaddockConfig } from '../config/schema'
import type { HassEntities } from '../ha/types'
import { buildAlerts, type Alert } from './alerts'
import { gateEntries, minutesOpen, toGateView } from './gate'
import { nobodyHome, openingsStatus, readOpenings } from './openings'
import { toPerson } from './people'

/** The second home: its name and the origin of its Home Assistant. */
export interface OtherHome {
  name: string
  url: string
}

/** Null without the block, or when its address is not the one of a Home Assistant: no switcher then. */
export function otherHome(multi?: MultiHomeConfig): OtherHome | null {
  const first = multi?.others?.[0]
  const url = first && typeof first.url === 'string' ? homeAddress(first.url) : null
  return first && url ? { name: first.name, url } : null
}

/** A page opened from the device's own home, which goes back there by itself. */
export const isVisit = (search: string) => new URLSearchParams(search).get('visit') === '1'

/** The other home's Paddock. Going back from a visit is not itself a visit. */
export const switchUrl = (home: OtherHome, visiting: boolean) => `${home.url}/local/paddock.html${visiting ? '' : '?visit=1'}`

/** A visit left alone this long comes back. */
export const VISIT_MS = 5 * 60_000

/** A page served in https may not call an http address: asking would always fail. */
export const canProbe = (pageProtocol: string, url: string) => !(pageProtocol === 'https:' && url.startsWith('http:'))

/** null: the other home was checked and is calm. */
export type HomeDot = 'alarm' | 'unreachable' | 'event' | null

export function homeDot({ connected, alarm, alerts, unseen }: { connected: boolean; alarm: boolean; alerts: number; unseen: boolean }): HomeDot {
  if (alarm) return 'alarm'
  if (!connected) return 'unreachable'
  return alerts > 0 || unseen ? 'event' : null
}

/** The alerts that light the dot: what happens in the home. Weather, prices and batteries would keep it lit for days. */
export const watchedAlerts = (alerts: Alert[]) => alerts.filter((a) => a.kind === 'openings' || a.kind === 'gate-open' || a.kind === 'person').length

/** The sensors that say someone is there: the home page's own, or else the cameras'. */
const watchedPeople = (config: PaddockConfig) =>
  config.home.alerts.people ?? (config.cameras?.list ?? []).filter((c) => c.person).map((c) => ({ name: c.name, sensor: c.person! }))

/** Someone seen right now: the dot then stays until that home is visited. */
export const personSeen = (config: PaddockConfig, entities: HassEntities): boolean =>
  watchedPeople(config).some((p) => entities[p.sensor]?.state === 'on')

/** How many things of the other home light its dot, from its own settings and entities. */
export function otherHomeAlerts(config: PaddockConfig, entities: HassEntities, now: number): number {
  const empty = nobodyHome(config.people.map((p) => toPerson(p, entities[p.entity])))
  const openings = openingsStatus(readOpenings(config.home.openings ?? [], entities), empty).alert
  const gates = gateEntries(config.home).map((cfg) => {
    const of = (id?: string) => (id ? entities[id] : undefined)
    const view = toGateView(cfg, { command: of(cfg.command), sensor: of(cfg.sensor), hold: of(cfg.hold), pedestrianHold: of(cfg.pedestrianHold), pedestrian: of(cfg.pedestrian), pedestrianSensor: of(cfg.pedestrianSensor), pressedAt: null, now })
    const openMinutes = view.state === 'open' && view.openSince !== null ? minutesOpen(view, now) : null
    return { name: cfg.name, openMinutes, alertAfter: view.alertAfterMinutes }
  })
  const people = watchedPeople(config)
  return watchedAlerts(buildAlerts({ entities, config: { ...config.home.alerts, people }, offline: [], openings, gates }))
}

/** A visit nobody has touched for a while: time to go back home. */
export const visitOver = (search: string, lastTouch: number, now: number): boolean => isVisit(search) && now - lastTouch > VISIT_MS
