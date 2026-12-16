/**
 * The tablet's menu: a few screens always in the bar ("main"), the others behind ⋯ ("more").
 *
 * paddock.yaml sets it (`navigation.main`, `navigation.more`, `navigation.hidden`); a screen can change the main
 * screens from the menu itself, kept by the Paddock integration for every screen of the home (0.14.0 and later),
 * and go back to what paddock.yaml says. A screen the home does not have is never shown, whatever is named.
 */
import type { NavigationConfig } from '../config/schema'

export interface Navigation {
  main: string[]
  more: string[]
}

/** Without `navigation.main`: this many screens in the bar. */
export const DEFAULT_MAIN = 5
/** At most this many in the bar: the current screen's name and the presence chip must still fit beside them. */
export const MAX_MAIN = 7
/** The phone's bar (the phone layout of the page, the iPhone app): this many tabs, then Plus. */
export const PHONE_TABS = 4

/** Which bar: the tablet's (navigation.main) or the phone's (navigation.phone). */
export type Bar = 'main' | 'phone'
export const maxPinned = (bar: Bar) => (bar === 'phone' ? PHONE_TABS : MAX_MAIN)

/**
 * The menu of this home.
 * `screens`: the screens this home has, in the usual order (hidden ones already left out).
 * `saved`: the main screens chosen on a screen, or null when none was (or it was reset).
 */
export function navigation(screens: string[], cfg: NavigationConfig | undefined, saved: string[] | null = null, bar: Bar = 'main'): Navigation {
  const has = (id: string) => screens.includes(id)
  const max = maxPinned(bar)
  const wanted = saved ?? (bar === 'phone' ? cfg?.phone : cfg?.main) ?? screens.slice(0, bar === 'phone' ? PHONE_TABS : DEFAULT_MAIN)
  // home first when nothing says otherwise is the yaml's business; here only: known, once, not too many
  let main = [...new Set(wanted.filter(has))].slice(0, max)
  if (!main.length) main = screens.slice(0, 1)
  const rest = screens.filter((id) => !main.includes(id))
  // `more` orders the rest; what it leaves out still comes after, so that no screen is ever lost
  const ordered = cfg?.more ? [...cfg.more.filter((id) => rest.includes(id)), ...rest.filter((id) => !cfg.more!.includes(id))] : rest
  return { main, more: [...new Set(ordered)] }
}

/** What the bar shows: the main screens, and the current one at the end while it is opened from ⋯. */
export function barScreens(nav: Navigation, current: string): string[] {
  return nav.main.includes(current) || !nav.more.includes(current) ? nav.main : [...nav.main, current]
}

/** A screen pinned to the bar, or taken off it. Never the last one, never more than the bar holds. */
export function togglePinned(main: string[], id: string, max = MAX_MAIN): string[] {
  if (main.includes(id)) return main.length > 1 ? main.filter((x) => x !== id) : main
  return main.length >= max ? main : [...main, id]
}

/** One place to the left (-1) or to the right (+1) in the bar. */
export function movePinned(main: string[], id: string, by: -1 | 1): string[] {
  const i = main.indexOf(id)
  const j = i + by
  if (i < 0 || j < 0 || j >= main.length) return main
  const next = [...main]
  ;[next[i], next[j]] = [next[j], next[i]]
  return next
}
