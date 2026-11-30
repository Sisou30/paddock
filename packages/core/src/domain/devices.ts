import type { HassEntity, ServiceCall } from '../ha/types'

/**
 * A device with more than on and off: a pool pump that runs, follows its schedule, or stays off.
 * Home Assistant holds the choice in a `select` or an `input_select`; Paddock shows its options as one button
 * with several states and writes the chosen one back. What each state does is Home Assistant's business.
 */
export interface DeviceMode {
  /** The options of the entity, in its own order and words. */
  options: string[]
  /** The current one, or null while the entity is unknown or unavailable. */
  current: string | null
}

/** A button holds a few states; a longer list is not a button any more. */
export const MAX_DEVICE_MODES = 5

/** The states to offer, or null when the entity is missing or has too few or too many options to make a button. */
export function deviceMode(entity: HassEntity | undefined): DeviceMode | null {
  const options = entity?.attributes.options as unknown
  if (!Array.isArray(options) || options.length < 2 || options.length > MAX_DEVICE_MODES) return null
  const list = options.map(String)
  return { options: list, current: entity && list.includes(entity.state) ? entity.state : null }
}

export function deviceModeCall(entity: string, option: string): ServiceCall {
  return { domain: entity.split('.')[0], service: 'select_option', target: entity, data: { option } }
}

const ICONS: Array<[RegExp, string]> = [
  [/^(auto|automatic|automatique|schedule|planning|programme|program|timer)$/, 'schedule'],
  [/^(on|marche|run|running|forced?|forcé|forcee|forcée|manual|manuel)$/, 'play_arrow'],
  [/^(off|arr[eê]t|stop|stopped|arr[eê]t[eé]e?)$/, 'power_settings_new'],
  [/^(eco|éco|low|bas|lent|slow)$/, 'eco'],
  [/^(boost|high|haut|rapide|fast|max)$/, 'bolt'],
]

/** A pictogram for the usual words (on, auto, off… in English or French); none for the others. */
export function deviceModeIcon(option: string): string | undefined {
  const word = option.trim().toLowerCase()
  return ICONS.find(([pattern]) => pattern.test(word))?.[1]
}
