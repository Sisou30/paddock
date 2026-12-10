import { LightPanel, LightTile } from '@paddock/ui'
import { COLOR_PRESETS, WHITE_PRESETS, hasTints, sameColor, sameWhite, type LightConfig } from '@paddock/core'
import { config } from '../config'
import { t, type MessageKey } from '../i18n'
import { useLightList, useLights } from '../stores/lights.store'
import { useUi } from '../stores/ui.store'
import { WithAutomations } from './WithAutomations'

/** One light tile, connected to Home Assistant. Held still: its colours and whites (when it has any). */
export function LightWidget({ cfg, size }: { cfg: LightConfig; size?: 'normal' | 'large' }) {
  const [light] = useLightList([cfg])
  const toggle = useLights((s) => s.toggle)
  const setLevel = useLights((s) => s.setLevel)

  const state = !light.available ? 'offline' : light.on ? 'on' : 'off'
  const status = state === 'offline' ? t('light.offline') : t(state === 'on' ? 'light.on' : 'light.off') + (light.occupied ? t('light.presence') : '')

  return (
    <WithAutomations entity={cfg.entity} name={cfg.name} place="light">
      <LightTile
        name={light.name}
        icon={light.icon}
        status={status}
        state={state}
        level={light.brightness}
        dimmable={light.dimmable}
        onToggle={() => toggle(light)}
        onLevelChange={(level, phase) => setLevel(light, level, phase)}
        onHold={hasTints(light) ? () => useUi.getState().open({ kind: 'light', id: cfg.id }) : undefined}
        holdTint={light.color ? 'rainbow' : 'accent'}
        size={size}
      />
    </WithAutomations>
  )
}

/** The panel of the light being held open: brightness, whites, colours. */
function LightPanelWidget({ cfg }: { cfg: LightConfig }) {
  const [light] = useLightList([cfg])
  const lights = useLights()
  const close = () => useUi.getState().open(null)
  const level = light.on ? light.brightness : 0
  const status = !light.available
    ? t('light.offline')
    : light.on && light.dimmable
      ? t('light.level', { state: t('light.on'), n: light.brightness })
      : t(light.on ? 'light.on' : 'light.off')
  return (
    <LightPanel
      name={light.name}
      icon={light.icon}
      status={status}
      on={light.on && light.available}
      level={level}
      dimmable={light.dimmable}
      rgb={light.rgb}
      whites={light.whites ? WHITE_PRESETS.map((k) => ({ kelvin: k, label: t(`light.white.${k}` as MessageKey), active: sameWhite(light.kelvin, k) })) : []}
      colors={light.color ? COLOR_PRESETS.map((c) => ({ id: c.id, label: t(`light.color.${c.id}` as MessageKey), rgb: c.rgb, active: light.kelvin === null && sameColor(light.rgb, c.rgb) })) : []}
      whitesTitle={t('light.whites')}
      colorsTitle={t('light.colors')}
      otherTitle={t('light.otherColor')}
      toggleLabel={t(light.on ? 'light.turnOff' : 'light.turnOn')}
      closeLabel={t('common.close')}
      onToggle={() => lights.toggle(light)}
      onLevel={(l, phase) => lights.setLevel(light, l, phase)}
      onWhite={(k) => lights.setWhite(light, k)}
      onColor={(rgb) => lights.setColor(light, rgb)}
      onHue={(hue) => lights.setHue(light, hue)}
      onClose={close}
    />
  )
}

export function LightOverlay() {
  const overlay = useUi((s) => s.overlay)
  const cfg = overlay?.kind === 'light' ? config.lighting.lights.find((l) => l.id === overlay.id) : undefined
  return cfg ? <LightPanelWidget key={cfg.id} cfg={cfg} /> : null
}
