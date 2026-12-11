import { AlertsWidget } from '../widgets/AlertsWidget'
import { GatesWidget } from '../widgets/GateWidget'
import { QuickActionsWidget } from '../widgets/QuickActionsWidget'
import { SummaryWidget } from '../widgets/SummaryWidget'
import { HomeHeatingWidget } from '../widgets/HomeHeatingWidget'
import { ThermostatWidget } from '../widgets/ThermostatWidget'
import { config } from '../config'
import styles from './HomePage.module.css'

/** Without a thermostat tile nor a gate, the rooms take the whole row (six of them instead of four). */
const roomsAlone = !config.home.climate && !config.home.gate && !config.home.gates?.length

export function HomePage() {
  return (
    <div className={styles.page}>
      <AlertsWidget />
      <SummaryWidget />
      <div className={roomsAlone ? `${styles.main} ${styles.single}` : styles.main}>
        {config.home.climate ? <ThermostatWidget /> : <HomeHeatingWidget wide={roomsAlone} />}
        <div className={styles.gates}>
          <GatesWidget />
        </div>
      </div>
      <div className={styles.quick}>
        <QuickActionsWidget />
      </div>
    </div>
  )
}
