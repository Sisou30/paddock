import { useEffect } from 'react'
import { MachinePanel, MachineTile, Sheet } from '@paddock/ui'
import { faultCode, isAvailable, localInput, numericState, steppedNumber, toMachine, toNumberSetting, type HeatingMachineConfig, type Machine } from '@paddock/core'
import { useShallow } from 'zustand/react/shallow'
import { config } from '../config'
import { decimal, formatShortDate, t } from '../i18n'
import { useHass } from '../stores/hass.store'
import { machine, remember } from '../stores/machine.store'
import { useUi } from '../stores/ui.store'
import { readingValue } from './readings'
import styles from './MachineWidgets.module.css'

/** Everything the tile and the panel show, with the user's pending changes applied. */
function useMachine(cfg: HeatingMachineConfig) {
  const a = cfg.absence
  const ids = [cfg.mode, cfg.temperature, cfg.error, a?.entity, a?.from, a?.to, a?.temperature, a?.coolingTemperature, ...(cfg.readings ?? []).map((r) => r.entity)]
  const [modeEntity, temperature, error, absence, from, to, away, awayCooling, ...readings] = useHass(useShallow((s) => ids.map((id) => (id ? s.entities[id] : undefined))))
  const holds = machine.useHeld()
  const read = toMachine(cfg, modeEntity)
  const mode = (holds[`mode:${cfg.mode}`] as string | undefined) ?? read.mode
  const state: Machine = { ...read, mode, off: !!cfg.stop && mode === cfg.stop, cooling: !!cfg.cooling && mode === cfg.cooling }

  const absent = a ? ((holds[`switch:${a.entity}`] as boolean | undefined) ?? absence?.state === 'on') : false
  const date = (id: string | undefined, entity: typeof from) => (id ? ((holds[`date:${id}`] as string | undefined) ?? localInput(entity)) : '')
  const back = date(a?.to, to)

  // the temperature kept while away: its cooling setting while the house cools
  const cooling = state.cooling && !!a?.coolingTemperature
  const awayId = cooling ? a!.coolingTemperature : a?.temperature
  const setting = toNumberSetting(cooling ? awayCooling : away)
  const awayValue = awayId ? ((holds[`number:${awayId}`] as number | undefined) ?? setting.value) : null

  const values = (cfg.readings ?? []).map((r, i) => {
    const e = readings[i]
    return { label: r.name, value: e && isAvailable(e) && e.state !== 'unknown' ? readingValue(e) : '—' }
  })
  const outdoor = numericState(temperature)
  return {
    state,
    current: cfg.temperature ? decimal(outdoor) : undefined,
    fault: faultCode(error),
    absent,
    from: date(a?.from, from),
    back,
    awayId,
    awayValue,
    setting,
    values,
  }
}

const label = (cfg: HeatingMachineConfig, option: string) => cfg.labels?.[option] ?? option.charAt(0).toUpperCase() + option.slice(1)

/** The line under the big number: a fault first, then an absence, else what the number is and today's values. */
function statusLine(cfg: HeatingMachineConfig, m: ReturnType<typeof useMachine>): string {
  if (!m.state.available) return t('climate.offline')
  if (m.fault) return t('heating.fault', { code: m.fault })
  if (m.absent) return m.back ? t('heating.absentUntil', { date: formatShortDate(new Date(m.back)) }) : t('heating.absent')
  const parts = [cfg.temperatureName, ...m.values.map((v) => v.value)].filter(Boolean)
  return m.state.off ? [t('heating.off'), ...parts].join(' · ') : parts.join(' · ')
}

export function MachineWidget({ cfg, large }: { cfg: HeatingMachineConfig; large: boolean }) {
  const m = useMachine(cfg)
  // chosen elsewhere (another screen, the maker's app): the power button must start again in that mode too
  useEffect(() => {
    if (!m.state.off && m.state.mode && m.state.available) remember(m.state.mode)
  }, [m.state.off, m.state.mode, m.state.available])
  return (
    <MachineTile
      name={cfg.name}
      icon={cfg.icon}
      current={m.current}
      status={statusLine(cfg, m)}
      fault={!!m.fault}
      modes={m.state.modes.map((o) => ({ id: o, label: label(cfg, o), active: m.state.mode === o }))}
      onMode={(o) => machine.setMode(cfg, o)}
      off={m.state.off}
      // stopping the whole house is asked first; starting is not
      onPower={m.state.switchable ? () => (m.state.off ? machine.power(cfg, m.state) : useUi.getState().open({ kind: 'machineStop' })) : undefined}
      powerLabel={t('heating.power')}
      onOpen={() => useUi.getState().open({ kind: 'machine' })}
      openLabel={cfg.name}
      large={large}
    />
  )
}

function Panel({ cfg }: { cfg: HeatingMachineConfig }) {
  const m = useMachine(cfg)
  const a = cfg.absence
  const dates = [
    { id: a?.from, label: t('heating.departure'), value: m.from },
    { id: a?.to, label: t('heating.return'), value: m.back },
  ]
  return (
    <MachinePanel
      title={cfg.name}
      icon={cfg.icon}
      current={m.current}
      status={cfg.temperatureName ?? ''}
      stepper={
        m.awayId
          ? {
              value: m.awayValue === null ? '—' : `${decimal(m.awayValue)}°`,
              caption: t('heating.absenceTemperature'),
              onStep: (dir) => {
                const next = steppedNumber({ ...m.setting, value: m.awayValue }, dir)
                if (next !== null) machine.setNumber(m.awayId!, next)
              },
            }
          : undefined
      }
      absence={
        a && {
          title: t('heating.absence'),
          choices: [
            { id: 'on', label: t('heating.absenceOn'), active: m.absent },
            { id: 'off', label: t('heating.absenceOff'), active: !m.absent },
          ],
          onPick: (id) => machine.turn(a.entity, id === 'on'),
          dates: dates.filter((d) => !!d.id).map((d) => ({ id: d.id!, label: d.label, value: d.value, onChange: (v: string) => machine.setDate(d.id!, v) })),
        }
      }
      rows={[...m.values, ...(cfg.error ? [{ label: m.fault ? t('heating.fault', { code: m.fault }) : t('heating.noFault'), fault: !!m.fault }] : [])]}
      closeLabel={t('common.close')}
      onClose={() => useUi.getState().open(null)}
    />
  )
}

function StopConfirm({ cfg }: { cfg: HeatingMachineConfig }) {
  const m = useMachine(cfg)
  const close = () => useUi.getState().open(null)
  return (
    <Sheet onClose={close} frame={{ top: 'auto', bottom: 24, left: '50%', right: 'auto', transform: 'translateX(-50%)' }} className={styles.confirm}>
      <h2>{t('heating.stopTitle', { name: cfg.name })}</h2>
      <p>{t('heating.stopText')}</p>
      <div className={styles.buttons}>
        <button onClick={close}>{t('heating.cancel')}</button>
        <button
          className={styles.stop}
          onClick={() => {
            machine.power(cfg, m.state)
            close()
          }}
        >
          {t('heating.stop')}
        </button>
      </div>
    </Sheet>
  )
}

export function MachineOverlay() {
  const kind = useUi((s) => s.overlay?.kind)
  const cfg = config.heating?.machine
  if (!cfg) return null
  if (kind === 'machineStop') return <StopConfirm cfg={cfg} />
  return kind === 'machine' ? <Panel cfg={cfg} /> : null
}
