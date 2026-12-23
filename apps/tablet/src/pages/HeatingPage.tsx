import { ReadingList, Segmented } from '@paddock/ui'
import { heatingLayout, isAvailable } from '@paddock/core'
import { useShallow } from 'zustand/react/shallow'
import { config } from '../config'
import { t } from '../i18n'
import { useHass } from '../stores/hass.store'
import { heating, useHeatingActions, useHeatingMode, useHeatingZones } from '../stores/heating.store'
import { HeatingActionWidget, HeatingZoneWidget } from '../widgets/HeatingWidgets'
import { MachineWidget } from '../widgets/MachineWidgets'
import { readingValue } from '../widgets/readings'
import styles from './HeatingPage.module.css'

function Readings() {
  const list = config.heating!.readings ?? []
  const entities = useHass(useShallow((s) => list.map((r) => s.entities[r.entity])))
  if (!list.length) return null
  const readings = list.map((r, i) => {
    const e = entities[i]
    return { label: r.name, value: isAvailable(e) && e.state !== 'unknown' ? readingValue(e) : '—', icon: r.icon }
  })
  return <ReadingList title={t('heating.readings')} readings={readings} />
}

export function HeatingPage() {
  const cfg = config.heating!
  const zones = useHeatingZones(cfg.zones)
  const actions = useHeatingActions(cfg.actions)
  const mode = useHeatingMode(cfg.mode?.entity)
  const showMode = !!cfg.mode && !!mode && mode.options.length > 0
  // no action, no mode, no reading: the rooms take the whole page instead of leaving an empty column
  const column = showMode || cfg.actions.length > 0 || (cfg.readings?.length ?? 0) > 0
  // tall tiles (one line of them): the temperature is centred and can be read from afar
  const { three, large } = heatingLayout(cfg.zones.length, !!cfg.machine, column)

  return (
    <div className={column ? styles.page : `${styles.page} ${styles.alone}`}>
      <div className={three ? `${styles.zones} ${styles.three}` : styles.zones}>
        {cfg.machine && <MachineWidget cfg={cfg.machine} large={large} />}
        {cfg.zones.map((z, i) => (
          <HeatingZoneWidget key={`${z.name}-${i}`} cfg={z} zone={zones[i]} large={large} />
        ))}
      </div>
      {column && (
      <div className={styles.column}>
        {cfg.mode && mode && mode.options.length > 0 && (
          <div className={styles.mode}>
            <span className={styles.title}>{cfg.mode.name}</span>
            <Segmented
              stretch
              size="sm"
              disabled={!mode.available}
              value={mode.value ?? ''}
              options={mode.options.map((o) => ({ id: o, label: cfg.mode!.labels?.[o] ?? o.charAt(0).toUpperCase() + o.slice(1) }))}
              onChange={(o) => heating.select(cfg.mode!.entity, o)}
            />
          </div>
        )}
        {cfg.actions.length > 0 && (
          <div className={styles.actions}>
            {cfg.actions.map((a, i) => (
              <div key={a.entity} className={styles.action}>
                <HeatingActionWidget cfg={a} action={actions[i]} />
              </div>
            ))}
          </div>
        )}
        <Readings />
      </div>
      )}
    </div>
  )
}
