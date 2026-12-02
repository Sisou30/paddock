import { AlertsWidget } from '../widgets/AlertsWidget'
import { GateWidget } from '../widgets/GateWidget'
import { QuickActionsWidget } from '../widgets/QuickActionsWidget'
import { SummaryWidget } from '../widgets/SummaryWidget'
import { HomeHeatingWidget } from '../widgets/HomeHeatingWidget'
import { ThermostatWidget } from '../widgets/ThermostatWidget'
import { config } from '../config'
import styles from './HomePage.module.css'

export function HomePage() {
  return (
    <div className={styles.page}>
      <AlertsWidget />
      <SummaryWidget />
      <div className={styles.main}>
        {config.home.climate ? <ThermostatWidget /> : <HomeHeatingWidget />}
        <GateWidget />
      </div>
      <div className={styles.quick}>
        <QuickActionsWidget />
      </div>
    </div>
  )
}
