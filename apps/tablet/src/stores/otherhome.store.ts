import { create } from 'zustand'
import {
  canProbe,
  HomeAssistant,
  homeDot,
  loadOtherCredentials,
  otherHome,
  otherHomeAlerts,
  personSeen,
  ringSeen,
  signInElsewhere,
  validateConfig,
  type Alarm,
  type HassEntities,
  type HomeDot,
  type OtherHome,
  type PaddockConfig,
} from '@paddock/core'
import { config } from '../config'
import { isDesktop } from '../desktop'
import { cameras } from './cameras.store'

/** This home's name and the other home, or null: one home only, or the desktop app (which cannot leave its own page). */
export function homes(): { name: string; other: OtherHome } | null {
  const other = isDesktop ? null : otherHome(config.multiHome)
  return other && config.multiHome ? { name: config.multiHome.name, other } : null
}

/** True when the other home answers. A wall tablet must not be sent to an error page. */
export async function answers(home: OtherHome): Promise<boolean> {
  if (!canProbe(location.protocol, home.url)) return true
  try {
    await fetch(`${home.url}/manifest.json`, { mode: 'no-cors', signal: AbortSignal.timeout(4000) })
    return true
  } catch {
    return false
  }
}

/** The second connection: it watches the other home, and never touches this one's. */
export const otherHa = new HomeAssistant()

interface OtherHomeState {
  signedIn: boolean
  /** Its settings and entities are here, and the line is up: what the dot says was really checked. */
  connected: boolean
  alarm: boolean
  alerts: number
  /** Something happened there since this home was last visited. */
  unseen: boolean
  /** Its settings and entities, for its doorbell's view; null until both are here. */
  home: { config: PaddockConfig; entities: HassEntities } | null
}

export const useOtherHome = create<OtherHomeState>()(() => ({ signedIn: false, connected: false, alarm: false, alerts: 0, unseen: false, home: null }))

export const useOtherDot = (): HomeDot => useOtherHome((s) => homeDot(s))

let theirs: PaddockConfig | null = null
let lastRing: string | undefined

function read() {
  const connected = !!theirs && otherHa.status === 'live' && Object.keys(otherHa.entities).length > 0
  useOtherHome.setState({ connected, alerts: connected ? otherHomeAlerts(theirs!, otherHa.entities, Date.now()) : 0 })
  if (!connected) return
  const entities = otherHa.entities
  useOtherHome.setState({ home: { config: theirs!, entities } })
  if (personSeen(theirs!, entities)) useOtherHome.setState({ unseen: true })

  const doorbell = theirs!.cameras?.doorbell
  if (!doorbell) return
  const seen = ringSeen(lastRing, doorbell.event ? entities[doorbell.event]?.state : undefined, Date.now())
  lastRing = seen.last
  if (!seen.ring) return
  // stays lit until that home is visited: switching there loads another page
  useOtherHome.setState({ unseen: true })
  cameras.ringElsewhere(doorbell.camera)
}

const RETRY_MS = 30000

async function watch(url: string) {
  const credentials = loadOtherCredentials(url)
  useOtherHome.setState({ signedIn: !!credentials })
  if (!credentials) return
  try {
    await otherHa.connect(credentials)
    const fresh = await otherHa.command<PaddockConfig>({ type: 'paddock/config' })
    if (validateConfig(fresh).some((p) => p.level === 'error')) throw new Error('invalid paddock.yaml')
    theirs = fresh
    read()
    // an older integration has no alarm: the rest is still watched
    otherHa.subscribe<Alarm>({ type: 'paddock/alarm/subscribe' }, (alarm) => useOtherHome.setState({ alarm: alarm.state.state === 'triggered' })).catch(() => {})
  } catch (error) {
    console.warn('[paddock] other home', error)
    otherHa.close()
    // a token it refuses will not be accepted later either: ask to sign in again
    if ((error as Error).message === 'invalid-auth') useOtherHome.setState({ signedIn: false })
    else setTimeout(() => watch(url), RETRY_MS)
  }
}

/** Called once at startup: nothing happens with one home. */
export function startOtherHome() {
  const found = homes()
  if (!found) return
  otherHa.onStatus((status) => {
    // the alarm is not kept while the line is down: it is sent again when it comes back
    if (status !== 'live') useOtherHome.setState({ alarm: false })
    read()
  })
  otherHa.onEntities(read)
  // a gate "left open" is a matter of time, not of a change
  setInterval(read, 60000)
  watch(found.other.url)
}

/** To Home Assistant's own page of the other home, which sends the browser back here. */
export async function connectOtherHome(home: OtherHome): Promise<boolean> {
  if (!(await answers(home))) return false
  signInElsewhere(home.url, 'other')
  return true
}
