import type { Alarm } from '../domain/alarm'
import type { PaddockConfig } from '../config/schema'
import type { HomeAssistant } from './connection'

export interface Follower {
  /** False: settings the dot cannot be read from. */
  valid(config: PaddockConfig): boolean
  config(config: PaddockConfig): void
  ringing(on: boolean): void
  /** True once the settings and the alarm have answered on the line as it is now. */
  checked(on: boolean): void
  /** The token stopped being accepted. */
  refused(): void
}

/**
 * Watches a home over a line that comes and goes. Everything is asked again each time it returns: a Home Assistant
 * that restarts takes connections before Paddock is loaded, and the library forgets a subscription refused then.
 */
export function followHome(ha: Pick<HomeAssistant, 'onStatus' | 'command' | 'subscribe'>, on: Follower, retryMs = 30000): () => void {
  let line = 0
  let worked = false
  let retry: ReturnType<typeof setTimeout> | undefined

  async function ask(mine: number) {
    try {
      const config = await ha.command<PaddockConfig>({ type: 'paddock/config' })
      if (mine !== line) return
      if (!on.valid(config)) throw new Error('invalid paddock.yaml')
      on.config(config)
      try {
        await ha.subscribe<Alarm>({ type: 'paddock/alarm/subscribe' }, (alarm) => mine === line && on.ringing(alarm.state.state === 'triggered'), { resubscribe: false })
      } catch (error) {
        // the settings answered, so Paddock is loaded: an unknown command is an integration without the alarm
        if ((error as { code?: string }).code !== 'unknown_command') throw error
      }
      if (mine === line) on.checked(true)
    } catch (error) {
      if (mine !== line) return
      console.warn('[paddock] other home', error)
      retry = setTimeout(() => ask(mine), retryMs)
    }
  }

  return ha.onStatus((status) => {
    line += 1
    clearTimeout(retry)
    if (status === 'live') {
      worked = true
      void ask(line)
      return
    }
    on.checked(false)
    on.ringing(false)
    if (status === 'error' && worked) {
      worked = false
      on.refused()
    }
  })
}
