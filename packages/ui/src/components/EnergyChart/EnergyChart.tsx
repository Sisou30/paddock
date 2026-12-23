import { useEffect, useRef, useState, type CSSProperties, type KeyboardEvent, type PointerEvent } from 'react'
import styles from './EnergyChart.module.css'

/** One half hour of the day, as read under a finger. */
export interface EnergyChartPoint {
  /** Where its two points are, in the 824 × 230 box */
  x: number
  yProduction: number
  yConsumption: number
  /** Texts of the bubble: "14:00 – 14:30", "2,4 kW" */
  time: string
  production: string
  consumption: string
  /** One per line of `extras`, in the same order */
  extras?: { y: number; text: string }[]
}

/** An extra line of the chart (a heat pump, a water heater…). */
export interface EnergyChartExtra {
  id: string
  label: string
  /** SVG path in the same box */
  path: string
  /** Colour of its line, a design token: `var(--pd-coral)` */
  color: string
}

/** A coloured area of the chart: where the energy comes from, or goes into the battery. */
export interface EnergyChartSource {
  id: 'sun' | 'fromBattery' | 'grid' | 'toBattery'
  /** Name and total of the day: "From the grid 7.0 kWh" */
  label: string
  path: string
}

export interface EnergyChartProps {
  /** Given: the areas are drawn, with their legend, and the consumption line turns neutral so it is not taken for the grid */
  sources?: EnergyChartSource[]
  /** Given: a button that shows or hides the coloured sources */
  sourcesButton?: { label: string; on: boolean; onToggle: () => void }
  title: string
  /** Omit for a home without production: only consumption is drawn. */
  productionLabel?: string
  consumptionLabel: string
  scaleLabel: string
  /** SVG paths in a 824 × 230 box, stretched to the width of the card */
  production: string
  area: string
  consumption: string
  now: string
  hours: string[]
  /** Details of the consumption, one line each */
  extras?: EnergyChartExtra[]
  /** Ids of the lines turned off: `production`, `consumption`, or the id of an extra */
  hidden?: string[]
  /** Given: the legend entries are buttons that turn their line on or off */
  onToggle?: (id: string) => void
  /** The half hours drawn, in order: a finger on the chart reads the nearest one. Without them the chart is only looked at. */
  points?: EnergyChartPoint[]
}

export const ENERGY_CHART = { width: 824, height: 230 }

/** How long the values stay once the finger is lifted (it was hiding them). */
const LINGER_MS = 3500

/** Production (area + line) and consumption (line) over the day, drawn on display; a finger on it reads the values. */
export function EnergyChart(p: EnergyChartProps) {
  const { width, height } = ENERGY_CHART
  const points = p.points ?? []
  const box = useRef<HTMLDivElement>(null)
  const timer = useRef<ReturnType<typeof setTimeout>>(undefined)
  // the place stays when the values fade, so they fade where they were
  const [at, setAt] = useState(0)
  const [shown, setShown] = useState(false)
  useEffect(() => () => clearTimeout(timer.current), [])

  const show = (index: number) => {
    clearTimeout(timer.current)
    setAt(Math.max(0, Math.min(points.length - 1, index)))
    setShown(true)
  }
  const hide = (delay: number) => {
    clearTimeout(timer.current)
    if (delay) timer.current = setTimeout(() => setShown(false), delay)
    else setShown(false)
  }
  const read = (e: PointerEvent) => {
    const rect = box.current?.getBoundingClientRect()
    if (!rect || !rect.width || !points.length) return
    // a share of the width, so the scale of the stage does not matter
    const x = ((e.clientX - rect.left) / rect.width) * width
    let nearest = 0
    for (let i = 1; i < points.length; i++) if (Math.abs(points[i].x - x) < Math.abs(points[nearest].x - x)) nearest = i
    show(nearest)
  }
  const onKey = (e: KeyboardEvent) => {
    if (e.key === 'ArrowLeft' || e.key === 'ArrowRight') {
      e.preventDefault()
      show(shown ? at + (e.key === 'ArrowLeft' ? -1 : 1) : points.length - 1)
    } else if (e.key === 'Escape' && shown) {
      e.stopPropagation()
      hide(0)
    }
  }

  const extras = p.extras ?? []
  const off = new Set(p.hidden ?? [])
  const lit = (id: string) => !off.has(id)
  // an area goes with its line: what is used with the consumption, what goes into the battery with the production
  const sources = p.sources ?? []
  const tone = (id: EnergyChartSource['id']) => (id === 'grid' ? styles.fromGrid : styles[id])
  const bands = sources.filter((s) => (s.id === 'toBattery' ? !!p.productionLabel && lit('production') : lit('consumption')))
  const coloured = sources.length > 0
  const consSwatch = coloured ? `${styles.swatchCons} ${styles.neutral}` : styles.swatchCons
  /** A legend entry: a button when the lines can be turned off. */
  const key = (id: string, label: string, swatch: string, color?: string) => {
    const mark = <span className={swatch} style={color ? ({ '--line': color } as CSSProperties) : undefined} />
    if (!p.onToggle) {
      return (
        <span key={id} className={styles.key}>
          {mark}
          {label}
        </span>
      )
    }
    return (
      <button key={id} type="button" className={lit(id) ? styles.key : `${styles.key} ${styles.keyOff}`} aria-pressed={lit(id)} onClick={() => p.onToggle?.(id)}>
        {mark}
        {label}
      </button>
    )
  }

  const point = points[Math.min(at, points.length - 1)]
  const place = (x: number, y: number): CSSProperties => ({ transform: `translate3d(${((x / width) * 100).toFixed(2)}%, ${((y / height) * 100).toFixed(2)}%, 0)` })

  return (
    <div className={coloured ? `${styles.card} ${styles.coloured}` : styles.card}>
      <div className={styles.legend}>
        <span className={styles.title}>{p.title}</span>
        {p.productionLabel && key('production', p.productionLabel, styles.swatchProd)}
        {key('consumption', p.consumptionLabel, consSwatch)}
        {extras.map((x) => key(x.id, x.label, styles.swatchExtra, x.color))}
        {p.sourcesButton && (
          <button type="button" className={p.sourcesButton.on ? `${styles.toggle} ${styles.toggleOn}` : styles.toggle} aria-pressed={p.sourcesButton.on} onClick={p.sourcesButton.onToggle}>
            {p.sourcesButton.label}
          </button>
        )}
        <span className={styles.scale}>{p.scaleLabel}</span>
      </div>
      {coloured && (
        <div className={styles.sources}>
          {/* the areas of what is used first, then what goes into the battery */}
          {[...sources].sort((a, b) => Number(a.id === 'toBattery') - Number(b.id === 'toBattery')).map((s) => (
            <span key={s.id} className={styles.source}>
              <span className={`${styles.patch} ${tone(s.id)}`} />
              {s.label}
            </span>
          ))}
        </div>
      )}
      <div
        className={point ? `${styles.plot} ${styles.readable}` : styles.plot}
        {...(point
          ? {
              tabIndex: 0,
              'aria-label': p.title,
              onPointerDown: read,
              onPointerMove: read,
              onPointerUp: (e: PointerEvent) => e.pointerType !== 'mouse' && hide(LINGER_MS),
              onPointerCancel: () => hide(LINGER_MS),
              onPointerLeave: (e: PointerEvent) => e.pointerType === 'mouse' && hide(0),
              onKeyDown: onKey,
              onBlur: () => hide(0),
            }
          : {})}
      >
        <svg width={width} height={height} viewBox={`0 0 ${width} ${height}`} preserveAspectRatio="none" className={styles.svg}>
          <path d={`M0 0 H${width} M0 ${(height / 3).toFixed(1)} H${width} M0 ${((height * 2) / 3).toFixed(1)} H${width} M0 ${height} H${width}`} className={styles.grid} />
          {p.productionLabel && lit('production') && !coloured && <path d={p.area} className={styles.area} />}
          {bands.map((s) => <path key={s.id} d={s.path} className={`${styles.band} ${tone(s.id)}`} />)}
          {p.productionLabel && lit('production') && <path d={p.production} pathLength={1} className={styles.prod} />}
          {lit('consumption') && <path d={p.consumption} pathLength={1} className={styles.cons} />}
          {extras.map((x) => lit(x.id) && <path key={x.id} d={x.path} pathLength={1} className={styles.extra} style={{ '--line': x.color } as CSSProperties} />)}
          <path d={p.now} className={styles.now} />
        </svg>
        {point && (
          // everything here follows the finger by `transform` alone: a box moved by a share of itself
          <div ref={box} className={shown ? `${styles.reading} ${styles.shown}` : styles.reading} aria-hidden={!shown}>
            <div className={styles.clip}>
              {/* as tall as the card allows: the bubble sits above the lines when there is room */}
              <div className={`${styles.mover} ${styles.tall}`} style={place(point.x, 0)}>
                <span className={styles.cursor} />
                <div className={point.x > width * 0.5 ? `${styles.bubble} ${styles.before}` : styles.bubble} aria-live="polite">
                  <span className={styles.time}>{point.time}</span>
                  {p.productionLabel && lit('production') && (
                    <span className={styles.value}>
                      <span className={styles.swatchProd} />
                      <span className={styles.what}>{p.productionLabel}</span>
                      <b>{point.production}</b>
                    </span>
                  )}
                  {lit('consumption') && (
                    <span className={styles.value}>
                      <span className={consSwatch} />
                      <span className={styles.what}>{p.consumptionLabel}</span>
                      <b>{point.consumption}</b>
                    </span>
                  )}
                  {extras.map(
                    (x, i) =>
                      lit(x.id) && (
                        <span key={x.id} className={styles.value}>
                          <span className={styles.swatchExtra} style={{ '--line': x.color } as CSSProperties} />
                          <span className={styles.what}>{x.label}</span>
                          <b>{point.extras?.[i]?.text}</b>
                        </span>
                      ),
                  )}
                </div>
              </div>
              {/* the box of the drawing: a dot on each line */}
              <div className={styles.drawing}>
                {p.productionLabel && lit('production') && (
                  <div className={styles.mover} style={place(point.x, point.yProduction)}>
                    <span className={`${styles.dot} ${styles.dotProd}`} />
                  </div>
                )}
                {lit('consumption') && (
                  <div className={styles.mover} style={place(point.x, point.yConsumption)}>
                    <span className={`${styles.dot} ${styles.dotCons}`} />
                  </div>
                )}
                {extras.map(
                  (x, i) =>
                    lit(x.id) &&
                    point.extras?.[i] && (
                      <div key={x.id} className={styles.mover} style={place(point.x, point.extras[i].y)}>
                        <span className={`${styles.dot} ${styles.dotExtra}`} style={{ '--line': x.color } as CSSProperties} />
                      </div>
                    ),
                )}
              </div>
            </div>
          </div>
        )}
      </div>
      <div className={styles.hours}>
        {p.hours.map((h) => (
          <span key={h}>{h}</span>
        ))}
      </div>
    </div>
  )
}
