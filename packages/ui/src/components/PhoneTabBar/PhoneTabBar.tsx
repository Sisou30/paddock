import { useEffect, useRef } from 'react'
import { Icon } from '../Icon/Icon'
import styles from './PhoneTabBar.module.css'

export interface PhoneTab {
  id: string
  label: string
  icon: string
  /** A coral dot on the icon (somebody at a camera, for instance). */
  alert?: boolean
}

export interface PhoneTabBarProps {
  tabs: PhoneTab[]
  current: string
  onSelect: (id: string) => void
}

/** Up to this many tabs share the width; more, and they scroll sideways (the last one, Plus, stays put). */
export const PHONE_BAR_FITS = 5

/**
 * Bottom navigation of the phone layout: the current tab widens into a pill with its name.
 * As many tabs as the home wants: past five they scroll sideways, the last one (Plus) staying at the end.
 */
export function PhoneTabBar({ tabs, current, onSelect }: PhoneTabBarProps) {
  const scroller = useRef<HTMLDivElement>(null)
  const scrolls = tabs.length > PHONE_BAR_FITS
  const head = scrolls ? tabs.slice(0, -1) : tabs
  const last = scrolls ? tabs[tabs.length - 1] : undefined

  // the current tab is always in view, gently
  useEffect(() => {
    if (!scrolls) return
    scroller.current?.querySelector<HTMLElement>('[aria-current="page"]')?.scrollIntoView({ inline: 'nearest', block: 'nearest', behavior: 'smooth' })
  }, [current, scrolls])

  const button = (tab: PhoneTab) => {
    const active = tab.id === current
    return (
      <button key={tab.id} title={tab.label} aria-current={active ? 'page' : undefined} className={active ? `${styles.tab} ${styles.active}` : styles.tab} onClick={() => onSelect(tab.id)}>
        <Icon name={tab.icon} size={22} filled={active} />
        {active && <span className={styles.label}>{tab.label}</span>}
        {tab.alert && !active && <span className={styles.alert} />}
      </button>
    )
  }

  return (
    <nav className={scrolls ? `${styles.bar} ${styles.many}` : styles.bar}>
      {scrolls ? (
        <>
          <div ref={scroller} className={styles.scroller}>
            {head.map(button)}
          </div>
          {last && button(last)}
        </>
      ) : (
        head.map(button)
      )}
    </nav>
  )
}
