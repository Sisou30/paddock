import { useEffect, useRef, useState } from 'react'
import { useEscape } from '../../hooks/useEscape'
import { Icon } from '../Icon/Icon'
import { Segmented } from '../Segmented/Segmented'
import styles from './HomeSwitch.module.css'

export type HomeSwitchDot = 'alarm' | 'unreachable' | 'event' | null

export interface HomeSwitchProps {
  /** The home shown, then the other one */
  names: [string, string]
  /** What to say about the other home */
  dot: HomeSwitchDot
  dotLabel: string
  /** 'sidebar': a small line above the clock. 'title': the title of the phone's home page. */
  size: 'sidebar' | 'title'
  /** Said under the name, e.g. that the other home does not answer */
  note?: string
  /** What the closed name does, for screen readers */
  label: string
  onSelectOther: () => void
  /** Offered under the two homes, e.g. signing in to the other one */
  action?: { label: string; onPress: () => void }
}

const COLOURS = { alarm: 'var(--pd-coral)', unreachable: 'var(--pd-text-3)', event: 'var(--pd-accent)' }
/** The unfolded choice closes by itself after this long. */
const CLOSE_AFTER_MS = 5000
const MAX_NAME = 14
const short = (name: string) => (name.length > MAX_NAME ? `${name.slice(0, MAX_NAME - 1)}…` : name)

/** The name of the home shown, which unfolds into the two homes to choose from. */
export function HomeSwitch({ names, dot, dotLabel, size, note, label, onSelectOther, action }: HomeSwitchProps) {
  const [open, setOpen] = useState(false)
  return (
    <div className={`${styles.switch} ${styles[size]}`}>
      <button className={styles.name} aria-label={`${names[0]}. ${label}`} aria-expanded={open} onClick={() => setOpen(true)}>
        {size === 'sidebar' && <Icon name="home" size={18} filled color="var(--pd-accent)" />}
        <span className={styles.label}>
          <span className={styles.text}>{short(names[0])}</span>
          {dot && <span className={styles.dot} style={{ background: COLOURS[dot] }} role="img" aria-label={dotLabel} />}
        </span>
        <Icon name="chevron_right" size={size === 'title' ? 26 : 20} color="var(--pd-text-2)" />
      </button>
      {note && !open && <p className={styles.note}>{note}</p>}
      {open && (
        <Choice
          names={names}
          dot={dot ? COLOURS[dot] : undefined}
          action={
            action && {
              label: action.label,
              onPress: () => {
                setOpen(false)
                action.onPress()
              },
            }
          }
          onClose={() => setOpen(false)}
          onSelectOther={() => {
            setOpen(false)
            onSelectOther()
          }}
        />
      )}
    </div>
  )
}

function Choice({ names, dot, onClose, onSelectOther, action }: { names: [string, string]; dot?: string; onClose: () => void; onSelectOther: () => void; action?: HomeSwitchProps['action'] }) {
  const box = useRef<HTMLDivElement>(null)
  const close = useRef(onClose)
  useEffect(() => {
    close.current = onClose
  })
  useEscape(onClose)
  useEffect(() => {
    const timer = setTimeout(() => close.current(), CLOSE_AFTER_MS)
    const outside = (e: PointerEvent) => !box.current?.contains(e.target as Node) && close.current()
    window.addEventListener('pointerdown', outside, true)
    return () => {
      clearTimeout(timer)
      window.removeEventListener('pointerdown', outside, true)
    }
  }, [])
  return (
    <div ref={box} className={styles.choice}>
      <Segmented
        options={[
          { id: 'here', label: short(names[0]), icon: 'home' },
          { id: 'other', label: short(names[1]), icon: 'home', dot },
        ]}
        value="here"
        onChange={(id) => (id === 'other' ? onSelectOther() : onClose())}
        size="sm"
        compact
        stretch="fit"
      />
      {action && (
        <button className={styles.action} onClick={action.onPress}>
          {action.label}
        </button>
      )}
    </div>
  )
}
