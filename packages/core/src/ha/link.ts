import { homeAddress } from '../config/address'
import type { MultiHomeConfig } from '../config/schema'
import { otherHome, type OtherHome } from '../domain/homes'
import type { Credentials } from './connection'
import { nonce } from './signin'

/**
 * Watching the other home with one sign-in. This home sends the browser to the other one's Paddock, someone signs in
 * there and allows it, and a token for this home comes back after the `#`, which no server is sent.
 * Two checks: the other home only sends it to the address its own paddock.yaml declares, and this device only
 * accepts it when it just asked.
 */

const ASKED = 'paddock_link'

/** The other home's Paddock, asked to let `from` watch it. */
export const linkPage = (url: string, request: string, from: string) => `${url}/local/paddock.html?${new URLSearchParams({ visit: '1', link: request, from })}`

/** Leaves for the other home to ask. */
export function askLink(url: string): void {
  const request = nonce()
  try {
    sessionStorage.setItem(ASKED, JSON.stringify({ nonce: request, url }))
  } catch {
    /* storage blocked: the answer will not be accepted */
  }
  location.assign(linkPage(url, request, location.origin))
}

/** Over there: who asks. null when nobody does, 'unknown' when paddock.yaml does not declare that address. */
export function linkAsked(search: string, multi: MultiHomeConfig | undefined): { nonce: string; home: OtherHome } | 'unknown' | null {
  const query = new URLSearchParams(search)
  const request = query.get('link')
  if (!request) return null
  const home = otherHome(multi)
  return home && homeAddress(query.get('from') ?? '') === home.url ? { nonce: request, home } : 'unknown'
}

/** Back to the home that asked, with its token. */
export const linkReturn = (back: string, token: string, request: string) => `${back}/local/paddock.html#${new URLSearchParams({ pd_link: token, pd_nonce: request })}`

/** The credentials an answer carries, when it answers what was asked; null otherwise. */
export function takeLink(hash: string, stored: string | null): Credentials | null {
  const answer = new URLSearchParams(hash.replace(/^#/, ''))
  const token = answer.get('pd_link')
  let asked: { nonce?: unknown; url?: unknown } | null = null
  try {
    asked = JSON.parse(stored || 'null')
  } catch {
    return null
  }
  if (!token || !asked || typeof asked.url !== 'string' || !asked.nonce || answer.get('pd_nonce') !== asked.nonce) return null
  return { url: asked.url, token }
}

/** Once at startup: the answer, if the address carries one. The token leaves the address at once. */
export function returnFromLink(): Credentials | null {
  if (!new URLSearchParams(location.hash.replace(/^#/, '')).has('pd_link')) return null
  const { hash } = location
  history.replaceState(null, '', location.pathname + location.search)
  try {
    const stored = sessionStorage.getItem(ASKED)
    sessionStorage.removeItem(ASKED)
    return takeLink(hash, stored)
  } catch {
    return null
  }
}
