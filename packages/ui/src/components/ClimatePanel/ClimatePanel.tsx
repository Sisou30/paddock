import { useEscape } from '../../hooks/useEscape'
import { Icon } from '../Icon/Icon'
import { CloseButton, Sheet } from '../Sheet/Sheet'
import styles from './ClimatePanel.module.css'

export interface ClimateChoice {
  id: string
  label: string
  icon?: string
  active: boolean
}

export interface ClimatePanelProps {
  title: string
  icon: string
  /** "20,4" or '—' */
  current: string
  status: string
  /** "21,0°", undefined without a setpoint */
  target?: string
  targetCaption: string
  onStep: (direction: 1 | -1) => void
  modesTitle: string
  modes: ClimateChoice[]
  onMode: (id: string) => void
  fanTitle: string
  fans: ClimateChoice[]
  onFan: (id: string) => void
  presetTitle: string
  presets: ClimateChoice[]
  onPreset: (id: string) => void
  closeLabel: string
  onClose: () => void
}

function Choices({ items, onPick, big }: { items: ClimateChoice[]; onPick: (id: string) => void; big?: boolean }) {
  return (
    <div className={big ? `${styles.choices} ${styles.big}` : styles.choices}>
      {items.map((c) => (
        <button key={c.id} aria-pressed={c.active} className={c.active ? `${styles.choice} ${styles.on}` : styles.choice} onClick={() => onPick(c.id)}>
          {c.icon && <Icon name={c.icon} size={22} filled={c.active} />}
          {c.label}
        </button>
      ))}
    </div>
  )
}

/** One room's thermostat in full: setpoint, mode (heat, cool…) and fan speed. Opened from its tile. */
export function ClimatePanel(p: ClimatePanelProps) {
  useEscape(p.onClose)
  return (
    <Sheet onClose={p.onClose} frame={{ top: 80, bottom: 'auto', left: 320, right: 40 }} className={styles.panel}>
      <header className={styles.header}>
        <span className={styles.iconCircle}>
          <Icon name={p.icon} size={26} filled />
        </span>
        <div className={styles.heading}>
          <h2>{p.title}</h2>
          <span className={styles.status}>
            {p.current}° · {p.status}
          </span>
        </div>
        <CloseButton label={p.closeLabel} onPress={p.onClose} />
      </header>

      {p.target !== undefined && (
        <div className={styles.stepper}>
          <button className={styles.round} onClick={() => p.onStep(-1)} aria-label="−">
            <Icon name="remove" size={28} />
          </button>
          <div className={styles.setpoint}>
            <span className={styles.setValue}>{p.target}</span>
            <span className={styles.setCaption}>{p.targetCaption}</span>
          </div>
          <button className={styles.round} onClick={() => p.onStep(1)} aria-label="+">
            <Icon name="add" size={28} />
          </button>
        </div>
      )}

      {p.modes.length > 0 && (
        <section className={styles.section}>
          <span className={styles.title}>{p.modesTitle}</span>
          <Choices items={p.modes} onPick={p.onMode} big />
        </section>
      )}
      {p.presets.length > 0 && (
        <section className={styles.section}>
          <span className={styles.title}>{p.presetTitle}</span>
          <Choices items={p.presets} onPick={p.onPreset} />
        </section>
      )}
      {p.fans.length > 0 && (
        <section className={styles.section}>
          <span className={styles.title}>{p.fanTitle}</span>
          <Choices items={p.fans} onPick={p.onFan} />
        </section>
      )}
    </Sheet>
  )
}
