import { Icon } from '../Icon/Icon'
import styles from './BatteryCard.module.css'

export interface BatteryCardProps {
  title: string
  kwh: string
  note: string
  /** How full, 0–100: drawn as the level of the card's background, rising from the bottom. */
  level: number
  /** 0–100 written out, only for a real battery with a known capacity */
  percent?: number
}

export function BatteryCard({ title, kwh, note, level, percent }: BatteryCardProps) {
  const height = Math.max(0, Math.min(100, level))
  return (
    <div className={styles.card}>
      <div className={styles.level} style={{ height: `${height}%` }} data-empty={height < 0.5 || undefined} data-full={height > 99.5 || undefined} />
      <span className={styles.title}>
        <Icon name="battery_charging_80" size={22} filled color="var(--pd-green-text)" />
        {title}
      </span>
      <div className={styles.body}>
        <div className={styles.value}>
          <span className={styles.big}>{kwh}</span>
          <span className={styles.unit}>kWh</span>
        </div>
        <div className={styles.note}>{note}</div>
      </div>
      {percent !== undefined && <div className={styles.percent}>{percent} %</div>}
    </div>
  )
}
