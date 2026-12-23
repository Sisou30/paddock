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
  /** Named after the caption and highlighted: the temperature in use ("Comfort"). */
  targetProfile?: string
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
  /** Temperatures set from the panel (comfort, eco…), the one in use highlighted. */
  temperatures?: { title: string; items: { id: string; label: string; value: string; active: boolean; onStep: (direction: 1 | -1) => void }[] }
  /** A setpoint forced by hand, shown while it lasts. */
  override?: { title: string; detail?: string; duration?: { value: string; onStep: (direction: 1 | -1) => void }; action: string; onPress: () => void }
  closeLabel: string
  onClose: () => void
}

function Choices({ items, onPick }: { items: ClimateChoice[]; onPick: (id: string) => void }) {
  return (
    <div className={styles.choices}>
      {items.map((c) => (
        <button key={c.id} aria-pressed={c.active} className={c.active ? `${styles.choice} ${styles.on}` : styles.choice} onClick={() => onPick(c.id)}>
          {c.icon && <Icon name={c.icon} size={20} filled />}
          {c.label}
        </button>
      ))}
    </div>
  )
}

/** One room's thermostat in full: setpoint, mode (heat, cool…), preset and fan speed. Rises from the bottom. */
export function ClimatePanel(p: ClimatePanelProps) {
  useEscape(p.onClose)
  const sections = [
    { title: p.modesTitle, items: p.modes, onPick: p.onMode },
    { title: p.presetTitle, items: p.presets, onPick: p.onPreset },
    { title: p.fanTitle, items: p.fans, onPick: p.onFan },
  ].filter((x) => x.items.length > 0)
  return (
    // right of the sidebar, which stays in sight; on a phone the sheet takes the whole width anyway
    <Sheet onClose={p.onClose} frame={{ top: 'auto', bottom: 0, left: 280, right: 0 }} className={styles.panel}>
      <span className={styles.grip} />
      <header className={styles.header}>
        <span className={styles.iconCircle}>
          <Icon name={p.icon} size={26} filled />
        </span>
        <h2 className={styles.name}>{p.title}</h2>
        <CloseButton label={p.closeLabel} onPress={p.onClose} />
      </header>

      <div className={styles.readout}>
        <div>
          <span className={styles.current}>{p.current}°</span>
          <span className={styles.status}>{p.status}</span>
        </div>
        {p.target !== undefined && (
          <div className={styles.stepper}>
            <button className={styles.round} onClick={() => p.onStep(-1)} aria-label="−">
              <Icon name="remove" size={28} />
            </button>
            <div className={styles.setpoint}>
              <span className={styles.setValue}>{p.target}</span>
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
            <button className={styles.round} onClick={() => p.onStep(1)} aria-label="+">
              <Icon name="add" size={28} />
            </button>
          </div>
        )}
      </div>

      <div className={styles.sections}>
        {sections.map((x) => (
          <section key={x.title} className={styles.section} style={{ flexGrow: x.items.length }}>
            <span className={styles.title}>{x.title}</span>
            <Choices items={x.items} onPick={x.onPick} />
          </section>
        ))}
      </div>

      {p.temperatures && p.temperatures.items.length > 0 && (
        <section className={styles.block}>
          <span className={styles.title}>{p.temperatures.title}</span>
          <div className={styles.temperatures}>
            {p.temperatures.items.map((x) => (
              <div key={x.id} className={x.active ? `${styles.temperature} ${styles.inUse}` : styles.temperature}>
                <span className={styles.temperatureName}>{x.label}</span>
                <button className={styles.small} onClick={() => x.onStep(-1)} aria-label={`${x.label} −`}>
                  <Icon name="remove" size={22} />
                </button>
                <span className={styles.temperatureValue}>{x.value}</span>
                <button className={styles.small} onClick={() => x.onStep(1)} aria-label={`${x.label} +`}>
                  <Icon name="add" size={22} />
                </button>
              </div>
            ))}
          </div>
        </section>
      )}

      {p.override && (
        <section className={styles.override}>
          {p.override.duration ? (
            <div className={styles.temperature}>
              <span className={styles.temperatureName}>{p.override.title}</span>
              <button className={styles.small} onClick={() => p.override!.duration!.onStep(-1)} aria-label={`${p.override.title} −`}>
                <Icon name="remove" size={22} />
              </button>
              <span className={styles.temperatureValue}>{p.override.duration.value}</span>
              <button className={styles.small} onClick={() => p.override!.duration!.onStep(1)} aria-label={`${p.override.title} +`}>
                <Icon name="add" size={22} />
              </button>
            </div>
          ) : (
            <span className={styles.title}>{p.override.title}</span>
          )}
          {p.override.detail && <span className={styles.left}>{p.override.detail}</span>}
          <button className={`${styles.choice} ${styles.back}`} onClick={p.override.onPress}>
            <Icon name="undo" size={20} />
            {p.override.action}
          </button>
        </section>
      )}
    </Sheet>
  )
}
