import { Flames } from '../Ambience/Ambience'
import { Icon } from '../Icon/Icon'
import styles from './HeatingZoneTile.module.css'

export interface HeatingZoneTileProps {
  name: string
  icon: string
  /** Room temperature, already formatted ("20,4"), or '—'. */
  current: string
  /** e.g. "54 %" */
  humidity?: string
  /** Setpoint, already formatted ("21,0°"), or undefined when there is none. */
  target?: string
  /** Caption of the setpoint ("Setpoint", "Computed"). */
  targetCaption: string
  /** Named after the caption and highlighted: the temperature in use ("Comfort"). */
  targetProfile?: string
  /** "Heating", "Off", "Offline"… */
  status: string
  heating: boolean
  off: boolean
  /** − / + around the setpoint. Without it, the setpoint is only shown. */
  onStep?: (direction: 1 | -1) => void
  /** Power button (on / off). */
  onPower?: () => void
  powerLabel?: string
  /** A press on the room's name opens its panel (modes, fan). */
  onOpen?: () => void
  openLabel?: string
  /** Small tile (Home page): the setpoint is read on the status line, − / + are in the room's panel. */
  compact?: boolean
  /** A tall tile (one or two rooms): the temperature and the setpoint are centred and bigger. Not on a phone. */
  large?: boolean
}

/** One room of the heating page: its real temperature, its setpoint and, when allowed, − / + and power. */
export function HeatingZoneTile(p: HeatingZoneTileProps) {
  const warm = p.heating && !p.off
  return (
    <div className={[styles.tile, warm && styles.heating, p.large && styles.large].filter(Boolean).join(' ')}>
      <Flames active={warm} height={30} />
      <div className={styles.head}>
        <button className={styles.open} onClick={p.onOpen} disabled={!p.onOpen} aria-label={p.openLabel}>
          <span className={styles.iconCircle}>
            <Icon name={p.icon} size={24} filled={warm} />
          </span>
          <span className={styles.name}>{p.name}</span>
          {p.onOpen && <Icon name="tune" size={20} />}
        </button>
        {p.onPower && (
          <button className={p.off ? styles.power : `${styles.power} ${styles.powerOn}`} onClick={p.onPower} aria-label={p.powerLabel} aria-pressed={!p.off}>
            <Icon name="power_settings_new" size={22} />
          </button>
        )}
      </div>

      <div className={styles.body}>
        <div className={styles.readout}>
          <div className={styles.currentRow}>
            <span className={styles.current}>{p.current}</span>
            <span className={styles.degree}>°</span>
          </div>
          <span className={warm ? `${styles.status} ${styles.statusHeating}` : styles.status}>
            {warm && <Icon name="local_fire_department" size={16} filled />}
            {p.status}
            {p.humidity && <span className={styles.humidity}>· {p.humidity}</span>}
            {p.compact && p.target !== undefined && <span className={styles.humidity}>· {p.target}</span>}
          </span>
        </div>

        {p.target !== undefined && !p.compact && (
          <div className={styles.stepper}>
            {p.onStep && (
              <button className={styles.round} onClick={() => p.onStep!(-1)} aria-label="−">
                <Icon name="remove" size={22} />
              </button>
            )}
            <div className={styles.setpoint}>
              <span className={p.off ? `${styles.setValue} ${styles.setOff}` : styles.setValue}>{p.target}</span>
              <span className={styles.setCaption}>
                {p.targetCaption}
                {p.targetProfile && (
                  <>
                    {' · '}
                    <span className={styles.profile}>{p.targetProfile}</span>
                  </>
                )}
              </span>
            </div>
            {p.onStep && (
              <button className={styles.round} onClick={() => p.onStep!(1)} aria-label="+">
                <Icon name="add" size={22} />
              </button>
            )}
          </div>
        )}
      </div>
    </div>
  )
}
