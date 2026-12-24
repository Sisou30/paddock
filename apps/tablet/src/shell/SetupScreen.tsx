import { useRef, useState, type FormEvent } from 'react'
import { finishSignIn, isVisit, loadCredentials, signInElsewhere, SignInFlow, type SignInStep } from '@paddock/core'
import { desktopPost, isDesktop } from '../desktop'
import { deviceName } from '../device'
import { t } from '../i18n'
import { useConnection } from '../stores/connection.store'
import styles from './SetupScreen.module.css'

const clean = (url: string) => url.trim().replace(/\/+$/, '')

/**
 * Paddock's own form only works where Home Assistant answers it: a page it serves itself, or the desktop app.
 * From any other address the browser goes to Home Assistant's page and comes back.
 */
function formWorks(url: string) {
  if (isDesktop) return true
  try {
    return new URL(clean(url)).origin === location.origin
  } catch {
    return false
  }
}

/**
 * Signs this device in: the address of Home Assistant, then a name and a password (and the code of a second factor),
 * or a long-lived token pasted by hand. Either way only a token stays, on this device.
 */
export function SetupScreen() {
  const message = useConnection((s) => s.message)
  const connect = useConnection((s) => s.connect)
  const initial = loadCredentials()
  const [url, setUrl] = useState(initial.url)
  const [way, setWay] = useState<'account' | 'token'>('account')
  const [stage, setStage] = useState<'form' | 'code'>('form')
  const [username, setUsername] = useState('')
  const [password, setPassword] = useState('')
  const [code, setCode] = useState('')
  const [token, setToken] = useState(initial.token)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')
  const flow = useRef<SignInFlow | null>(null)

  const here = formWorks(url)

  async function advance(result: SignInStep) {
    if (result.step === 'done') {
      const current = flow.current!
      const made = await finishSignIn(current, result.code, deviceName(), desktopPost)
      setPassword('')
      connect({ url: current.url, token: made })
    } else if (result.step === 'code') {
      setCode('')
      setStage('code')
    } else if (result.step === 'refused') {
      setCode('')
      if (result.reason !== 'code') setStage('form')
      setError(t(`setup.refused.${result.reason}`))
    } else if (isDesktop) {
      setStage('form')
      setError(t('setup.elsewhere.desktop'))
    } else {
      signInElsewhere(url)
    }
  }

  /** One step of the sign-in, with its failures put into words. */
  async function step(run: () => Promise<SignInStep>) {
    setBusy(true)
    setError('')
    try {
      await advance(await run())
    } catch (failure) {
      setStage('form')
      setError(t((failure as Error).message === 'refused' ? 'setup.refused.token' : 'setup.unreachable'))
    } finally {
      setBusy(false)
    }
  }

  async function leave(address: string) {
    setBusy(true)
    setError('')
    try {
      // only to say "unreachable" here instead of on an error page of the browser
      await fetch(`${address}/manifest.json`, { mode: 'no-cors' })
      signInElsewhere(address)
    } catch {
      setError(t('setup.unreachable'))
      setBusy(false)
    }
  }

  function submit(event: FormEvent) {
    event.preventDefault()
    if (busy) return
    const address = clean(url)
    if (!address) return setError(t('setup.required.url'))
    if (way === 'token') {
      if (!token.trim()) return setError(t('setup.required.token'))
      return void connect({ url: address, token: token.trim() })
    }
    if (stage === 'code') {
      if (!code.trim()) return setError(t('setup.required.code'))
      return void step(() => flow.current!.code(code))
    }
    if (!here) return void leave(address)
    if (!username.trim() || !password) return setError(t('setup.required.account'))
    flow.current = new SignInFlow(address, desktopPost)
    void step(() => flow.current!.password(username.trim(), password))
  }

  /** Home Assistant's own page: other ways of signing in, such as trusted networks (a wall tablet signs in with nothing to type). */
  function viaHomeAssistant() {
    if (busy) return
    const address = clean(url)
    if (!address) return setError(t('setup.required.url'))
    void leave(address)
  }

  function change(next: 'account' | 'token') {
    setWay(next)
    setStage('form')
    setError('')
  }

  const asking = way === 'account' && stage === 'code'
  const help = way === 'token' ? 'setup.help.token' : asking ? 'setup.help.code' : here ? 'setup.help.account' : 'setup.help.elsewhere'
  const action = busy ? 'setup.busy' : asking ? 'setup.verify' : way === 'account' && !here ? 'setup.continue' : 'setup.connect'

  return (
    <div className={styles.overlay}>
      <form className={styles.card} onSubmit={submit}>
        <h2>{t('setup.title')}</h2>
        <p>{t(help)}</p>
        {!asking && (
          <>
            <label htmlFor="pd-url">{t('setup.url')}</label>
            <input id="pd-url" type="url" inputMode="url" autoComplete="off" autoCapitalize="none" spellCheck={false} placeholder="http://homeassistant.local:8123" value={url} onChange={(e) => setUrl(e.target.value)} />
          </>
        )}
        {way === 'account' && stage === 'form' && here && (
          <>
            <label htmlFor="pd-username">{t('setup.username')}</label>
            <input id="pd-username" name="username" type="text" autoComplete="username" autoCapitalize="none" autoCorrect="off" spellCheck={false} value={username} onChange={(e) => setUsername(e.target.value)} />
            <label htmlFor="pd-password">{t('setup.password')}</label>
            <input id="pd-password" name="password" type="password" autoComplete="current-password" value={password} onChange={(e) => setPassword(e.target.value)} />
          </>
        )}
        {asking && (
          <>
            <label htmlFor="pd-code">{t('setup.code')}</label>
            <input id="pd-code" name="code" type="text" inputMode="numeric" autoComplete="one-time-code" autoFocus className={styles.code} value={code} onChange={(e) => setCode(e.target.value)} />
          </>
        )}
        {way === 'token' && (
          <>
            <label htmlFor="pd-token">{t('setup.token')}</label>
            <input id="pd-token" type="password" autoComplete="off" placeholder="eyJ…" value={token} onChange={(e) => setToken(e.target.value)} />
          </>
        )}
        <button type="submit" className={styles.submit} disabled={busy}>
          {t(action)}
        </button>
        <div className={styles.message}>{error || message}</div>
        {way === 'account' && stage === 'form' && here && !isDesktop && (
          <button type="button" className={styles.other} onClick={viaHomeAssistant}>
            {t('setup.viaHomeAssistant')}
          </button>
        )}
        <button type="button" className={styles.other} onClick={() => change(asking || way === 'token' ? 'account' : 'token')}>
          {t(asking ? 'setup.restart' : way === 'token' ? 'setup.useAccount' : 'setup.useToken')}
        </button>
        {/* a visit to the other home: its sign-in must not keep the screen there */}
        {isVisit(location.search) && history.length > 1 && (
          <button type="button" className={styles.other} onClick={() => history.back()}>
            {t('homes.back')}
          </button>
        )}
      </form>
    </div>
  )
}
