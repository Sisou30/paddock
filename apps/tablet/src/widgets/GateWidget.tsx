import { GateCard } from '@paddock/ui'
import { config } from '../config'
import { t } from '../i18n'
import { useClock } from '../stores/clock.store'
import { pressGate, pressPedestrian, useGates, type GateTile } from '../stores/gate.store'

/** The home page shows two gates at most; the others only raise alerts. */
export const HOME_GATES = 2

function GateTileCard({ gate }: { gate: GateTile }) {
  const open = gate.state === 'open'
  const moving = gate.state === 'opening' || gate.state === 'closing'
  const minutes = open && gate.openSince ? Math.max(0, Math.floor((Date.now() - gate.openSince) / 60000)) : 0
  const busy = gate.sent || (moving && !gate.stoppable) || (gate.timed && open)
  return (
    <GateCard
      name={gate.name}
      status={!gate.available ? t('gate.offline') : t(`gate.${gate.state}`)}
      since={open ? (minutes ? t('gate.since', { n: minutes }) : t('gate.justNow')) : moving ? t('gate.moving') : t('gate.closedDetail', { name: gate.name })}
      tone={open ? 'open' : moving ? 'moving' : 'closed'}
      icon={gate.type === 'portail' ? 'gate' : open ? 'garage_door_open' : 'garage_door'}
      buttonLabel={gate.sent ? t('gate.sent') : gate.stoppable ? t('gate.stop') : busy ? t('gate.wait') : open ? t('gate.doClose') : t('gate.doOpen')}
      busy={busy}
      onPress={() => pressGate(gate)}
      second={gate.pedestrian ? { label: t('gate.pedestrian'), icon: 'directions_walk', onPress: () => pressPedestrian(gate) } : undefined}
    />
  )
}

/** One card per configured gate, the first `limit` only. */
export function GatesWidget({ limit = HOME_GATES }: { limit?: number }) {
  const now = useClock((s) => s.now)
  const gates = useGates(now).slice(0, limit)
  if (!config.home.gate && !config.home.gates?.length) return null
  return (
    <>
      {gates.map((gate) => (
        <GateTileCard key={gate.name} gate={gate} />
      ))}
    </>
  )
}
