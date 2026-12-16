/**
 * Languages of the interface. The texts are in apps/tablet/src/i18n/locales/<code>.json;
 * en.json is the reference that every other file follows.
 */
export const LOCALES = ['en', 'fr', 'es', 'de', 'it', 'pl', 'ru', 'zh', 'ja', 'sv'] as const
export type Locale = (typeof LOCALES)[number]

/** Each language's name in itself, for menus and docs. */
export const LOCALE_NAMES: Record<Locale, string> = {
  en: 'English',
  fr: 'Français',
  es: 'Español',
  de: 'Deutsch',
  it: 'Italiano',
  pl: 'Polski',
  ru: 'Русский',
  zh: '简体中文',
  ja: '日本語',
  sv: 'Svenska',
}

/** Region used to format dates and numbers. `zh` is Simplified Chinese. */
export const LOCALE_TAGS: Record<Locale, string> = {
  en: 'en-GB',
  fr: 'fr-FR',
  es: 'es-ES',
  de: 'de-DE',
  it: 'it-IT',
  pl: 'pl-PL',
  ru: 'ru-RU',
  zh: 'zh-CN',
  ja: 'ja-JP',
  sv: 'sv-SE',
}

export const isLocale = (value: unknown): value is Locale => typeof value === 'string' && (LOCALES as readonly string[]).includes(value)

/**
 * The supported language closest to a language tag ("de-AT" → "de", "zh-Hans" → "zh", "zh-TW" → null:
 * Traditional Chinese is not Simplified). Null when none matches.
 */
export function matchLocale(tag: string | null | undefined): Locale | null {
  if (!tag) return null
  const lower = tag.toLowerCase()
  if (/^zh[-_](tw|hk|mo|hant)/.test(lower)) return null
  const base = lower.split(/[-_]/)[0]
  return isLocale(base) ? base : null
}

/** The first of the device's preferred languages Paddock speaks, English otherwise. */
export function preferredLocale(tags: readonly (string | null | undefined)[]): Locale {
  for (const tag of tags) {
    const found = matchLocale(tag)
    if (found) return found
  }
  return 'en'
}
