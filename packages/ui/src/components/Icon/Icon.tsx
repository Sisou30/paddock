import { useId, type CSSProperties } from 'react'
import { GLYPHS } from './glyphs'
import styles from './Icon.module.css'

export interface IconProps {
  /** Material Symbols name, e.g. 'lightbulb', or one of Paddock's own pictograms (see glyphs.tsx). */
  name: string
  size?: number
  filled?: boolean
  color?: string
  className?: string
  style?: CSSProperties
}

export function Icon({ name, size = 24, filled = false, color, className, style }: IconProps) {
  const id = useId()
  const own = GLYPHS[name]
  if (own) {
    return (
      <svg aria-hidden viewBox="0 0 24 24" width={size} height={size} fill="currentColor" className={className ? `${styles.own} ${className}` : styles.own} style={{ color, ...style }}>
        {own(filled, id)}
      </svg>
    )
  }
  return (
    <span
      aria-hidden
      className={className ? `${styles.icon} ${className}` : styles.icon}
      style={{ fontSize: size, color, fontVariationSettings: filled ? "'FILL' 1" : "'FILL' 0", ...style }}
    >
      {name}
    </span>
  )
}
