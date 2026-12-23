import { PoolCard, SwitchTile, useTween } from '@paddock/ui'
import { deviceModeIcon, numericState, optionLabel, type DeviceConfig, type DeviceMode, type PoolPumpConfig } from '@paddock/core'
import { config } from '../config'
import { decimal, t } from '../i18n'
import { setDeviceMode, toggleDevice, useDeviceModes, useDevices } from '../stores/devices.store'
import { useEntity } from '../stores/hass.store'
import { PoolPumpWidget } from '../widgets/PoolPumpWidget'
import { WithAutomations } from '../widgets/WithAutomations'
import styles from './OutdoorPage.module.css'

/** The states of a device as positions of one button: the options of its entity, with a pictogram for the usual words. */
function modeProps(device: DeviceConfig, mode: DeviceMode | null) {
  if (!mode) return {}
  return {
    modes: mode.options.map((option) => ({ id: option, label: optionLabel((device as PoolPumpConfig).labels, option), icon: deviceModeIcon(option) })),
    mode: mode.current ?? undefined,
    onMode: (option: string) => setDeviceMode(device, option),
  }
}

export function OutdoorPage() {
  const cfg = config.outdoor!
  const pool = numericState(useEntity(cfg.pool))
  const shownPool = useTween(pool ?? 0, 500, 0.005).value
  // The pool column: the pump first, then the other tiles of the pool (the light...); the rest is the right column
  const poolTiles = [...(cfg.poolDevice ? [cfg.poolDevice] : []), ...(cfg.poolDevices ?? [])]
  const all = [...poolTiles, ...cfg.devices]
  const states = useDevices(all)
  const modes = useDeviceModes(all)
  const stateOf = (i: number) => states[i]
  const probe = numericState(useEntity(cfg.poolProbe?.entity))
  const poolTile = (d: DeviceConfig, i: number) => ({
    name: d.name,
    icon: d.icon,
    on: stateOf(i),
    status: stateOf(i) ? d.on : d.off,
    onToggle: () => toggleDevice(d, stateOf(i)),
    ...modeProps(d, modes[i]),
  })

  return (
    <div className={cfg.devices.length ? styles.page : `${styles.page} ${styles.alone}`}>
      <div className={styles.column}>
        <span className={styles.title}>{t('outdoor.pool')}</span>
        <PoolCard
          label={cfg.poolName ?? t('outdoor.water')}
          temperature={pool === null ? '—' : decimal(shownPool)}
          pumping={!!cfg.poolDevice && stateOf(0)}
          second={cfg.poolProbe && { label: cfg.poolProbe.name, temperature: probe === null ? '—' : decimal(probe) }}
        />
        {poolTiles.map((d, i) => (
          <div key={d.entity} className={styles.pump}>
            {d === cfg.poolDevice ? (
              <PoolPumpWidget pump={cfg.poolDevice} tile={poolTile(d, i)} />
            ) : (
              <WithAutomations entity={d.entity} name={d.name} place="corner">
                <SwitchTile {...poolTile(d, i)} />
              </WithAutomations>
            )}
          </div>
        ))}
      </div>
      {cfg.devices.length > 0 && <div className={styles.column}>
        <span className={styles.title}>{t('outdoor.title')}</span>
        {cfg.devices.map((d, i) => (
          <div key={d.entity} className={styles.device}>
            <WithAutomations entity={d.entity} name={d.name} place="corner">
              <SwitchTile size="large" name={d.name} icon={d.icon} on={stateOf(i + poolTiles.length)} status={stateOf(i + poolTiles.length) ? d.on : d.off} onToggle={() => toggleDevice(d, stateOf(i + poolTiles.length))} {...modeProps(d, modes[i + poolTiles.length])} />
            </WithAutomations>
          </div>
        ))}
      </div>}
    </div>
  )
}
