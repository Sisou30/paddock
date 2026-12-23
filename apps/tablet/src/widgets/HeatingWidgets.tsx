import { ClimatePanel, HeatingZoneTile, QuickAction, SwitchTile } from '@paddock/ui'
import { activeTemperature, hasZonePanel, steppedNumber, toMachine, toNumberSetting, toOverride, type HeatingAction, type HeatingActionConfig, type HeatingZone, type HeatingZoneConfig } from '@paddock/core'
import { config } from '../config'
import { decimal, t } from '../i18n'
import type { MessageKey } from '../i18n'
import { heating, useHeatingZones, useStarted } from '../stores/heating.store'
import { useUi } from '../stores/ui.store'
import { PRESET_ICONS, presetName } from './presets'
import { machine } from '../stores/machine.store'
import { useHass } from '../stores/hass.store'
import { useShallow } from 'zustand/react/shallow'
import { MachineOverlay } from './MachineWidgets'

const MODE_ICONS: Record<string, string> = {
  off: 'power_settings_new',
  heat: 'local_fire_department',
  cool: 'ac_unit',
  auto: 'hdr_auto',
  heat_cool: 'thermostat_auto',
  dry: 'water_drop',
  fan_only: 'mode_fan',
}

/** Name of a thermostat mode; an unknown one as Home Assistant names it. */
function modeName(mode: string): string {
  const key = `heating.mode.${mode}` as MessageKey
  const label = t(key)
  return label === key ? mode : label
}

function zoneStatus(cfg: HeatingZoneConfig, zone: HeatingZone): string {
  if (!zone.available) return t(cfg.entity ? 'climate.offline' : 'heating.sensorOffline')
  if (!cfg.entity) return t('heating.sensorOnly')
  if (zone.off) return t('heating.off')
  if (zone.heating) return t('climate.heating')
  // an air conditioner cooling, drying, only blowing: say so
  if (zone.mode && zone.mode !== 'heat') return modeName(zone.mode)
  return t('climate.reached')
}

/** The temperature settings of a room (cooling ones while the house cools) and the one in use now. */
export function useTemperatureInUse(cfg: HeatingZoneConfig, zone: Pick<HeatingZone, 'mode'>) {
  const house = config.heating?.machine
  const houseMode = useHass((s) => (house ? s.entities[house.mode] : undefined))
  const cooling = zone.mode === 'cool' || (!!house && toMachine(house, houseMode).cooling)
  const list = cfg.temperatures ?? []
  const profileId = cooling && cfg.coolingProfile ? cfg.coolingProfile : cfg.profile
  const profile = useHass((s) => (profileId ? s.entities[profileId]?.state : undefined))
  const inUse = profile === undefined ? undefined : list.find((x) => x.when === profile)
  return { list, ids: list.map((x) => activeTemperature(x, cooling)), inUse }
}

/** One room: Heating page, and Home page when there is no thermostat tile. */
export function HeatingZoneWidget({ cfg, zone, compact = false, large = false }: { cfg: HeatingZoneConfig; zone: HeatingZone; compact?: boolean; large?: boolean }) {
  const { inUse } = useTemperatureInUse(cfg, zone)
  return (
    <HeatingZoneTile
      targetProfile={zone.off ? undefined : inUse?.name}
      name={cfg.name}
      icon={cfg.icon}
      current={zone.current === null ? '—' : decimal(zone.current)}
      humidity={zone.humidity === null ? undefined : `${Math.round(zone.humidity)} %`}
      target={zone.target === null ? undefined : `${decimal(zone.target)}°`}
      targetCaption={t(cfg.setpoint ? 'heating.computed' : 'climate.setpoint')}
      status={zoneStatus(cfg, zone)}
      heating={zone.heating}
      off={zone.off}
      onStep={zone.adjustable ? (dir) => heating.step(cfg, zone, dir) : undefined}
      onPower={zone.switchable ? () => heating.power(cfg, zone) : undefined}
      powerLabel={t('heating.power')}
      compact={compact}
      large={large}
      // compact, the setpoint is changed in the panel: it opens for any adjustable room
      onOpen={hasZonePanel(zone) || (cfg.temperatures?.length ?? 0) > 0 || !!cfg.override || (compact && zone.adjustable) ? () => useUi.getState().open({ kind: 'zone', index: config.heating!.zones.indexOf(cfg) }) : undefined}
      openLabel={t('heating.openPanel')}
    />
  )
}

/** The room's panel: setpoint, mode and fan speed (opened from its tile). */
function ZonePanel({ cfg }: { cfg: HeatingZoneConfig }) {
  const [zone] = useHeatingZones([cfg])
  const { list, ids, inUse } = useTemperatureInUse(cfg, zone)
  const found = useHass(useShallow((s) => ids.map((id) => s.entities[id])))
  const holds = machine.useHeld()
  const forced = useHass((s) => (cfg.override ? s.entities[cfg.override.entity] : undefined))
  const left = useHass((s) => (cfg.override?.remaining ? s.entities[cfg.override.remaining] : undefined))
  const override = toOverride(forced, left)
  const durationId = cfg.override?.duration
  const duration = toNumberSetting(useHass((s) => (durationId ? s.entities[durationId] : undefined)))
  const lasting = durationId ? ((holds[`number:${durationId}`] as number | undefined) ?? duration.value) : null
  const durationUnit = useHass((s) => (durationId ? (s.entities[durationId]?.attributes.unit_of_measurement as string | undefined) : undefined))
  const close = () => useUi.getState().open(null)
  return (
    <ClimatePanel
      title={cfg.name}
      icon={cfg.icon}
      current={zone.current === null ? '—' : decimal(zone.current)}
      status={zoneStatus(cfg, zone)}
      target={zone.target === null ? undefined : `${decimal(zone.target)}°`}
      targetCaption={t('climate.setpoint')}
      targetProfile={zone.off ? undefined : inUse?.name}
      onStep={(dir) => heating.step(cfg, zone, dir)}
      modesTitle={t('heating.modes')}
      modes={zone.modes.map((m) => ({ id: m, label: modeName(m), icon: MODE_ICONS[m] ?? 'thermostat', active: (zone.off ? 'off' : zone.mode) === m }))}
      onMode={(m) => heating.setMode(cfg, zone, m)}
      fanTitle={t('heating.fan')}
      fans={zone.fanModes.map((f) => ({ id: f, label: cfg.fanModes?.[f] ?? f, active: zone.fanMode === f }))}
      onFan={(f) => heating.setFan(cfg, zone, f)}
      presetTitle={t('heating.presets')}
      presets={zone.presets.map((p) => ({ id: p, label: presetName(p), icon: PRESET_ICONS[p], active: zone.preset === p }))}
      onPreset={(p) => heating.setPreset(cfg, zone, p)}
      temperatures={{
        title: t('heating.temperatures'),
        items: list.map((x, i) => {
          const n = toNumberSetting(found[i])
          const value = (holds[`number:${ids[i]}`] as number | undefined) ?? n.value
          return {
            id: ids[i],
            label: x.name,
            value: value === null ? '—' : `${decimal(value)}°`,
            active: x === inUse,
            onStep: (dir: 1 | -1) => {
              const next = steppedNumber({ ...n, value }, dir)
              if (next !== null) machine.setNumber(ids[i], next)
            },
          }
        }),
      }}
      override={
        cfg.override && override.active
          ? {
              title: t(durationId ? 'heating.overrideDuration' : 'heating.override'),
              duration: durationId
                ? {
                    value: lasting === null ? '—' : `${decimal(lasting, Number.isInteger(lasting) ? 0 : 1)}${durationUnit ? ` ${durationUnit}` : ''}`,
                    onStep: (dir: 1 | -1) => {
                      const next = steppedNumber({ ...duration, value: lasting }, dir)
                      if (next !== null) machine.setNumber(durationId, next)
                    },
                  }
                : undefined,
              detail: override.left === null ? undefined : t('heating.overrideLeft', { time: override.left }),
              action: t('heating.backToSchedule'),
              onPress: () => machine.turn(cfg.override!.entity, false),
            }
          : undefined
      }
      closeLabel={t('common.close')}
      onClose={close}
    />
  )
}

export function HeatingZoneOverlay() {
  const overlay = useUi((s) => s.overlay)
  const cfg = overlay?.kind === 'zone' ? config.heating?.zones[overlay.index] : undefined
  if (overlay?.kind === 'machine' || overlay?.kind === 'machineStop') return <MachineOverlay />
  return cfg ? <ZonePanel key={overlay!.kind === 'zone' ? overlay!.index : 0} cfg={cfg} /> : null
}

function actionDetail(cfg: HeatingActionConfig, action: HeatingAction, started: boolean): string {
  if (!action.available) return t('heating.unavailable')
  if (action.kind === 'toggle') return cfg.detail ?? t(action.active ? 'heating.on' : 'heating.offState')
  return started ? t('heating.started') : action.active ? t('heating.running') : (cfg.detail ?? t('heating.run'))
}

/**
 * A heating button. On the Heating page a toggle is a switch tile; on the Home page (`quick`)
 * every button is a quick action, highlighted while on or running.
 */
export function HeatingActionWidget({ cfg, action, quick = false, onPress }: { cfg: HeatingActionConfig; action: HeatingAction; quick?: boolean; onPress?: () => void }) {
  const started = useStarted(cfg.entity)
  const detail = actionDetail(cfg, action, started)
  // a button of home.actions with a code: the code is asked first (QuickActionsWidget)
  const press = onPress ?? (() => heating.press(cfg, action))
  if (action.kind === 'toggle' && !quick) {
    return <SwitchTile name={cfg.name} icon={cfg.icon} on={action.active} status={detail} onToggle={() => heating.press(cfg, action)} />
  }
  return <QuickAction icon={cfg.icon} label={cfg.name} detail={detail} state={started ? 'done' : action.active ? 'active' : 'idle'} onPress={press} />
}
