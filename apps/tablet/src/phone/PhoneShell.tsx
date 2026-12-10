import { useEffect, useRef } from 'react'
import { Icon, PhoneTabBar, Segmented, Stage } from '@paddock/ui'
import { formatLongDate, t } from '../i18n'
import type { MessageKey } from '../i18n'
import { PlaceholderPage } from '../pages/PlaceholderPage'
import { useCameraList } from '../stores/cameras.store'
import { useMinute } from '../stores/clock.store'
import { useHass } from '../stores/hass.store'
import { useUi, type ViewId } from '../stores/ui.store'
import { PAGES } from '../shell/pages'
import { TABS } from '../shell/tabs'
import { AlarmOverlays } from '../widgets/AlarmWidgets'
import { AutomationOverlays } from '../widgets/AutomationOverlays'
import { CameraOverlays } from '../widgets/CameraOverlays'
import { MovieOverlays } from '../widgets/MovieOverlays'
import { PresenceWidget } from '../widgets/PresenceWidget'
import { SidebarOverlays } from '../widgets/SidebarOverlays'
import { HeatingZoneOverlay } from '../widgets/HeatingWidgets'
import { LightOverlay } from '../widgets/LightWidget'
import { PhoneHome } from './PhoneHome'
import styles from './PhoneShell.module.css'

/** Five tabs at the bottom; neighbouring screens share a tab and a selector at the top. */
const GROUPS: { id: string; icon: string; label: MessageKey; views: ViewId[]; titled?: 'view' }[] = [
  { id: 'home', icon: 'home', label: 'tab.home', views: ['home'] },
  { id: 'house', icon: 'lightbulb', label: 'phone.house', views: ['lights', 'covers', 'cleaning', 'outdoor', 'automations'] },
  { id: 'cameras', icon: 'videocam', label: 'tab.cameras', views: ['cameras'] },
  { id: 'leisure', icon: 'movie', label: 'phone.leisure', views: ['cinema', 'gaming', 'music'] },
  // heating and energy share a tab: the selector switches between them, and the title names the one shown
  { id: 'energy', icon: 'bolt', label: 'tab.energy', views: ['energy', 'heating'], titled: 'view' },
]
/** Names short enough for five choices side by side. */
const SHORT: Partial<Record<ViewId, MessageKey>> = { automations: 'phone.autos' }

// a screen that is not configured is not offered, and a tab without any screen disappears
const enabled = new Set(TABS.map((tab) => tab.id))
const groups = GROUPS.map((g) => ({ ...g, views: g.views.filter((v) => enabled.has(v)) }))
  .filter((g) => g.views.length)
  // a group named after its view, left with a single one (heating without energy): that screen's name and icon
  .map((g) => {
    const only = g.titled === 'view' && g.views.length === 1 ? TABS.find((x) => x.id === g.views[0]) : undefined
    return only ? { ...g, label: only.label, icon: only.icon } : g
  })
/** The screen last seen in each tab: coming back to the tab comes back to it. */
const last: Record<string, ViewId> = {}

/** The phone layout: header, selector, the scrolling screen, and the tab bar. */
export function PhoneShell() {
  const view = useUi((s) => s.view)
  const theme = useUi((s) => s.theme)
  const { go, toggleTheme, touched } = useUi.getState()
  const status = useHass((s) => s.status)
  const today = new Date(useMinute() * 60000)
  const someone = useCameraList().some((c) => c.person)
  const group = groups.find((g) => g.views.includes(view)) ?? groups[0]
  last[group.id] = view

  // every screen starts at its top
  const scroll = useRef<HTMLElement>(null)
  // a block, not an expression: scrollTo returns a promise in recent browsers, and React would call it as a cleanup
  useEffect(() => {
    scroll.current?.scrollTo({ top: 0 })
  }, [view])

  const Page = view === 'home' ? PhoneHome : PAGES[view]
  const tab = TABS.find((x) => x.id === view)

  return (
    <Stage theme={theme} onActivity={touched}>
      <div className={styles.root}>
        <header className={styles.header}>
          <div className={styles.titles}>
            <span className={styles.date}>
              <i className={styles.dot} data-status={status === 'live' ? 'live' : status === 'error' ? 'error' : 'pending'} />
              {status === 'live' ? formatLongDate(today) : t(`conn.${status}`)}
            </span>
            <h1 className={styles.title}>{t(group.titled === 'view' ? (TABS.find((x) => x.id === view)?.label ?? group.label) : group.label)}</h1>
          </div>
          <PresenceWidget />
          <button className={styles.theme} title={t('theme.toggle')} onClick={toggleTheme}>
            <Icon name="contrast" size={22} filled />
          </button>
        </header>
        {group.views.length > 1 && (
          <div className={styles.sections}>
            <Segmented
              stretch
              size="sm"
              options={group.views.map((v) => ({ id: v, label: t(SHORT[v] ?? TABS.find((x) => x.id === v)!.label) }))}
              value={view}
              onChange={(id) => go(id as ViewId)}
            />
          </div>
        )}
        <main ref={scroll} className={styles.scroll}>
          <div key={view} className={styles.page} data-view={view}>
            {Page ? <Page /> : <PlaceholderPage label={tab?.label ?? 'tab.home'} icon={tab?.icon ?? 'home'} />}
          </div>
        </main>
        <div className={styles.bar}>
          <PhoneTabBar
            tabs={groups.map((g) => ({ id: g.id, label: t(g.label), icon: g.icon, alert: g.id === 'cameras' && someone }))}
            current={group.id}
            onSelect={(id) => {
              const g = groups.find((x) => x.id === id)!
              go(last[g.id] ?? g.views[0])
            }}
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
    </Stage>
  )
}
