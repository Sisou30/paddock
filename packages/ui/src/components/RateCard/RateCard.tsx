import { Icon } from '../Icon/Icon'
import styles from './RateCard.module.css'

export type RateTone = 'blue' | 'white' | 'red' | 'green' | 'yellow' | 'unknown'

export interface RateDay {
  /** "Today", "Tomorrow" */
  caption: string
  /** "Blue", "Not known yet" */
  label: string
  tone: RateTone
}

export interface RateCardProps {
  title: string
  today: RateDay
  tomorrow?: RateDay
  /** Days left in the season, e.g. [{ label: 'Red day · 18', tone: 'red' }] */
  remaining: { label: string; tone: RateTone }[]
}

/** Rate of the day: the colour of today and tomorrow, and the days of each colour left. */
export function RateCard({ title, today, tomorrow, remaining }: RateCardProps) {
  return (
    <div className={styles.card}>
      <div className={styles.head}>
        <span className={styles.title}>
          <Icon name="bolt" size={22} filled color="var(--pd-accent-text)" />
          {title}
        </span>
        {remaining.length > 0 && (
          <div className={styles.remaining}>
            {remaining.map((r) => (
              <span key={r.label} className={styles.left}>
                <span className={`${styles.dot} ${styles[r.tone]}`} />
                {r.label}
              </span>
            ))}
          </div>
        )}
      </div>
      <div className={styles.days}>
        {[today, ...(tomorrow ? [tomorrow] : [])].map((day) => (
          <div key={day.caption} className={`${styles.day} ${styles[day.tone]}`}>
            <span className={styles.caption}>{day.caption}</span>
            <span className={styles.label}>{day.label}</span>
          </div>
        ))}
      </div>
    </div>
  )
}
