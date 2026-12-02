import { Icon } from '../Icon/Icon'
import styles from './AlarmCard.module.css'

export interface AlarmCardProps {
  /** off: disarmed · arming: the exit delay runs · armed · alert: a detection, or it has gone off */
  tone: 'off' | 'arming' | 'armed' | 'alert'
  icon: string
  /** "Disarmed", "Active in 0:42", "Armed"… */
  status: string
  /** "3 sensors · silent trial", "since 22:04"… */
  detail?: string
  /** The one thing to do now: arm, cancel, disarm. Without it the card is only read. */
  action?: { label: string; onPress: () => void }
}

/** The alarm at a glance: its state, and the button that arms or disarms it. */
export function AlarmCard({ tone, icon, status, detail, action }: AlarmCardProps) {
  return (
    <div className={`${styles.card} ${styles[tone]}`}>
      <span className={styles.iconCircle}>
        <Icon name={icon} size={28} filled={tone !== 'off'} />
      </span>
      <div className={styles.texts}>
        <span className={styles.status}>{status}</span>
        {detail && <span className={styles.detail}>{detail}</span>}
      </div>
      {action && (
        <button className={styles.action} onClick={action.onPress}>
          {action.label}
        </button>
      )}
    </div>
  )
}
