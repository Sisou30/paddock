import { ConnectionStatus, Divider, PanelFooter, RoundButton, RoundButtonGroup, SidePanel } from '@paddock/ui'
import { t } from '../i18n'
import { useHass } from '../stores/hass.store'
import { useMusicPlayer } from '../stores/music.store'
import { homes } from '../stores/otherhome.store'
import { useUi } from '../stores/ui.store'
import styles from './Shell.module.css'
import { AgendaWidget } from '../widgets/AgendaWidget'
import { ClockWidget } from '../widgets/ClockWidget'
import { HomeSwitchWidget } from '../widgets/HomeSwitchWidget'
import { IndoorWidget, PoolWidget } from '../widgets/IndoorWidget'
import { MiniPlayerWidget } from '../widgets/MiniPlayerWidget'
import { WeatherWidget } from '../widgets/WeatherWidget'

export const SIDEBAR_WIDTH = 280

export function Sidebar() {
  const view = useUi((s) => s.view)
  const night = useUi((s) => s.night)
  const { toggleTheme, toggleNight, openSaver } = useUi.getState()
  const status = useHass((s) => s.status)
  const music = useMusicPlayer()
  const showPlayer = music.visible && view !== 'music'

  // with a second home, its name takes a line: the gaps below give it the room
  const two = !!homes()

  return (
    <SidePanel width={SIDEBAR_WIDTH}>
      {two && (
        <div className={styles.home}>
          <HomeSwitchWidget size="sidebar" />
        </div>
      )}
      <ClockWidget />
      <Divider space={two ? [12, 4] : [18, 6]} />
      <WeatherWidget />
      <Divider space={two ? [4, 4] : [6, 6]} />
      <IndoorWidget />
      {view !== 'outdoor' && <PoolWidget />}
      <Divider space={two ? [12, 10] : [18, 16]} />
      <AgendaWidget compact={showPlayer} />
      <PanelFooter>
        {showPlayer && music.player && <MiniPlayerWidget player={music.player} />}
        {!showPlayer && (
          <ConnectionStatus
            status={status === 'live' ? 'live' : status === 'error' ? 'error' : 'pending'}
            label={t(`conn.${status}`)}
          />
        )}
        <RoundButtonGroup>
          <RoundButton icon="contrast" label={t('theme.toggle')} onPress={toggleTheme} />
          <RoundButton icon="bedtime" label={t('night.toggle')} active={night} onPress={toggleNight} />
          <RoundButton icon="schedule" label={t('saver.open')} filled={false} onPress={openSaver} />
        </RoundButtonGroup>
      </PanelFooter>
    </SidePanel>
  )
}
