import { Auth, createConnection, getAuth } from 'home-assistant-js-websocket'

/**
 * Signing in with a name and a password, on Paddock's own screen.
 *
 * It follows the steps of Home Assistant's sign-in page (`/auth/login_flow`), then asks Home Assistant
 * for a long-lived token named after this device and keeps only that: the password is never stored,
 * and the token shows up in the person's profile, where it can be revoked.
 *
 * `/auth/login_flow` only answers a page served by Home Assistant itself (or the desktop shell, which is
 * not a browser). Anywhere else, and for what this screen does not know (several second factors, another
 * way of signing in), the browser goes to Home Assistant's own page and comes back: `signInElsewhere`.
 */

/** How a POST reaches Home Assistant: `fetch` in a page, the shell in the desktop app. */
export type Post = (url: string, body: string, type: 'json' | 'form') => Promise<{ status: number; body: unknown }>

export const fetchPost: Post = async (url, body, type) => {
  const response = await fetch(url, {
    method: 'POST',
    headers: { 'Content-Type': type === 'json' ? 'application/json' : 'application/x-www-form-urlencoded' },
    body,
  })
  return { status: response.status, body: await response.json().catch(() => null) }
}

export type SignInStep =
  /** Home Assistant accepted: `code` is exchanged for tokens (see `deviceToken`). */
  | { step: 'done'; code: string }
  /** The account has a second factor: ask for its code. */
  | { step: 'code' }
  /** `password`: wrong name or password. `code`: wrong second factor, try another. `blocked`: this account or
   *  this device may not sign in (too many attempts, account limited to the home network). `expired`: start again. */
  | { step: 'refused'; reason: 'password' | 'code' | 'blocked' | 'expired' }
  /** Something this screen does not know: Home Assistant's own page will. */
  | { step: 'elsewhere' }

interface FlowResult {
  type?: string
  flow_id?: string
  step_id?: string
  errors?: { base?: string } | null
  result?: string
  message?: string
}

const clean = (url: string) => url.trim().replace(/\/+$/, '')

/** The name Home Assistant keeps for Paddock's sign-ins: an address on its own host, so nothing is looked up online. */
export const clientIdFor = (url: string) => `${clean(url)}/local/paddock.html`

/** The steps of one sign-in. Throws 'unreachable' when there is no Home Assistant at this address. */
export class SignInFlow {
  readonly url: string
  readonly clientId: string
  private flow = ''

  constructor(
    url: string,
    private post: Post = fetchPost,
  ) {
    this.url = clean(url)
    this.clientId = clientIdFor(url)
  }

  async password(username: string, password: string): Promise<SignInStep> {
    const started = await this.send('/auth/login_flow', {
      client_id: this.clientId,
      handler: ['homeassistant', null],
      redirect_uri: this.clientId,
    })
    const flow = started.body as FlowResult | null
    if (started.status === 403) return { step: 'refused', reason: 'blocked' }
    // "Invalid handler specified": this home does not sign in with names and passwords
    if (started.status === 404 && flow?.message) return { step: 'elsewhere' }
    if (started.status !== 200 || flow?.type !== 'form' || !flow.flow_id) throw new Error('unreachable')
    if (flow.step_id !== 'init') return { step: 'elsewhere' }
    this.flow = flow.flow_id
    return this.answer({ username, password })
  }

  async code(code: string): Promise<SignInStep> {
    if (!this.flow) return { step: 'refused', reason: 'expired' }
    return this.answer({ code: code.replace(/\s/g, '') })
  }

  private async answer(values: Record<string, string>): Promise<SignInStep> {
    const { status, body } = await this.send(`/auth/login_flow/${this.flow}`, { client_id: this.clientId, ...values })
    const result = body as FlowResult | null
    if (status === 403) return { step: 'refused', reason: 'blocked' }
    // the flow is gone (ten minutes without an answer, Home Assistant restarted)
    if (status !== 200 || !result) return this.over('expired')
    if (result.type === 'create_entry' && result.result) {
      this.flow = ''
      return { step: 'done', code: result.result }
    }
    if (result.type === 'form' && result.step_id === 'init') {
      return result.errors?.base === 'invalid_auth' ? this.over('password') : { step: 'elsewhere' }
    }
    if (result.type === 'form' && result.step_id === 'mfa') {
      return result.errors?.base === 'invalid_code' ? { step: 'refused', reason: 'code' } : { step: 'code' }
    }
    // several second factors to choose from, or a step added by a later Home Assistant
    if (result.type === 'form') return { step: 'elsewhere' }
    // abort: too many wrong codes, or the sign-in took too long
    return this.over('expired')
  }

  private over(reason: 'password' | 'expired'): SignInStep {
    this.flow = ''
    return { step: 'refused', reason }
  }

  private async send(path: string, body: Record<string, unknown>) {
    try {
      return await this.post(this.url + path, JSON.stringify(body), 'json')
    } catch {
      throw new Error('unreachable')
    }
  }
}

const form = (values: Record<string, string>) => new URLSearchParams(values).toString()

/**
 * Turns what Home Assistant gave after a sign-in into this device's own token:
 * a long-lived token called `name` (the list of tokens in the profile shows it), then the sign-in itself is closed.
 * `name` has to be unique for the account: a second try adds the seconds.
 */
export async function deviceToken(url: string, access: string, name: string): Promise<string> {
  const hassUrl = clean(url)
  const auth = new Auth({ hassUrl, clientId: null, access_token: access, refresh_token: '', expires: Date.now() + 60e3, expires_in: 60 })
  const connection = await createConnection({ auth, setupRetry: 0 })
  const create = (client_name: string) =>
    connection.sendMessagePromise<string>({ type: 'auth/long_lived_access_token', client_name, lifespan: 3650 })
  try {
    return await create(name).catch(() => create(`${name} · ${String(Date.now() % 60000).padStart(5, '0')}`))
  } finally {
    connection.close()
  }
}

/** After `SignInFlow` said 'done': the code becomes this device's token. Throws 'unreachable' or 'refused'. */
export async function finishSignIn(flow: SignInFlow, code: string, name: string, post: Post = fetchPost): Promise<string> {
  let tokens: { access_token?: string; refresh_token?: string } | null
  try {
    const answer = await post(`${flow.url}/auth/token`, form({ grant_type: 'authorization_code', code, client_id: flow.clientId }), 'form')
    if (answer.status !== 200) throw new Error('refused')
    tokens = answer.body as typeof tokens
  } catch (error) {
    throw new Error((error as Error).message === 'refused' ? 'refused' : 'unreachable')
  }
  if (!tokens?.access_token) throw new Error('refused')
  try {
    return await deviceToken(flow.url, tokens.access_token, name)
  } catch {
    throw new Error('refused')
  } finally {
    // the sign-in has served: only the device's token stays in the profile
    if (tokens.refresh_token) post(`${flow.url}/auth/revoke`, form({ token: tokens.refresh_token }), 'form').catch(() => {})
  }
}

/** Why this device went to sign in: to open its home, or to watch the other one. */
export type SignInPurpose = 'home' | 'other'

/** What this device asked for, kept in the tab while Home Assistant's page is shown. */
const ASKED = 'paddock_signin'

// getRandomValues, not randomUUID: a wall tablet on http has no secure context
const nonce = () => Array.from(crypto.getRandomValues(new Uint8Array(16)), (b) => b.toString(16).padStart(2, '0')).join('')

/** Leaves for Home Assistant's own sign-in page; it sends the browser back here with `?auth_callback=1`. */
export function signInElsewhere(url: string, purpose: SignInPurpose = 'home'): void {
  const asked = { nonce: nonce(), url: clean(url), purpose }
  const query = new URLSearchParams(location.search)
  query.set('pd', asked.nonce)
  try {
    sessionStorage.setItem(ASKED, JSON.stringify(asked))
  } catch {
    /* storage blocked: the return will not be accepted */
  }
  const redirectUrl = `${location.protocol}//${location.host}${location.pathname}?${query}`
  getAuth({ hassUrl: asked.url, redirectUrl }).catch((error) => console.warn('[paddock] sign-in', error))
}

/** True when the browser has just come back from Home Assistant's sign-in page. */
export const backFromSignIn = () => new URLSearchParams(location.search).has('auth_callback')

/**
 * What this device asked for, when the return in the address is the answer to it; null otherwise.
 * Anyone can write a link that looks like a return: only the value put in our own request tells them apart.
 */
export function expectedReturn(search: string, stored: string | null): { url: string; purpose: SignInPurpose } | null {
  let asked: { nonce?: unknown; url?: unknown; purpose?: unknown } | null = null
  try {
    asked = JSON.parse(stored || 'null')
  } catch {
    return null
  }
  if (!asked || typeof asked.nonce !== 'string' || !asked.nonce || typeof asked.url !== 'string') return null
  if (new URLSearchParams(search).get('pd') !== asked.nonce) return null
  return { url: asked.url, purpose: asked.purpose === 'other' ? 'other' : 'home' }
}

/** Reads what was asked, once. */
function takeAsked(): string | null {
  try {
    const stored = sessionStorage.getItem(ASKED)
    sessionStorage.removeItem(ASKED)
    return stored
  } catch {
    return null
  }
}

/**
 * Back from Home Assistant's page: finishes the sign-in and returns this device's credentials,
 * or null when the answer could not be used (not asked by this device, page reloaded, link opened twice).
 */
export async function returnFromSignIn(name: string): Promise<{ url: string; token: string; purpose: SignInPurpose } | null> {
  const query = new URLSearchParams(location.search)
  const expected = expectedReturn(location.search, takeAsked())
  try {
    if (!expected) return null
    // limitHassInstance: the address carried back has to be the one asked
    const auth = await getAuth({ hassUrl: expected.url, limitHassInstance: true })
    try {
      return { url: auth.data.hassUrl, token: await deviceToken(auth.data.hassUrl, auth.accessToken, name), purpose: expected.purpose }
    } finally {
      auth.revoke().catch(() => {})
    }
  } catch (error) {
    console.warn('[paddock] sign-in', error)
    return null
  } finally {
    // the code only works once: it does not stay in the address
    for (const key of ['auth_callback', 'code', 'state', 'pd']) query.delete(key)
    const rest = query.toString()
    history.replaceState(null, '', location.pathname + (rest ? `?${rest}` : '') + location.hash)
  }
}
