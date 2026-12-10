import { useRef, useState, type CSSProperties, type KeyboardEvent, type PointerEvent } from 'react'
import { useEscape } from '../../hooks/useEscape'
import { Icon } from '../Icon/Icon'
import { CloseButton, Sheet } from '../Sheet/Sheet'
import styles from './LightPanel.module.css'

export interface LightWhite {
  kelvin: number
  label: string
  active: boolean
}

export interface LightColor {
  id: string
  label: string
  rgb: readonly number[]
  active: boolean
}

export interface LightPanelProps {
  name: string
  icon: string
  /** "On · 70 %", "Off"… already translated */
  status: string
  on: boolean
  /** 0–100 */
  level: number
  dimmable: boolean
  /** [r, g, b] the lamp shows, for the brightness bar; null: the accent */
  rgb: readonly number[] | null
  whites: LightWhite[]
  colors: LightColor[]
  whitesTitle: string
  colorsTitle: string
  /** Title of the strip of every hue */
  otherTitle: string
  /** "Turn on" / "Turn off" */
  toggleLabel: string
  closeLabel: string
  onToggle: () => void
  /** While dragging ('preview') and when the finger is lifted ('commit'); 0 = off */
  onLevel: (level: number, phase: 'preview' | 'commit') => void
  onWhite: (kelvin: number) => void
  onColor: (rgb: readonly number[]) => void
  /** A hue of the strip, 0–360°, when the finger is lifted */
  onHue: (hue: number) => void
  onClose: () => void
}

/** Rough look of a white of this temperature, for its swatch (not the colour the lamp will make). */
export function whiteSwatch(kelvin: number): string {
  if (kelvin < 2500) return '#ffb45a'
  if (kelvin < 3200) return '#ffd08a'
  if (kelvin < 5000) return '#fff1dc'
  return '#dde8ff'
}

const css = (rgb: readonly number[]) => `rgb(${rgb[0]}, ${rgb[1]}, ${rgb[2]})`

/** A bar to drag with a finger, 1–100 (0 past the left edge). Keyboard: arrows by ten. */
function Bar({ value, tint, label, onChange }: { value: number; tint: string; label: string; onChange: (v: number, phase: 'preview' | 'commit') => void }) {
  const [drag, setDrag] = useState<number | null>(null)
  const rect = useRef<DOMRect | null>(null)
  const at = (x: number) => {
    const r = rect.current!
    const ratio = (x - r.left) / r.width
    return ratio <= 0.01 ? 0 : Math.max(1, Math.min(100, Math.round(ratio * 100)))
  }
  const down = (e: PointerEvent<HTMLDivElement>) => {
    e.currentTarget.setPointerCapture?.(e.pointerId)
    rect.current = e.currentTarget.getBoundingClientRect()
    const v = at(e.clientX)
    setDrag(v)
    onChange(v, 'preview')
  }
  const move = (e: PointerEvent<HTMLDivElement>) => {
    if (drag === null) return
    const v = at(e.clientX)
    setDrag(v)
    onChange(v, 'preview')
  }
  const up = () => {
    if (drag !== null) onChange(drag, 'commit')
    setDrag(null)
  }
  const key = (e: KeyboardEvent<HTMLDivElement>) => {
    const step = e.key === 'ArrowRight' || e.key === 'ArrowUp' ? 10 : e.key === 'ArrowLeft' || e.key === 'ArrowDown' ? -10 : 0
    if (!step) return
    e.preventDefault()
    onChange(Math.max(0, Math.min(100, value + step)), 'commit')
  }
  const shown = drag ?? value
  return (
    <div
      role="slider"
      aria-label={label}
      aria-valuenow={shown}
      aria-valuemin={0}
      aria-valuemax={100}
      tabIndex={0}
      className={styles.bar}
      style={{ '--tint': tint } as CSSProperties}
      onPointerDown={down}
      onPointerMove={move}
      onPointerUp={up}
      onPointerCancel={up}
      onKeyDown={key}
    >
      <div className={styles.barFill} style={{ width: `max(64px, ${shown}%)`, opacity: shown > 0 ? 1 : 0 }} />
      <span className={styles.barIcon}>
        <Icon name={shown > 0 ? 'light_mode' : 'brightness_low'} size={26} filled />
      </span>
      <span className={styles.barValue}>{shown > 0 ? `${shown} %` : ''}</span>
    </div>
  )
}

/** Every hue on one strip: slide, lift to choose. */
function HueStrip({ label, onHue }: { label: string; onHue: (hue: number) => void }) {
  const [hue, setHue] = useState<number | null>(null)
  const rect = useRef<DOMRect | null>(null)
  const at = (x: number) => Math.round(Math.max(0, Math.min(1, (x - rect.current!.left) / rect.current!.width)) * 360)
  return (
    <div
      role="slider"
      aria-label={label}
      aria-valuemin={0}
      aria-valuemax={360}
      aria-valuenow={hue ?? 0}
      tabIndex={0}
      className={styles.hues}
      onPointerDown={(e) => {
        e.currentTarget.setPointerCapture?.(e.pointerId)
        rect.current = e.currentTarget.getBoundingClientRect()
        setHue(at(e.clientX))
      }}
      onPointerMove={(e) => {
        if (hue !== null) setHue(at(e.clientX))
      }}
      onPointerUp={() => {
        if (hue !== null) onHue(hue)
        setHue(null)
      }}
      onPointerCancel={() => setHue(null)}
      onKeyDown={(e) => {
        const step = e.key === 'ArrowRight' ? 20 : e.key === 'ArrowLeft' ? -20 : 0
        if (!step) return
        e.preventDefault()
        const next = ((((hue ?? 0) + step) % 360) + 360) % 360
        setHue(next)
        onHue(next)
      }}
    >
      {hue !== null && <span className={styles.hueKnob} style={{ left: `${(hue / 360) * 100}%`, background: `hsl(${hue} 100% 50%)` }} />}
    </div>
  )
}

/** A lamp in full: brightness, on and off, its whites and its colours. Opened by holding its tile. */
export function LightPanel(p: LightPanelProps) {
  useEscape(p.onClose)
  const tint = p.rgb ? css(p.rgb) : 'var(--pd-accent)'
  return (
    <Sheet onClose={p.onClose} frame={{ inset: 'auto', top: 80, left: 'calc(50% - 320px)', width: 640 }} className={styles.panel}>
      <header className={styles.header}>
        <span className={styles.iconCircle} style={{ '--tint': tint } as CSSProperties} data-on={p.on || undefined}>
          <Icon name={p.icon} size={26} filled={p.on} />
        </span>
        <div className={styles.heading}>
          <h2>{p.name}</h2>
          <span className={styles.status}>{p.status}</span>
        </div>
        <CloseButton label={p.closeLabel} onPress={p.onClose} />
      </header>

      <div className={styles.row}>
        {p.dimmable && <Bar value={p.on ? p.level : 0} tint={tint} label={p.name} onChange={p.onLevel} />}
        <button className={p.on ? `${styles.power} ${styles.lit}` : styles.power} aria-pressed={p.on} aria-label={p.toggleLabel} onClick={p.onToggle}>
          <Icon name="power_settings_new" size={26} />
          {!p.dimmable && p.toggleLabel}
        </button>
      </div>

      {p.whites.length > 0 && (
        <section className={styles.section}>
          <span className={styles.title}>{p.whitesTitle}</span>
          <div className={styles.whites}>
            {p.whites.map((w) => (
              <button key={w.kelvin} className={styles.white} aria-pressed={w.active} onClick={() => p.onWhite(w.kelvin)}>
                <span className={styles.swatch} style={{ background: whiteSwatch(w.kelvin) }} />
                {w.label}
              </button>
            ))}
          </div>
        </section>
      )}

      {p.colors.length > 0 && (
        <section className={styles.section}>
          <span className={styles.title}>{p.colorsTitle}</span>
          <div className={styles.colors}>
            {p.colors.map((c) => (
              <button key={c.id} className={styles.color} aria-pressed={c.active} onClick={() => p.onColor(c.rgb)}>
                <span className={styles.dot} style={{ background: css(c.rgb) }} />
                <span className={styles.colorName}>{c.label}</span>
              </button>
            ))}
          </div>
          <span className={styles.title}>{p.otherTitle}</span>
          <HueStrip label={p.otherTitle} onHue={p.onHue} />
        </section>
      )}
    </Sheet>
  )
}
