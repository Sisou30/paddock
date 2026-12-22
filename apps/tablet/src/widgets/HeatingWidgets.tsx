import { ClimatePanel, HeatingZoneTile, QuickAction, SwitchTile } from '@paddock/ui'
import { hasZonePanel, type HeatingAction, type HeatingActionConfig, type HeatingZone, type HeatingZoneConfig } from '@paddock/core'
import { config } from '../config'
import { decimal, t } from '../i18n'
import type { MessageKey } from '../i18n'
import { heating, useHeatingZones, useStarted } from '../stores/heating.store'
import { useUi } from '../stores/ui.store'
import { PRESET_ICONS, presetName } from './presets'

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

/** One room: Heating page, and Home page when there is no thermostat tile. */
export function HeatingZoneWidget({ cfg, zone, compact = false, large = false }: { cfg: HeatingZoneConfig; zone: HeatingZone; compact?: boolean; large?: boolean }) {
  return (
    <HeatingZoneTile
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
      onOpen={hasZonePanel(zone) || (compact && zone.adjustable) ? () => useUi.getState().open({ kind: 'zone', index: config.heating!.zones.indexOf(cfg) }) : undefined}
      openLabel={t('heating.openPanel')}
    />
  )
}

/** The room's panel: setpoint, mode and fan speed (opened from its tile). */
function ZonePanel({ cfg }: { cfg: HeatingZoneConfig }) {
  const [zone] = useHeatingZones([cfg])
  const close = () => useUi.getState().open(null)
  return (
    <ClimatePanel
      title={cfg.name}
      icon={cfg.icon}
      current={zone.current === null ? '—' : decimal(zone.current)}
      status={zoneStatus(cfg, zone)}
      target={zone.target === null ? undefined : `${decimal(zone.target)}°`}
      targetCaption={t('climate.setpoint')}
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
      closeLabel={t('common.close')}
      onClose={close}
    />
  )
}

export function HeatingZoneOverlay() {
  const overlay = useUi((s) => s.overlay)
  const cfg = overlay?.kind === 'zone' ? config.heating?.zones[overlay.index] : undefined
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
