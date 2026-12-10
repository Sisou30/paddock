import { useRef, useState, type KeyboardEvent, type PointerEvent } from 'react'
import { cva } from 'class-variance-authority'
import { Icon } from '../Icon/Icon'
import { useStage } from '../Stage/Stage'
import { bumpScale, useTween } from '../../hooks/useTween'
import { haptic, hideValueTooltip, ripple, showValueTooltip } from '../../feedback/feedback'
import styles from './LightTile.module.css'

export type LightTileState = 'on' | 'off' | 'offline'

export interface LightTileProps {
  name: string
  icon: string
  /** Second line, already translated: "On", "Off · presence", "Offline"… */
  status: string
  state: LightTileState
  /** Brightness shown on the tile, 0–100. */
  level: number
  onToggle: () => void
  /**
   * Called while dragging ('preview') and when the finger is lifted ('commit').
   * Level 0 = the finger went past the left edge: the light should turn off.
   */
  onLevelChange: (level: number, phase: 'preview' | 'commit') => void
  /** 'large': roomier padding and title (cinema page). */
  size?: 'normal' | 'large'
  /** False for what can only be switched (a relay, a lamp without brightness): no level, no slide, a touch toggles. */
  dimmable?: boolean
  /**
   * Held still for a moment: a wave grows from the finger across the tile, the border lights up, then this is called
   * (the lamp's colours and whites). Without it, a held finger is just a touch.
   */
  onHold?: () => void
  /** Colour of the wave: the spectrum for a colour lamp, the accent otherwise. */
  holdTint?: 'rainbow' | 'accent'
}

/** How long a finger stays still before the tile opens its settings: the time the wave takes to cover it. */
export const HOLD_MS = 450

const tile = cva(styles.tile, {
  variants: {
    state: { on: styles.on, off: styles.off, offline: styles.offline },
    lifted: { true: styles.lifted },
    size: { normal: '', large: styles.large },
  },
})

/** Pixels the finger must travel before a touch becomes a drag. */
const DRAG_THRESHOLD = 8

/** Finger position across the tile → 0–100 %. At (or past) the left edge: 0 = off. */
function levelAt(x: number, rect: DOMRect): number {
  const ratio = (x - rect.left) / rect.width
  if (ratio <= 0.01) return 0
  return Math.max(1, Math.min(100, Math.round(ratio * 100)))
}

/** Fades a node out from where it is now, then drops every animation on it (back to its resting opacity, 0). */
function fadeOut(node: HTMLElement | null, ms: number) {
  if (!node) return
  try {
    const opacity = getComputedStyle(node).opacity
    node.animate([{ opacity }, { opacity: 0 }], { duration: ms, easing: 'ease-out', fill: 'forwards' }).onfinish = () =>
      node.getAnimations().forEach((a) => a.cancel())
  } catch {
    /* no Web Animations: nothing was drawn */
  }
}

export function LightTile({ name, icon, status, state, level, onToggle, onLevelChange, size = 'normal', dimmable = true, onHold, holdTint = 'accent' }: LightTileProps) {
  const { scale } = useStage()
  const [lifted, setLifted] = useState(false)
  const drag = useRef<{ x0: number; rect: DOMRect; moved: boolean; level: number } | null>(null)
  const wave = useRef<HTMLDivElement>(null)
  const ring = useRef<HTMLDivElement>(null)
  const hold = useRef<{ timer: ReturnType<typeof setTimeout>; fired: boolean } | null>(null)

  /** The wave starts under the finger; drawn with transform and opacity only (the wall tablet is slow). */
  function startHold(e: PointerEvent<HTMLDivElement>) {
    const tileEl = e.currentTarget
    const w = wave.current
    if (!onHold || !w || !ring.current) return
    const rect = tileEl.getBoundingClientRect()
    const k = tileEl.offsetWidth / rect.width // screen pixels → the tile's own (the stage is scaled)
    const x = (e.clientX - rect.left) * k
    const y = (e.clientY - rect.top) * k
    const width = tileEl.offsetWidth
    const height = tileEl.offsetHeight
    const far = Math.max(Math.hypot(x, y), Math.hypot(width - x, y), Math.hypot(x, height - y), Math.hypot(width - x, height - y))
    w.style.left = `${x - far}px`
    w.style.top = `${y - far}px`
    w.style.width = w.style.height = `${2 * far}px`
    try {
      w.getAnimations().forEach((a) => a.cancel())
      ring.current.getAnimations().forEach((a) => a.cancel())
      w.animate([{ transform: `scale(${12 / far})`, opacity: 1 }, { transform: 'scale(1)', opacity: 1 }], { duration: HOLD_MS, easing: 'cubic-bezier(.25,.6,.35,1)', fill: 'forwards' })
      ring.current.animate([{ opacity: 0 }, { opacity: 1 }], { duration: HOLD_MS, easing: 'ease-in', fill: 'forwards' })
    } catch {
      /* no Web Animations: the hold still works, without the wave */
    }
    hold.current = {
      fired: false,
      timer: setTimeout(() => {
        if (!hold.current) return
        hold.current.fired = true
        haptic(14)
        fadeOut(wave.current, 450)
        fadeOut(ring.current, 450)
        onHold()
      }, HOLD_MS),
    }
  }

  /** Let go early, or the finger slid: the wave fades where it is. True when the hold had already opened the settings. */
  function endHold(): boolean {
    const h = hold.current
    hold.current = null
    if (!h) return false
    clearTimeout(h.timer)
    if (!h.fired) {
      fadeOut(wave.current, 260)
      fadeOut(ring.current, 260)
    }
    return h.fired
  }

  const shown = useTween(state === 'on' ? level : 0, 70, 0.05)
  const percent = Math.min(100, Math.max(0, shown.value))
  const on = state === 'on'

  function down(e: PointerEvent<HTMLDivElement>) {
    if (state === 'offline') return
    e.currentTarget.setPointerCapture?.(e.pointerId)
    if (onHold) startHold(e)
    else ripple(e.clientX, e.clientY, scale)
    drag.current = { x0: e.clientX, rect: e.currentTarget.getBoundingClientRect(), moved: false, level }
  }

  function move(e: PointerEvent<HTMLDivElement>) {
    const d = drag.current
    if (!d || !dimmable || hold.current?.fired) return
    if (!d.moved && Math.abs(e.clientX - d.x0) < DRAG_THRESHOLD) return
    if (!d.moved) {
      endHold()
      setLifted(true)
    }
    d.moved = true
    d.level = levelAt(e.clientX, d.rect)
    // step -1 for "off" so crossing the edge always gives a haptic tick
    const step = d.level === 0 ? -1 : Math.round(d.level / 5)
    showValueTooltip(e.clientX, e.clientY, `${d.level} %`, step, scale, getComputedStyle(e.currentTarget).fontFamily)
    onLevelChange(d.level, 'preview')
  }

  function up() {
    const d = drag.current
    drag.current = null
    if (endHold()) return // the hold opened the settings: no toggle
    if (!d) return
    if (d.moved) {
      setLifted(false)
      hideValueTooltip()
      onLevelChange(d.level, 'commit')
    } else {
      onToggle()
    }
  }

  function cancel() {
    endHold()
    if (drag.current?.moved) up()
    drag.current = null
  }

  /** With a keyboard: Enter or Space switches the light, the arrows change its brightness by ten. */
  function key(e: KeyboardEvent<HTMLDivElement>) {
    if (state === 'offline') return
    const step = !dimmable ? 0 : e.key === 'ArrowRight' || e.key === 'ArrowUp' ? 10 : e.key === 'ArrowLeft' || e.key === 'ArrowDown' ? -10 : 0
    if (e.key === 'Enter' || e.key === ' ') onToggle()
    else if (step) onLevelChange(Math.max(0, Math.min(100, (on ? Math.round(level) : 0) + step)), 'commit')
    else return
    e.preventDefault()
  }

  return (
    <div
      {...(dimmable ? { role: 'slider', 'aria-valuenow': on ? Math.round(level) : 0, 'aria-valuemin': 0, 'aria-valuemax': 100 } : { role: 'switch', 'aria-checked': on })}
      aria-label={name}
      tabIndex={state === 'offline' ? -1 : 0}
      onKeyDown={key}
      className={[tile({ state, lifted, size }), !dimmable && styles.plain, onHold && holdTint === 'rainbow' && styles.rainbow].filter(Boolean).join(' ')}
      onPointerDown={down}
      onPointerMove={move}
      onPointerUp={up}
      onPointerCancel={cancel}
    >
      {dimmable && <div className={styles.fill} style={{ width: `${percent}%` }} />}
      {onHold && <div ref={wave} className={styles.wave} aria-hidden />}
      <div className={styles.content}>
        <div className={styles.top}>
          <div className={styles.iconCircle}>
            <Icon name={icon} size={26} filled={on} />
          </div>
          <div className={styles.switch}>
            <span className={styles.knob} />
          </div>
        </div>
        <div className={styles.bottom}>
          <div className={styles.text}>
            <div className={styles.name}>{name}</div>
            <div className={styles.status}>{status}</div>
          </div>
          {dimmable && (
            <span className={styles.percent} style={{ transform: bumpScale(shown.distance, 25, 0.16) }}>
              {on ? `${Math.round(percent)}%` : ''}
            </span>
          )}
        </div>
      </div>
      {onHold && <div ref={ring} className={styles.ring} aria-hidden />}
    </div>
  )
}
