import { t } from '../i18n'
import type { MessageKey } from '../i18n'

export const PRESET_ICONS: Record<string, string> = { away: 'ac_unit', eco: 'eco', comfort: 'sunny', boost: 'bolt', home: 'home', sleep: 'bedtime', activity: 'directions_walk', prog: 'schedule', none: 'block' }

/** Name of a thermostat preset; an unknown one as Home Assistant names it. */
export function presetName(preset: string | null): string {
  if (!preset) return '—'
  const key = `preset.${preset}` as MessageKey
  const label = t(key)
  return label === key ? preset.charAt(0).toUpperCase() + preset.slice(1) : label
}
