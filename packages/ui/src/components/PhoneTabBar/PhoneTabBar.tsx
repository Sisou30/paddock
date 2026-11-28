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

/** Bottom navigation of the phone layout: the current tab widens into a pill with its name. */
export function PhoneTabBar({ tabs, current, onSelect }: PhoneTabBarProps) {
  return (
    <nav className={styles.bar}>
      {tabs.map((tab) => {
        const active = tab.id === current
        return (
          <button key={tab.id} title={tab.label} aria-current={active ? 'page' : undefined} className={active ? `${styles.tab} ${styles.active}` : styles.tab} onClick={() => onSelect(tab.id)}>
            <Icon name={tab.icon} size={22} filled={active} />
            {active && <span className={styles.label}>{tab.label}</span>}
            {tab.alert && !active && <span className={styles.alert} />}
          </button>
        )
      })}
    </nav>
  )
}
