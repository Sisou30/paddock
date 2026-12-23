import { cva } from 'class-variance-authority'
import type { ReactNode } from 'react'
import { Icon } from '../Icon/Icon'
import { Segmented, type SegmentOption } from '../Segmented/Segmented'
import styles from './SwitchTile.module.css'

export interface SwitchTileProps {
  name: string
  icon: string
  status: string
  on: boolean
  onToggle: () => void
  /** 'large': bigger icon and title (outdoor page). */
  size?: 'normal' | 'large'
  /**
   * A device with more than on and off (a pump: on, auto, off): its states, shown as one button with several
   * positions in place of the switch. The tile itself then no longer toggles.
   */
  modes?: SegmentOption[]
  mode?: string
  onMode?: (id: string) => void
  /** A second row under the name (the pool pump: its boost). The tile itself then no longer toggles. */
  footer?: ReactNode
}

const tile = cva(styles.tile, { variants: { on: { true: styles.on, false: styles.off }, size: { normal: '', large: styles.large } } })

/** On/off device (projector, amplifier, plug…), or one with a few states. */
export function SwitchTile({ name, icon, status, on, onToggle, size = 'normal', modes, mode, onMode, footer }: SwitchTileProps) {
  const text = (
    <div className={styles.text}>
      <div className={styles.name}>{name}</div>
      <div className={styles.status}>{status}</div>
    </div>
  )
  if (modes?.length || footer) {
    return (
      <div role="group" aria-label={name} className={`${tile({ on, size })} ${styles.withModes}`}>
        <div className={styles.top}>
          <div className={styles.iconCircle}>
            <Icon name={icon} size={size === 'large' ? 30 : 26} filled={on} />
          </div>
          {modes?.length ? (
            <div className={styles.modes}>
              <Segmented options={modes} value={mode ?? ''} onChange={(id) => onMode?.(id)} compact={modes.length > 2} />
            </div>
          ) : (
            <button className={styles.switch} onClick={onToggle} aria-pressed={on} aria-label={name}>
              <span className={styles.knob} />
            </button>
          )}
        </div>
        {text}
        {footer && <div className={styles.footer}>{footer}</div>}
      </div>
    )
  }
  return (
    <button className={tile({ on, size })} onClick={onToggle} aria-pressed={on}>
      <div className={styles.top}>
        <div className={styles.iconCircle}>
          <Icon name={icon} size={size === 'large' ? 30 : 26} filled={on} />
        </div>
        <div className={styles.switch}>
          <span className={styles.knob} />
        </div>
      </div>
      {text}
    </button>
  )
}
