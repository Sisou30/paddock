import type { ReactNode } from 'react'

/**
 * Paddock's own pictograms, for what Material Symbols has no shape for. Drawn on the same 24-unit grid,
 * with the same weight, so they sit beside the others. Each one comes outlined and filled, like the font.
 *
 * round_speaker       a small round speaker: the two drivers of Material's `speaker`, in a ball
 * round_speaker_pair  two of them, for a stereo pair
 */

/** A circle as a closed path: several of them in one path, with fill-rule evenodd, cut holes into the first. */
const disc = (cx: number, cy: number, r: number) => `M${cx - r} ${cy}a${r} ${r} 0 1 0 ${2 * r} 0a${r} ${r} 0 1 0 ${-2 * r} 0Z`
const n = (value: number) => Math.round(value * 100) / 100

/** Filled ball: the tweeter and the woofer are cut out of it, the woofer keeps its cone. */
function ballFilled(cx: number, cy: number, r: number) {
  const k = r / 9
  return disc(cx, cy, r) + disc(cx, n(cy - 5.1 * k), n(1.3 * k)) + disc(cx, n(cy + 1.5 * k), n(3.5 * k)) + disc(cx, n(cy + 1.5 * k), n(1.45 * k))
}

function ballOutlined(cx: number, cy: number, r: number) {
  const k = r / 8
  return (
    <>
      <circle cx={cx} cy={cy} r={r} fill="none" stroke="currentColor" strokeWidth={2} />
      <circle cx={cx} cy={n(cy - 4.1 * k)} r={n(1.15 * k)} />
      <circle cx={cx} cy={n(cy + 1.6 * k)} r={n(2.6 * k)} fill="none" stroke="currentColor" strokeWidth={n(1.9 * Math.max(k, 0.85))} />
    </>
  )
}

const FRONT = { x: 14.9, y: 14.9 }
const BACK = { x: 8.1, y: 8.1 }

export const GLYPHS: Record<string, (filled: boolean, id: string) => ReactNode> = {
  round_speaker: (filled) => (filled ? <path fillRule="evenodd" d={ballFilled(12, 12, 9)} /> : ballOutlined(12, 12, 8)),
  round_speaker_pair: (filled, id) => (
    <>
      {/* the speaker behind stops short of the one in front */}
      <mask id={id} maskUnits="userSpaceOnUse" x={0} y={0} width={24} height={24}>
        <rect width={24} height={24} fill="#fff" />
        <circle cx={FRONT.x} cy={FRONT.y} r={8.7} fill="#000" />
      </mask>
      <g mask={`url(#${id})`}>{filled ? <path fillRule="evenodd" d={ballFilled(BACK.x, BACK.y, 6.1)} /> : ballOutlined(BACK.x, BACK.y, 5.1)}</g>
      {filled ? <path fillRule="evenodd" d={ballFilled(FRONT.x, FRONT.y, 7.1)} /> : ballOutlined(FRONT.x, FRONT.y, 6.1)}
    </>
  ),
}
