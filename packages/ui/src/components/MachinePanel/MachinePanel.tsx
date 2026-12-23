import { useEscape } from '../../hooks/useEscape'
import { Icon } from '../Icon/Icon'
import { CloseButton, Sheet } from '../Sheet/Sheet'
// the room panel's look: the same sheet, pills and steppers
import panel from '../ClimatePanel/ClimatePanel.module.css'
import styles from './MachinePanel.module.css'

export interface MachinePanelProps {
  title: string
  icon: string
  current?: string
  status: string
  /** The temperature kept while away. */
  stepper?: { value: string; caption: string; onStep: (direction: 1 | -1) => void }
  absence?: {
    title: string
    choices: { id: string; label: string; active: boolean }[]
    onPick: (id: string) => void
    /** Date fields; `value` as <input type="datetime-local"> reads it. */
    dates: { id: string; label: string; value: string; onChange: (value: string) => void }[]
  }
  rows: { label: string; value?: string; fault?: boolean }[]
  closeLabel: string
  onClose: () => void
}

/** The machine in full: absence, its values, its fault. Rises from the bottom. */
export function MachinePanel(p: MachinePanelProps) {
  useEscape(p.onClose)
  return (
    <Sheet onClose={p.onClose} frame={{ top: 'auto', bottom: 0, left: 280, right: 0 }} className={panel.panel}>
      <span className={panel.grip} />
      <header className={panel.header}>
        <span className={panel.iconCircle}>
          <Icon name={p.icon} size={26} filled />
        </span>
        <h2 className={panel.name}>{p.title}</h2>
        <CloseButton label={p.closeLabel} onPress={p.onClose} />
      </header>

      <div className={panel.readout}>
        <div>
          {p.current !== undefined && <span className={panel.current}>{p.current}°</span>}
          <span className={panel.status}>{p.status}</span>
        </div>
        {p.stepper && (
          <div className={panel.stepper}>
            <button className={panel.round} onClick={() => p.stepper!.onStep(-1)} aria-label="−">
              <Icon name="remove" size={28} />
            </button>
            <div className={panel.setpoint}>
              <span className={panel.setValue}>{p.stepper.value}</span>
              <span className={panel.setCaption}>{p.stepper.caption}</span>
            </div>
            <button className={panel.round} onClick={() => p.stepper!.onStep(1)} aria-label="+">
              <Icon name="add" size={28} />
            </button>
          </div>
        )}
      </div>

      {p.absence && (
        <div className={styles.absence}>
          <section className={styles.section}>
            <span className={panel.title}>{p.absence.title}</span>
            <div className={panel.choices}>
              {p.absence.choices.map((c) => (
                <button key={c.id} aria-pressed={c.active} className={c.active ? `${panel.choice} ${panel.on}` : panel.choice} onClick={() => p.absence!.onPick(c.id)}>
                  {c.label}
                </button>
              ))}
            </div>
          </section>
          {p.absence.dates.map((d) => (
            <label key={d.id} className={styles.section}>
              <span className={panel.title}>{d.label}</span>
              <input className={styles.date} type="datetime-local" value={d.value} onChange={(e) => d.onChange(e.target.value)} />
            </label>
          ))}
        </div>
      )}

      {p.rows.length > 0 && (
        <div className={styles.rows}>
          {p.rows.map((r) => (
            <span key={r.label} className={r.fault ? `${styles.row} ${styles.fault}` : styles.row}>
              {r.value === undefined ? r.label : `${r.label} · ${r.value}`}
            </span>
          ))}
        </div>
      )}
    </Sheet>
  )
}
