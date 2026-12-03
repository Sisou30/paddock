import { activeDays, automationSensors, matchOf, type AutomatableDevice, type Automation, type AutomationAction, type AutomationSensor, type Trigger } from '@paddock/core'
import { config } from '../config'
import { decimal, t } from '../i18n'
import type { MessageKey } from '../i18n/fr'

/** Sensors automations can use, with the names of those that have none of their own ("Presence Office"). */
export const automationSensorList = (): AutomationSensor[] =>
  automationSensors(config, {
    presence: (place) => t('automations.sensor.presence', { place }),
    person: (camera) => t('automations.sensor.person', { camera }),
  })

export const sensorName = (entity: string, sensors = automationSensorList()) => sensors.find((s) => s.entity === entity)?.name ?? t('automations.unknownSensor')

/** A sensor's state in words: its own ("Open") when paddock.yaml gives them, "Detected" / "Nothing" otherwise. */
export function sensorStateText(entity: string, state: 'on' | 'off', sensors = automationSensorList()): string {
  const sensor = sensors.find((s) => s.entity === entity)
  return (state === 'on' ? sensor?.on : sensor?.off) ?? t(`automations.sensor.${state}`)
}

/** "Presence Office: nothing", as written in a list. */
const sensorText = (entity: string, state: 'on' | 'off') => t('automations.sensor.moment', { name: sensorName(entity), state: sensorStateText(entity, state).toLocaleLowerCase() })

/** "Weekdays", "Weekend", "Every day", or the days one by one. */
export function daysText(trigger: Trigger): string {
  const days = activeDays(trigger)
  const key = days.join('')
  if (days.length === 7) return t('automations.everyDay')
  if (key === '01234') return t('automations.weekdays')
  if (key === '56') return t('automations.weekend')
  return days.map((d) => t(`automations.dayShort.${d}`)).join(' ')
}

/** The moment alone: "06:00 → 08:00", "Sunset +15 min", "Everyone has left"; nothing for a mode. */
export function momentText(trigger: Trigger): string {
  if (trigger.type === 'manual') return ''
  if (trigger.type === 'time') return trigger.end ? `${trigger.at} → ${trigger.end}` : trigger.at
  if (trigger.type === 'presence') return t(trigger.event === 'everyone_left' ? 'automations.everyoneLeft' : 'automations.someoneArrived')
  if (trigger.type === 'sensor') {
    const text = sensorText(trigger.entity, trigger.event)
    return trigger.for ? t('automations.sensor.momentFor', { moment: text, n: trigger.for }) : text
  }
  const offset = trigger.offset === 0 ? '' : ` ${trigger.offset > 0 ? '+' : '−'}${Math.abs(trigger.offset)} min`
  return t(trigger.event === 'sunrise' ? 'automations.sunrise' : 'automations.sunset') + offset
}

/** "if nobody is home, at night, Garage door: open, Presence Office: nothing"; "… or …" when one is enough; nothing without conditions. */
export function conditionsText(automation: Automation, devices: AutomatableDevice[]): string {
  const parts = (automation.conditions ?? []).map((c) => {
    if (c.type === 'time') return t('automations.conditionShort.time', { after: c.after, before: c.before })
    if (c.type === 'sensor') return sensorText(c.entity, c.state)
    if (c.type !== 'device') return t(`automations.conditionShort.${c.state}`)
    const name = devices.find((d) => d.entity === c.entity)?.name ?? t('automations.unknownDevice')
    return t('automations.conditionShort.device', { name, state: t(`automations.deviceStateShort.${c.state}`) })
  })
  return parts.join(matchOf(automation) === 'any' ? t('automations.or') : ', ')
}

export function whenText(trigger: Trigger): string {
  if (trigger.type === 'manual') return ''
  // a sensor already makes a long line, and "every day" says little about what happens when it happens
  if (trigger.type === 'sensor' && activeDays(trigger).length === 7) return momentText(trigger)
  // the dot stays with the days: a line never starts with it
  return `${daysText(trigger)}\u00a0· ${momentText(trigger)}`
}

/** A preset of the thermostat in words: "Comfort"; one the interface has no word for keeps its own name. */
export function presetLabel(preset: string): string {
  const key = `preset.${preset}` as MessageKey
  const label = t(key)
  return label === key ? preset.charAt(0).toUpperCase() + preset.slice(1) : label
}

/** What the heating is asked for: "Comfort", "20.5°", "Heat", "Auto", "Turn off". */
export function heatText(action: Pick<AutomationAction, 'do' | 'value' | 'preset'>): string {
  if (action.do !== 'heat') return t(`automations.do.${action.do}`)
  if (action.preset) return presetLabel(action.preset)
  return action.value !== undefined ? t('automations.heat.degrees', { n: decimal(action.value) }) : t('automations.do.heat')
}

/** "Turn off after 5 min" on a line of its own, or nothing when the lights stay on. */
export const offAfterText = (automation: Automation): string | undefined =>
  automation.offAfter ? t('automations.offAfter.summary', { n: automation.offAfter }) : undefined

/** One device: "Pump · Turn on", "Office heating · Comfort"; several: "3 shutters · 2 lights". */
export function whatText(automation: Automation, devices: AutomatableDevice[]): string {
  const known = automation.actions.map((a) => ({ action: a, device: devices.find((d) => d.entity === a.entity) })).filter((x) => x.device)
  if (!known.length) return t('automations.nothing')
  if (known.length === 1) {
    const { action, device } = known[0]
    const what =
      device!.kind === 'climate'
        ? heatText(action)
        : action.do === 'position'
          ? t((action.value ?? 0) <= 20 ? 'automations.do.ajar' : 'automations.do.position', { n: action.value ?? 0 })
          : action.do === 'brightness'
            ? t('automations.do.brightness', { n: action.value ?? 0 })
            : t(`automations.do.${action.do}`)
    return `${device!.name} · ${what}`
  }
  const count = (kinds: AutomatableDevice['kind'][]) => known.filter((x) => kinds.includes(x.device!.kind)).length
  const parts: string[] = []
  if (count(['cover', 'gate'])) parts.push(t('automations.covers', { n: count(['cover', 'gate']) }))
  if (count(['light'])) parts.push(t('automations.lights', { n: count(['light']) }))
  if (count(['switch', 'scene', 'climate'])) parts.push(t('automations.others', { n: count(['switch', 'scene', 'climate']) }))
  return parts.join(' · ')
}
