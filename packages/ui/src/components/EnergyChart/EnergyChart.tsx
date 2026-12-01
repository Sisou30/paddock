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
}

export interface EnergyChartProps {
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

  const point = points[Math.min(at, points.length - 1)]
  const place = (x: number, y: number): CSSProperties => ({ transform: `translate3d(${((x / width) * 100).toFixed(2)}%, ${((y / height) * 100).toFixed(2)}%, 0)` })

  return (
    <div className={styles.card}>
      <div className={styles.legend}>
        <span className={styles.title}>{p.title}</span>
        {p.productionLabel && (
          <span className={styles.key}>
            <span className={styles.swatchProd} />
            {p.productionLabel}
          </span>
        )}
        <span className={styles.key}>
          <span className={styles.swatchCons} />
          {p.consumptionLabel}
        </span>
        <span className={styles.scale}>{p.scaleLabel}</span>
      </div>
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
          {p.productionLabel && <path d={p.area} className={styles.area} />}
          {p.productionLabel && <path d={p.production} pathLength={1} className={styles.prod} />}
          <path d={p.consumption} pathLength={1} className={styles.cons} />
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
                  {p.productionLabel && (
                    <span className={styles.value}>
                      <span className={styles.swatchProd} />
                      <span className={styles.what}>{p.productionLabel}</span>
                      <b>{point.production}</b>
                    </span>
                  )}
                  <span className={styles.value}>
                    <span className={styles.swatchCons} />
                    <span className={styles.what}>{p.consumptionLabel}</span>
                    <b>{point.consumption}</b>
                  </span>
                </div>
              </div>
              {/* the box of the drawing: a dot on each line */}
              <div className={styles.drawing}>
                {p.productionLabel && (
                  <div className={styles.mover} style={place(point.x, point.yProduction)}>
                    <span className={`${styles.dot} ${styles.dotProd}`} />
                  </div>
                )}
                <div className={styles.mover} style={place(point.x, point.yConsumption)}>
                  <span className={`${styles.dot} ${styles.dotCons}`} />
                </div>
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
