/**
 * Paddock push relay — a Cloudflare Worker, one file, no dependency (pasted as is in the Cloudflare editor).
 *
 * It lets the Paddock integration of any home tell its iPhones something, through Apple (APNs), without
 * holding Apple's key: the key is a secret of this Worker. It sees nothing of the homes:
 *  - the iPhone makes its own key and gives it to its Home Assistant only; the integration encrypts every
 *    notification with it, and the Notification Service Extension of the app decrypts it on the phone;
 *  - the relay passes an opaque blob (`p`), with a fixed title, and keeps nothing (no storage, no log of bodies).
 *
 * Endpoints (JSON):
 *   GET  /                 health: { service, ok }
 *   POST /v1/register      the app: { token, env: "production" | "sandbox" } → { device, key }
 *                          `key` signs `device`; only whoever has both can push to that phone.
 *   POST /v1/send          the integration: { device, key, p, urgent?, collapse?, badge? } → { ok } | { gone } | { error }
 *                          `gone`: the app was removed (Apple says so): forget this phone.
 *
 * Settings (Workers › Settings › Variables and Secrets):
 *   APNS_KEY      secret: the whole .p8 file (BEGIN / END lines included)
 *   RELAY_SECRET  secret: any long random text; signs the device keys (changing it unregisters every phone)
 *   APNS_KEY_ID   text: the key's id (10 characters)
 *   APNS_TEAM_ID  text: the Apple team id
 *   APNS_TOPIC    text: the app's bundle id (how.pad.paddock)
 * Abuse: a rate-limiting rule of Cloudflare on push.<domain>/v1/* (Security › WAF), the checks below, and a limit
 * per phone: PER_PHONE notifications a minute. With the binding PHONE_LIMIT (wrangler.toml) it is Cloudflare's own
 * counter; without it (code pasted in the dashboard), a counter of this Worker's instance, rougher but enough
 * to stop a home that runs wild from eating the free plan's 100,000 requests a day of everyone.
 */

const MAX_BODY = 6 * 1024 // a request: the blob plus a little
const MAX_BLOB = 3 * 1024 // APNs takes 4 KB per notification
const TOKEN = /^[0-9a-f]{64,200}$/
const ENVS = { production: 'api.push.apple.com', sandbox: 'api.sandbox.push.apple.com' }
const PER_PHONE = 20 // a minute

/** false when this phone was sent too much in the last minute */
const recent = new Map()
async function allowed(env, device, now = Date.now()) {
  if (env.PHONE_LIMIT) return (await env.PHONE_LIMIT.limit({ key: device })).success
  const times = (recent.get(device) ?? []).filter((t) => now - t < 60e3)
  if (times.length >= PER_PHONE) return false
  times.push(now)
  recent.set(device, times)
  if (recent.size > 5000) recent.clear() // never grows without end
  return true
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url)
    try {
      if (request.method === 'GET' && url.pathname === '/') return json({ service: 'paddock-push', ok: true })
      if (request.method !== 'POST') return json({ error: 'method' }, 405)
      const body = await readJSON(request)
      if (url.pathname === '/v1/register') return json(await register(body, env))
      if (url.pathname === '/v1/send') return await send(body, env)
      return json({ error: 'not_found' }, 404)
    } catch (err) {
      if (err instanceof Refused) return json({ error: err.message }, err.status)
      return json({ error: 'internal' }, 500)
    }
  },
}

class Refused extends Error {
  constructor(message, status = 400) {
    super(message)
    this.status = status
  }
}

const json = (value, status = 200) =>
  new Response(JSON.stringify(value), { status, headers: { 'content-type': 'application/json', 'cache-control': 'no-store' } })

async function readJSON(request) {
  const text = await request.text()
  if (text.length > MAX_BODY) throw new Refused('too_large', 413)
  try {
    const value = JSON.parse(text)
    if (value && typeof value === 'object') return value
  } catch {}
  throw new Refused('json')
}

// ---------- the phones ----------

/** A phone of the app: its device id (environment and token) and the key that lets someone push to it. */
async function register(body, env) {
  const token = String(body.token ?? '').toLowerCase()
  const where = body.env === 'sandbox' ? 'sandbox' : 'production'
  if (!TOKEN.test(token)) throw new Refused('token')
  const device = `${where === 'sandbox' ? 's' : 'p'}.${token}`
  return { device, key: await sign(env, device) }
}

async function send(body, env) {
  const device = String(body.device ?? '')
  const [where, token] = device.split('.')
  if (!['s', 'p'].includes(where) || !TOKEN.test(token ?? '')) throw new Refused('device')
  if (!(await same(String(body.key ?? ''), await sign(env, device)))) throw new Refused('key', 403)
  if (!(await allowed(env, device))) throw new Refused('rate', 429)
  const blob = String(body.p ?? '')
  if (!blob || blob.length > MAX_BLOB || !/^[A-Za-z0-9+/=_-]+$/.test(blob)) throw new Refused('payload')
  const urgent = body.urgent === true
  const collapse = typeof body.collapse === 'string' && /^[a-z0-9-]{1,64}$/.test(body.collapse) ? body.collapse : null

  // what anyone sees before the app has decrypted it (and if it could not): the app's name, nothing of the home
  const payload = {
    aps: {
      alert: { title: 'Paddock', body: '…' },
      sound: 'default',
      'mutable-content': 1,
      'interruption-level': urgent ? 'time-sensitive' : 'active',
      ...(Number.isInteger(body.badge) && body.badge >= 0 && body.badge < 1000 ? { badge: body.badge } : {}),
    },
    p: blob,
  }
  const headers = {
    authorization: `bearer ${await appleToken(env)}`,
    'apns-topic': env.APNS_TOPIC,
    'apns-push-type': 'alert',
    'apns-priority': '10',
    'apns-expiration': String(Math.floor(Date.now() / 1000) + 3600),
    'content-type': 'application/json',
  }
  if (collapse) headers['apns-collapse-id'] = collapse
  const host = where === 's' ? ENVS.sandbox : ENVS.production
  const answer = await fetch(`https://${host}/3/device/${token}`, { method: 'POST', headers, body: JSON.stringify(payload) })
  if (answer.status === 200) return json({ ok: true })
  const reason = await answer
    .json()
    .then((r) => String(r.reason ?? ''))
    .catch(() => '')
  // the app was removed, or the token is not one of this environment: the integration forgets the phone
  if (answer.status === 410 || reason === 'BadDeviceToken' || reason === 'Unregistered' || reason === 'DeviceTokenNotForTopic') return json({ gone: true, reason }, 200)
  if (answer.status === 403 && reason === 'ExpiredProviderToken') cachedToken = null
  return json({ error: 'apple', status: answer.status, reason }, 502)
}

// ---------- signatures ----------

let hmacKey = null
async function sign(env, text) {
  if (!env.RELAY_SECRET || env.RELAY_SECRET.length < 32) throw new Refused('not_configured', 503)
  hmacKey ??= await crypto.subtle.importKey('raw', new TextEncoder().encode(env.RELAY_SECRET), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign'])
  return base64url(await crypto.subtle.sign('HMAC', hmacKey, new TextEncoder().encode(text)))
}

/** Compares two strings in a time that does not depend on where they differ. */
async function same(a, b) {
  const [x, y] = await Promise.all([a, b].map((s) => crypto.subtle.digest('SHA-256', new TextEncoder().encode(s))))
  const u = new Uint8Array(x)
  const v = new Uint8Array(y)
  let diff = 0
  for (let i = 0; i < u.length; i++) diff |= u[i] ^ v[i]
  return diff === 0
}

// Apple's token (JWT, ES256): made again every 50 minutes, Apple wants one between 20 and 60 minutes old
let cachedToken = null
let signingKey = null
export async function appleToken(env, now = Date.now()) {
  if (cachedToken && now - cachedToken.at < 50 * 60e3) return cachedToken.jwt
  if (!env.APNS_KEY || !env.APNS_KEY_ID || !env.APNS_TEAM_ID || !env.APNS_TOPIC) throw new Refused('not_configured', 503)
  signingKey ??= await crypto.subtle.importKey('pkcs8', pem(env.APNS_KEY), { name: 'ECDSA', namedCurve: 'P-256' }, false, ['sign'])
  const head = base64url(new TextEncoder().encode(JSON.stringify({ alg: 'ES256', kid: env.APNS_KEY_ID })))
  const claims = base64url(new TextEncoder().encode(JSON.stringify({ iss: env.APNS_TEAM_ID, iat: Math.floor(now / 1000) })))
  // WebCrypto gives r || s (64 bytes), which is what a JWT wants
  const signature = await crypto.subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, signingKey, new TextEncoder().encode(`${head}.${claims}`))
  cachedToken = { jwt: `${head}.${claims}.${base64url(signature)}`, at: now }
  return cachedToken.jwt
}

function pem(text) {
  const b64 = String(text).replace(/-----[^-]+-----/g, '').replace(/\s+/g, '')
  return Uint8Array.from(atob(b64), (c) => c.charCodeAt(0)).buffer
}

function base64url(buffer) {
  let s = ''
  for (const b of new Uint8Array(buffer)) s += String.fromCharCode(b)
  return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '')
}
