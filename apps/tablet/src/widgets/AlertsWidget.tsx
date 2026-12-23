import { AlertBar, type AlertChip } from '@paddock/ui'
import { buildAlerts, faultCode, minutesOpen, rateAlerts, rateDays, type Alert } from '@paddock/core'
import { config } from '../config'
import { t } from '../i18n'
import { useCoverList } from '../stores/covers.store'
import { useGates } from '../stores/gate.store'
import { useShallow } from 'zustand/react/shallow'
import { useHass } from '../stores/hass.store'
import { useLightList } from '../stores/lights.store'
import { useClock, useMinute } from '../stores/clock.store'
import { useCameras } from '../stores/cameras.store'
import { useIntegration } from '../stores/integration.store'
import { useOpenings } from './OpeningsWidget'
import { MIN_INTEGRATION } from '@paddock/core'

const ICONS: Record<Alert['kind'], string> = {
  'gate-open': 'garage_door_open',
  offline: 'cloud_off',
  fault: 'error',
  battery: 'battery_alert',
  vigilance: 'warning',
  rain: 'rainy',
  person: 'person_alert',
  doorbell: 'doorbell',
  rate: 'event_upcoming',
  openings: 'window',
}

function chip(a: Alert): AlertChip {
  const icon = ICONS[a.kind]
  switch (a.kind) {
    case 'gate-open':
      return { icon, title: t('alert.gateOpen', { name: a.name }), detail: t('gate.since', { n: a.minutes }) }
    case 'offline':
      return { icon, title: t('alert.offline'), detail: a.name }
    case 'fault':
      return { icon, title: a.name, detail: t('heating.fault', { code: a.code }) }
    case 'battery':
      return { icon, title: t('alert.battery'), detail: `${a.name} · ${a.percent} %` }
    case 'vigilance':
      return { icon, title: t('alert.vigilance', { level: a.level }), detail: a.risks.join(', ') }
    case 'rain':
      return { icon, title: a.minutes === 0 ? t('alert.raining') : t('alert.rainIn', { n: a.minutes }), detail: a.text }
    case 'person':
      return { icon, title: t('alert.person'), detail: a.camera }
    case 'doorbell':
      return { icon, title: t('alert.doorbell'), detail: t('alert.doorbellDetail') }
    case 'openings':
      return { icon, title: t('alert.openings'), detail: a.names.join(', ') }
    case 'rate':
      return { icon, title: a.name, detail: t(a.day === 'today' ? 'alert.rateToday' : 'alert.rateTomorrow', { rate: config.energy?.rate?.name ?? '' }) }
  }
}

/** Entities the alerts look at (batteries, weather warnings, cameras). */
const a = config.home.alerts
/** Person sensors: from the alerts config, or every camera with one. */
const PEOPLE = a.people ?? (config.cameras?.list ?? []).filter((c) => c.person).map((c) => ({ name: c.name, sensor: c.person! }))
const RATE = config.energy?.rate
const WATCHED = [...a.batteries, ...PEOPLE.map((p) => p.sensor), a.vigilance, a.nextRain, RATE?.today, RATE?.tomorrow].filter((id): id is string => !!id)

export function AlertsWidget() {
  const watched = useHass(useShallow((s) => WATCHED.map((id) => s.entities[id])))
  const entities = Object.fromEntries(WATCHED.map((id, i) => [id, watched[i]]).filter(([, e]) => e))
  const house = config.heating?.machine
  const code = faultCode(useHass((s) => (house?.error ? s.entities[house.error] : undefined)))
  const lights = useLightList(config.lighting.lights)
  const covers = useCoverList()
  const now = useMinute() * 60000
  const gates = useGates(now)
  const ringAt = useCameras((s) => s.ringAt)
  const ringing = useClock((s) => s.now - ringAt < 120e3)

  const { alert: leftOpen, silent } = useOpenings()

  const offline = [
    ...silent,
    ...gates.filter((g) => !g.available).map((g) => g.name),
    ...lights.filter((l) => !l.available).map((l) => l.name),
    ...covers.filter((c) => !c.available).map((c) => c.name),
  ]
  const alerts = buildAlerts({
    entities,
    config: { ...config.home.alerts, people: PEOPLE },
    ringing,
    openings: leftOpen,
    offline,
    fault: house && code ? { name: house.name, code } : null,
    gates: gates.map((g) => ({
      name: g.name,
      openMinutes: g.state === 'open' && g.openSince !== null ? minutesOpen(g, now) : null,
      alertAfter: g.alertAfterMinutes,
    })),
    rate: RATE ? rateAlerts(rateDays(entities, RATE)) : undefined,
  }).map(chip)
  // an older integration than this interface was made for: what is new is missing on every screen
  const outdated = useIntegration((s) => s.outdated)
  if (outdated) alerts.push({ icon: 'system_update', title: t('alert.integration'), detail: t('alert.integrationDetail', { version: MIN_INTEGRATION }) })

  // every alert: the bar slides when they do not fit
  return <AlertBar alerts={alerts} />
}
