import { useEffect, useRef, useState } from 'react'
import { Icon } from '../Icon/Icon'
import styles from './Keypad.module.css'

export interface KeypadProps {
  /** Fewest and most digits of a code */
  minLength?: number
  maxLength?: number
  /** Line under the dots: what is asked ("New code"), or what went wrong ("Wrong code") */
  message?: string
  /** The message is an error: it is shown in red and the dots shake */
  error?: boolean
  /** Nothing can be typed (the code is being checked, or the keypad is locked for a while) */
  disabled?: boolean
  submitLabel: string
  eraseLabel: string
  /** Typing again after an error */
  onType?: () => void
  onSubmit: (code: string) => void
}

const DIGITS = ['1', '2', '3', '4', '5', '6', '7', '8', '9']

/**
 * Ten digits to type a code, shown as dots. The code never leaves through a prop: it is handed to `onSubmit`
 * and forgotten. Give the keypad a new `key` to empty it (after a wrong code). Keys of a keyboard work too.
 */
export function Keypad({ minLength = 4, maxLength = 8, message, error = false, disabled = false, submitLabel, eraseLabel, onType, onSubmit }: KeypadProps) {
  const [value, setValue] = useState('')
  const ready = value.length >= minLength && !disabled
  // the keyboard listener is set once and reads what is current
  const latest = useRef({ value, ready, disabled, onType, onSubmit })
  latest.current = { value, ready, disabled, onType, onSubmit }

  const type = (digit: string) => {
    const now = latest.current
    if (now.disabled || now.value.length >= maxLength) return
    now.onType?.()
    setValue(now.value + digit)
  }
  const erase = () => {
    if (latest.current.disabled) return
    latest.current.onType?.()
    setValue(latest.current.value.slice(0, -1))
  }
  const submit = () => {
    if (latest.current.ready) latest.current.onSubmit(latest.current.value)
  }

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.metaKey || e.ctrlKey || e.altKey) return
      if (/^\d$/.test(e.key)) type(e.key)
      else if (e.key === 'Backspace') erase()
      else if (e.key === 'Enter') submit()
      else return
      e.preventDefault()
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  const dots = Math.max(minLength, value.length)
  return (
    <div className={styles.keypad}>
      <div className={error ? `${styles.dots} ${styles.shake}` : styles.dots} aria-hidden>
        {Array.from({ length: dots }, (_, i) => (
          <span key={i} className={i < value.length ? `${styles.dot} ${styles.typed}` : styles.dot} />
        ))}
      </div>
      <span className={error ? `${styles.message} ${styles.wrong}` : styles.message} role={error ? 'alert' : undefined}>
        {message ?? ' '}
      </span>
      <div className={styles.keys}>
        {DIGITS.map((digit) => (
          <button key={digit} className={styles.key} disabled={disabled} onClick={() => type(digit)}>
            {digit}
          </button>
        ))}
        <button className={`${styles.key} ${styles.quiet}`} disabled={disabled || !value} aria-label={eraseLabel} onClick={erase}>
          <Icon name="backspace" size={26} />
        </button>
        <button className={styles.key} disabled={disabled} onClick={() => type('0')}>
          0
        </button>
        <button className={`${styles.key} ${styles.submit}`} disabled={!ready} aria-label={submitLabel} onClick={submit}>
          <Icon name="check" size={30} />
        </button>
      </div>
    </div>
  )
}
