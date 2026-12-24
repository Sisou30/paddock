import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import { layoutFor } from '@paddock/ui'
import { App } from './App'
import { config } from './config'
import { isDesktop, startDesktop } from './desktop'
import { startConnection } from './stores/connection.store'
import { startOtherHome } from './stores/otherhome.store'
import { watchVisit } from './visit'
import { watchHome, watchIdle } from './stores/ui.store'
// Data sources that start with the connection
import './stores/agenda.store'
import './stores/weather.store'
import './stores/energy.store'
import './stores/music.store'
import './stores/cameras.store'
import './stores/gaming.store'
import './stores/account.store'
import './stores/automations.store'

/** Loaded once the configuration is known (see main.tsx). */
export function start() {
  startConnection()
  startOtherHome()
  startDesktop()
  // The screensaver protects a wall tablet that stays on; a computer has its own
  // and a phone is held in the hand, then locked
  if (!isDesktop && layoutFor(window.innerWidth, window.innerHeight) !== 'phone') {
    watchIdle(config.idleMinutes)
    watchHome(config.homeAfterMinutes)
    watchVisit()
  }
  createRoot(document.getElementById('root')!).render(
    <StrictMode>
      <App />
    </StrictMode>,
  )
}
