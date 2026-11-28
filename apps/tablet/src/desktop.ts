import type { Post } from '@paddock/core'

/**
 * The same interface also runs in the desktop app (apps/desktop, a Tauri window on Mac, Windows and Linux).
 * This is the only place that knows about it: the shell exposes three commands, nothing else.
 */
type Invoke = (command: string, args?: Record<string, unknown>) => Promise<unknown>

const invoke = (globalThis as { __TAURI_INTERNALS__?: { invoke?: Invoke } }).__TAURI_INTERNALS__?.invoke

/** True in the desktop app, false on the wall tablet and in a browser. */
export const isDesktop = typeof invoke === 'function'

/**
 * Signing in with a name and a password: Home Assistant only answers its sign-in requests to its own pages,
 * and the window of the desktop app is not one of them. The shell sends them instead (it is not a browser).
 */
export const desktopPost: Post | undefined = invoke
  ? async (url, body, type) => {
      const [status, text] = (await invoke('sign_in_post', { url, body, form: type === 'form' })) as [number, string]
      let parsed: unknown = null
      try {
        parsed = JSON.parse(text)
      } catch {
        /* not Home Assistant: the caller sees a status without a body */
      }
      return { status, body: parsed }
    }
  : undefined

export function startDesktop() {
  if (!invoke) return
  // Links (sources, game pages…) open in the system browser, not inside the window
  document.addEventListener('click', (event) => {
    const link = (event.target as Element | null)?.closest?.('a[href]') as HTMLAnchorElement | null
    if (!link || !/^https?:\/\//.test(link.href)) return
    event.preventDefault()
    invoke('open_external', { url: link.href }).catch((error) => console.warn('[paddock] link', error))
  })
  // F11: full screen, like a browser
  window.addEventListener('keydown', (event) => {
    if (event.key !== 'F11') return
    event.preventDefault()
    invoke('toggle_fullscreen').catch((error) => console.warn('[paddock] full screen', error))
  })
}
