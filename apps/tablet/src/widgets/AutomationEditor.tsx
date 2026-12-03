import { useEffect, useRef, useState } from 'react'
import { ChipChoice, CloseButton, Icon, Segmented, Sheet, useStage } from '@paddock/ui'
import {
  actionFor,
  activeDays,
  automationProblems,
  availablePresets,
  conditionKinds,
  conditionOf,
  conditionStates,
  COVER_POSITIONS,
  OFF_AFTER_CHOICES,
  BRIGHTNESS_RANGE,
  deviceConditionFor,
  deviceConditions,
  heatTemperature,
  matchOf,
  MAX_DEVICE_CONDITIONS,
  MAX_SENSOR_CONDITIONS,
  sameAction,
  SENSOR_DELAYS,
  sensorConditionFor,
  sensorConditions,
  withAction,
  withCondition,
  withDay,
  withDeviceCondition,
  withSensorCondition,
  withTrigger,
  type ActionKind,
  type AutomatableDevice,
  type Automation,
  type Condition,
  type DeviceState,
  type Trigger,
  type Weekday,
} from '@paddock/core'
import { config } from '../config'
import { decimal, t } from '../i18n'
import { deleteAutomation, saveAutomation } from '../stores/automations.store'
import { useThermostat } from '../stores/climate.store'
import { automationSensorList, presetLabel, sensorName, sensorStateText } from './automationTexts'
import styles from './AutomationEditor.module.css'

const ICONS = ['bolt', 'logout', 'login', 'bedtime', 'wb_sunny', 'wb_twilight', 'schedule', 'blinds', 'lightbulb', 'local_fire_department', 'valve', 'park', 'movie', 'flight_takeoff', 'home']
const DAYS: Weekday[] = [0, 1, 2, 3, 4, 5, 6]
const OFFSETS = [-60, -30, -15, 0, 15, 30, 60]

/** One chip per condition; the two of a pair replace each other, a second press removes it. */
const CONDITIONS: { id: 'nobody_home' | 'someone_home' | 'day' | 'night' | 'time'; condition: Exclude<Condition, { type: 'device' | 'sensor' }> }[] = [
  { id: 'nobody_home', condition: { type: 'presence', state: 'nobody_home' } },
  { id: 'someone_home', condition: { type: 'presence', state: 'someone_home' } },
  { id: 'day', condition: { type: 'sun', state: 'day' } },
  { id: 'night', condition: { type: 'sun', state: 'night' } },
  { id: 'time', condition: { type: 'time', after: '18:00', before: '23:00' } },
]

interface Choice {
  id: string
  label: string
  do: ActionKind
  value?: number
}

/** Chips offered for a device: one per thing an automation can do with it. */
function choices(device: AutomatableDevice): Choice[] {
  return device.choices.flatMap((kind): Choice[] => {
    if (kind === 'position') return COVER_POSITIONS.map((value) => ({ id: `position-${value}`, label: t(value <= 20 ? 'automations.do.ajar' : 'automations.do.position', { n: value }), do: kind, value }))
    // a light that dims: the stepper ("Brightness") and the shortcut to half, as the shutters have theirs
    if (kind === 'brightness') return [{ id: kind, label: t('automations.do.dim'), do: kind }, { id: 'brightness-50', label: t('automations.do.brightness', { n: 50 }), do: kind, value: 50 }]
    return [{ id: kind, label: t(`automations.do.${kind}`), do: kind }]
  })
}

/** Create or change a mode or a schedule: name, when it runs, what each device does. */
export function AutomationEditor({ initial, devices, onClose }: { initial: Automation; devices: AutomatableDevice[]; onClose: () => void }) {
  const [draft, setDraftState] = useState(initial)
  const [error, setError] = useState('')
  // any change answers the last message
  const setDraft = (next: Automation) => {
    setError('')
    setDraftState(next)
  }
  const [saving, setSaving] = useState(false)
  // an existing automation opens on its first device, not on the top of a long list
  const list = useRef<HTMLDivElement>(null)
  const devicesSection = useRef<HTMLElement>(null)
  const { layout } = useStage()
  // the list of devices shows what they do, or the state a condition asks of them
  const [panel, setPanel] = useState<'actions' | 'states'>('actions')
  // the lights whose brightness is being stepped (the "Brightness" chip); the 50 % chip sets it and closes this
  const [steppers, setSteppers] = useState<string[]>([])
  useEffect(() => {
    // On the tablet the device list scrolls on its own: show the first device already set.
    // On a phone the whole sheet is one column, which must open on the name.
    // braces on purpose: recent browsers return a promise from scrollIntoView, and an effect must return nothing
    if (layout !== 'phone') list.current?.querySelector(`.${styles.deviceOn}`)?.scrollIntoView({ block: 'center' })
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])
  const trigger = draft.trigger
  const groups = [...new Set(devices.map((d) => d.group))]
  // the sensors paddock.yaml names: a presence detector, a person seen by a camera…
  const sensors = automationSensorList()
  // what the heating accepts (its modes, presets or a temperature) is only known while it answers
  const thermostat = useThermostat()
  const heating = thermostat?.available ? thermostat : null

  const setTrigger = (next: Trigger) => setDraft(withTrigger(draft, next))
  // presence is counted over the people of the configuration: without them such a condition would never hold
  const kinds = conditionKinds(trigger).filter((kind) => kind !== 'presence' || config.people.length > 0)
  const offered = CONDITIONS.filter((c) => kinds.includes(c.condition.type))
  const chosen = offered.filter((c) => {
    const current = conditionOf(draft, c.condition.type)
    return !!current && (current.type === 'time' || current.state === (c.condition as { state?: string }).state)
  })
  const between = conditionOf(draft, 'time')
  const watched = deviceConditions(draft)
  const sensed = sensorConditions(draft)
  const states = panel === 'states' && kinds.includes('device')
  const deviceName = (entity: string) => devices.find((d) => d.entity === entity)?.name ?? t('automations.unknownDevice')
  const conditionChips = [
    ...offered.map((c) => ({ id: c.id, label: t(`automations.condition.${c.id}`) })),
    ...watched.map((c) => ({ id: `device:${c.entity}`, label: t('automations.conditionShort.device', { name: deviceName(c.entity), state: t(`automations.deviceStateShort.${c.state}`) }) })),
    ...sensed.map((c) => ({ id: `sensor:${c.entity}`, label: t('automations.sensor.moment', { name: sensorName(c.entity, sensors), state: sensorStateText(c.entity, c.state, sensors).toLocaleLowerCase() }) })),
    ...(kinds.includes('device') ? [{ id: 'devices', label: t(sensors.length ? 'automations.condition.devicesOrSensors' : 'automations.condition.devices') }] : []),
  ]
  function pressCondition(id: string) {
    if (id === 'devices') {
      setPanel(states ? 'actions' : 'states')
      // on a phone the list is further down the same column
      if (!states && layout === 'phone') requestAnimationFrame(() => devicesSection.current?.scrollIntoView({ block: 'start', behavior: 'smooth' }))
    } else if (id.startsWith('device:')) {
      setDraft(withDeviceCondition(draft, id.slice(7), null))
    } else if (id.startsWith('sensor:')) {
      setDraft(withSensorCondition(draft, id.slice(7), null))
    } else {
      const pressed = offered.find((c) => c.id === id)!
      setDraft(withCondition(draft, pressed.condition.type, chosen.includes(pressed) ? null : pressed.condition))
    }
  }
  const days = trigger.type === 'manual' ? undefined : trigger.days
  const setKind = (kind: string) => {
    if (kind === trigger.type) return
    if (kind === 'manual') setTrigger({ type: 'manual' })
    if (kind === 'time') setTrigger({ type: 'time', at: '07:00', days })
    if (kind === 'sun') setTrigger({ type: 'sun', event: 'sunset', offset: 0, days })
    if (kind === 'presence') setTrigger({ type: 'presence', event: 'everyone_left', days })
    if (kind === 'sensor') setTrigger({ type: 'sensor', entity: sensors[0]?.entity ?? '', event: 'on', days })
  }
  // offered when paddock.yaml names a sensor (or when this automation already starts from one)
  const sensorKind = sensors.length > 0 || trigger.type === 'sensor'
  const usesSensor = trigger.type === 'sensor' || sensed.length > 0

  async function save() {
    const problems = automationProblems(draft)
    if (problems.length) return setError(t(`automations.problem.${problems[0]}`))
    setSaving(true)
    const refused = await saveAutomation({ ...draft, name: draft.name.trim() })
    setSaving(false)
    if (!refused) return onClose()
    // an integration from before the heating does not know the thermostat as a device
    if (refused === 'device' && draft.actions.some((a) => devices.find((d) => d.entity === a.entity)?.kind === 'climate')) return setError(t('automations.problem.heatingOutdated'))
    // an integration from before sensors refuses the trigger or the condition it does not know
    if (usesSensor && (refused === 'trigger' || refused === 'conditions')) return setError(t('automations.problem.sensorsOutdated'))
    if (refused === 'sensor') return setError(t('automations.problem.sensorGone'))
    return setError(refused === 'outdated' ? t('automations.problem.outdated') : t('automations.problem.refused', { reason: refused }))
  }

  return (
    <Sheet onClose={onClose} className={styles.sheet}>
      <header className={styles.header}>
        <h2>{t(initial.id ? 'automations.edit' : trigger.type === 'manual' ? 'automations.newMode' : 'automations.newSchedule')}</h2>
        <CloseButton label={t('common.close')} onPress={onClose} />
      </header>

      <div className={styles.body}>
        <section className={styles.settings}>
          <label className={styles.label} htmlFor="pd-automation-name">
            {t('automations.name')}
          </label>
          <input
            id="pd-automation-name"
            className={styles.input}
            value={draft.name}
            maxLength={40}
            autoComplete="off"
            placeholder={t(trigger.type === 'manual' ? 'automations.namePlaceholderMode' : 'automations.namePlaceholderSchedule')}
            onChange={(e) => setDraft({ ...draft, name: e.target.value })}
          />

          <span className={styles.label}>{t('automations.icon')}</span>
          <div className={styles.icons}>
            {ICONS.map((icon) => (
              <button key={icon} aria-pressed={draft.icon === icon} className={draft.icon === icon ? `${styles.icon} ${styles.iconOn}` : styles.icon} onClick={() => setDraft({ ...draft, icon })}>
                <Icon name={icon} size={22} filled={draft.icon === icon} />
              </button>
            ))}
          </div>

          <span className={styles.label}>{t('automations.when')}</span>
          <Segmented
            stretch={sensorKind ? 'fit' : true}
            compact
            size="sm"
            value={trigger.type}
            onChange={setKind}
            options={[
              // five choices do not leave room for the pictograms
              { id: 'manual', label: t('automations.trigger.manual'), icon: sensorKind ? undefined : 'touch_app' },
              { id: 'time', label: t('automations.trigger.time'), icon: sensorKind ? undefined : 'schedule' },
              { id: 'sun', label: t('automations.trigger.sun'), icon: sensorKind ? undefined : 'wb_twilight' },
              { id: 'presence', label: t('automations.trigger.presence'), icon: sensorKind ? undefined : 'directions_walk' },
              ...(sensorKind ? [{ id: 'sensor', label: t('automations.trigger.sensor') }] : []),
            ]}
          />

          {trigger.type === 'manual' && <p className={styles.hint}>{t('automations.hint.manual')}</p>}

          {trigger.type === 'time' && (
            <>
              <div className={styles.times}>
                <label className={styles.time}>
                  <span>{t('automations.at')}</span>
                  <input type="time" className={styles.input} value={trigger.at} onChange={(e) => setTrigger({ ...trigger, at: e.target.value })} />
                </label>
                <label className={styles.time}>
                  <span>{t('automations.until')}</span>
                  <input type="time" className={styles.input} value={trigger.end ?? ''} onChange={(e) => setTrigger({ ...trigger, end: e.target.value || undefined })} />
                </label>
              </div>
              <p className={styles.hint}>{t(trigger.end ? 'automations.hint.range' : 'automations.hint.time')}</p>
            </>
          )}

          {trigger.type === 'sun' && (
            <>
              <Segmented
                stretch
                size="sm"
                value={trigger.event}
                onChange={(event) => setTrigger({ ...trigger, event: event as 'sunrise' | 'sunset' })}
                options={[
                  { id: 'sunrise', label: t('automations.sunrise') },
                  { id: 'sunset', label: t('automations.sunset') },
                ]}
              />
              <ChipChoice
                options={OFFSETS.map((m) => ({ id: String(m), label: m === 0 ? t('automations.offset.none') : t(m < 0 ? 'automations.offset.before' : 'automations.offset.after', { n: Math.abs(m) }) }))}
                selected={[String(trigger.offset)]}
                onPress={(id) => setTrigger({ ...trigger, offset: Number(id) })}
              />
            </>
          )}

          {trigger.type === 'presence' && (
            <Segmented
              stretch
              size="sm"
              value={trigger.event}
              onChange={(event) => setTrigger({ ...trigger, event: event as 'everyone_left' | 'someone_arrived' })}
              options={[
                { id: 'everyone_left', label: t('automations.everyoneLeft') },
                { id: 'someone_arrived', label: t('automations.someoneArrived') },
              ]}
            />
          )}

          {trigger.type === 'sensor' && (
            <>
              <ChipChoice
                options={[...sensors, ...(sensors.some((x) => x.entity === trigger.entity) || !trigger.entity ? [] : [{ entity: trigger.entity, name: t('automations.unknownSensor') }])].map((x) => ({ id: x.entity, label: x.name }))}
                selected={[trigger.entity]}
                onPress={(entity) => setTrigger({ ...trigger, entity })}
              />
              <Segmented
                stretch
                size="sm"
                value={trigger.event}
                onChange={(event) => setTrigger({ ...trigger, event: event as 'on' | 'off' })}
                options={[
                  { id: 'on', label: sensorStateText(trigger.entity, 'on', sensors) },
                  { id: 'off', label: sensorStateText(trigger.entity, 'off', sensors) },
                ]}
              />
              <span className={styles.label}>{t('automations.sensor.for')}</span>
              <ChipChoice
                options={SENSOR_DELAYS.map((m) => ({ id: String(m), label: m === 0 ? t('automations.sensor.atOnce') : t('automations.sensor.minutes', { n: m }) }))}
                selected={[String(trigger.for ?? 0)]}
                onPress={(id) => setTrigger({ ...trigger, for: Number(id) || undefined })}
              />
              <p className={styles.hint}>{t('automations.hint.sensor')}</p>
            </>
          )}

          <span className={styles.label}>{t('automations.offAfter.title')}</span>
          <ChipChoice
            options={[{ id: 'never', label: t('automations.offAfter.never') }, ...OFF_AFTER_CHOICES.map((m) => ({ id: String(m), label: t('automations.offAfter.minutes', { n: m }) }))]}
            selected={[draft.offAfter ? String(draft.offAfter) : 'never']}
            onPress={(id) => setDraft({ ...draft, offAfter: id === 'never' ? undefined : Number(id) })}
          />
          <p className={styles.hint}>{t('automations.offAfter.hint')}</p>

          {trigger.type !== 'manual' && (
            <>
              <span className={styles.label}>{t('automations.days')}</span>
              <ChipChoice
                shape="round"
                options={DAYS.map((d) => ({ id: String(d), label: t(`automations.day.${d}`) }))}
                selected={activeDays(trigger).map(String)}
                onPress={(id) => setTrigger(withDay(trigger.days?.length ? trigger : { ...trigger, days: [...DAYS] }, Number(id) as Weekday))}
              />
            </>
          )}

          {kinds.length > 0 && (
            <>
              <span className={styles.label}>{t('automations.onlyIf')}</span>
              <ChipChoice
                options={conditionChips}
                selected={[...chosen.map((c) => c.id), ...watched.map((c) => `device:${c.entity}`), ...sensed.map((c) => `sensor:${c.entity}`), ...(states ? ['devices'] : [])]}
                onPress={pressCondition}
              />
              {between && (
                <div className={styles.times}>
                  <label className={styles.time}>
                    <span>{t('automations.condition.after')}</span>
                    <input type="time" className={styles.input} value={between.after} onChange={(e) => setDraft(withCondition(draft, 'time', { ...between, after: e.target.value }))} />
                  </label>
                  <label className={styles.time}>
                    <span>{t('automations.condition.before')}</span>
                    <input type="time" className={styles.input} value={between.before} onChange={(e) => setDraft(withCondition(draft, 'time', { ...between, before: e.target.value }))} />
                  </label>
                </div>
              )}
              {(draft.conditions?.length ?? 0) >= 2 && (
                <Segmented
                  stretch
                  size="sm"
                  value={matchOf(draft)}
                  onChange={(match) => setDraft({ ...draft, match: match as 'all' | 'any' })}
                  options={[
                    { id: 'all', label: t('automations.match.all') },
                    { id: 'any', label: t('automations.match.any') },
                  ]}
                />
              )}
              <p className={styles.hint}>
                {t(!draft.conditions?.length ? 'automations.hint.noCondition' : draft.conditions.length === 1 ? 'automations.hint.condition' : matchOf(draft) === 'any' ? 'automations.hint.conditionsAny' : 'automations.hint.conditions')}
                {!!draft.conditions?.length && trigger.type === 'time' && trigger.end && ` ${t('automations.hint.conditionsRange')}`}
              </p>
            </>
          )}
        </section>

        <section className={styles.devices} ref={devicesSection}>
          <div className={styles.devicesHeader}>
            <span className={styles.label}>{t(states ? 'automations.whichStates' : 'automations.what')}</span>
            {states && (
              <button className={styles.back} onClick={() => setPanel('actions')}>
                {t('automations.backToActions')}
              </button>
            )}
          </div>
          <div className={styles.list} ref={list}>
            {states && sensors.length > 0 && (
              <div className={styles.group}>
                <span className={styles.groupName}>{t('automations.group.sensors')}</span>
                {sensors.map((sensor) => {
                  const current = sensorConditionFor(draft, sensor.entity)
                  return (
                    <div key={sensor.entity} className={current ? `${styles.device} ${styles.deviceOn}` : styles.device}>
                      <Icon name={sensor.icon} size={22} filled={!!current} />
                      <span className={styles.deviceName}>{sensor.name}</span>
                      <ChipChoice
                        options={(['on', 'off'] as const).map((state) => ({ id: state, label: sensorStateText(sensor.entity, state, sensors) }))}
                        selected={current ? [current.state] : []}
                        onPress={(id) => {
                          if (!current && sensed.length >= MAX_SENSOR_CONDITIONS) return setError(t('automations.problem.conditions'))
                          // a second press on the chosen state stops asking about the sensor
                          setDraft(withSensorCondition(draft, sensor.entity, current?.state === id ? null : (id as 'on' | 'off')))
                        }}
                      />
                    </div>
                  )
                })}
              </div>
            )}
            {groups.map((group) => {
              const members = devices.filter((d) => d.group === group && (!states || conditionStates(d).length > 0))
              if (!members.length) return null
              return (
                <div key={group} className={styles.group}>
                  <span className={styles.groupName}>{group}</span>
                  {members.map((device) => {
                    if (states) {
                      const asked = deviceConditionFor(draft, device.entity)
                      return (
                        <div key={device.entity} className={asked ? `${styles.device} ${styles.deviceOn}` : styles.device}>
                          <Icon name={device.icon} size={22} filled={!!asked} />
                          <span className={styles.deviceName}>{device.name}</span>
                          <ChipChoice
                            options={conditionStates(device).map((state) => ({ id: state, label: t(`automations.deviceState.${state}`) }))}
                            selected={asked ? [asked.state] : []}
                            onPress={(id) => {
                              if (!asked && watched.length >= MAX_DEVICE_CONDITIONS) return setError(t('automations.problem.conditions'))
                              // a second press on the chosen state stops looking at the device
                              setDraft(withDeviceCondition(draft, device.entity, asked?.state === id ? null : (id as DeviceState)))
                            }}
                          />
                        </div>
                      )
                    }
                    const current = actionFor(draft, device.entity)
                    if (device.kind === 'climate') {
                      // only the modes the thermostat has; switching it off is always possible
                      const modes = choices(device).filter((o) => o.do === 'off' || !heating || heating.modes.includes(o.do))
                      const presets = heating?.usesPresets ? availablePresets(heating) : []
                      const degrees = heating?.setsTemperature ? heating : null
                      const heats = current?.do === 'heat'
                      // a preset or a temperature saved earlier stays shown, even if the thermostat no longer says it has it
                      const offered = [...new Set([...presets, ...(heats && current.preset ? [current.preset] : [])])]
                      const asked = heats && current.value !== undefined ? current.value : null
                      const step = (dir: 1 | -1) => {
                        const from = asked ?? degrees?.target ?? 20
                        setDraft(withAction(draft, device.entity, { do: 'heat', value: heatTemperature(asked === null ? from : from + dir * 0.5, degrees?.min, degrees?.max) }))
                      }
                      return (
                        <div key={device.entity} className={current ? `${styles.device} ${styles.deviceOn} ${styles.deviceTall}` : `${styles.device} ${styles.deviceTall}`}>
                          <Icon name={device.icon} size={22} filled={!!current} />
                          <span className={styles.deviceName}>{device.name}</span>
                          <ChipChoice
                            options={modes}
                            selected={modes.filter((o) => sameAction(current, o.do)).map((o) => o.id)}
                            onPress={(id) => {
                              const o = modes.find((x) => x.id === id)!
                              if (sameAction(current, o.do)) return setDraft(withAction(draft, device.entity, null))
                              if (o.do !== 'heat') return setDraft(withAction(draft, device.entity, { do: o.do }))
                              // heating starts with a setting: comfort when it has presets, else the temperature it is set to
                              const preset = presets.includes('comfort') ? 'comfort' : presets[0]
                              setDraft(withAction(draft, device.entity, { do: 'heat', preset, value: !preset && degrees ? heatTemperature(degrees.target, degrees.min, degrees.max) : undefined }))
                            }}
                          />
                          {heats && offered.length > 0 && (
                            <div className={styles.setting}>
                              <span className={styles.settingName}>{t('automations.heat.preset')}</span>
                              <ChipChoice
                                options={offered.map((preset) => ({ id: preset, label: presetLabel(preset) }))}
                                selected={current.preset ? [current.preset] : []}
                                // a second press leaves the heating on the setting it has
                                onPress={(preset) => setDraft(withAction(draft, device.entity, { do: 'heat', preset: current.preset === preset ? undefined : preset }))}
                              />
                            </div>
                          )}
                          {heats && offered.length === 0 && (degrees || asked !== null) && (
                            <div className={styles.setting}>
                              <span className={styles.settingName}>{t('automations.heat.temperature')}</span>
                              <div className={styles.stepper}>
                                <button className={styles.step} aria-label={t('automations.heat.less')} onClick={() => step(-1)}>
                                  <Icon name="remove" size={20} />
                                </button>
                                <span className={styles.degrees}>{asked === null ? t('automations.heat.unchanged') : t('automations.heat.degrees', { n: decimal(asked) })}</span>
                                <button className={styles.step} aria-label={t('automations.heat.more')} onClick={() => step(1)}>
                                  <Icon name="add" size={20} />
                                </button>
                              </div>
                            </div>
                          )}
                        </div>
                      )
                    }
                    const options = choices(device)
                    // a light that dims: its brightness is a stepper under the chips, chosen while the device is set
                    const dims = current?.do === 'brightness'
                    const level = current?.value ?? BRIGHTNESS_RANGE.start
                    // a fixed 50 % (the shortcut) has no stepper; any other value does, as does the "Brightness" chip
                    const stepping = dims && (steppers.includes(device.entity) || level !== 50)
                    const closeStepper = () => setSteppers((list) => list.filter((e) => e !== device.entity))
                    const stepLevel = (dir: 1 | -1) => {
                      const next = Math.min(BRIGHTNESS_RANGE.max, Math.max(BRIGHTNESS_RANGE.min, level + dir * BRIGHTNESS_RANGE.step))
                      setDraft(withAction(draft, device.entity, { do: 'brightness', value: next }))
                    }
                    const classes = [styles.device, current && styles.deviceOn, stepping && styles.deviceTall].filter(Boolean).join(' ')
                    return (
                      <div key={device.entity} className={classes}>
                        <Icon name={device.icon} size={22} filled={!!current} />
                        <span className={styles.deviceName}>{device.name}</span>
                        <ChipChoice
                          options={options}
                          selected={options.filter((o) => (o.do !== 'brightness' ? sameAction(current, o.do, o.value) : o.value === undefined ? stepping : dims && !stepping && level === o.value)).map((o) => o.id)}
                          onPress={(id) => {
                            const o = options.find((x) => x.id === id)!
                            if (o.do === 'brightness' && o.value === undefined) {
                              // the stepper: a second press on its chip leaves the light off
                              if (stepping) {
                                closeStepper()
                                return setDraft(withAction(draft, device.entity, null))
                              }
                              setSteppers((list) => [...list.filter((e) => e !== device.entity), device.entity])
                              if (!dims) setDraft(withAction(draft, device.entity, { do: 'brightness', value: BRIGHTNESS_RANGE.start }))
                              return
                            }
                            if (o.do === 'brightness') {
                              // 50 % is set as it is: a second press leaves the light alone, and no stepper opens
                              closeStepper()
                              if (dims && !stepping && level === o.value) return setDraft(withAction(draft, device.entity, null))
                              return setDraft(withAction(draft, device.entity, { do: 'brightness', value: o.value }))
                            }
                            // a second press on the chosen chip leaves the device alone
                            setDraft(withAction(draft, device.entity, sameAction(current, o.do, o.value) ? null : { do: o.do, value: o.value }))
                          }}
                        />
                        {stepping && (
                          <div className={styles.setting}>
                            <span className={styles.settingName}>{t('automations.do.dim')}</span>
                            <div className={styles.stepper}>
                              <button className={styles.step} aria-label={t('automations.dim.less')} onClick={() => stepLevel(-1)}>
                                <Icon name="remove" size={20} />
                              </button>
                              <span className={styles.degrees}>{t('automations.do.brightness', { n: level })}</span>
                              <button className={styles.step} aria-label={t('automations.dim.more')} onClick={() => stepLevel(1)}>
                                <Icon name="add" size={20} />
                              </button>
                            </div>
                          </div>
                        )}
                      </div>
                    )
                  })}
                </div>
              )
            })}
          </div>
        </section>
      </div>

      <footer className={styles.footer}>
        {initial.id && (
          <button
            className={styles.delete}
            onClick={() => {
              deleteAutomation(initial.id!)
              onClose()
            }}
          >
            <Icon name="delete" size={20} />
            {t('automations.delete')}
          </button>
        )}
        <span className={styles.error}>{error}</span>
        {draft.actions.length > 0 && <span className={styles.count}>{t('automations.count', { n: draft.actions.length })}</span>}
        <button className={styles.save} disabled={saving} onClick={save}>
          {t('automations.save')}
        </button>
      </footer>
    </Sheet>
  )
}
