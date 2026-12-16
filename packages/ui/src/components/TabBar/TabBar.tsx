import { useLayoutEffect, useRef, useState, type ReactNode } from 'react'
import { Icon } from '../Icon/Icon'
import styles from './TabBar.module.css'

export interface Tab {
  id: string
  label: string
  icon: string
}

export interface TabBarProps {
  tabs: Tab[]
  current: string
  onSelect: (id: string) => void
  /** After the tabs, inside the capsule (the ⋯ button of the other screens). */
  trailing?: ReactNode
}

/**
 * Navigation capsule: icons, and the name of the current screen beside its icon, under a sliding highlight.
 * It takes the room its neighbours leave (the presence chip beside it never moves): the other tabs tighten
 * first, and when the name still does not fit, the current tab goes back to its icon alone.
 */
export function TabBar({ tabs, current, onSelect, trailing }: TabBarProps) {
  const bar = useRef<HTMLElement>(null)
  const highlight = useRef<HTMLSpanElement>(null)
  const lefts = useRef(new Map<string, number>())
  const measured = useRef(-1)
  // counts the changes of the room left to the capsule (the window, the chip beside it), to measure again
  const [room, setRoom] = useState(0)
  // the screen and the room for which the name was found too long: rather no name than half a name
  const [cut, setCut] = useState('')
  const key = `${current}/${room}`
  const named = cut !== key
  // with every screen configured (11 tabs) the capsule gets tighter, so that the presence chip still fits beside it
  const width = tabs.length > 10 ? 54 : 64

  useLayoutEffect(() => {
    const nav = bar.current
    if (!nav?.parentElement) return
    // the capsule's own size follows its content: what matters is what surrounds it
    const observer = new ResizeObserver(() => setRoom((n) => n + 1))
    observer.observe(nav.parentElement)
    for (const neighbour of nav.parentElement.children) if (neighbour !== nav) observer.observe(neighbour)
    // the name is measured with the font it is drawn in: once more when the fonts have arrived
    let listening = true
    document.fonts?.ready.then(() => listening && setRoom((n) => n + 1))
    return () => {
      listening = false
      observer.disconnect()
    }
  }, [])

  useLayoutEffect(() => {
    const nav = bar.current
    const mark = highlight.current
    if (!nav || !mark) return
    const label = nav.querySelector<HTMLElement>('[data-label]')
    if (label && label.scrollWidth > label.clientWidth + 1) {
      setCut(key) // rendered again without the name before anything is painted
      return
    }
    // a slide only between two screens: not on the first measure, nor when the room around changed
    const slide = measured.current === room
    for (const tab of nav.querySelectorAll<HTMLElement>('button[data-tab]')) {
      const id = tab.dataset.tab ?? ''
      const before = lefts.current.get(id)
      const now = tab.offsetLeft
      // the tabs between the old and the new current one change place: they slide there instead of jumping
      if (slide && before !== undefined && before !== now) {
        tab.animate([{ transform: `translateX(${before - now}px)` }, { transform: 'none' }], { duration: 380, easing: 'cubic-bezier(.2,.8,.2,1)' })
      }
      lefts.current.set(id, now)
      if (tab.getAttribute('aria-current')) {
        mark.style.transitionDuration = slide ? '' : '0s'
        mark.style.width = `${tab.offsetWidth}px`
        mark.style.transform = `translateX(${now}px)`
      }
    }
    measured.current = room
  }, [current, tabs.length, key, named, room])

  return (
    <nav ref={bar} className={styles.bar}>
      <span ref={highlight} className={styles.highlight} />
      {tabs.map((tab) => {
        const active = tab.id === current
        return (
          <button
            key={tab.id}
            data-tab={tab.id}
            title={tab.label}
            aria-current={active ? 'page' : undefined}
            className={active ? `${styles.tab} ${styles.active} ${named ? styles.named : ''}` : styles.tab}
            style={active && named ? undefined : { width }}
            onClick={() => onSelect(tab.id)}
          >
            <Icon name={tab.icon} size={24} filled={active} />
            {active && named && (
              <span data-label className={styles.label}>
                {tab.label}
              </span>
            )}
          </button>
        )
      })}
      {trailing}
    </nav>
  )
}
