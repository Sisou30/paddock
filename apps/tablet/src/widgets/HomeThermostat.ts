import { homeNotice, localInput, toOverride, type HeatingZoneConfig } from '@paddock/core'
import { config } from '../config'
import { formatShortDate, t } from '../i18n'
import { useHass } from '../stores/hass.store'
import { machine } from '../stores/machine.store'
import { useUi } from '../stores/ui.store'
import { useTemperatureInUse } from './HeatingWidgets'

const NO_ZONE: HeatingZoneConfig = { name: '', icon: '' }

/** What the heating settings say about the Home thermostat: the temperature in use, and what departs from the schedule. */
export function useHomeThermostat(mode: string) {
  const zone = config.heating?.zones.find((z) => z.entity === config.home.climate?.entity)
  const { inUse } = useTemperatureInUse(zone ?? NO_ZONE, { mode })
  const absence = config.heating?.machine?.absence
  const override = zone?.override
  const holds = machine.useHeld()
  const away = useHass((s) => (absence ? s.entities[absence.entity]?.state === 'on' : false))
  const back = useHass((s) => (absence?.to ? s.entities[absence.to] : undefined))
  const forced = useHass((s) => (override ? s.entities[override.entity] : undefined))
  const left = useHass((s) => (override?.remaining ? s.entities[override.remaining] : undefined))
  const state = toOverride(forced, left)

  const absent = !!absence && ((holds[`switch:${absence.entity}`] as boolean | undefined) ?? away)
  const kind = homeNotice(absent, !!override && ((holds[`switch:${override.entity}`] as boolean | undefined) ?? state.active))
  const until = (absence?.to && (holds[`date:${absence.to}`] as string | undefined)) || localInput(back)

  const notice =
    kind === 'absence'
      ? {
          icon: 'luggage',
          text: until ? t('heating.absentUntil', { date: formatShortDate(new Date(until)) }) : t('heating.absent'),
          onOpen: () => useUi.getState().open({ kind: 'machine' }),
        }
      : kind === 'override'
        ? {
            icon: 'schedule',
            text: [t('heating.override'), state.left === null ? null : t('heating.overrideLeft', { time: state.left })].filter(Boolean).join(' · '),
            action: { label: t('heating.backToSchedule'), onPress: () => machine.turn(override!.entity, false) },
          }
        : undefined

  return { profile: inUse?.name, notice }
}
