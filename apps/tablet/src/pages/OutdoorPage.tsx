import { PoolCard, SwitchTile, useTween } from '@paddock/ui'
import { deviceModeIcon, numericState, type DeviceConfig, type DeviceMode } from '@paddock/core'
import { config } from '../config'
import { decimal, t } from '../i18n'
import { setDeviceMode, toggleDevice, useDeviceModes, useDevices } from '../stores/devices.store'
import { useEntity } from '../stores/hass.store'
import { WithAutomations } from '../widgets/WithAutomations'
import styles from './OutdoorPage.module.css'

/** The states of a device as positions of one button: the options of its entity, with a pictogram for the usual words. */
function modeProps(device: DeviceConfig, mode: DeviceMode | null) {
  if (!mode) return {}
  return {
    modes: mode.options.map((option) => ({ id: option, label: option, icon: deviceModeIcon(option) })),
    mode: mode.current ?? undefined,
    onMode: (option: string) => setDeviceMode(device, option),
  }
}

export function OutdoorPage() {
  const cfg = config.outdoor!
  const pool = numericState(useEntity(cfg.pool))
  const shownPool = useTween(pool ?? 0, 500, 0.005).value
  const all = [...(cfg.poolDevice ? [cfg.poolDevice] : []), ...cfg.devices]
  const states = useDevices(all)
  const modes = useDeviceModes(all)
  const stateOf = (i: number) => states[i]
  const offset = cfg.poolDevice ? 1 : 0

  return (
    <div className={styles.page}>
      <div className={styles.column}>
        <span className={styles.title}>{t('outdoor.pool')}</span>
        <PoolCard label={t('outdoor.water')} temperature={pool === null ? '—' : decimal(shownPool)} pumping={!!cfg.poolDevice && stateOf(0)} />
        {cfg.poolDevice && (
          <div className={styles.pump}>
            <WithAutomations entity={cfg.poolDevice.entity} name={cfg.poolDevice.name} place="corner">
              <SwitchTile
                name={cfg.poolDevice.name}
                icon={cfg.poolDevice.icon}
                on={stateOf(0)}
                status={stateOf(0) ? cfg.poolDevice.on : cfg.poolDevice.off}
                onToggle={() => toggleDevice(cfg.poolDevice!, stateOf(0))}
                {...modeProps(cfg.poolDevice, modes[0])}
              />
            </WithAutomations>
          </div>
        )}
      </div>
      <div className={styles.column}>
        <span className={styles.title}>{t('outdoor.title')}</span>
        {cfg.devices.map((d, i) => (
          <div key={d.entity} className={styles.device}>
            <WithAutomations entity={d.entity} name={d.name} place="corner">
              <SwitchTile size="large" name={d.name} icon={d.icon} on={stateOf(i + offset)} status={stateOf(i + offset) ? d.on : d.off} onToggle={() => toggleDevice(d, stateOf(i + offset))} {...modeProps(d, modes[i + offset])} />
            </WithAutomations>
          </div>
        ))}
      </div>
    </div>
  )
}
