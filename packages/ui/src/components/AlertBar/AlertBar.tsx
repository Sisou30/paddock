import { useEffect, useRef, useState } from 'react'
import { Icon } from '../Icon/Icon'
import styles from './AlertBar.module.css'

export interface AlertChip {
  icon: string
  title: string
  detail?: string
}

/**
 * Red banner with one chip per alert. Render nothing when there is no alert.
 * Every alert is there: when they do not fit, the row slides under the finger (or the wheel of a mouse),
 * and its end fades where there is more to see.
 */
export function AlertBar({ alerts }: { alerts: AlertChip[] }) {
  const row = useRef<HTMLDivElement>(null)
  // which ends hide something: the fade says where to slide
  const [more, setMore] = useState({ before: false, after: false })

  useEffect(() => {
    const el = row.current
    if (!el) return
    const update = () => {
      const before = el.scrollLeft > 4
      const after = el.scrollLeft + el.clientWidth < el.scrollWidth - 4
      setMore((m) => (m.before === before && m.after === after ? m : { before, after }))
    }
    update()
    const observer = new ResizeObserver(update)
    observer.observe(el)
    el.addEventListener('scroll', update, { passive: true })
    return () => {
      observer.disconnect()
      el.removeEventListener('scroll', update)
    }
  }, [alerts.length])

  if (!alerts.length) return null
  return (
    <div className={styles.bar} role="alert">
      <Icon name="warning" size={24} filled color="var(--pd-coral-text)" />
      <div
        ref={row}
        className={styles.chips}
        data-before={more.before || undefined}
        data-after={more.after || undefined}
        onWheel={(e) => {
          // a mouse wheel turns up and down: here it moves the row sideways
          if (Math.abs(e.deltaY) > Math.abs(e.deltaX)) e.currentTarget.scrollLeft += e.deltaY
        }}
      >
        {alerts.map((a, i) => (
          <div key={i} className={styles.chip}>
            <Icon name={a.icon} size={20} color="var(--pd-alert-icon)" />
            <span className={styles.title}>{a.title}</span>
            <span className={styles.detail}>{a.detail}</span>
          </div>
        ))}
      </div>
    </div>
  )
}
