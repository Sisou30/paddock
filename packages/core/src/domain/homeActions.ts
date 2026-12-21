import type { HomeActionConfig } from '../config/schema'

/**
 * The quick actions of `home.actions`. Some ask for a code first (a lock for children, not security): only on the
 * screens `codeOn` names (tablet, phone), on both without it.
 */

/** The code of a button, as digits (YAML may give 2361 as a number), or null when it has none. */
export function actionCode(cfg: Pick<HomeActionConfig, 'code'>): string | null {
  const code = cfg.code === undefined || cfg.code === null ? '' : String(cfg.code)
  return /^\d{4,8}$/.test(code) ? code : null
}

/** Whether this screen asks for the code before a press. */
export function codeAsked(cfg: Pick<HomeActionConfig, 'code' | 'codeOn'>, layout: 'tablet' | 'phone'): boolean {
  return actionCode(cfg) !== null && (cfg.codeOn ?? ['tablet', 'phone']).includes(layout)
}
