import { useEffect, useRef, useState } from 'react'
import { HomeSwitch, type HomeSwitchProps } from '@paddock/ui'
import { canProbe, isVisit, switchUrl, VISIT_MS, type OtherHome } from '@paddock/core'
import { t } from '../i18n'
import { answers, connectOtherHome, homes, useOtherDot, useOtherHome } from '../stores/otherhome.store'
import { useUi } from '../stores/ui.store'

/** Leaves for the other home's Paddock, unless it does not answer. */
async function leaveFor(home: OtherHome): Promise<boolean> {
  if (!(await answers(home))) return false
  location.assign(switchUrl(home, isVisit(location.search)))
  return true
}

const DOT_LABELS = { alarm: 'homes.alarm', unreachable: 'homes.offline', event: 'homes.event' } as const

export function HomeSwitchWidget({ size }: { size: HomeSwitchProps['size'] }) {
  const found = homes()
  const [silent, setSilent] = useState(false)
  const timer = useRef<ReturnType<typeof setTimeout>>(undefined)
  const dot = useOtherDot()
  const signedIn = useOtherHome((s) => s.signedIn)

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

  /** Says for a moment that the other home does not answer. */
  async function attempt(go: (home: OtherHome) => Promise<boolean>) {
    clearTimeout(timer.current)
    setSilent(false)
    if (await go(found!.other)) return
    setSilent(true)
    timer.current = setTimeout(() => setSilent(false), 4000)
  }

  // the dot needs a sign-in of its own; an https page cannot make one at an http address
  const connect = !signedIn && canProbe(location.protocol, found.other.url)
  return (
    <HomeSwitch
      names={[found.name, found.other.name]}
      dot={dot}
      dotLabel={dot ? t(DOT_LABELS[dot], { name: found.other.name }) : ''}
      size={size}
      label={t('homes.switch')}
      note={silent ? t('homes.unreachable', { name: found.other.name }) : undefined}
      action={connect ? { label: t('homes.connect', { name: found.other.name }), onPress: () => attempt(connectOtherHome) } : undefined}
      onSelectOther={() => attempt(leaveFor)}
    />
  )
}
