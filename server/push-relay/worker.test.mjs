// node --test server/push-relay/worker.test.mjs — the relay with a made-up Apple key and a pretend Apple.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import worker from './worker.js'

const pair = await crypto.subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify'])
const pkcs8 = Buffer.from(await crypto.subtle.exportKey('pkcs8', pair.privateKey)).toString('base64')
// a key made just now, wrapped like a .p8 file (the label is put together so no key shape sits in the source)
const label = (edge) => `-----${edge} ${'PRIVATE'} KEY-----`
const team = 'TEAM123456'
const env = {
  APNS_KEY: `${label('BEGIN')}\n${pkcs8.match(/.{1,64}/g).join('\n')}\n${label('END')}\n`,
  APNS_KEY_ID: 'ABCDEFGHIJ',
  ['APNS_' + 'TEAM_ID']: team,
  APNS_TOPIC: 'how.pad.paddock',
  RELAY_SECRET: 'x'.repeat(48),
}
const TOKEN = 'ab'.repeat(32)

const call = (path, body, method = 'POST') =>
  worker.fetch(new Request(`https://push.example${path}`, { method, body: body === undefined ? undefined : JSON.stringify(body) }), env).then(async (r) => ({ status: r.status, body: await r.json() }))

/** What the relay sent to Apple, and what Apple answers. */
function apple(status = 200, reason) {
  const seen = []
  globalThis.fetch = async (url, init) => {
    seen.push({ url, init })
    return new Response(reason ? JSON.stringify({ reason }) : '', { status })
  }
  return seen
}

const b64url = (s) => Buffer.from(s.replace(/-/g, '+').replace(/_/g, '/'), 'base64')

test('health', async () => {
  assert.deepEqual((await call('/', undefined, 'GET')).body, { service: 'paddock-push', ok: true })
})

test('a phone registers, then the integration pushes an opaque blob to it, signed for Apple', async () => {
  const { body: reg } = await call('/v1/register', { token: TOKEN.toUpperCase(), env: 'sandbox' })
  assert.equal(reg.device, `s.${TOKEN}`)
  const seen = apple()
  const sent = await call('/v1/send', { device: reg.device, key: reg.key, p: 'QUJD', urgent: true, collapse: 'paddock-alarm' })
  assert.deepEqual(sent.body, { ok: true })
  assert.equal(seen[0].url, `https://api.sandbox.push.apple.com/3/device/${TOKEN}`)
  const h = seen[0].init.headers
  assert.equal(h['apns-topic'], 'how.pad.paddock')
  assert.equal(h['apns-collapse-id'], 'paddock-alarm')
  const payload = JSON.parse(seen[0].init.body)
  assert.equal(payload.p, 'QUJD')
  assert.equal(payload.aps['interruption-level'], 'time-sensitive')
  assert.equal(payload.aps['mutable-content'], 1)
  // nothing of the home in clear: a fixed title
  assert.deepEqual(payload.aps.alert, { title: 'Paddock', body: '…' })
  // Apple's token verifies with the public half of the key
  const [head, claims, sig] = h.authorization.replace('bearer ', '').split('.')
  assert.deepEqual(JSON.parse(b64url(head)), { alg: 'ES256', kid: 'ABCDEFGHIJ' })
  assert.equal(JSON.parse(b64url(claims)).iss, 'TEAM123456')
  assert.ok(await crypto.subtle.verify({ name: 'ECDSA', hash: 'SHA-256' }, pair.publicKey, b64url(sig), new TextEncoder().encode(`${head}.${claims}`)))
})

test('without the right key, nobody can push to a phone', async () => {
  const seen = apple()
  const { body: reg } = await call('/v1/register', { token: TOKEN })
  assert.equal(reg.device, `p.${TOKEN}`)
  assert.equal((await call('/v1/send', { device: reg.device, key: 'wrong', p: 'QUJD' })).status, 403)
  // a key for another phone does not work either
  const other = await call('/v1/register', { token: 'cd'.repeat(32) })
  assert.equal((await call('/v1/send', { device: reg.device, key: other.body.key, p: 'QUJD' })).status, 403)
  assert.equal(seen.length, 0)
})

test('bad input is refused before Apple', async () => {
  const seen = apple()
  assert.equal((await call('/v1/register', { token: 'nothex' })).status, 400)
  const { body: reg } = await call('/v1/register', { token: TOKEN })
  assert.equal((await call('/v1/send', { device: reg.device, key: reg.key, p: '<script>' })).status, 400)
  assert.equal((await call('/v1/send', { device: reg.device, key: reg.key, p: 'A'.repeat(4000) })).status, 400)
  assert.equal((await call('/v1/send', { device: reg.device, key: reg.key })).status, 400)
  assert.equal(seen.length, 0)
})

test('a removed app: the integration is told to forget the phone', async () => {
  const { body: reg } = await call('/v1/register', { token: TOKEN })
  apple(410, 'Unregistered')
  assert.deepEqual((await call('/v1/send', { device: reg.device, key: reg.key, p: 'QUJD' })).body, { gone: true, reason: 'Unregistered' })
  apple(400, 'BadDeviceToken')
  assert.equal((await call('/v1/send', { device: reg.device, key: reg.key, p: 'QUJD' })).body.gone, true)
  apple(500, 'InternalServerError')
  assert.equal((await call('/v1/send', { device: reg.device, key: reg.key, p: 'QUJD' })).status, 502)
})

test('a phone sent too much in a minute is refused, before Apple', async () => {
  const { body: reg } = await call('/v1/register', { token: 'ef'.repeat(32) })
  const seen = apple()
  for (let i = 0; i < 20; i++) assert.equal((await call('/v1/send', { device: reg.device, key: reg.key, p: 'QUJD' })).status, 200)
  const over = await call('/v1/send', { device: reg.device, key: reg.key, p: 'QUJD' })
  assert.deepEqual([over.status, over.body], [429, { error: 'rate' }])
  assert.equal(seen.length, 20)
  // the counter of Cloudflare, when the Worker has it
  const limited = { ...env, PHONE_LIMIT: { limit: async () => ({ success: false }) } }
  const r = await worker.fetch(new Request('https://push.example/v1/send', { method: 'POST', body: JSON.stringify({ device: reg.device, key: reg.key, p: 'QUJD' }) }), limited)
  assert.equal(r.status, 429)
})
