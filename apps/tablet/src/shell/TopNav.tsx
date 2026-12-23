import { useRef } from 'react'
import { Icon, TabBar } from '@paddock/ui'
import { barScreens } from '@paddock/core'
import { t } from '../i18n'
import { openMenu, useMenu, useNavigation } from '../stores/navigation.store'
import { useUi } from '../stores/ui.store'
import { OpeningsWidget } from '../widgets/OpeningsWidget'
import { PresenceWidget } from '../widgets/PresenceWidget'
import { TABS } from './tabs'
import styles from './Shell.module.css'

/** The main screens, the current one when it was opened from ⋯, then ⋯ for the others (paddock.yaml › navigation). */
export function TopNav() {
  const view = useUi((s) => s.view)
  const go = useUi((s) => s.go)
  const menu = useMenu()
  const open = useNavigation((s) => s.open)
  const more = useRef<HTMLButtonElement>(null)
  const shown = barScreens(menu, view)
  const tabs = shown.map((id) => TABS.find((tab) => tab.id === id)!).filter(Boolean)

  // where the button's right edge is on the stage: the menu opens under it
  function toggle() {
    const button = more.current
    if (!button) return
    let el: HTMLElement | null = button
    let x = button.offsetWidth
    while (el && el.offsetParent instanceof HTMLElement && !el.offsetParent.hasAttribute('data-pd-layout')) {
      x += el.offsetLeft
      el = el.offsetParent
    }
    if (open) useNavigation.setState({ open: false })
    else openMenu(x)
  }

  // a home with every screen in the bar (or a menu that can be changed) still gets ⋯
  const editable = useNavigation((s) => s.editable)
  const showMore = menu.more.length > 0 || editable
  return (
    <header className={styles.nav}>
      <TabBar
        tabs={tabs.map((tab) => ({ id: tab.id, label: t(tab.label), icon: tab.icon }))}
        current={view}
        onSelect={(id) => go(id as typeof view)}
        trailing={
          showMore && (
            <>
              <span className={styles.split} />
              <button ref={more} className={open ? `${styles.more} ${styles.moreOpen}` : styles.more} title={t('nav.more')} aria-expanded={open} onClick={toggle}>
                <Icon name="more_horiz" size={24} />
              </button>
            </>
          )
        }
      />
      <OpeningsWidget />
      <PresenceWidget />
    </header>
  )
}
