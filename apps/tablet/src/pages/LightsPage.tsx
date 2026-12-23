import { HouseCard, RowHeader, SceneButton } from '@paddock/ui'
import { countLit, type LightConfig } from '@paddock/core'
import { config } from '../config'
import { t } from '../i18n'
import { useLightList, useLights } from '../stores/lights.store'
import { LightWidget } from '../widgets/LightWidget'
import styles from './LightsPage.module.css'

/** A room: its name, how many lights are on, then one tile per light. */
function RoomRow({ room, lights }: { room: string; lights: LightConfig[] }) {
  const states = useLightList(lights)
  const lit = countLit(states)
  return (
    <div className={styles.row}>
      <RowHeader
        title={room}
        subtitle={lit ? t('lights.countOn', { n: lit }) : t('lights.allOff')}
        highlight={lit > 0}
        // one light alone already has its own switch
        action={lights.length > 1 ? { icon: 'power_settings_new', label: t('lights.turnRoomOff'), onPress: () => useLights.getState().allOff(states) } : undefined}
      />
      {lights.map((cfg) => (
        <LightWidget key={cfg.id} cfg={cfg} />
      ))}
    </div>
  )
}

function ScenesRow() {
  const activeScene = useLights((s) => s.activeScene)
  const { applyScene } = useLights.getState()
  return (
    <div className={styles.row}>
      <RowHeader title={t('lights.scenes')} />
      <div className={styles.scenes}>
        {config.lighting.scenes.map((scene) => (
          <SceneButton
            key={scene.id}
            name={scene.name}
            icon={scene.icon}
            active={activeScene === scene.id}
            subtitle={t(activeScene === scene.id ? 'scene.active' : 'scene.idle')}
            onPress={() => applyScene(scene.id)}
          />
        ))}
      </div>
    </div>
  )
}

export function LightsPage() {
  const { rows, lights, scenes } = config.lighting
  const all = useLightList(lights)
  const lit = countLit(all)
  // a home without scenes leaves their row out
  const shown = rows.filter((row) => row.type !== 'scenes' || scenes.length > 0)
  return (
    <div className={styles.page} style={{ gridTemplateRows: `auto repeat(${shown.length}, minmax(0, 1fr))` }}>
      <HouseCard
        title={t('covers.house')}
        summary={lit ? t('lights.countOn', { n: lit }) : t('lights.nothingOn')}
        actions={[{ icon: 'power_settings_new', label: t('lights.turnAllOff'), onPress: () => useLights.getState().allOff(all) }]}
      />
      {shown.map((row) =>
        row.type === 'scenes' ? (
          <ScenesRow key="scenes" />
        ) : (
          <RoomRow key={row.room} room={row.room} lights={lights.filter((l) => l.room === row.room)} />
        ),
      )}
    </div>
  )
}
