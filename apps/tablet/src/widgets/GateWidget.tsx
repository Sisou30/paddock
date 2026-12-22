import { GateCard } from '@paddock/ui'
import { config } from '../config'
import { t } from '../i18n'
import { useClock } from '../stores/clock.store'
import { holdGate, pressGate, pressPedestrian, releaseGate, useGates, type GateTile } from '../stores/gate.store'

/** The home page shows two gates at most; the others only raise alerts. */
export const HOME_GATES = 2

function GateTileCard({ gate }: { gate: GateTile }) {
  const open = gate.state === 'open'
  const moving = gate.state === 'opening' || gate.state === 'closing'
  const minutes = open && gate.openSince ? Math.max(0, Math.floor((Date.now() - gate.openSince) / 60000)) : 0
  // resting (a gate closing by itself, an opening on foot) keeps the gate's icon: a wheel turning for a minute says nothing
  const resting = gate.resting && !gate.held
  const busy = gate.sent || (!resting && ((moving && !gate.stoppable) || (gate.timed && open)))
  const choices = [
    ...(gate.holds.full ? [{ label: t('gate.holdFull'), icon: 'gate', onPress: () => holdGate(gate, 'full') }] : []),
    ...(gate.holds.pedestrian ? [{ label: t('gate.holdPedestrian'), icon: 'directions_walk', onPress: () => holdGate(gate, 'pedestrian') }] : []),
  ]
  const lock = choices.length
    ? { held: !!gate.held, label: t(gate.held ? 'gate.release' : 'gate.hold'), question: t('gate.holdAsk'), cancel: t('gate.holdCancel'), choices, onRelease: () => releaseGate(gate) }
    : undefined
  return (
    <GateCard
      locked={!!gate.held || gate.resting}
      lock={lock}
      name={gate.name}
      status={!gate.available ? t('gate.offline') : t(`gate.${gate.state}`)}
      since={gate.held ? t(gate.held === 'full' ? 'gate.held' : 'gate.heldPedestrian') : gate.pedestrianOpen && !open ? t('gate.pedestrianOpen') : open ? (minutes ? t('gate.since', { n: minutes }) : t('gate.justNow')) : moving ? t('gate.moving') : t('gate.closedDetail', { name: gate.name })}
      tone={open ? 'open' : moving ? 'moving' : 'closed'}
      icon={gate.type === 'portail' ? 'gate' : open ? 'garage_door_open' : 'garage_door'}
      buttonLabel={gate.sent ? t('gate.sent') : gate.stoppable ? t('gate.stop') : busy || resting ? t('gate.wait') : open ? t('gate.doClose') : t('gate.doOpen')}
      busy={busy}
      onPress={() => pressGate(gate)}
      second={gate.pedestrian ? { label: gate.pedestrianOpen || (gate.resting && !gate.held) ? t('gate.wait') : t('gate.pedestrian'), disabled: gate.pedestrianResting, icon: 'directions_walk', onPress: () => pressPedestrian(gate) } : undefined}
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
