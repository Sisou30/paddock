import { QuickAction, useStage } from '@paddock/ui'
import { bulkCovers, codeAsked, countLit, isOpen, pauseCall, type HomeActionConfig } from '@paddock/core'
import { config } from '../config'
import { ha } from '../ha'
import { t } from '../i18n'
import { cinema, useCinema } from '../stores/cinema.store'
import { moveCovers, useCoverList } from '../stores/covers.store'
import { useEntity } from '../stores/hass.store'
import { createHold } from '../stores/hold'
import { useLightList, useLights } from '../stores/lights.store'
import { useMusicPlayer } from '../stores/music.store'
import { heating, useHeatingActions } from '../stores/heating.store'
import { HeatingActionWidget } from './HeatingWidgets'
import { askCode } from './CodeOverlay'

/** The buttons of `home.actions` (a plug, a scene…), then the heating buttons flagged `home: true`: they fill the free places of the row (four actions at most). */
const HOME: HomeActionConfig[] = config.home.actions ?? []
const HEATING = (config.heating?.actions ?? []).filter((a) => a.home)

/** Green "done" check for 1.8 s after a press. */
const done = createHold<boolean>()

export function QuickActionsWidget() {
  const lights = useLightList(config.lighting.lights)
  const covers = bulkCovers(useCoverList())
  const lit = lights.filter((l) => l.on && l.available).map((l) => l.id)
  const cine = useCinema(lit)
  const video = useEntity(config.home.cinema?.player?.media)
  const musicPlayer = useMusicPlayer()
  const offDone = done.useValue('off')
  const coversDone = done.useValue('covers')

  const devicesOn = countLit(lights) + (cine?.steps.projector ? 1 : 0) + (cine?.steps.amplifier ? 1 : 0)
  const openCovers = covers.filter(isOpen).length

  function allOff() {
    useLights.getState().allOff(lights)
    if (cine?.on) cinema.toggle(cine)
    else {
      if (cine?.steps.amplifier) cinema.amplifierOff()
      if (cine?.steps.projector) cinema.projectorOff()
    }
    if (video?.state === 'playing') ha.call(pauseCall(video.entity_id))
    if (musicPlayer.player?.state === 'playing') ha.call(pauseCall(musicPlayer.player.entity))
    done.hold('off', true, 1800)
  }

  // nothing it could turn off: no lights, no cinema, no music
  const canTurnOff = lights.length > 0 || !!config.home.cinema || !!config.music
  const heatingActions = useHeatingActions(HEATING)
  const homeActions = useHeatingActions(HOME)
  const free = 4 - (canTurnOff ? 1 : 0) - 1 - (cine ? 1 : 0)
  const homeShown = Math.max(0, Math.min(HOME.length, free))
  // a button with a code: the keypad first (CodeOverlay, over the page), the press once the code is right
  const { layout } = useStage()
  const pressHome = (i: number) =>
    codeAsked(HOME[i], layout) ? askCode(HOME[i], () => heating.press(HOME[i], homeActions[i])) : heating.press(HOME[i], homeActions[i])

  return (
    <>
      {canTurnOff && (
        <QuickAction
          icon="power_settings_new"
          label={t('quick.allOff')}
          detail={offDone ? t('quick.done') : devicesOn ? t('quick.devicesOn', { n: devicesOn }) : t('quick.nothingOn')}
          state={offDone ? 'done' : devicesOn ? 'ready' : 'quiet'}
          onPress={allOff}
        />
      )}
      <QuickAction
        icon="blinds_closed"
        label={t('quick.closeCovers')}
        detail={coversDone ? t('quick.done') : openCovers ? t('quick.coversOpen', { n: openCovers }) : t('quick.allClosed')}
        state={coversDone ? 'done' : openCovers ? 'ready' : 'quiet'}
        onPress={() => {
          moveCovers(covers, 'down')
          done.hold('covers', true, 1800)
        }}
      />
      {cine && (
        <QuickAction
          icon="movie"
          label={t('quick.cinema')}
          detail={cine.status === 'on' ? t('quick.cinemaOn') : cine.status === 'starting' ? t('quick.cinemaStarting') : t('quick.cinemaIdle')}
          state={cine.status === 'off' ? 'idle' : 'active'}
          onPress={() => cinema.toggle(cine)}
        />
      )}
      {HOME.slice(0, homeShown).map((a, i) => (
        <HeatingActionWidget key={a.entity} cfg={a} action={homeActions[i]} quick onPress={() => pressHome(i)} />
      ))}
      {HEATING.slice(0, Math.max(0, free - homeShown)).map((a, i) => (
        <HeatingActionWidget key={a.entity} cfg={a} action={heatingActions[i]} quick />
      ))}
    </>
  )
}
