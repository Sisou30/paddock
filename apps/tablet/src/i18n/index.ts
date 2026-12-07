import { LOCALE_TAGS, isLocale, type Locale } from '@paddock/core'
import en from './locales/en.json'

/**
 * Texts of the interface, one JSON file per language in ./locales. en.json is the reference:
 * it holds every key, and `pnpm check:i18n` refuses another file whose keys, placeholders
 * or plural forms do not match it. A key missing from a language shows the English text.
 *
 * A text is a string, or an object of plural forms chosen from `{n}` by the rules of the language
 * (Intl.PluralRules): English and French use one / other, Polish and Russian one / few / many / other,
 * Chinese and Japanese only other.
 */
export type MessageKey = keyof typeof en
export type PluralForms = Partial<Record<Intl.LDMLPluralRule, string>> & { other: string }
export type Message = string | PluralForms
export type Messages = Partial<Record<string, Message>>

// English ships in the main bundle (it is also the fallback); the others are loaded when chosen
const files = import.meta.glob<Messages>(['./locales/*.json', '!./locales/en.json'], { import: 'default' })
const reference: Messages = en

/** The language of the interface; set once by loadLanguage() before the screens load. */
export let locale: Locale = 'en'
let tag = LOCALE_TAGS.en
let dict: Messages = reference
let plurals = new Intl.PluralRules(tag)

/** Loads a language (falls back to English when unknown or when its file cannot be loaded) and marks the page with it. */
export async function loadLanguage(code: string): Promise<void> {
  const next: Locale = isLocale(code) ? code : 'en'
  let messages = reference
  if (next !== 'en') {
    try {
      messages = await files[`./locales/${next}.json`]()
    } catch (error) {
      console.warn('[paddock] language', next, error)
    }
  }
  locale = messages === reference ? 'en' : next
  tag = LOCALE_TAGS[locale]
  dict = messages
  plurals = new Intl.PluralRules(tag)
  if (typeof document !== 'undefined') document.documentElement.lang = tag
}

const pick = (message: Message, n: number): string =>
  typeof message === 'string' ? message : message[plurals.select(n)] ?? message.other

/**
 * t('lights.countOn', { n: 2 }) → "2 allumées".
 * A text with plural forms picks the one that fits `n`.
 */
export function t(key: MessageKey, vars: Record<string, string | number> = {}): string {
  const message = dict[key] ?? reference[key]
  if (message === undefined) return key
  const text = pick(message, Number(vars.n ?? 0))
  return text.replace(/\{(\w+)\}/g, (_, name) => String(vars[name] ?? ''))
}

/** For keys built at run time (e.g. a genre name from a web service). */
export const hasMessage = (key: string): key is MessageKey => key in reference

/** 12.8 → "12,8" (fr, de…) / "12.8" (en, ja…); null → "—" */
export function decimal(value: number | null, digits = 1): string {
  if (value === null || Number.isNaN(value)) return '—'
  return value.toLocaleString(tag, { minimumFractionDigits: digits, maximumFractionDigits: digits, useGrouping: false })
}

const capitalize = (s: string) => s.charAt(0).toLocaleUpperCase(tag) + s.slice(1)

export const formatTime = (d: Date) => d.toLocaleTimeString(tag, { hour: '2-digit', minute: '2-digit' })
export const formatLongDate = (d: Date) => capitalize(d.toLocaleDateString(tag, { weekday: 'long', day: 'numeric', month: 'long' }))
export const formatWeekday = (d: Date) => capitalize(d.toLocaleDateString(tag, { weekday: 'short' }))
export const formatShortDate = (d: Date) => d.toLocaleDateString(tag, { day: 'numeric', month: 'short' })
export const formatDate = (d: Date, options: Intl.DateTimeFormatOptions) => d.toLocaleDateString(tag, options)

/** "since 5 min", "since 2 h 05", "since 3 days" */
export function since(time: number | null, now: number): string {
  if (!time) return ''
  const minutes = Math.max(0, Math.round((now - time) / 60000))
  if (minutes < 1) return t('ago.now')
  if (minutes < 60) return t('ago.minutes', { n: minutes })
  if (minutes < 1440) {
    const h = Math.floor(minutes / 60)
    const m = minutes % 60
    return m ? t('ago.hoursMinutes', { h, m: String(m).padStart(2, '0') }) : t('ago.hours', { h })
  }
  return t('ago.days', { n: Math.floor(minutes / 1440) })
}
