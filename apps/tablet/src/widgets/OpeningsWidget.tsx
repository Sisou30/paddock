import { OpeningsChip, OpeningsPanel, type OpeningGroup } from '@paddock/ui'
import { nobodyHome, openingsStatus, readOpenings, toPerson, type Opening } from '@paddock/core'
import { useShallow } from 'zustand/react/shallow'
import { config } from '../config'
import { t } from '../i18n'
import { useHass } from '../stores/hass.store'
import { useUi } from '../stores/ui.store'

const CONFIG = config.home.openings ?? []

/** The doors and windows of paddock.yaml, and whether everyone is away. */
export function useOpenings() {
  const sensors = useHass(useShallow((s) => CONFIG.map((o) => s.entities[o.entity])))
  const trackers = useHass(useShallow((s) => config.people.map((p) => s.entities[p.entity])))
  const openings = readOpenings(CONFIG, Object.fromEntries(CONFIG.map((o, i) => [o.entity, sensors[i]]).filter(([, e]) => e)))
  const empty = nobodyHome(config.people.map((cfg, i) => toPerson(cfg, trackers[i])))
  return { openings, ...openingsStatus(openings, empty) }
}

/** In the top bar, and only when there is something to say. */
export function OpeningsWidget() {
  const { indicator } = useOpenings()
  const connected = useHass((s) => s.status === 'live')
  if (!indicator || !connected) return null
  const label = indicator.open ? t('openings.open', { n: indicator.open }) : t('openings.unknown', { n: indicator.unknown })
  return <OpeningsChip open={indicator.open} label={label} onPress={() => useUi.getState().open({ kind: 'openings' })} />
}

const STATE = { open: 'openings.stateOpen', closed: 'openings.stateClosed', unknown: 'openings.stateUnknown' } as const
/** What is open first, then what does not answer. */
const RANK = { open: 0, unknown: 1, closed: 2 }

function group(kind: Opening['kind'], openings: Opening[]): OpeningGroup {
  const list = openings.filter((o) => o.kind === kind).sort((a, b) => RANK[a.state] - RANK[b.state])
  const open = list.filter((o) => o.state === 'open').length
  const unknown = list.filter((o) => o.state === 'unknown').length
  return {
    title: t(kind === 'door' ? 'openings.doors' : 'openings.windows'),
    summary: open ? t('openings.open', { n: open }) : unknown ? t('openings.unknown', { n: unknown }) : t('openings.allClosed'),
    icon: kind === 'door' ? 'door_front' : 'window',
    rows: list.map((o) => ({ id: o.entity, name: o.name, state: o.state, stateLabel: t(STATE[o.state]) })),
  }
}

export function OpeningsOverlay() {
  const { openings } = useOpenings()
  const groups = (['door', 'window'] as const).map((kind) => group(kind, openings)).filter((g) => g.rows.length)
  return <OpeningsPanel title={t('openings.title')} groups={groups} closeLabel={t('common.close')} onClose={() => useUi.getState().open(null)} />
}
