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
  /** Which way the current runs: a band of light climbs the charge while it fills, and falls through it while it empties. */
  flow?: 'charging' | 'discharging' | 'idle'
}

export function BatteryCard({ title, kwh, note, level, percent, flow = 'idle' }: BatteryCardProps) {
  const height = Math.max(0, Math.min(100, level))
  return (
    <div className={styles.card}>
      <div className={styles.level} style={{ height: `${height}%` }} data-empty={height < 0.5 || undefined} data-full={height > 99.5 || undefined} data-flow={flow !== 'idle' ? flow : undefined}>
        {flow !== 'idle' && <span className={styles.band} />}
      </div>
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
