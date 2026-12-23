import type { OpeningConfig } from '../config/schema'
import { UNKNOWN_STATES, type HassEntities } from '../ha/types'
import type { Person } from './people'

export interface Opening {
  entity: string
  name: string
  /** From the sensor's device class: `window`, and everything else is a door. */
  kind: 'door' | 'window'
  /** `unknown`: the sensor does not answer, so nobody can say it is closed. */
  state: 'open' | 'closed' | 'unknown'
}

export function readOpenings(configs: OpeningConfig[], entities: HassEntities): Opening[] {
  return configs.map(({ entity, name }) => {
    const e = entities[entity]
    return {
      entity,
      name,
      kind: e?.attributes.device_class === 'window' ? 'window' : 'door',
      state: !e || UNKNOWN_STATES.includes(e.state) ? 'unknown' : e.state === 'on' ? 'open' : 'closed',
    }
  })
}

/** Every person is known to be away. Someone who cannot be located may be at home. */
export function nobodyHome(people: Person[]): boolean {
  return people.length > 0 && people.every((p) => p.tracked && !p.home)
}

export interface OpeningsStatus {
  /** How many the discreet indicator says are open: 0 when there is nothing to say, or the alert says it. */
  open: number
  /** Names of what is open while nobody is home: for the alert banner. */
  alert: string[]
  /** Names of the sensors that do not answer: offline, in the alert banner like any other device. */
  silent: string[]
}

export function openingsStatus(openings: Opening[], empty: boolean): OpeningsStatus {
  const names = (state: Opening['state']) => openings.filter((o) => o.state === state).map((o) => o.name)
  const open = names('open')
  return { open: empty ? 0 : open.length, alert: empty ? open : [], silent: names('unknown') }
}
