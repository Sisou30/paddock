import { visitOver } from '@paddock/core'
import { homes } from './stores/otherhome.store'
import { useUi } from './stores/ui.store'
import { leaveFor } from './widgets/HomeSwitchWidget'

/**
 * A wall tablet left on the other home comes back: nobody switches off the heating there believing to be at home.
 * Without that home's settings (its sign-in screen) or a way back declared there, the previous page is this home.
 */
export function watchVisit() {
  setInterval(() => {
    if (!visitOver(location.search, useUi.getState().lastTouch, Date.now())) return
    const found = homes()
    if (found) leaveFor(found.other)
    else history.back()
  }, 15000)
}
