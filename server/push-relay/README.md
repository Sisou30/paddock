# Paddock push relay

A Cloudflare Worker (free plan) that passes the notifications of the Paddock integration to the iPhones of the
Paddock app, through Apple (APNs). One relay serves every home: it holds Apple's key, the homes do not.

It sees nothing of a home. Each iPhone makes its own key and gives it to its Home Assistant only; the integration
encrypts every notification with it, the app's Notification Service Extension decrypts it on the phone. The relay
gets an opaque blob, puts the fixed title "Paddock" around it, and keeps nothing.

```
Home Assistant (Paddock integration) ──► relay (Cloudflare) ──► Apple (APNs) ──► iPhone (Paddock app)
      encrypted for that phone               sees nothing                          decrypts, shows
```

## Endpoints
| | Called by | Body | Answer |
|---|---|---|---|
| `GET /` | anyone | | `{ service, ok }` |
| `POST /v1/register` | the app | `{ token, env: "production" \| "sandbox" }` | `{ device, key }` — `key` signs `device`: only whoever has both can push to the phone |
| `POST /v1/send` | the integration | `{ device, key, p, urgent?, collapse?, badge? }` | `{ ok }`, or `{ gone }` when the app was removed (forget the phone) |

## Set up (Cloudflare dashboard, no terminal)
1. **Workers & Pages › Create application › Start with Hello World**, name `paddock-push`, Deploy.
2. **Edit code**: replace everything with [`worker.js`](worker.js), Deploy.
3. **Settings › Variables and Secrets**:
   | Name | Type | Value |
   |---|---|---|
   | `APNS_KEY_ID` | Text | the key's id (Apple Developer › Keys) |
   | `APNS_TEAM_ID` | Text | the Apple team id |
   | `APNS_TOPIC` | Text | `how.pad.paddock` |
   | `APNS_KEY` | Secret | the whole `.p8` file, `BEGIN` / `END` lines included |
   | `RELAY_SECRET` | Secret | a long random text (`openssl rand -base64 48`); changing it unregisters every phone |
4. **Domains › Add Domain**: `push.<your domain>`.
5. **Security › WAF › Rate limiting rules** (one rule on the free plan): host is `push.<your domain>` and path starts
   with `/v1/` → 20 requests per 10 seconds per IP, block for 10 seconds.
6. Check: `https://push.<your domain>/` answers `{"service":"paddock-push","ok":true}`.

The Apple key needs *Apple Push Notifications service (APNs)*, team scoped, Sandbox & Production. Never put it in
the repository.

## Limits
Each phone gets at most 20 notifications a minute through the relay (`429 {"error":"rate"}` beyond), so that one
home running wild cannot use up the free plan's 100,000 requests a day for everyone. Pasted in the dashboard, the
Worker counts per instance (rough); deployed with `npx wrangler deploy` from this folder, it uses Cloudflare's own
counter (`PHONE_LIMIT` in [`wrangler.toml`](wrangler.toml), which the dashboard cannot set). The integration itself
tells each phone at most 30 times an hour, the alarm always.

## Tests
`node --test server/push-relay/worker.test.mjs` — a made-up key and a pretend Apple.
