import { useEffect, useRef } from 'react'
import { Icon, PhoneTabBar, Stage } from '@paddock/ui'
import { formatLongDate, t } from '../i18n'
import { PlaceholderPage } from '../pages/PlaceholderPage'
import { useCameraList } from '../stores/cameras.store'
import { useMinute } from '../stores/clock.store'
import { useHass } from '../stores/hass.store'
import { useUi, type ViewId } from '../stores/ui.store'
import { PAGES } from '../shell/pages'
import { TABS } from '../shell/tabs'
import { AlarmOverlays } from '../widgets/AlarmWidgets'
import { NavigationMenu } from '../widgets/NavigationMenu'
import { CodeOverlay } from '../widgets/CodeOverlay'
import { openMenu, useMenu } from '../stores/navigation.store'
import { HomeSwitchWidget } from '../widgets/HomeSwitchWidget'
import { homes } from '../stores/otherhome.store'
import { AutomationOverlays } from '../widgets/AutomationOverlays'
import { CameraOverlays } from '../widgets/CameraOverlays'
import { MovieOverlays } from '../widgets/MovieOverlays'
import { OpeningsWidget } from '../widgets/OpeningsWidget'
import { PresenceWidget } from '../widgets/PresenceWidget'
import { SidebarOverlays } from '../widgets/SidebarOverlays'
import { HeatingZoneOverlay } from '../widgets/HeatingWidgets'
import { LightOverlay } from '../widgets/LightWidget'
import { PhoneHome } from './PhoneHome'
import styles from './PhoneShell.module.css'

/** The fifth place of the bar: Plus, or the screen opened from it. */
const MORE = '__more'

/** The phone layout: header, the scrolling screen, and the bar: four tabs (paddock.yaml › navigation.phone), then Plus. */
export function PhoneShell() {
  const view = useUi((s) => s.view)
  const theme = useUi((s) => s.theme)
  const { go, toggleTheme, touched } = useUi.getState()
  const status = useHass((s) => s.status)
  const today = new Date(useMinute() * 60000)
  const someone = useCameraList().some((c) => c.person)
  const menu = useMenu('phone')
  // a screen opened from Plus takes its place, named, until another tab is chosen
  const fromMore = !menu.main.includes(view)

  // every screen starts at its top
  const scroll = useRef<HTMLElement>(null)
  // a block, not an expression: scrollTo returns a promise in recent browsers, and React would call it as a cleanup
  useEffect(() => {
    scroll.current?.scrollTo({ top: 0 })
  }, [view])

  const Page = view === 'home' ? PhoneHome : PAGES[view]
  const tab = TABS.find((x) => x.id === view)
  const two = homes()
  const date = formatLongDate(today)

  return (
    <Stage theme={theme} onActivity={touched}>
      <div className={styles.root}>
        <header className={styles.header}>
          <div className={styles.titles}>
            <span className={styles.date}>
              <i className={styles.dot} data-status={status === 'live' ? 'live' : status === 'error' ? 'error' : 'pending'} />
              {/* away from the home page, the small line says which home one acts on */}
              {two && view !== 'home' && `${two.name} · `}
              {status === 'live' ? date : t(`conn.${status}`)}
            </span>
            {two && view === 'home' ? <HomeSwitchWidget size="title" /> : <h1 className={styles.title}>{t(tab?.label ?? 'tab.home')}</h1>}
          </div>
          <OpeningsWidget />
          <PresenceWidget />
          <button className={styles.theme} title={t('theme.toggle')} onClick={toggleTheme}>
            <Icon name="contrast" size={22} filled />
          </button>
        </header>
        <main ref={scroll} className={styles.scroll}>
          <div key={view} className={styles.page} data-view={view}>
            {Page ? <Page /> : <PlaceholderPage label={tab?.label ?? 'tab.home'} icon={tab?.icon ?? 'home'} />}
          </div>
        </main>
        <div className={styles.bar}>
          <PhoneTabBar
            tabs={[
              ...menu.main.map((id) => {
                const screen = TABS.find((x) => x.id === id)!
                return { id, label: t(screen.label), icon: screen.icon, alert: id === 'cameras' && someone }
              }),
              fromMore && tab
                ? { id: MORE, label: t(tab.label), icon: tab.icon }
                : { id: MORE, label: t('nav.plus'), icon: 'grid_view', alert: someone && !menu.main.includes('cameras') },
            ]}
            current={fromMore ? MORE : view}
            onSelect={(id) => (id === MORE ? openMenu(0) : go(id as ViewId))}
          />
        </div>
      </div>
      <SidebarOverlays />
      <HeatingZoneOverlay />
      <LightOverlay />
      <CameraOverlays />
      <MovieOverlays />
      <AutomationOverlays />
      <AlarmOverlays />
      <NavigationMenu bar="phone" />
      <CodeOverlay />
    </Stage>
  )
}
