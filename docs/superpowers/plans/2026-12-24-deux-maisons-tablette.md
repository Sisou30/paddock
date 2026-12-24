# Two Homes, Wall Tablet and Browser — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Switch between a main and a second home from the tablet, see that something happens in the other one, and see its doorbell.

**Architecture:** Each home keeps its own Paddock; switching navigates to the other address. A second `HomeAssistant` instance watches the other home (dot, doorbell). Rules are pure functions in `core/src/domain/homes.ts`.

**Tech Stack:** TypeScript, React, Zustand, Vitest, home-assistant-js-websocket. No new dependency.

**Spec:** `docs/superpowers/specs/2026-12-24-deux-maisons-design.md`. The iPhone has its own plan (`2026-12-24-deux-maisons-iphone.md`).

## Global Constraints

- Follow the `paddock-develop` skill and `AGENTS.md`. Branch from `main` (`two-homes`), not from the current fix branch.
- Without `multiHome` in `paddock.yaml`, nothing changes on any screen.
- Desktop app (`isDesktop`): the switcher and the watching are off.
- One other home. Names are cut with `…`; advised 12 characters.
- Visit comes back after **5 minutes** without a touch (tablet layout only). Switcher closes after **5 s**, on outside tap, on Escape.
- Every new text in every file of `apps/tablet/src/i18n/locales/` (`pnpm check:i18n`). Tokens `--pd-*`, CSS Modules.
- Nothing about a real home in a tracked file. No real device is operated to test.
- Commits end with `Co-Authored-By: Claude Sonnet 5.6 <noreply@anthropic.com>`.

## Review Focus

1. The configured address of the other home changes: the token saved for the old address must never be sent to the new one (Task 5).
2. A visit, then the switcher used to go back: no bounce to the other home afterwards (Task 2).
3. The other home is down at start, or drops later: grey dot, retries, the current home unaffected (Task 5).
4. A sign-in return this device did not start: credentials untouched (Task 4).
5. An old ring (tablet restarted, reconnection): no full screen (Task 6).

---

### Task 0: Verify what two origins allow (throwaway)

Two disposable Home Assistant instances (Docker, two ports), no real home. From a page served by A:

- [ ] `getAuth({ hassUrl: B })` goes to B, comes back, and the code exchange succeeds without `cors_allowed_origins`.
- [ ] A websocket to B answers `paddock/config`, entity states, `paddock/alarm/subscribe`.
- [ ] An `<img>` with B's `entity_picture` shows; WebRTC live works with a demo camera; note what HLS does.
- [ ] Write the results at the end of this file. If sign-in or websocket fails, stop and go back to the spec. If only video fails, Task 6 shows the refreshed picture.

### Task 1: The `multiHome` setting

**Files:** Modify `packages/core/src/config/schema.ts`, `validate.ts`, `validate.test.ts`, `apps/tablet/src/config/paddock.config.example.ts`, `apps/apple/Shared/PaddockConfig.swift`, `apps/apple/Homation/Sources/HA/DemoHome.swift`, `docs/{en,fr}/configuration.md`; regenerate `paddock.example.yaml` and the Swift fixture.

**Produces:** `OtherHomeConfig { name: string; url: string }`, `MultiHomeConfig { name: string; others: OtherHomeConfig[] }`, `PaddockConfig.multiHome?: MultiHomeConfig`; Swift `PaddockConfig.MultiHome?` with the same fields.

- [ ] Failing tests in `validate.test.ts` (on a copy of the example): `url: 'javascript:alert(1)'`, `'ftp://x'`, `'https://cabin.example.org/lovelace'` each give one **warning** at `multiHome.others[0].url`; `'https://cabin.example.org'` and with a trailing `/` give none; two entries give `{ path: 'multiHome.others', kind: 'limit', expected: '1', level: 'warning' }`; a missing `name` is an error.
- [ ] Run `pnpm test validate` → FAIL.
- [ ] Add the interfaces (each field commented), a `url` rule in `validate.ts`, the limit check next to `energyConsumers`.
- [ ] Example: `multiHome: { name: 'Home', others: [{ name: 'Cabin', url: 'https://cabin.example.org' }] }`. Add the Swift struct; `DemoHome` drops it (no switcher in the demo).
- [ ] `pnpm config:export --example`; document the block in both `configuration.md`.
- [ ] `pnpm test && pnpm typecheck && pnpm config:check --example && pnpm check:private`, and the `SharedTests` scheme (`apps/apple/README.md`) → PASS. Commit `Two homes: the multiHome setting`.

### Task 2: The rules

**Files:** Create `packages/core/src/domain/homes.ts`, `homes.test.ts`; modify `packages/core/src/index.ts`.

**Produces:**
```ts
export interface OtherHome { name: string; url: string }          // url = origin, no trailing slash
export function otherHome(multi?: MultiHomeConfig): OtherHome | null   // null: absent, empty list, address not http(s)
export function isVisit(search: string): boolean                   // ?visit=1
export function switchUrl(home: OtherHome, visiting: boolean): string
export const VISIT_MS = 5 * 60_000
export function canProbe(pageProtocol: string, url: string): boolean
export type HomeDot = 'alarm' | 'unreachable' | 'event' | null
export function homeDot(i: { connected: boolean; alarm: boolean; alerts: number; unseen: boolean }): HomeDot
export function watchedAlerts(alerts: Alert[]): number             // only 'openings', 'gate-open', 'person'
```

- [ ] Failing tests:
```ts
expect(switchUrl(cabin, false)).toBe('https://cabin.example.org/local/paddock.html?visit=1')
expect(switchUrl(cabin, true)).toBe('https://cabin.example.org/local/paddock.html')   // going back: no bounce
expect(canProbe('https:', 'http://homeassistant.local:8123')).toBe(false)
expect(canProbe('http:', 'https://cabin.example.org')).toBe(true)
expect(homeDot({ connected: false, alarm: true, alerts: 1, unseen: true })).toBe('alarm')
expect(homeDot({ connected: false, alarm: false, alerts: 1, unseen: false })).toBe('unreachable')
expect(homeDot({ connected: true, alarm: false, alerts: 0, unseen: true })).toBe('event')
expect(homeDot({ connected: true, alarm: false, alerts: 0, unseen: false })).toBeNull()
expect(watchedAlerts([{ kind: 'rain', minutes: 5, text: '' }, { kind: 'person', camera: 'Porch' }])).toBe(1)
```
- [ ] Run `pnpm test homes` → FAIL. Implement. Run → PASS. Commit `Two homes: rules`.

### Task 3: The switcher

**Files:** Create `packages/ui/src/components/HomeSwitch/HomeSwitch.{tsx,module.css}`, `apps/tablet/src/widgets/HomeSwitchWidget.tsx`; modify `packages/ui/src/index.ts`, `apps/tablet/src/shell/Sidebar.tsx`, `apps/tablet/src/phone/PhoneShell.tsx`, the locales.

**Consumes:** Task 2. **Produces:**
```ts
HomeSwitch(props: { names: [string, string]; dot: 'alarm'|'unreachable'|'event'|null; dotLabel: string;
                    size: 'sidebar' | 'title'; onSelectOther: () => void })
```
`names[0]` is the home shown. Closed: house icon, name, `chevron_right`, dot. Open: `Segmented` unfolding to the right (`--pd-ease-nav`), dot on the second option; `useEscape`; none of the motion with reduced motion or `data-pd-still`.

- [ ] Component as above. Dot colours: `--pd-coral`, `--pd-text-3`, `--pd-accent`.
- [ ] Widget: nothing when `otherHome(config.multiHome)` is null or `isDesktop`. Choosing the other: if `canProbe`, `fetch(url + '/manifest.json', { mode: 'no-cors' })` with a 4 s limit; on failure show `homes.unreachable` ("{name} does not answer") under the name for 4 s; else `location.assign(switchUrl(home, isVisit(location.search)))`.
- [ ] Sidebar: above `ClockWidget`, centred on the height of the tab bar; tighten the three `Divider` spaces only when shown. Phone: replaces the `h1` on the home view; on other views the date line reads `"{home} · {date}"`.
- [ ] Visit return (in the widget, tablet layout only): when `isVisit` and `now - useUi.lastTouch > VISIT_MS`, `location.assign(switchUrl(home, true))`.
- [ ] Texts: `homes.switch`, `homes.unreachable`, `homes.alarm`, `homes.event`, `homes.offline`.
- [ ] Verify with `pnpm dev`: tablet size and 393 px (`?layout=phone`), sidebar with the music player and two agenda events, a 20-character name; without the block, screenshots identical to `main`.
- [ ] `pnpm check:i18n && pnpm typecheck && pnpm build` → PASS. Commit `Two homes: switching from the tablet`.

### Task 4: A sign-in return only for what was asked

**Files:** Modify `packages/core/src/ha/signin.ts`, `signin.test.ts`, `apps/tablet/src/main.tsx`, `shell/SetupScreen.tsx`.

**Produces:**
```ts
export type SignInPurpose = 'home' | 'other'
export function signInElsewhere(url: string, purpose?: SignInPurpose): void   // default 'home'
export function expectedReturn(search: string, stored: string | null): { url: string; purpose: SignInPurpose } | null
returnFromSignIn(name): Promise<{ url: string; token: string; purpose: SignInPurpose } | null>
```
`signInElsewhere` stores `{ nonce, url, purpose }` in `sessionStorage['paddock_signin']` and passes `redirectUrl` = current address plus `pd=<nonce>` to `getAuth`.

- [ ] First read how the installed `home-assistant-js-websocket` checks `state`; note it here.
- [ ] Failing tests of `expectedReturn`: matching `pd` → the record; wrong `pd`, no `pd`, nothing stored, broken JSON → `null`. Plus: a returned `hassUrl` whose origin differs from the stored url is refused.
- [ ] Implement; `returnFromSignIn` returns null without calling `getAuth` when not expected, removes the record and `pd`. `main.tsx` saves credentials only for purpose `'home'`; `'other'` goes to Task 5's `saveOtherCredentials`.
- [ ] `pnpm test signin` → PASS; try the real redirect sign-in once on the test instances. Commit `Sign-in: accept only a return this device asked for`.

### Task 5: Watching the other home

**Files:** Create `apps/tablet/src/stores/otherhome.store.ts`, `apps/tablet/src/stores/otherhome.credentials.ts`, `.../otherhome.credentials.test.ts`; modify `packages/core/src/ha/connection.ts`, `apps/tablet/src/start.tsx`, `HomeSwitchWidget.tsx`, `HomeSwitch`, locales.

**Produces:** `HomeAssistant.close(): void`; `saveOtherCredentials(c: Credentials)`, `otherCredentials(url: string): Credentials | null` (`localStorage['paddock_other']`, **null unless the saved url equals `url`**); `useOtherHome` `{ signedIn: boolean; status: ConnectionStatus; config: PaddockConfig | null; dot: HomeDot; unseen: boolean }`; `otherHa: HomeAssistant`.

- [ ] Failing test: saved for `https://a.example.org`, asked for `https://b.example.org` → null. Implement → PASS.
- [ ] Store: connect with those credentials, retry every 30 s after a failure, fetch `paddock/config` and check it with `validateConfig`, subscribe to `paddock/alarm/subscribe`; alerts = `watchedAlerts(buildAlerts(...))` built from the other config with `readOpenings`/`openingsStatus`, `gateEntries`/`toGateView`, its camera person sensors. Recompute on entities and every minute. `dot = homeDot(...)`.
- [ ] Not signed in: grey dot, and under the open switcher a button `homes.connect` ("Connect to {name}") → `signInElsewhere(url, 'other')`.
- [ ] Verify on the test instances: each dot; B stopped then restarted; A stays responsive. Commit `Two homes: the dot`.

### Task 6: The other home's doorbell

**Files:** Modify `packages/core/src/domain/cameras.ts` + test, `apps/tablet/src/live/camera-stream.ts`, `stores/cameras.store.ts`, `widgets/CameraOverlays.tsx`, `stores/otherhome.store.ts`, `packages/ui/src/components/CameraViewer`.

**Produces:** `ringSeen(previous: string | undefined, state: string | undefined, now: number): { last: string | undefined; ring: boolean }` (moved from `cameras.store`); `startCameraStream(entity, host, cb, source: { ha: HomeAssistant; url: string } = current)`; `CameraViewer` prop `place?: string`.

- [ ] Failing tests of `ringSeen`: first value seen → no ring; `unknown`/`unavailable` → no ring; new timestamp younger than 120 s → ring; older → none. Implement, use it for the current home → PASS.
- [ ] On a ring of the other home: wake (`saver: false`), open the full-screen viewer with its camera, its actions (sent through `otherHa`) and `place` = its name, written large; same 120 s closing. A ring of the current home replaces it. Set `unseen` (cleared by switching there).
- [ ] Person detected also sets `unseen`; nothing takes the screen.
- [ ] Verify on the test instances: ring B → full screen on A; restart A after a ring → nothing. Commit `Two homes: the other home's doorbell`.

### Task 7: Guides and last checks

**Files:** `docs/{en,fr}/install.md`, `security.md`.

- [ ] "Add a second home": install Paddock there, remote access (Nabu Casa, VPN or reverse proxy), declare each home in the other, connect once, kiosk must allow the second address, what the dot means. Security: non-administrator account on each, prefer https, the tablet holds a token of both.
- [ ] `pnpm check:private && pnpm check:i18n && pnpm typecheck && pnpm test && pnpm build && pnpm config:check --example` → PASS. Commit. Deploy only with the person's yes.

## Task 0 results (2026-12-24)

Two disposable Home Assistant 2026.12.3 (no Docker on this machine: `uv` virtualenv, localhost only), page served
by A, B on another origin, no `cors_allowed_origins`.

| Check | Result |
|---|---|
| Sign in to B from A (`getAuth` redirect), code exchange, long-lived token | works |
| Websocket: `paddock/config`, entities, `paddock/alarm/subscribe` | works |
| `<img>` with B's `entity_picture`, `manifest.json` probe | works |
| REST `fetch` to B | blocked (not used) |
| HLS through hls.js | blocked: `/api/hls` only answers configured origins (from headers and source; no stream played) |
| WebRTC | **not tested** (the demo camera only offers HLS); its signalling goes over the websocket |

Consequences:

- Task 6: the other home's live view is WebRTC, else the refreshed picture. No HLS fallback there. Try it with a real
  go2rtc camera before calling it done. Safari's own HLS needs no CORS and may stay as it is.
- A page served in https cannot reach an http home (mixed content): sign-in and dot impossible. Say it in
  `install.md` (Task 7) and in the dot's help; switching by navigation still works.
- Task 4: `home-assistant-js-websocket` checks `state` only when it carries a `nonce`, which it adds only with PKCE
  (secure pages). A crafted return without `nonce` is accepted, so the check is still needed. Make the nonce with
  `crypto.getRandomValues`: `randomUUID` and `subtle` do not exist on an http page.
