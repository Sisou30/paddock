import { create } from 'zustand'
import { olderThan } from '@paddock/core'
import { ha } from '../ha'

/**
 * The Paddock integration this Home Assistant runs. `outdated`: older than this interface needs (or too old to say),
 * so some screens lack what they need: a chip on Home asks to update it.
 */
export const useIntegration = create<{ version: string | null; outdated: boolean }>()(() => ({ version: null, outdated: false }))

let asked = false
ha.onStatus(async (status) => {
  if (status !== 'live' || asked) return
  asked = true
  try {
    const info = await ha.command<{ version?: string }>({ type: 'paddock/info' })
    useIntegration.setState({ version: info?.version ?? null, outdated: olderThan(info?.version) })
  } catch {
    // before 0.12.0 the command did not exist
    useIntegration.setState({ version: null, outdated: true })
  }
})
