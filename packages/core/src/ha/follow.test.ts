import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { HomeAssistant } from './connection'
import { followHome } from './follow'
import type { ConnectionStatus } from './types'

const goodConfig = { fine: true }

/** A line to the other home whose answers the test chooses. */
function fakeHome() {
  let listener: (s: ConnectionStatus) => void = () => {}
  let forward: (alarm: unknown) => void = () => {}
  const home = {
    alarmError: null as null | { code: string },
    subscriptions: 0,
    options: undefined as unknown,
    onStatus: (l: (s: ConnectionStatus) => void) => ((listener = l), () => {}),
    command: vi.fn(async () => goodConfig as never),
    subscribe: async (_m: unknown, cb: (a: never) => void, options?: unknown) => {
      if (home.alarmError) throw home.alarmError
      home.subscriptions += 1
      home.options = options
      forward = cb as (a: unknown) => void
      return () => {}
    },
    status: (s: ConnectionStatus) => listener(s),
    alarm: (state: string) => forward({ state: { state } }),
  }
  return home
}

function follow(home: ReturnType<typeof fakeHome>) {
  const seen = { checked: false, ringing: false, refused: 0, configs: 0 }
  followHome(
    home,
    {
      valid: () => true,
      config: () => (seen.configs += 1),
      ringing: (on) => (seen.ringing = on),
      checked: (on) => (seen.checked = on),
      refused: () => (seen.refused += 1),
    },
    1000,
  )
  return seen
}

const settle = () => vi.advanceTimersByTimeAsync(0)

beforeEach(() => void vi.useFakeTimers())
afterEach(() => void vi.useRealTimers())

describe('following the other home', () => {
  it('is checked once its settings and its alarm have answered', async () => {
    const home = fakeHome()
    const seen = follow(home)
    home.status('live')
    await settle()
    expect(seen).toMatchObject({ checked: true, configs: 1 })
    home.alarm('triggered')
    expect(seen.ringing).toBe(true)
  })

  it('asks again for the settings and the alarm each time the line comes back', async () => {
    const home = fakeHome()
    const seen = follow(home)
    home.status('live')
    await settle()
    home.status('reconnecting')
    expect(seen).toMatchObject({ checked: false, ringing: false })
    home.status('live')
    await settle()
    expect(home.subscriptions).toBe(2)
    expect(home.options).toEqual({ resubscribe: false })
    expect(seen).toMatchObject({ checked: true, configs: 2 })
  })

  it('is not checked, and tries again, while Paddock over there is still starting', async () => {
    const home = fakeHome()
    const seen = follow(home)
    home.command.mockRejectedValueOnce({ code: 'unknown_command' })
    home.status('live')
    await settle()
    expect(seen.checked).toBe(false)
    await vi.advanceTimersByTimeAsync(1000)
    expect(seen.checked).toBe(true)
  })

  it('is not checked while its alarm fails to answer', async () => {
    const home = fakeHome()
    const seen = follow(home)
    home.alarmError = { code: 'unknown_error' }
    home.status('live')
    await settle()
    expect(seen.checked).toBe(false)
    home.alarmError = null
    await vi.advanceTimersByTimeAsync(1000)
    expect(seen.checked).toBe(true)
  })

  it('is checked without an alarm when the integration there has none', async () => {
    const home = fakeHome()
    const seen = follow(home)
    home.alarmError = { code: 'unknown_command' }
    home.status('live')
    await settle()
    expect(seen.checked).toBe(true)
  })

  it('says the token is refused when the line is given up after having worked', async () => {
    const home = fakeHome()
    const seen = follow(home)
    home.status('error')
    expect(seen.refused).toBe(0)
    home.status('live')
    await settle()
    home.status('error')
    expect(seen).toMatchObject({ refused: 1, checked: false })
  })
})

describe('a line that may have died without saying so', () => {
  const withLine = (ping: () => Promise<unknown>) => {
    const home = new HomeAssistant()
    const reconnect = vi.fn()
    Object.assign(home, { connection: { ping, reconnect }, status: 'live' })
    return { home, reconnect }
  }

  it('is left alone when it answers', async () => {
    const { home, reconnect } = withLine(async () => ({}))
    await home.checkAlive(1000)
    expect(reconnect).not.toHaveBeenCalled()
  })

  it('is dropped and opened again when it does not', async () => {
    const { home, reconnect } = withLine(() => new Promise(() => {}))
    const check = home.checkAlive(1000)
    await vi.advanceTimersByTimeAsync(1000)
    await check
    expect(reconnect).toHaveBeenCalledWith(true)
  })
})
