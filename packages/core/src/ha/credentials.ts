import type { Credentials } from './connection'

/**
 * The long-lived token stays on the device (localStorage), never in the build.
 * Keys are the same as the legacy UI so an existing tablet connects without re-entering the token.
 */
const KEYS = { url: 'ha_url', token: 'ha_token' }

function read(key: string): string | null {
  try {
    return localStorage.getItem(key)
  } catch {
    return null
  }
}

export function loadCredentials(): Credentials {
  const sameOrigin = /^https?:$/.test(location.protocol) ? location.origin : ''
  return { url: read(KEYS.url) || sameOrigin, token: read(KEYS.token) || '' }
}

export function saveCredentials({ url, token }: Credentials): void {
  try {
    localStorage.setItem(KEYS.url, url)
    localStorage.setItem(KEYS.token, token)
  } catch {
    /* private mode: the user will have to enter it again */
  }
}

/** The other home's token, apart from this one's: it lets this device watch it. */
const OTHER = 'paddock_other'

/** Null unless it was made at this very address: a token is never sent anywhere else. */
export function loadOtherCredentials(url: string): Credentials | null {
  try {
    const kept = JSON.parse(read(OTHER) || 'null') as Credentials | null
    return kept && kept.url === url && kept.token ? { url: kept.url, token: kept.token } : null
  } catch {
    return null
  }
}

export function saveOtherCredentials({ url, token }: Credentials): void {
  try {
    localStorage.setItem(OTHER, JSON.stringify({ url, token }))
  } catch {
    /* private mode: the connection will be asked again */
  }
}
