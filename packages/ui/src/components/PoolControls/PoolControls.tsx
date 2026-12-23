import { Segmented, type SegmentOption } from '../Segmented/Segmented'
import styles from './PoolControls.module.css'

export interface PoolControlsProps {
  /** How the pump is scheduled */
  program?: { options: SegmentOption[]; value: string; onChange: (id: string) => void }
  /** `running`: only the button that stops it; otherwise the duration to choose and the button that starts it */
  boost?:
    | { running: true; stopLabel: string; onStop: () => void }
    | { running: false; duration: string; label: string; lessLabel: string; moreLabel: string; onLess?: () => void; onMore?: () => void; onStart: () => void }
}

/** The second row of the pool pump's tile. */
export function PoolControls({ program, boost }: PoolControlsProps) {
  return (
    <div className={styles.row}>
      {program && <Segmented options={program.options} value={program.value} onChange={program.onChange} size="sm" />}
      {boost && (
        <div className={styles.boost}>
          {boost.running ? (
            <button className={styles.action} onClick={boost.onStop}>
              {boost.stopLabel}
            </button>
          ) : (
            <>
              <button className={styles.step} onClick={boost.onLess} disabled={!boost.onLess} aria-label={boost.lessLabel}>
                −
              </button>
              <span className={styles.duration}>{boost.duration}</span>
              <button className={styles.step} onClick={boost.onMore} disabled={!boost.onMore} aria-label={boost.moreLabel}>
                +
              </button>
              <button className={styles.action} onClick={boost.onStart}>
                {boost.label}
              </button>
            </>
          )}
        </div>
      )}
    </div>
  )
}
