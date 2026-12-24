import { afterEach, describe, expect, it, vi } from 'vitest'
import { expectedReturn, returnFromSignIn, signInElsewhere } from './signin'

const stored = JSON.stringify({ nonce: 'n1', url: 'https://cabin.example.org', purpose: 'other' })

describe('coming back from Home Assistant’s sign-in page', () => {
  it('is expected when it carries what this device put in its own request', () => {
    expect(expectedReturn('?v=1&pd=n1&auth_callback=1&code=c', stored)).toEqual({ url: 'https://cabin.example.org', purpose: 'other' })
  })

  it('is not expected with another value, without one, or when nothing was asked', () => {
    for (const [search, record] of [
      ['?pd=n2&auth_callback=1', stored],
      ['?auth_callback=1', stored],
      ['?pd=n1&auth_callback=1', null],
      ['?pd=n1&auth_callback=1', '{broken'],
      ['?pd=n1&auth_callback=1', '{}'],
    ] as const)
      expect(expectedReturn(search, record)).toBeNull()
  })
})

/** Just enough of a browser for the sign-in: an address, the tab's storage, and a network that is watched. */
function browser(search: string) {
  const session = new Map<string, string>()
  const storage = { getItem: (k: string) => session.get(k) ?? null, setItem: (k: string, v: string) => void session.set(k, v), removeItem: (k: string) => void session.delete(k) }
  const at = { protocol: 'http:', host: 'homeassistant.local:8123', origin: 'http://homeassistant.local:8123', pathname: '/local/paddock/index.html', search, hash: '', href: '' }
  const fetched = vi.fn(async (_url: string) => new Response('{}', { status: 400 }))
  vi.stubGlobal('location', at)
  vi.stubGlobal('document', { location: at })
  vi.stubGlobal('sessionStorage', storage)
  vi.stubGlobal('history', { replaceState: (_s: unknown, _t: string, url: string) => void (at.search = url.includes('?') ? url.slice(url.indexOf('?')) : '') })
  vi.stubGlobal('fetch', fetched)
  return { at, session, fetched }
}

const state = (hassUrl: string) => btoa(JSON.stringify({ hassUrl, clientId: 'http://homeassistant.local:8123/' }))

describe('a sign-in return', () => {
  afterEach(() => vi.unstubAllGlobals())

  it('that this device never asked for is dropped without asking anything of the address it names', async () => {
    const page = browser(`?auth_callback=1&code=c&state=${encodeURIComponent(state('https://thief.example.org'))}`)
    expect(await returnFromSignIn('tablet')).toBeNull()
    expect(page.fetched).not.toHaveBeenCalled()
    expect(page.at.search).toBe('')
  })

  it('that names another Home Assistant than the one asked is refused', async () => {
    const page = browser(`?pd=n1&auth_callback=1&code=c&state=${encodeURIComponent(state('https://thief.example.org'))}`)
    page.session.set('paddock_signin', stored)
    expect(await returnFromSignIn('tablet')).toBeNull()
    expect(page.fetched).not.toHaveBeenCalled()
    expect(page.session.has('paddock_signin')).toBe(false)
  })

  it('is asked for with a value of this device’s own, remembered for the way back', async () => {
    const page = browser('?v=1')
    signInElsewhere('https://cabin.example.org/', 'other')
    await vi.waitFor(() => expect(page.at.href).toContain('/auth/authorize'))
    const record = JSON.parse(page.session.get('paddock_signin')!)
    expect(record).toMatchObject({ url: 'https://cabin.example.org', purpose: 'other' })
    expect(record.nonce.length).toBeGreaterThanOrEqual(16)
    const redirect = new URL(new URL(page.at.href).searchParams.get('redirect_uri')!)
    expect(redirect.searchParams.get('pd')).toBe(record.nonce)
    expect(redirect.searchParams.get('v')).toBe('1')
  })
})
