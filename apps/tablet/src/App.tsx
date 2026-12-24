import { useWindowLayout } from '@paddock/ui'
import { PhoneShell } from './phone/PhoneShell'
import { Shell } from './shell/Shell'
import { LinkHome } from './shell/LinkHome'
import { SetupScreen } from './shell/SetupScreen'
import { useConnection } from './stores/connection.store'

export function App() {
  const setupOpen = useConnection((s) => s.setupOpen)
  // a narrow screen held upright gets the phone layout; the same address serves both
  const phone = useWindowLayout() === 'phone'
  return (
    <>
      {phone ? <PhoneShell /> : <Shell />}
      {setupOpen ? <SetupScreen /> : <LinkHome />}
    </>
  )
}
