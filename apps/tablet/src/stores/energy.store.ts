import { create } from 'zustand'
import { energyDay, lastDay, type EnergyDay, type StatPoint } from '@paddock/core'
import { config } from '../config'
import { ha } from '../ha'

/** Today's energy, from Home Assistant statistics (5-minute changes summed per half hour). */
export const useEnergy = create<{ day: EnergyDay | null; gas: { kwh: number; start: number } | null; loadedAt: number }>()(() => ({
  day: null,
  gas: null,
  loadedAt: 0,
}))

/** Gas: daily statistics of the last week, the newest day with gas used (the meter reports late). */
async function loadGas(gas: string) {
  const since = new Date()
  since.setHours(0, 0, 0, 0)
  since.setDate(since.getDate() - 7)
  try {
    const stats = await ha.command<Record<string, StatPoint[]>>({
      type: 'recorder/statistics_during_period',
      start_time: since.toISOString(),
      statistic_ids: [gas],
      period: 'day',
      types: ['change'],
      units: { energy: 'kWh' },
    })
    useEnergy.setState({ gas: lastDay(stats?.[gas]) })
  } catch (error) {
    console.warn('[paddock] gas statistics', error)
  }
}

async function load() {
  const cfg = config.energy
  if (!cfg) return
  if (cfg.gas) loadGas(cfg.gas)
  const ids = [cfg.solar, cfg.grid, cfg.green, cfg.discharge, cfg.charge, ...(cfg.consumers ?? []).map((c) => c.entity)].filter((x): x is string => !!x)
  if (!ids.length) return
  const dayStart = new Date()
  dayStart.setHours(0, 0, 0, 0)
  try {
    const stats = await ha.command<Record<string, StatPoint[]>>({
      type: 'recorder/statistics_during_period',
      start_time: dayStart.toISOString(),
      statistic_ids: ids,
      period: '5minute',
      types: ['change'],
      units: { energy: 'kWh' },
    })
    useEnergy.setState({ day: energyDay(stats ?? {}, cfg, dayStart), loadedAt: Date.now() })
  } catch (error) {
    console.warn('[paddock] energy statistics', error)
  }
}

let started = false
ha.onStatus((status) => {
  if (status !== 'live' || started || !config.energy) return
  started = true
  load()
  setInterval(load, 5 * 60e3)
})

/** When the Energy tab opens: refresh if older than 2 minutes. */
export function refreshEnergy() {
  if (Date.now() - useEnergy.getState().loadedAt > 120e3) load()
}
