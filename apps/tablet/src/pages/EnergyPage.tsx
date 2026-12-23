import { useEffect, useRef, useState, type CSSProperties } from 'react'
import { BatteryCard, EnergyChart, ENERGY_CHART, PowerStat, RingGauge, useTween } from '@paddock/ui'
import { batteryFlow, batteryFlowFromState, batteryLevel, chartPaths, livePower, numericState, sourceBands, sumKwh, type BatteryFlow } from '@paddock/core'
import { config } from '../config'
import { decimal, formatLongDate, formatTime, t } from '../i18n'
import { useMinute } from '../stores/clock.store'
import { refreshEnergy, useEnergy } from '../stores/energy.store'
import { useEntity } from '../stores/hass.store'
import { RateWidget } from '../widgets/RateWidget'
import styles from './EnergyPage.module.css'

/** Without a new reading for this long, the battery is no longer shown as moving */
const FLOW_HOLD_MS = 10 * 60e3

/** Colours of the consumer lines (the blue and the yellow are the consumption and the production). */
const EXTRA_COLOURS = ['var(--pd-coral)', 'var(--pd-green)', 'var(--pd-text-2)']
/** With the coloured sources, yellow, coral, green and blue each mean a source and white is the consumption. */
const SOURCE_VIEW_COLOURS = ['var(--pd-violet)', 'var(--pd-pink)', 'var(--pd-text-3)']
/** Each device remembers whether it shows the sources. */
const SOURCES_KEY = 'paddock.energy.sources'

export function EnergyPage() {
  const cfg = config.energy!
  const day = useEnergy((s) => s.day)
  const gas = useEnergy((s) => s.gas)
  const now = new Date(useMinute() * 60000)
  useEffect(refreshEnergy, [])

  // Only what the home has: a home without solar panels or a battery is not shown a page of zeros
  const hasSolar = !!cfg.solar
  const hasRates = hasSolar || !!cfg.autonomy || !!cfg.selfConsumption
  const hasBattery = !!cfg.battery
  const hasStats = hasSolar || !!cfg.grid
  // the row shares its width between the blocks shown (two gauges count for two)
  // the rate of the day is twice as wide as a card; beside the gauges and the battery the row would be too
  // crowded, so it then gets a row of its own
  const rateBelow = !!cfg.rate && (hasRates || hasBattery)
  const blocks = (hasRates ? 2 : 0) + (hasBattery ? 1 : 0) + (hasStats ? 1 : 0) + (cfg.gas ? 1 : 0) + (cfg.rate && !rateBelow ? 2 : 0)

  const autonomySensor = numericState(useEntity(cfg.autonomy)) ?? 0
  const selfSensor = numericState(useEntity(cfg.selfConsumption)) ?? 0
  const batteryReading = numericState(useEntity(cfg.battery)) ?? undefined
  const battery = batteryReading ?? 0
  // which way the battery runs: the sensor of paddock.yaml says it when it has one, else it is worked out
  // from the last two readings of the level
  const sensorFlow = batteryFlowFromState(useEntity(cfg.batteryState)?.state)
  const [guessedFlow, setFlow] = useState<BatteryFlow>('idle')
  const flow = sensorFlow ?? guessedFlow
  const lastReading = useRef<number | undefined>(undefined)
  useEffect(() => {
    if (batteryReading === undefined) return // not loaded yet: 0 is not a reading
    const previous = lastReading.current
    lastReading.current = batteryReading
    if (previous !== undefined) setFlow(batteryFlow(previous, batteryReading))
  }, [batteryReading])
  useEffect(() => {
    if (guessedFlow === 'idle') return
    const timer = setTimeout(() => setFlow('idle'), FLOW_HOLD_MS)
    return () => clearTimeout(timer)
  }, [guessedFlow, battery])
  // lines turned off from the legend (kept while the page is open)
  // the coloured sources, off until asked for; only a home that uses its sun or a battery has something to tell
  const canSources = !!(cfg.green || cfg.discharge || cfg.charge)
  const [wanted, setWanted] = useState(() => localStorage.getItem(SOURCES_KEY) === 'on')
  const coloured = canSources && wanted
  const toggleSources = () => {
    localStorage.setItem(SOURCES_KEY, wanted ? 'off' : 'on')
    setWanted(!wanted)
  }
  // the lines turned off with and without the sources are kept apart: with them, the consumers start off so the areas can be read
  const [hiddenPlain, setHiddenPlain] = useState<string[]>([])
  const [hiddenColoured, setHiddenColoured] = useState<string[]>(() => (cfg.consumers ?? []).map((c) => c.entity))
  const hidden = coloured ? hiddenColoured : hiddenPlain
  const toggle = (id: string) => (coloured ? setHiddenColoured : setHiddenPlain)((h) => (h.includes(id) ? h.filter((x) => x !== id) : [...h, id]))
  const chart = chartPaths(day, now, ENERGY_CHART.width, ENERGY_CHART.height, new Set(hidden))
  // the consumers of paddock.yaml, each with a colour of the design: three at most
  const extras = (cfg.consumers ?? []).slice(0, EXTRA_COLOURS.length).map((c, i) => ({
    id: c.entity,
    label: c.name,
    color: (coloured ? SOURCE_VIEW_COLOURS : EXTRA_COLOURS)[i],
    path: chart.consumers.find((x) => x.entity === c.entity)?.path ?? '',
  }))
  const sources = coloured
    ? sourceBands(day, now, ENERGY_CHART.width, ENERGY_CHART.height, chart.maxKw).map((s) => ({ id: s.id, path: s.path, label: `${t(`energy.sources.${s.id}`)} ${decimal(s.kwh)} kWh` }))
    : undefined
  // what a finger on the chart reads: the half hour and its two values
  const clock = (minutes: number) => formatTime(new Date(2000, 0, 1, 0, minutes))
  const points = chart.points.map((point, i) => ({
    x: point.x,
    yProduction: point.yProduction,
    yConsumption: point.yConsumption,
    time: `${clock(point.minutes)} – ${clock(point.minutes + 30)}`,
    production: `${decimal(point.production)} kW`,
    consumption: `${decimal(point.consumption)} kW`,
    extras: extras.map((x) => {
      const line = chart.consumers.find((c) => c.entity === x.id)
      return { y: line?.y[i] ?? 0, text: `${decimal(line?.kw[i] ?? 0)} kW` }
    }),
  }))

  // Values count up from 0 when the tab opens
  const batteryKwh = useTween(battery, 200, 0.005, 0).value
  const solarNow = useTween(chart.solarNow, 200, 0.005, 0).value
  // the meter's live power when there is one, else the last half hour's average
  const powerEntity = useEntity(cfg.power)
  const power = livePower(numericState(powerEntity), powerEntity?.attributes.unit_of_measurement)
  const gridNow = useTween(power?.value ?? chart.gridNow, 200, 0.005, 0).value
  const gasKwh = useTween(gas?.kwh ?? 0, 200, 0.005, 0).value
  const capacity = cfg.batteryCapacityKwh
  const percent = capacity ? Math.max(0, Math.min(100, Math.round((batteryKwh / capacity) * 100))) : undefined
  const level = batteryLevel(batteryKwh, cfg)

  return (
    <div className={styles.page}>
      {blocks > 0 && (
        <div className={styles.top} style={{ '--blocks': blocks } as CSSProperties}>
          {hasRates && <RingGauge label={t('energy.autonomy')} value={day?.autonomy ?? autonomySensor} />}
          {hasRates && <RingGauge label={t('energy.selfConsumption')} value={day?.selfConsumption ?? selfSensor} />}
          {hasBattery && (
            <BatteryCard title={t('energy.battery')} kwh={decimal(batteryKwh)} note={capacity ? t('energy.capacity', { n: capacity }) : (cfg.batteryNote ?? '')} level={level} percent={percent} flow={flow} />
          )}
          {cfg.rate && !rateBelow && (
            <div className={styles.wide}>
              <RateWidget />
            </div>
          )}
          {hasStats && (
            <div className={styles.stats}>
              {hasSolar && (
                <PowerStat title={t('energy.solar')} icon="solar_power" tone="accent" value={decimal(solarNow)} unit="kW" detail={t('energy.today', { n: decimal(day ? sumKwh(day.solar) : 0) })} />
              )}
              {cfg.grid && (
                <PowerStat title={t('energy.grid')} icon="electric_bolt" tone="blue" value={decimal(gridNow)} unit={power?.unit ?? 'kW'} detail={t('energy.today', { n: decimal(day ? sumKwh(day.grid) : 0) })} />
              )}
            </div>
          )}
          {cfg.gas && (
            <div className={styles.stats}>
              <PowerStat
                title={t('energy.gas')}
                icon="local_fire_department"
                tone="accent"
                value={gas ? decimal(gasKwh) : '—'}
                unit="kWh"
                detail={gas ? t('energy.gasDay', { day: formatLongDate(new Date(gas.start)) }) : t('energy.gasNone')}
              />
            </div>
          )}
        </div>
      )}
      {rateBelow && (
        <div className={styles.below}>
          <RateWidget />
        </div>
      )}
      <EnergyChart
        title={t('energy.chartTitle')}
        productionLabel={hasSolar ? t('energy.production') : undefined}
        consumptionLabel={t('energy.consumption')}
        scaleLabel={`${chart.maxKw} kW`}
        production={chart.production}
        area={chart.area}
        consumption={chart.consumption}
        now={chart.now}
        extras={extras}
        sources={sources}
        sourcesButton={canSources ? { label: t('energy.sources.button'), on: coloured, onToggle: toggleSources } : undefined}
        hidden={hidden}
        onToggle={toggle}
        hours={['0 h', '6 h', '12 h', '18 h', '24 h']}
        points={day ? points : undefined}
      />
    </div>
  )
}
