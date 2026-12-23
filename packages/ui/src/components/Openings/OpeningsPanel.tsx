import { Icon } from '../Icon/Icon'
import { CloseButton, Sheet } from '../Sheet/Sheet'
import styles from './Openings.module.css'

export interface OpeningRow {
  id: string
  name: string
  state: 'open' | 'closed' | 'unknown'
  stateLabel: string
}

export interface OpeningGroup {
  title: string
  summary: string
  icon: string
  rows: OpeningRow[]
}

export interface OpeningsPanelProps {
  title: string
  /** Doors, windows: a group without rows is not passed */
  groups: OpeningGroup[]
  closeLabel: string
  onClose: () => void
}

/** Every door and window with its state, doors beside windows. */
export function OpeningsPanel({ title, groups, closeLabel, onClose }: OpeningsPanelProps) {
  return (
    <Sheet className={styles.panel} frame={{ inset: 'auto', top: 84, right: 24, width: groups.length > 1 ? 720 : 380 }} onClose={onClose}>
      <div className={styles.head}>
        <span className={styles.title}>{title}</span>
        <CloseButton label={closeLabel} onPress={onClose} />
      </div>
      <div className={styles.groups}>
        {groups.map((g) => (
          <section key={g.title} className={styles.group}>
            <div className={styles.groupHead}>
              <span className={styles.groupTitle}>{g.title}</span>
              <span className={g.rows.some((r) => r.state === 'open') ? styles.summaryOpen : styles.summary}>{g.summary}</span>
            </div>
            {g.rows.map((r) => (
              <div key={r.id} className={`${styles.row} ${styles[r.state]}`}>
                <Icon name={g.icon} size={24} className={styles.icon} />
                <span className={styles.name}>{r.name}</span>
                <span className={styles.state}>{r.stateLabel}</span>
              </div>
            ))}
          </section>
        ))}
      </div>
    </Sheet>
  )
}
