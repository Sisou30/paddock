import { Icon } from '../Icon/Icon'
import styles from './HouseCard.module.css'

export interface HouseCardProps {
  title: string
  summary: string
  actions: { icon: string; label: string; onPress: () => void }[]
}

/** "Whole house": what acts on everything of a page. A bar across its top, what one reaches for first. */
export function HouseCard({ title, summary, actions }: HouseCardProps) {
  return (
    <div className={styles.card}>
      <div className={styles.head}>
        <span className={styles.title}>{title}</span>
        <span className={styles.summary}>{summary}</span>
      </div>
      <div className={styles.buttons}>
        {actions.map((action) => (
          <button key={action.label} className={styles.button} onClick={action.onPress}>
            <Icon name={action.icon} size={24} />
            {action.label}
          </button>
        ))}
      </div>
    </div>
  )
}
