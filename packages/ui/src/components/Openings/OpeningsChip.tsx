import { Icon } from '../Icon/Icon'
import styles from './Openings.module.css'

export interface OpeningsChipProps {
  /** How many are open */
  open: number
  label: string
  onPress: () => void
}

/** Discreet indicator of the top bar: what is open. */
export function OpeningsChip({ open, label, onPress }: OpeningsChipProps) {
  return (
    <button className={styles.chip} title={label} onClick={onPress}>
      <Icon name="window" size={22} />
      <span className={styles.label}>{label}</span>
      <span className={styles.count}>{open}</span>
    </button>
  )
}
