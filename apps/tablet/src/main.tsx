import '@paddock/ui/styles.css'
import { backFromSignIn, loadCredentials, returnFromLink, returnFromSignIn, saveCredentials, saveOtherCredentials, type PaddockConfig } from '@paddock/core'
import { applyConfig, cachedConfig, config, receiveConfig } from './config'
import { deviceName } from './device'
import { ha } from './ha'
import { loadLanguage } from './i18n'

/**
 * Sign in first, then fetch the home's settings from Home Assistant, then load the screens:
 * they read the configuration when their modules are evaluated.
 */
async function boot() {
  // back from Home Assistant's own sign-in page (see the setup screen): this device gets its token
  if (backFromSignIn()) {
    const signedIn = await returnFromSignIn(deviceName())
    if (signedIn) saveCredentials(signedIn)
  }
  // back from the other home, which let this device watch it: never replaces the credentials of this one
  const linked = returnFromLink()
  if (linked) saveOtherCredentials(linked)
  const credentials = loadCredentials()
  const forced = ['#reglages', '#settings'].includes(location.hash)
  if (credentials.url && credentials.token && !forced) {
    try {
      await ha.connect(credentials)
      // paddock.yaml with a mistake the screens cannot live with: same fallback as when it cannot be read
      if (!receiveConfig(await ha.command<PaddockConfig>({ type: 'paddock/config' }))) throw new Error('invalid paddock.yaml')
    } catch (error) {
      // Home Assistant unreachable or restarting: last settings seen on this device.
      // Otherwise not signed in (setup screen), or the Paddock integration / paddock.yaml is missing (warning in the setup screen).
      console.warn('[paddock] configuration', error)
      const cached = cachedConfig()
      if (cached) applyConfig(cached, 'cache')
    }
  }
  // texts are read when the screens' modules are evaluated: the language comes first
  await loadLanguage(config.locale)
  const { start } = await import('./start')
  start()
}

boot()
