import { Icon } from '../Icon/Icon'
import styles from './ReadingList.module.css'

export interface Reading {
  label: string
  /** Already formatted, unit included ("20,5 °C", "Blue"). */
  value: string
  icon?: string
}

export interface ReadingListProps {
  title?: string
  readings: Reading[]
}

/** A short list of values, one per line: name on the left, value on the right. */
export function ReadingList({ title, readings }: ReadingListProps) {
  return (
    <div className={styles.card}>
      {title && <span className={styles.title}>{title}</span>}
      {readings.map((r) => (
        <div key={r.label} className={styles.row}>
          {r.icon && <Icon name={r.icon} size={20} />}
          <span className={styles.label}>{r.label}</span>
          <span className={styles.value}>{r.value}</span>
        </div>
      ))}
    </div>
  )
}
