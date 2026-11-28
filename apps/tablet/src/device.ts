import { layoutFor } from '@paddock/ui'
import { isDesktop } from './desktop'

/**
 * The name of the token Home Assistant creates for this device when someone signs in with a name and a password:
 * "Paddock · phone · 2026-05-16 16:41". It is what the list of tokens in the profile shows, so a lost phone
 * can be told from the wall tablet. Plain English: it is read in Home Assistant, before Paddock knows its language.
 */
export function deviceName(now = new Date()): string {
  const touch = navigator.maxTouchPoints > 0
  const kind = isDesktop ? 'desktop' : layoutFor(window.innerWidth, window.innerHeight) === 'phone' ? 'phone' : touch ? 'tablet' : 'browser'
  const two = (n: number) => String(n).padStart(2, '0')
  const day = `${now.getFullYear()}-${two(now.getMonth() + 1)}-${two(now.getDate())}`
  return `Paddock · ${kind} · ${day} ${two(now.getHours())}:${two(now.getMinutes())}`
}
