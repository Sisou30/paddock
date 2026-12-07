import { hasMessage, t } from '../i18n'
import type { MessageKey } from '../i18n'

const ESRB: Record<string, string> = { Everyone: 'gaming.esrb.everyone', 'Everyone 10+': 'gaming.esrb.ten', Teen: 'gaming.esrb.teen', Mature: 'gaming.esrb.mature', 'Adults Only': 'gaming.esrb.adults' }
export const esrb = (name: string) => (ESRB[name] ? t(ESRB[name] as MessageKey) : name)
/** RAWG genres are in English: their names are texts `gaming.genre.<name>`; an unknown one stays as it is. */
export const genre = (g: string) => {
  const key = `gaming.genre.${g}`
  return hasMessage(key) ? t(key) : g
}
