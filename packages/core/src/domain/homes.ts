import { homeAddress } from '../config/address'
import type { MultiHomeConfig } from '../config/schema'
import type { Alert } from './alerts'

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
