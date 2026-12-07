import { describe, expect, it } from 'vitest'
import { LOCALES, LOCALE_NAMES, LOCALE_TAGS, matchLocale, preferredLocale } from './locales'

describe('matchLocale', () => {
  it('keeps the language and drops the region', () => {
    expect(matchLocale('de-AT')).toBe('de')
    expect(matchLocale('fr')).toBe('fr')
    expect(matchLocale('pt_BR')).toBeNull()
  })
  it('takes Simplified Chinese only', () => {
    expect(matchLocale('zh-Hans')).toBe('zh')
    expect(matchLocale('zh-CN')).toBe('zh')
    expect(matchLocale('zh-TW')).toBeNull()
    expect(matchLocale('zh-Hant')).toBeNull()
  })
  it('is null without a tag', () => {
    expect(matchLocale(undefined)).toBeNull()
    expect(matchLocale('')).toBeNull()
  })
})

describe('preferredLocale', () => {
  it('takes the first language Paddock speaks', () => {
    expect(preferredLocale(['nl-NL', 'pl-PL', 'en'])).toBe('pl')
  })
  it('falls back to English', () => {
    expect(preferredLocale(['nl', 'pt'])).toBe('en')
    expect(preferredLocale([])).toBe('en')
  })
})

it('names and formats every language', () => {
  for (const code of LOCALES) {
    expect(LOCALE_NAMES[code]).toBeTruthy()
    expect(LOCALE_TAGS[code].startsWith(code)).toBe(true)
  }
})
