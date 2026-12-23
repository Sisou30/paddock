import { Icon } from '../Icon/Icon'
import styles from './Openings.module.css'

export interface OpeningsChipProps {
  /** How many are open; 0 when the chip is there only for a sensor that does not answer */
  open: number
  label: string
  onPress: () => void
}

/** Discreet indicator of the top bar: what is open, or what cannot be checked. */
export function OpeningsChip({ open, label, onPress }: OpeningsChipProps) {
  return (
    <button className={open ? `${styles.chip} ${styles.chipOpen}` : styles.chip} title={label} onClick={onPress}>
      <Icon name={open ? 'window' : 'help'} size={22} />
      <span className={styles.label}>{label}</span>
      {open > 0 && <span className={styles.count}>{open}</span>}
    </button>
  )
}
