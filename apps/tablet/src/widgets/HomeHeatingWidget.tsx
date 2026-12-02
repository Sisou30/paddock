import { config } from '../config'
import { useHeatingZones } from '../stores/heating.store'
import { HeatingZoneWidget } from './HeatingWidgets'
import styles from './HomeHeatingWidget.module.css'

/** Rooms flagged `home: true` (else the first ones): at most 4 next to the gate card, 6 on a whole row. */
const pick = (max: number) => {
  const zones = config.heating?.zones ?? []
  const chosen = zones.filter((z) => z.home)
  return (chosen.length ? chosen : zones).slice(0, max)
}
const NARROW = pick(4)
const WIDE = pick(6)

/** Home page without a thermostat tile: the main rooms of the Heating page instead. */
export function HomeHeatingWidget({ wide = false }: { wide?: boolean }) {
  const ZONES = wide ? WIDE : NARROW
  const zones = useHeatingZones(ZONES)
  if (!ZONES.length) return <div />
  // a whole row holds three rooms across; next to the gate card, two
  const columns = wide && ZONES.length > 4 ? 3 : 2
  return (
    <div
      className={styles.grid}
      style={{ gridTemplateColumns: `repeat(${columns}, minmax(0, 1fr))`, gridTemplateRows: `repeat(${Math.ceil(ZONES.length / columns)}, minmax(0, 1fr))` }}
    >
      {ZONES.map((z, i) => (
        <HeatingZoneWidget key={`${z.name}-${i}`} cfg={z} zone={zones[i]} compact />
      ))}
    </div>
  )
}
