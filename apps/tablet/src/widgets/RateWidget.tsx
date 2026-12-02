import { RateCard, type RateDay, type RateTone } from '@paddock/ui'
import { rateDays, type RateColourConfig } from '@paddock/core'
import { useShallow } from 'zustand/react/shallow'
import { config } from '../config'
import { t } from '../i18n'
import { useHass } from '../stores/hass.store'

const day = (caption: string, colour: RateColourConfig | null): RateDay => ({
  caption,
  label: colour?.name ?? t('energy.rate.unknown'),
  tone: (colour?.tone ?? 'unknown') as RateTone,
})

/** Energy page: today's and tomorrow's colour of the rate of the day, and the days left (`energy.rate`). */
export function RateWidget() {
  const cfg = config.energy!.rate!
  const ids = [cfg.today, cfg.tomorrow, ...cfg.colours.map((c) => c.left)]
  const found = useHass(useShallow((s) => ids.map((id) => (id ? s.entities[id] : undefined))))
  const entities = Object.fromEntries(found.filter((e) => !!e).map((e) => [e!.entity_id, e!]))
  const days = rateDays(entities, cfg)
  return (
    <RateCard
      title={cfg.name}
      today={day(t('energy.rate.today'), days.today)}
      tomorrow={cfg.tomorrow ? day(t('energy.rate.tomorrow'), days.tomorrow) : undefined}
      remaining={days.left.map((l) => ({ tone: l.colour.tone, label: t('energy.rate.left', { name: l.colour.name, n: l.days }) }))}
    />
  )
}
