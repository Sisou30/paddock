import { useEffect, useRef, useState } from 'react'
import { HomeSwitch, type HomeSwitchProps } from '@paddock/ui'
import { canProbe, isVisit, otherHome, switchUrl, VISIT_MS, type OtherHome } from '@paddock/core'
import { config } from '../config'
import { isDesktop } from '../desktop'
import { t } from '../i18n'
import { useUi } from '../stores/ui.store'

/** This home's name and the other home, or null: one home only, or the desktop app (which cannot leave its own page). */
export function homes(): { name: string; other: OtherHome } | null {
  const other = isDesktop ? null : otherHome(config.multiHome)
  return other && config.multiHome ? { name: config.multiHome.name, other } : null
}

/** Leaves for the other home's Paddock, unless it does not answer: a wall tablet must not end on an error page. */
async function leaveFor(home: OtherHome): Promise<boolean> {
  if (canProbe(location.protocol, home.url)) {
    try {
      await fetch(`${home.url}/manifest.json`, { mode: 'no-cors', signal: AbortSignal.timeout(4000) })
    } catch {
      return false
    }
  }
  location.assign(switchUrl(home, isVisit(location.search)))
  return true
}

export function HomeSwitchWidget({ size }: { size: HomeSwitchProps['size'] }) {
  const found = homes()
  const [silent, setSilent] = useState(false)
  const timer = useRef<ReturnType<typeof setTimeout>>(undefined)

  // a wall tablet left on the other home comes back: nobody switches off the heating there believing to be at home
  useEffect(() => {
    if (!found || size !== 'sidebar' || !isVisit(location.search)) return
    const check = setInterval(() => {
      if (Date.now() - useUi.getState().lastTouch > VISIT_MS) leaveFor(found.other)
    }, 15000)
    return () => clearInterval(check)
  }, [found?.other.url, size])
  useEffect(() => () => clearTimeout(timer.current), [])

  if (!found) return null
  return (
    <HomeSwitch
      names={[found.name, found.other.name]}
      dot={null}
      dotLabel=""
      size={size}
      label={t('homes.switch')}
      note={silent ? t('homes.unreachable', { name: found.other.name }) : undefined}
      onSelectOther={async () => {
        clearTimeout(timer.current)
        setSilent(false)
        if (await leaveFor(found.other)) return
        setSilent(true)
        timer.current = setTimeout(() => setSilent(false), 4000)
      }}
    />
  )
}
