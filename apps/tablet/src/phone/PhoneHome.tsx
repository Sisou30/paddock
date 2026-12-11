import { Divider } from '@paddock/ui'
import { useMusicPlayer } from '../stores/music.store'
import { AgendaWidget } from '../widgets/AgendaWidget'
import { AlertsWidget } from '../widgets/AlertsWidget'
import { GatesWidget } from '../widgets/GateWidget'
import { IndoorWidget, PoolWidget } from '../widgets/IndoorWidget'
import { MiniPlayerWidget } from '../widgets/MiniPlayerWidget'
import { QuickActionsWidget } from '../widgets/QuickActionsWidget'
import { SummaryWidget } from '../widgets/SummaryWidget'
import { HomeHeatingWidget } from '../widgets/HomeHeatingWidget'
import { ThermostatWidget } from '../widgets/ThermostatWidget'
import { config } from '../config'
import { WeatherWidget } from '../widgets/WeatherWidget'
import styles from './PhoneHome.module.css'

/** Home on a phone: what the tablet shows in its side panel and on its home screen, in one column. */
export function PhoneHome() {
  const music = useMusicPlayer()
  return (
    <div className={styles.page}>
      <AlertsWidget />
      <SummaryWidget />
      <section className={styles.panel}>
        <WeatherWidget />
        <Divider space={[8, 6]} />
        <IndoorWidget />
        <PoolWidget />
      </section>
      {config.home.climate ? (
        <div className={styles.thermostat}>
          <ThermostatWidget />
        </div>
      ) : (
        <HomeHeatingWidget />
      )}
      <div className={styles.gate}>
        <GatesWidget />
      </div>
      <div className={styles.quick}>
        <QuickActionsWidget />
      </div>
      {music.visible && music.player && <MiniPlayerWidget player={music.player} />}
      <section className={styles.panel}>
        <AgendaWidget compact={false} />
      </section>
    </div>
  )
}
