import { ThermostatCard } from '@paddock/ui'
import { availablePresets, isCooling, isHeating, RULER, thermostatModes } from '@paddock/core'
import { config } from '../config'
import { decimal, t } from '../i18n'
import { climate, useThermostat } from '../stores/climate.store'
import { useHomeThermostat } from './HomeThermostat'
import { PRESET_ICONS, presetName } from './presets'

const MODE_ICONS: Record<string, string> = { heat: 'local_fire_department', cool: 'ac_unit', heat_cool: 'thermostat_auto', off: 'power_settings_new', auto: 'schedule' }

export function ThermostatWidget() {
  const th = useThermostat()
  const house = useHomeThermostat(th?.mode ?? 'off')
  if (!th) return null
  const heating = isHeating(th)
  const status = !th.available
    ? t('climate.offline')
    : th.mode === 'off'
      ? t('climate.stopped')
      : heating
        ? t('climate.heating')
        : isCooling(th)
          ? t('climate.cooling')
        : th.usesPresets
          ? t('climate.idle')
          : t('climate.reached')

  return (
    <ThermostatCard
      name={config.home.climate!.name}
      modes={thermostatModes(th).map((m) => ({ id: m, label: t(`climate.${m}`), icon: MODE_ICONS[m], active: th.mode === m }))}
      onMode={climate.setMode}
      current={th.current}
      target={th.target}
      format={(v) => decimal(v)}
      status={status}
      heating={heating}
      off={th.mode === 'off'}
      presetLabel={th.usesPresets ? presetName(th.preset) : undefined}
      setpointCaption={t(th.usesPresets ? 'climate.mode' : 'climate.setpoint')}
      setpointProfile={th.mode === 'off' || th.usesPresets ? undefined : house.profile}
      notice={house.notice}
      onStep={(dir) => climate.step(th, dir)}
      ruler={th.usesPresets ? undefined : { from: RULER.min, to: RULER.max, min: th.min, max: th.max, onChange: (v) => climate.setTarget(th, v) }}
      presets={
        th.usesPresets
          ? availablePresets(th).map((p) => ({ id: p, label: presetName(p), icon: PRESET_ICONS[p], active: th.preset === p }))
          : undefined
      }
      onPreset={(p) => climate.setPreset(th, p)}
    />
  )
}
