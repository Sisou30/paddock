import { Stage } from '@paddock/ui'
import { PlaceholderPage } from '../pages/PlaceholderPage'
import { useUi } from '../stores/ui.store'
import { PAGES } from './pages'
import { Sidebar } from './Sidebar'
import { TABS } from './tabs'
import { AlarmOverlays } from '../widgets/AlarmWidgets'
import { NoticesOverlay } from '../widgets/NoticesWidgets'
import { NavigationMenu } from '../widgets/NavigationMenu'
import { CodeOverlay } from '../widgets/CodeOverlay'
import { AutomationOverlays } from '../widgets/AutomationOverlays'
import { CameraOverlays } from '../widgets/CameraOverlays'
import { MovieOverlays } from '../widgets/MovieOverlays'
import { SidebarOverlays } from '../widgets/SidebarOverlays'
import { HeatingZoneOverlay } from '../widgets/HeatingWidgets'
import { LightOverlay } from '../widgets/LightWidget'
import { SaverWidget } from '../widgets/SaverWidget'
import { TopNav } from './TopNav'
import styles from './Shell.module.css'

/** Sidebar + navigation + current page, on the scaled stage. */
export function Shell() {
  const view = useUi((s) => s.view)
  const theme = useUi((s) => s.theme)
  const night = useUi((s) => s.night)
  const touched = useUi((s) => s.touched)
  const saver = useUi((s) => s.saver)
  const tab = TABS.find((t) => t.id === view)

  const Page = PAGES[view]
  const page = Page ? <Page /> : <PlaceholderPage label={tab?.label ?? 'tab.home'} icon={tab?.icon ?? 'home'} />

  return (
    <Stage theme={night ? 'dark' : theme} dimmed={night} onActivity={touched}>
      <Sidebar />
      <TopNav />
      {/* under the screensaver, the animated backgrounds of the page rest */}
      <main className={styles.content} data-pd-still={saver || undefined}>
        <div key={view} className={styles.page}>
          {page}
        </div>
      </main>
      {!saver && <SidebarOverlays />}
      {!saver && <HeatingZoneOverlay />}
      {!saver && <LightOverlay />}
      {!saver && <CameraOverlays />}
      {!saver && <MovieOverlays />}
      {!saver && <AutomationOverlays />}
      {!saver && <AlarmOverlays />}
      {!saver && <NoticesOverlay />}
      {!saver && <NavigationMenu />}
      {!saver && <CodeOverlay />}
      {saver && <SaverWidget />}
    </Stage>
  )
}
