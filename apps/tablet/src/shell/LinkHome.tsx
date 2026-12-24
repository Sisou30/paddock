import { useState } from 'react'
import { linkAsked, linkReturn, loadCredentials } from '@paddock/core'
import { config, configSource } from '../config'
import { isDesktop } from '../desktop'
import { ha } from '../ha'
import { t } from '../i18n'
import styles from './SetupScreen.module.css'

/** Forgets the request, so that a reload does not ask again. */
function forget() {
  const query = new URLSearchParams(location.search)
  query.delete('link')
  query.delete('from')
  history.replaceState(null, '', `${location.pathname}?${query}${location.hash}`)
}

/** The other home asked to watch this one (see core/ha/link): nothing is given without a touch here. */
export function LinkHome() {
  // the example's other home is fiction: only this home's own settings say who may ask
  const [asked, setAsked] = useState(() => (isDesktop || configSource === 'example' ? null : linkAsked(location.search, config.multiHome)))
  const [busy, setBusy] = useState(false)
  const [failed, setFailed] = useState(false)
  if (!asked) return null

  function close() {
    forget()
    setAsked(null)
  }

  async function allow() {
    if (!asked || asked === 'unknown') return
    setBusy(true)
    setFailed(false)
    try {
      const token = await ha.command<string>({
        type: 'auth/long_lived_access_token',
        // Home Assistant refuses two tokens of one name
        client_name: `Paddock · ${asked.home.name} · ${new Date().toISOString().slice(0, 19).replace('T', ' ')}`,
        lifespan: 3650,
      })
      forget()
      location.assign(linkReturn(asked.home.url, token, asked.nonce))
    } catch (error) {
      console.warn('[paddock] link', error)
      setBusy(false)
      setFailed(true)
    }
  }

  return (
    <div className={styles.overlay}>
      <div className={styles.card}>
        {asked === 'unknown' ? (
          <p>{t('homes.link.unknown', { address: loadCredentials().url })}</p>
        ) : (
          <>
            <h2>{t('homes.link.title', { name: asked.home.name })}</h2>
            <p>{t('homes.link.help', { name: asked.home.name })}</p>
            <button type="button" className={styles.submit} disabled={busy} onClick={allow}>
              {t('homes.link.allow')}
            </button>
            <div className={styles.message}>{failed ? t('homes.link.failed') : ''}</div>
          </>
        )}
        <button type="button" className={styles.other} onClick={close}>
          {t('homes.link.cancel')}
        </button>
      </div>
    </div>
  )
}
