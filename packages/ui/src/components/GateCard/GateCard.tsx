import { useState } from 'react'
import { cva } from 'class-variance-authority'
import { Icon } from '../Icon/Icon'
import styles from './GateCard.module.css'

export interface GateCardProps {
  name: string
  /** "Open", "Closed", "Opening…" — already translated */
  status: string
  since: string
  tone: 'open' | 'moving' | 'closed'
  icon: string
  buttonLabel: string
  /** Shows a spinner instead of the icon (command sent / moving). */
  busy: boolean
  onPress: () => void
  /** A second, smaller button beside the first: opening for someone on foot. */
  second?: { label: string; icon: string; disabled?: boolean; onPress: () => void }
  /** A held or resting gate: the main button is off (the pedestrian one says so itself). */
  locked?: boolean
  /** The padlock: held, it lifts the hold; free, it asks which opening to keep, then holds it. */
  lock?: {
    held: boolean
    label: string
    question: string
    cancel: string
    choices: { label: string; icon: string; onPress: () => void }[]
    onRelease: () => void
  }
}

const card = cva(styles.card, { variants: { tone: { open: styles.open, moving: styles.moving, closed: styles.closed } } })

/** Garage door / gate: big status and one button. Turns coral while open. */
export function GateCard({ name, status, since, tone, icon, buttonLabel, busy, onPress, second, locked, lock }: GateCardProps) {
  const [asking, setAsking] = useState(false)
  // on a gate with a padlock, the coral card means "held": open for a passage looks as usual
  const look = lock && !lock.held ? 'closed' : tone
  if (asking && lock && !lock.held) {
    return (
      <div className={card({ tone: look })}>
        <div className={styles.question}>{lock.question}</div>
        <div className={styles.choices}>
          {lock.choices.map((c) => (
            <button
              key={c.label}
              className={`${styles.button} ${styles.choice}`}
              onClick={() => {
                setAsking(false)
                c.onPress()
              }}
            >
              <Icon name={c.icon} size={22} filled />
              <span>{c.label}</span>
            </button>
          ))}
          <button className={styles.button} onClick={() => setAsking(false)}>
            <span>{lock.cancel}</span>
          </button>
        </div>
      </div>
    )
  }
  return (
    <div className={card({ tone: look })}>
      <div className={styles.head}>
        <div className={styles.iconCircle}>
          <Icon name={icon} size={26} filled />
        </div>
        <span className={styles.name}>{name}</span>
        <span className={styles.since}>{since}</span>
        {lock && (
          <button className={styles.lock} aria-label={lock.label} aria-pressed={lock.held} onClick={() => (lock.held ? lock.onRelease() : setAsking(true))}>
            <Icon name={lock.held ? 'lock' : 'lock_open'} size={22} filled={lock.held} />
          </button>
        )}
      </div>
      <div className={styles.status}>{status}</div>
      <div className={styles.buttons}>
        <button className={styles.button} onClick={onPress} disabled={locked}>
          {busy ? <Icon name="progress_activity" size={22} filled className={styles.spin} /> : <Icon name={icon} size={22} filled />}
          <span>{buttonLabel}</span>
        </button>
        {second && (
          <button className={styles.button} onClick={second.onPress} disabled={second.disabled}>
            <Icon name={second.icon} size={22} filled />
            <span>{second.label}</span>
          </button>
        )}
      </div>
    </div>
  )
}
