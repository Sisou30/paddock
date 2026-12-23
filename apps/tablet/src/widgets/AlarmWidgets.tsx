import { useEffect, useState } from 'react'
import { AlarmCard, ChipChoice, CloseButton, Icon, Keypad, Sheet, type AlarmCardProps } from '@paddock/ui'
import {
  ALARM_DURATIONS,
  alarmAsksForCode,
  countdown,
  ENTRY_DELAYS,
  EXIT_DELAYS,
  isAlarmCode,
  lockedFor,
  mayArm,
  openForAlarm,
  secondsLeft,
  whereabouts,
  withAlarmNotifier,
  withAlarmSensor,
  type Alarm,
  type AlarmLogLine,
  type AlarmSettings,
  type Whereabouts,
} from '@paddock/core'
import { config } from '../config'
import { formatShortDate, formatTime, t } from '../i18n'
import { useHass } from '../stores/hass.store'
import { armAlarm, askToArm, closeArmQuestion, closeAlarmSettings, closeDisarm, disarmAlarm, dismissAlert, openAlarmSettings, openDisarm, saveAlarm, setAlarmCode, testAlarmNotify, useAlarm } from '../stores/alarm.store'
import { automationSensorList, sensorName } from './automationTexts'
import { openNotices } from '../stores/notices.store'
import styles from './AlarmWidgets.module.css'

/** The clock, twice a second while a delay is counted down. */
function useNow(running: boolean): number {
  const [now, setNow] = useState(Date.now)
  useEffect(() => {
    if (!running) return
    setNow(Date.now())
    const timer = setInterval(() => setNow(Date.now()), 500)
    return () => clearInterval(timer)
  }, [running])
  return now
}

const ICONS: Record<Alarm['state']['state'], string> = {
  disarmed: 'shield',
  arming: 'shield_lock',
  armed: 'shield_lock',
  pending: 'sensors',
  triggered: 'notification_important',
}
const TONES: Record<Alarm['state']['state'], AlarmCardProps['tone']> = {
  disarmed: 'off',
  arming: 'arming',
  armed: 'armed',
  pending: 'alert',
  triggered: 'alert',
}

/** "22:04" today, "30 Nov 22:04" another day. */
function logTime(at: string): string {
  const when = new Date(at)
  return when.toDateString() === new Date().toDateString() ? formatTime(when) : `${formatShortDate(when)} ${formatTime(when)}`
}

const delayText = (seconds: number) => (seconds === 0 ? t('alarm.edit.none') : seconds < 60 ? t('alarm.edit.seconds', { n: seconds }) : t('alarm.edit.minutes', { n: seconds / 60 }))

/** What Home Assistant refused, in words. */
function refusal(reason: string, alarm: Alarm | null, now: number): string {
  if (reason === 'code') return t('alarm.code.wrong')
  if (reason === 'locked')
    return t('alarm.code.locked', {
      n: Math.max(1, alarm ? lockedFor(alarm, now) : 60),
    })
  if (reason === 'sensors') return t('alarm.problem.sensors')
  if (reason === 'armed') return t('alarm.edit.armedHint')
  return t('alarm.problem.refused', { reason })
}

/** The alarm in the Automations tab: its state, the button that arms or disarms it, its settings. */
export function AlarmSection({ className, headerClass, titleClass, buttonClass }: { className: string; headerClass: string; titleClass: string; buttonClass: string }) {
  const alarm = useAlarm((s) => s.alarm)
  const status = useAlarm((s) => s.status)
  const refused = useAlarm((s) => s.refused)
  const now = useNow(!!alarm?.state.until)
  if (status === 'loading') return null
  const sensors = automationSensorList()

  let card: AlarmCardProps = {
    tone: 'off',
    icon: 'shield',
    status: t('alarm.unavailable'),
    detail: t('alarm.unsupported'),
  }
  if (alarm) {
    const { state, settings } = alarm
    const left = secondsLeft(state, now)
    const time = left === null ? '' : countdown(left)
    const chosen = settings.sensors.filter((entity) => sensors.some((s) => s.entity === entity)).length
    const disarm = () => (alarm.has_code ? openDisarm() : disarmAlarm())
    const arm = () => {
      const open = openForAlarm(settings.sensors, useHass.getState().entities)
      if (open.length) askToArm(open.map((entity) => sensorName(entity, sensors)))
      else armAlarm()
    }
    const problem = refused ? refusal(refused, alarm, Date.now()) : ''
    const idle = !sensors.length
      ? t('alarm.noSensorsInHome')
      : problem || [chosen ? t('alarm.detail.sensors', { n: chosen }) : t('alarm.detail.noSensors'), settings.silent ? t('alarm.detail.silent') : ''].filter(Boolean).join(' · ')
    card = {
      tone: TONES[state.state],
      icon: ICONS[state.state],
      status: t(`alarm.state.${state.state}`, { time }),
      detail:
        state.state === 'disarmed'
          ? idle
          : state.state === 'arming'
            ? t('alarm.detail.leave')
            : state.state === 'armed'
              ? t('alarm.detail.since', {
                  time: formatTime(new Date(state.since)),
                })
              : [state.sensor ? sensorName(state.sensor, sensors) : '', state.state === 'pending' ? t('alarm.detail.before', { time }) : t('alarm.alert.rearm', { time })].filter(Boolean).join(' · '),
      action:
        state.state === 'disarmed'
          ? sensors.length
            ? { label: t('alarm.arm'), onPress: arm }
            : undefined
          : {
              label: t(state.state === 'arming' ? 'alarm.cancel' : 'alarm.disarm'),
              onPress: disarm,
            },
    }
  }

  return (
    <section className={className}>
      <header className={headerClass}>
        <span className={titleClass}>{t('alarm.title')}</span>
        <span className={styles.headerButtons}>
          {/* the home's other notifications (doorbell, gate…): next to the alarm's, same phones */}
          <button className={buttonClass} onClick={openNotices}>
            <Icon name="notifications" size={22} />
            {t('notices.button')}
          </button>
          {alarm && (
            <button className={buttonClass} onClick={openAlarmSettings}>
              <Icon name="tune" size={22} />
              {t('alarm.settings')}
            </button>
          )}
        </span>
      </header>
      <AlarmCard {...card} />
    </section>
  )
}

// ---------- the keypad to disarm ----------

/** Types the code and disarms. Shows why a code was refused. */
function DisarmKeypad({ alarm }: { alarm: Alarm }) {
  const [attempt, setAttempt] = useState(0)
  const [refused, setRefused] = useState('')
  const [busy, setBusy] = useState(false)
  const now = useNow(!!alarm.locked_until)
  const locked = lockedFor(alarm, now)
  return (
    <Keypad
      key={attempt}
      message={locked ? t('alarm.code.locked', { n: locked }) : refused || t('alarm.code.title')}
      error={!!refused || locked > 0}
      disabled={busy || locked > 0}
      submitLabel={t('alarm.code.ok')}
      eraseLabel={t('alarm.code.erase')}
      onType={() => setRefused('')}
      onSubmit={async (code) => {
        setBusy(true)
        const reason = await disarmAlarm(code)
        setBusy(false)
        if (!reason) return
        setRefused(refusal(reason, alarm, Date.now()))
        setAttempt((n) => n + 1)
      }}
    />
  )
}

function DisarmButton() {
  return (
    <button className={styles.bigButton} onClick={() => disarmAlarm()}>
      <Icon name="lock_open" size={26} />
      {t('alarm.disarm')}
    </button>
  )
}

// ---------- the settings ----------

const LOG_ICONS: Record<AlarmLogLine['what'], string> = {
  arming: 'timer',
  armed: 'shield_lock',
  disarmed: 'shield',
  pending: 'sensors',
  triggered: 'notification_important',
  ended: 'restart_alt',
  wrong_code: 'dialpad',
  auto: 'logout',
  auto_blocked: 'person_search',
  auto_disarm: 'login',
}

/** "Maison · 100 m": a zone of Home Assistant as chosen in the settings. */
const zoneLabel = (zone: { attributes: Record<string, unknown> }, id: string) =>
  `${String(zone.attributes.friendly_name ?? id)} · ${typeof zone.attributes.radius === 'number' ? Math.round(zone.attributes.radius) : '?'} m`

/** Where the people of paddock.yaml are now, with respect to the zone chosen, and whether it could arm by itself. */
function ZonePeople({ zone, ignoreUntracked }: { zone: string; ignoreUntracked: boolean }) {
  const entities = useHass((s) => s.entities)
  const places: Whereabouts[] = config.people.map((p) => whereabouts(entities[p.entity], zone, entities))
  const group = (where: Whereabouts) => config.people.filter((_, i) => places[i] === where).map((p) => p.name)
  // once everyone placed has left: what would happen then (someone inside now does not change that)
  const why = mayArm(places.filter((where) => where !== 'inside').concat(places.includes('inside') ? ['outside'] : []), ignoreUntracked)
  const waiting = places.includes('inside') && why === null
  const lines = (['inside', 'outside', 'unknown'] as const)
    .map((where) => ({ where, names: group(where) }))
    .filter((line) => line.names.length)
  return (
    <div className={styles.people}>
      {lines.map(({ where, names }) => (
        <span key={where} className={styles.peopleLine}>
          <Icon name={where === 'inside' ? 'home_pin' : where === 'outside' ? 'directions_walk' : 'location_off'} size={18} />
          {t(`alarm.zone.${where}`, { names: names.join(', ') })}
        </span>
      ))}
      <span className={why === 'unknown' || why === 'nobody' ? `${styles.peopleNote} ${styles.peopleWarn}` : styles.peopleNote}>
        {t(waiting ? 'alarm.zone.waits' : why === null ? 'alarm.zone.wouldArm' : why === 'unknown' ? 'alarm.zone.blocked' : 'alarm.zone.nobody')}
      </span>
    </div>
  )
}

/** A new code typed twice; the one in place first. */
function CodeSteps({ hasCode, remove, onDone }: { hasCode: boolean; remove: boolean; onDone: () => void }) {
  const [step, setStep] = useState<'current' | 'new' | 'again'>(hasCode ? 'current' : 'new')
  const [current, setCurrent] = useState<string | undefined>()
  const [first, setFirst] = useState('')
  const [refused, setRefused] = useState('')
  const [attempt, setAttempt] = useState(0)
  const alarm = useAlarm((s) => s.alarm)
  const again = (message: string, back: typeof step) => {
    setRefused(message)
    setStep(back)
    setAttempt((n) => n + 1)
  }
  const send = async (code: string, with_: string | undefined) => {
    const reason = await setAlarmCode(code, with_)
    if (!reason) return onDone()
    again(refusal(reason, alarm, Date.now()), hasCode ? 'current' : 'new')
  }
  return (
    <Keypad
      key={`${step}-${attempt}`}
      message={refused || t(`alarm.code.${step}`)}
      error={!!refused}
      submitLabel={t('alarm.code.ok')}
      eraseLabel={t('alarm.code.erase')}
      onType={() => setRefused('')}
      onSubmit={(code) => {
        if (step === 'current') {
          if (remove) return send('', code)
          setCurrent(code)
          return setStep('new')
        }
        if (step === 'new') {
          if (!isAlarmCode(code)) return again(t('alarm.code.new'), 'new')
          setFirst(code)
          return setStep('again')
        }
        if (code !== first) return again(t('alarm.code.mismatch'), 'new')
        return send(code, current)
      }}
    />
  )
}

function AlarmSettingsSheet({ alarm }: { alarm: Alarm }) {
  const [draft, setDraft] = useState<AlarmSettings>(alarm.settings)
  const [error, setError] = useState('')
  const [code, setCode] = useState<'set' | 'remove' | null>(null)
  const sensors = automationSensorList()
  const armed = alarm.state.state !== 'disarmed'
  const change = (next: AlarmSettings) => {
    setError('')
    setDraft(next)
  }
  // a sensor chosen earlier and since taken out of paddock.yaml is shown as such, and left out when saving
  const gone = draft.sensors.filter((entity) => !sensors.some((s) => s.entity === entity))
  const chips = [
    ...sensors.map((s) => ({ id: s.entity, label: s.name })),
    ...gone.map((entity) => ({
      id: entity,
      label: t('automations.unknownSensor'),
    })),
  ]
  const history = [...alarm.log].reverse().slice(0, 12)
  // the phones of the Home Assistant app; one chosen earlier and gone since stays shown, to be taken off
  const [tested, setTested] = useState(false)
  const phones = [
    ...(alarm.notifiers ?? []).map((n) => ({ id: n.service, label: n.name })),
    ...(draft.notify ?? []).filter((s) => !(alarm.notifiers ?? []).some((n) => n.service === s)).map((s) => ({ id: s, label: t('alarm.edit.notifyGone') })),
  ]
  async function test() {
    const refused = await testAlarmNotify(draft.notify ?? [])
    if (refused) return setError(refusal(refused, alarm, Date.now()))
    setTested(true)
    setTimeout(() => setTested(false), 2500)
  }
  // the zones drawn on Home Assistant's map; the one chosen stays offered even if it was deleted since
  const entities = useHass((s) => s.entities)
  const zones = Object.values(entities)
    .filter((e) => e.entity_id.startsWith('zone.') && typeof e.attributes.latitude === 'number')
    .map((z) => ({ id: z.entity_id, label: zoneLabel(z, z.entity_id) }))
  if (!zones.some((z) => z.id === draft.zone)) zones.push({ id: draft.zone, label: t('alarm.zone.gone') })

  async function save() {
    const refused = await saveAlarm({
      ...draft,
      sensors: draft.sensors.filter((entity) => !gone.includes(entity)),
    })
    if (!refused) return closeAlarmSettings()
    setError(refusal(refused, alarm, Date.now()))
  }

  return (
    <Sheet onClose={closeAlarmSettings} className={styles.sheet}>
      <header className={styles.header}>
        <h2>{t('alarm.edit.title')}</h2>
        <CloseButton label={t('common.close')} onPress={closeAlarmSettings} />
      </header>

      {code ? (
        <div className={styles.codeStep}>
          <CodeSteps hasCode={alarm.has_code} remove={code === 'remove'} onDone={() => setCode(null)} />
          <button className={styles.link} onClick={() => setCode(null)}>
            {t('alarm.cancel')}
          </button>
        </div>
      ) : (
        <div className={styles.body}>
          <section className={styles.column}>
            <span className={styles.label}>{t('alarm.edit.sensors')}</span>
            {chips.length ? (
              <ChipChoice options={chips} selected={draft.sensors} onPress={(entity) => change(withAlarmSensor(draft, entity))} />
            ) : (
              <p className={styles.hint}>{t('alarm.noSensorsInHome')}</p>
            )}

            <span className={styles.label}>{t('alarm.edit.exit')}</span>
            <ChipChoice
              options={EXIT_DELAYS.map((s) => ({
                id: String(s),
                label: delayText(s),
              }))}
              selected={[String(draft.exit)]}
              onPress={(id) => change({ ...draft, exit: Number(id) })}
            />
            <p className={styles.hint}>{t('alarm.edit.exitHint')}</p>

            <span className={styles.label}>{t('alarm.edit.entry')}</span>
            <ChipChoice
              options={ENTRY_DELAYS.map((s) => ({
                id: String(s),
                label: delayText(s),
              }))}
              selected={[String(draft.entry)]}
              onPress={(id) => change({ ...draft, entry: Number(id) })}
            />
            <p className={styles.hint}>{t('alarm.edit.entryHint')}</p>

            <span className={styles.label}>{t('alarm.edit.duration')}</span>
            <ChipChoice
              options={ALARM_DURATIONS.map((m) => ({
                id: String(m),
                label: t('alarm.edit.minutes', { n: m }),
              }))}
              selected={[String(draft.duration)]}
              onPress={(id) => change({ ...draft, duration: Number(id) })}
            />
            <p className={styles.hint}>{t('alarm.edit.durationHint')}</p>

            {config.people.length > 0 && (
              <>
                <span className={styles.label}>{t('alarm.edit.arming')}</span>
                <ChipChoice options={[{ id: 'auto', label: t('alarm.edit.autoArm') }]} selected={draft.auto_arm ? ['auto'] : []} onPress={() => change({ ...draft, auto_arm: !draft.auto_arm, auto_disarm: draft.auto_arm ? false : draft.auto_disarm })} />
                {draft.auto_arm && (
                  <>
                    <span className={styles.label}>{t('alarm.edit.zone')}</span>
                    <ChipChoice options={zones} selected={[draft.zone]} onPress={(zone) => change({ ...draft, zone })} />
                    <p className={styles.hint}>{t('alarm.edit.zoneHint')}</p>
                    <ChipChoice
                      options={[{ id: 'ignore', label: t('alarm.edit.ignoreUntracked') }]}
                      selected={draft.ignore_untracked ? ['ignore'] : []}
                      onPress={() => change({ ...draft, ignore_untracked: !draft.ignore_untracked })}
                    />
                    <ZonePeople zone={draft.zone} ignoreUntracked={draft.ignore_untracked} />
                    <span className={styles.label}>{t('alarm.edit.disarming')}</span>
                    <ChipChoice options={[{ id: 'auto', label: t('alarm.edit.autoDisarm') }]} selected={draft.auto_disarm ? ['auto'] : []} onPress={() => change({ ...draft, auto_disarm: !draft.auto_disarm })} />
                    <p className={styles.hint}>{t('alarm.edit.autoDisarmHint')}</p>
                  </>
                )}
              </>
            )}

            {alarm.notifiers && (
              <>
                <span className={styles.label}>{t('alarm.edit.notify')}</span>
                {phones.length ? (
                  <ChipChoice options={phones} selected={draft.notify ?? []} onPress={(service) => change(withAlarmNotifier(draft, service))} />
                ) : (
                  <p className={styles.hint}>{t('alarm.edit.notifyNone')}</p>
                )}
                <p className={styles.hint}>{t('alarm.edit.notifyHint')}</p>
                {(draft.notify?.length ?? 0) > 0 && (
                  <div className={styles.codeRow}>
                    <button className={styles.pill} onClick={test}>
                      {t(tested ? 'alarm.edit.notifySent' : 'alarm.edit.notifyTest')}
                    </button>
                  </div>
                )}
              </>
            )}
          </section>

          <section className={styles.column}>
            <span className={styles.label}>{t('alarm.edit.code')}</span>
            <div className={styles.codeRow}>
              <span className={styles.codeState}>
                <Icon name={alarm.has_code ? 'lock' : 'lock_open'} size={22} filled={alarm.has_code} />
                {t(alarm.has_code ? 'alarm.edit.codeSet' : 'alarm.edit.codeNone')}
              </span>
              <button className={styles.pill} onClick={() => setCode('set')}>
                {t(alarm.has_code ? 'alarm.edit.changeCode' : 'alarm.edit.setCode')}
              </button>
              {alarm.has_code && (
                <button className={styles.pill} onClick={() => setCode('remove')}>
                  {t('alarm.edit.removeCode')}
                </button>
              )}
            </div>

            <p className={styles.trial}>
              <Icon name="volume_off" size={20} />
              {t('alarm.edit.trial')}
            </p>

            <span className={styles.label}>{t('alarm.edit.history')}</span>
            {history.length ? (
              <ul className={styles.history}>
                {history.map((line, i) => (
                  <li key={`${line.at}-${i}`}>
                    <Icon name={LOG_ICONS[line.what] ?? 'circle'} size={18} />
                    <span className={styles.when}>{logTime(line.at)}</span>
                    <span className={styles.what}>
                      {t(`alarm.log.${line.what}`)}
                      {line.sensor ? ` · ${sensorName(line.sensor, sensors)}` : ''}
                    </span>
                  </li>
                ))}
              </ul>
            ) : (
              <p className={styles.hint}>{t('alarm.edit.noHistory')}</p>
            )}
          </section>
        </div>
      )}

      {!code && (
        <footer className={styles.footer}>
          <span className={styles.error}>{error || (armed ? t('alarm.edit.armedHint') : '')}</span>
          <button className={styles.save} disabled={armed} onClick={save}>
            {t('alarm.save')}
          </button>
        </footer>
      )}
    </Sheet>
  )
}

// ---------- over any page ----------

/** The entry delay and the alarm itself: who detected what, the time left, and the way to disarm. */
function AlarmAlert({ alarm }: { alarm: Alarm }) {
  const now = useNow(true)
  const sensors = automationSensorList()
  const left = secondsLeft(alarm.state, now) ?? 0
  const pending = alarm.state.state === 'pending'
  return (
    <Sheet onClose={dismissAlert} className={pending ? styles.alert : `${styles.alert} ${styles.alertOn}`}>
      <div className={styles.alertInfo}>
        <span className={styles.alertIcon}>
          <Icon name={pending ? 'sensors' : 'notification_important'} size={40} filled />
        </span>
        <h2>{t(pending ? 'alarm.alert.pending' : 'alarm.alert.triggered')}</h2>
        {alarm.state.sensor && <span className={styles.alertSensor}>{sensorName(alarm.state.sensor, sensors)}</span>}
        <span className={styles.alertTime}>{countdown(left)}</span>
        <span className={styles.alertCaption}>{t(pending ? 'alarm.alert.before' : 'alarm.alert.rearmCaption')}</span>
        {alarm.settings.silent && <span className={styles.alertNote}>{t('alarm.alert.silent')}</span>}
      </div>
      <div className={styles.alertPad}>
        {alarm.has_code ? <DisarmKeypad alarm={alarm} /> : <DisarmButton />}
        <button className={styles.link} onClick={dismissAlert}>
          {t('alarm.alert.hide')}
        </button>
      </div>
    </Sheet>
  )
}

/** The alarm's windows, over any page: the alert that asks for the code, the keypad, the settings. */
export function AlarmOverlays() {
  const alarm = useAlarm((s) => s.alarm)
  const editing = useAlarm((s) => s.editing)
  const disarming = useAlarm((s) => s.disarming)
  const dismissed = useAlarm((s) => s.dismissed)
  const leftOpen = useAlarm((s) => s.leftOpen)
  if (!alarm) return null
  if (alarmAsksForCode(alarm.state) && dismissed !== alarm.state.since) return <AlarmAlert alarm={alarm} />
  if (disarming && alarm.state.state !== 'disarmed') {
    return (
      <Sheet onClose={closeDisarm} light className={styles.pad}>
        <header className={styles.header}>
          <h2>{t('alarm.disarm')}</h2>
          <CloseButton label={t('common.close')} onPress={closeDisarm} />
        </header>
        <DisarmKeypad alarm={alarm} />
      </Sheet>
    )
  }
  if (leftOpen.length && alarm.state.state === 'disarmed') {
    return (
      <Sheet onClose={closeArmQuestion} light className={styles.pad}>
        <header className={styles.header}>
          <h2>{t('alarm.open.title')}</h2>
          <CloseButton label={t('common.close')} onPress={closeArmQuestion} />
        </header>
        <p className={styles.openNames}>{leftOpen.join(', ')}</p>
        <p className={styles.hint}>{t('alarm.open.hint')}</p>
        <button className={styles.bigButton} onClick={() => armAlarm()}>
          <Icon name="shield_lock" size={26} />
          {t('alarm.open.arm')}
        </button>
        <button className={styles.link} onClick={closeArmQuestion}>
          {t('alarm.cancel')}
        </button>
      </Sheet>
    )
  }
  return editing ? <AlarmSettingsSheet alarm={alarm} /> : null
}
