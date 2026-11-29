import { useEffect, useRef } from 'react'

/** What is open, in the order it was opened: Escape closes the last one only. */
const open: Array<() => void> = []

function onKey(event: KeyboardEvent) {
  if (event.key !== 'Escape' || !open.length) return
  event.preventDefault()
  open[open.length - 1]()
}

/** Closes a window with the Escape key (desktop app, browser). On a wall tablet nothing changes. */
export function useEscape(close: () => void) {
  // the window keeps its place in the order however often it renders with a new `close`
  const latest = useRef(close)
  useEffect(() => {
    latest.current = close
  })
  useEffect(() => {
    const entry = () => latest.current()
    if (!open.length) window.addEventListener('keydown', onKey)
    open.push(entry)
    return () => {
      open.splice(open.indexOf(entry), 1)
      if (!open.length) window.removeEventListener('keydown', onKey)
    }
  }, [])
}
