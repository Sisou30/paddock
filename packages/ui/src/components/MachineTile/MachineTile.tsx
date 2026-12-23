import { Icon } from '../Icon/Icon'
// the same tile as a room's: the machine is one more card of the page
import tile from '../HeatingZoneTile/HeatingZoneTile.module.css'
import styles from './MachineTile.module.css'

export interface MachineTileProps {
  name: string
  icon: string
  /** Already formatted number without unit ("6,0"), undefined when there is no sensor. */
  current?: string
  /** Line under the number ("Outdoor · 5 kWh", "Away until 28 Dec"). */
  status: string
  /** The status reports a fault. */
  fault: boolean
  modes: { id: string; label: string; active: boolean }[]
  onMode: (id: string) => void
  off: boolean
  onPower?: () => void
  powerLabel?: string
  onOpen?: () => void
  openLabel?: string
  large?: boolean
}

/** The machine heating the house: what it measures, what it does, power. */
export function MachineTile(p: MachineTileProps) {
  return (
    <div className={p.large ? `${tile.tile} ${tile.large}` : tile.tile}>
      <div className={tile.head}>
        <button className={tile.open} onClick={p.onOpen} disabled={!p.onOpen} aria-label={p.openLabel}>
          <span className={tile.iconCircle}>
            <Icon name={p.icon} size={24} />
          </span>
          <span className={tile.name}>{p.name}</span>
          {p.onOpen && <Icon name="tune" size={20} />}
        </button>
        {p.onPower && (
          <button className={p.off ? tile.power : `${tile.power} ${tile.powerOn}`} onClick={p.onPower} aria-label={p.powerLabel} aria-pressed={!p.off}>
            <Icon name="power_settings_new" size={22} />
          </button>
        )}
      </div>

      <div className={tile.body}>
        <div className={tile.readout}>
          {p.current !== undefined && (
            <div className={tile.currentRow}>
              <span className={tile.current}>{p.current}</span>
              <span className={tile.degree}>°</span>
            </div>
          )}
          <span className={p.fault ? `${tile.status} ${styles.fault}` : tile.status}>{p.status}</span>
        </div>
        <div className={styles.modes}>
          {p.modes.map((m) => (
            <button key={m.id} aria-pressed={m.active} className={m.active ? `${styles.mode} ${styles.on}` : styles.mode} onClick={() => p.onMode(m.id)}>
              {m.label}
            </button>
          ))}
        </div>
      </div>
    </div>
  )
}
