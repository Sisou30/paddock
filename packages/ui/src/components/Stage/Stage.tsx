import { createContext, useContext, useEffect, useState, type ReactNode } from 'react'
import styles from './Stage.module.css'

/**
 * Fixed-height canvas (800 px) scaled to fill the screen, like a game viewport.
 * Width adapts to the screen ratio (1200–1700 px), so layouts are designed once at 800 px high.
 */
export const STAGE_HEIGHT = 800
/** The phone layout is designed once at this width, and scaled to the width of the phone. */
export const PHONE_WIDTH = 393

/** 'tablet': the landscape stage. 'phone': a narrow screen held upright, pages scroll. */
export type StageLayout = 'tablet' | 'phone'

/** Which layout suits this window. `?layout=phone` or `?layout=tablet` in the address forces one. */
export function layoutFor(w: number, h: number): StageLayout {
  const forced = new URLSearchParams(location.search).get('layout')
  if (forced === 'phone' || forced === 'tablet') return forced
  return w < h && w <= 600 ? 'phone' : 'tablet'
}

/** The layout of this window, kept up to date when it is resized or turned. */
export function useWindowLayout(): StageLayout {
  const [layout, setLayout] = useState(() => layoutFor(window.innerWidth, window.innerHeight))
  useEffect(() => {
    const onResize = () => setLayout(layoutFor(window.innerWidth, window.innerHeight))
    window.addEventListener('resize', onResize)
    return () => window.removeEventListener('resize', onResize)
  }, [])
  return layout
}

interface StageMetrics {
  layout: StageLayout
  scale: number
  width: number
  height: number
  x: number
  y: number
  /** Full-screen layer outside the scaled stage (real fullscreen overlays) */
  layer?: HTMLElement | null
}

/** `w` × `h`: the room the page really has. The window's own figures only serve before the first measure. */
function measure(w = window.innerWidth, h = window.innerHeight): StageMetrics {
  if (layoutFor(w, h) === 'phone') {
    // fixed width, the height follows the phone: the page scrolls inside
    const scale = w / PHONE_WIDTH
    return { layout: 'phone', scale, width: PHONE_WIDTH, height: Math.ceil(h / scale), x: 0, y: 0 }
  }
  const scale = w / h >= 1.5 ? h / STAGE_HEIGHT : w / 1200
  const width = Math.max(1200, Math.min(1700, Math.ceil(w / scale)))
  return { layout: 'tablet', scale, width, height: STAGE_HEIGHT, x: Math.floor((w - width * scale) / 2), y: Math.floor((h - STAGE_HEIGHT * scale) / 2) }
}

const StageContext = createContext<StageMetrics>({ layout: 'tablet', scale: 1, width: 1200, height: STAGE_HEIGHT, x: 0, y: 0 })

/** Current stage scale and width (e.g. to size overlays drawn outside the stage). */
export const useStage = () => useContext(StageContext)

export interface StageProps {
  theme: 'dark' | 'light'
  dimmed?: boolean
  background?: string
  onActivity?: () => void
  children: ReactNode
}

export function Stage({ theme, dimmed = false, background, onActivity, children }: StageProps) {
  const [metrics, setMetrics] = useState(measure)
  const [layer, setLayer] = useState<HTMLDivElement | null>(null)

  useEffect(() => {
    if (!layer) return
    // The size of the element that covers the screen, not `window.innerHeight`: on a phone (page added to the
    // home screen, toolbars that come and go) the window can report less than what is painted, and the stage
    // then stopped short of the bottom.
    const update = () => setMetrics(measure(layer.clientWidth, layer.clientHeight))
    update()
    const observer = new ResizeObserver(update)
    observer.observe(layer)
    window.addEventListener('resize', update)
    return () => {
      observer.disconnect()
      window.removeEventListener('resize', update)
    }
  }, [layer])

  // On a phone the browser shows the page's own background around what is painted (under its toolbar, past the
  // rounded corners): it takes the colour of the interface, so that nothing looks cut off. A tablet keeps its black bars.
  useEffect(() => {
    if (!layer) return
    const colour = metrics.layout === 'phone' ? getComputedStyle(layer).getPropertyValue('--pd-bg').trim() : ''
    document.documentElement.style.background = colour
    document.body.style.background = colour
    document.querySelector('meta[name="theme-color"]')?.setAttribute('content', colour || '#0b0a08')
  }, [layer, metrics.layout, theme])

  return (
    <StageContext.Provider value={{ ...metrics, layer }}>
      <div ref={setLayer} data-theme={theme} data-pd-layout={metrics.layout} className={styles.viewport} onPointerDownCapture={onActivity}>
        <div
          className={styles.stage}
          style={{
            // sizes taken from the real screen (safe areas) are divided by this inside the stage
            ['--pd-scale' as string]: metrics.scale,
            left: metrics.x,
            top: metrics.y,
            width: metrics.width,
            height: metrics.height,
            transform: `scale(${metrics.scale})`,
            background,
            filter: dimmed ? 'brightness(0.42) saturate(0.7) sepia(0.2)' : 'none',
          }}
        >
          {children}
        </div>
      </div>
    </StageContext.Provider>
  )
}
