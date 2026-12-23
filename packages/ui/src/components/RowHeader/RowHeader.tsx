import { Icon } from '../Icon/Icon'
import styles from './RowHeader.module.css'

export interface RowHeaderProps {
  title: string
  subtitle?: string
  /** Highlights the subtitle (e.g. "2 on"). */
  highlight?: boolean
  /** A button under the title that acts on the whole row. */
  action?: { icon: string; label: string; onPress: () => void }
}

/** Title column on the left of a row of tiles ("Living room · 1 on"). */
export function RowHeader({ title, subtitle, highlight = false, action }: RowHeaderProps) {
  return (
    <div className={styles.header}>
      <span className={styles.title}>{title}</span>
      {subtitle !== undefined && <span className={highlight ? styles.highlight : styles.subtitle}>{subtitle}</span>}
      {action && (
        <button className={styles.action} onClick={action.onPress}>
          <Icon name={action.icon} size={20} />
          {action.label}
        </button>
      )}
    </div>
  )
}
