/**
 * Checks the translations against English, the reference:
 *
 *   apps/tablet/src/i18n/locales/<code>.json   the interface, one file per language of LOCALES
 *   custom_components/paddock/translations/     the Home Assistant integration (its setup and its service)
 *
 * For every language: the same keys in the same order as en.json, no empty text, the same placeholders
 * ({n}, {name}…) as English, and plural forms that fit the language (Intl.PluralRules): a text that has
 * plural forms in English has all the forms of the language (Polish and Russian: one, few, many, other;
 * Chinese and Japanese may stay a plain string). A language may also give plural forms to a text
 * that is a plain string in English, as long as `{n}` is in it ("{n} days" needs them in Polish).
 *
 *   pnpm check:i18n      exit code 1 when something must be fixed
 */
import { readFileSync, readdirSync } from 'node:fs'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { LOCALES, LOCALE_TAGS } from '../packages/core/src/config/locales'

const root = fileURLToPath(new URL('..', import.meta.url))
const problems: string[] = []
const read = (path: string) => JSON.parse(readFileSync(join(root, path), 'utf8'))

type Message = string | Record<string, string>
const placeholders = (message: Message) => {
  const texts = typeof message === 'string' ? [message] : Object.values(message)
  return [...new Set(texts.flatMap((text) => [...String(text).matchAll(/\{(\w+)\}/g)].map((m) => m[1])))].sort().join(',')
}

// --- the interface
const dir = 'apps/tablet/src/i18n/locales'
const reference: Record<string, Message> = read(`${dir}/en.json`)
const keys = Object.keys(reference)
const files = readdirSync(join(root, dir)).filter((f) => f.endsWith('.json')).map((f) => f.slice(0, -5))
for (const code of files) if (!(LOCALES as readonly string[]).includes(code)) problems.push(`${dir}/${code}.json: not a language of LOCALES (packages/core/src/config/locales.ts)`)

for (const code of LOCALES) {
  const file = `${dir}/${code}.json`
  if (!files.includes(code)) {
    problems.push(`${file}: missing`)
    continue
  }
  const messages: Record<string, Message> = read(file)
  const rules = new Intl.PluralRules(LOCALE_TAGS[code])
  const categories = rules.resolvedOptions().pluralCategories as string[]
  // forms a count of things can actually take: French "many" (1 000 000) is optional, Russian "many" (5) is not
  const needed = [...new Set(['other', ...Array.from({ length: 1001 }, (_, n) => rules.select(n))])]
  const own = Object.keys(messages)
  for (const key of own) if (!(key in reference)) problems.push(`${file}: "${key}" is not in en.json`)
  const missing = keys.filter((key) => !(key in messages))
  for (const key of missing) problems.push(`${file}: "${key}" is missing`)
  if (!missing.length && own.length === keys.length && own.some((key, i) => key !== keys[i])) problems.push(`${file}: keys are not in the order of en.json`)

  for (const key of keys) {
    const message = messages[key]
    if (message === undefined) continue
    const english = reference[key]
    if (typeof message === 'string') {
      if (!message.trim()) problems.push(`${file}: "${key}" is empty`)
      if (typeof english !== 'string' && needed.length > 1) problems.push(`${file}: "${key}" needs the plural forms ${needed.join(', ')}`)
    } else {
      const forms = Object.keys(message)
      const wrong = forms.filter((form) => !categories.includes(form))
      const absent = needed.filter((form) => !forms.includes(form))
      if (wrong.length) problems.push(`${file}: "${key}" has forms ${wrong.join(', ')}, which ${code} does not use (${categories.join(', ')})`)
      if (absent.length) problems.push(`${file}: "${key}" lacks the plural forms ${absent.join(', ')}`)
      if (Object.values(message).some((text) => typeof text !== 'string' || !text.trim())) problems.push(`${file}: "${key}" has an empty form`)
      if (!placeholders(message).split(',').includes('n')) problems.push(`${file}: "${key}" has plural forms but no {n}`)
    }
    if (placeholders(message) !== placeholders(english)) problems.push(`${file}: "${key}" uses {${placeholders(message)}} where English uses {${placeholders(english)}}`)
  }
}

// --- the integration: same keys as en.json, nothing empty
const integration = 'custom_components/paddock/translations'
const shape = (value: unknown, path = ''): string[] =>
  value && typeof value === 'object' ? Object.entries(value).flatMap(([k, v]) => shape(v, path ? `${path}.${k}` : k)) : [path]
const englishShape = shape(read(`${integration}/en.json`)).sort().join('\n')
for (const file of readdirSync(join(root, integration)).filter((f) => f.endsWith('.json'))) {
  const content = read(`${integration}/${file}`)
  if (shape(content).sort().join('\n') !== englishShape) problems.push(`${integration}/${file}: keys differ from en.json`)
  if (shape(content).some((path) => !String(path.split('.').reduce((o: any, k) => o?.[k], content)).trim())) problems.push(`${integration}/${file}: empty text`)
}

if (problems.length) {
  console.error(problems.join('\n'))
  console.error(`\n${problems.length} problem(s) in the translations.`)
  process.exit(1)
}
console.log(`Translations: ${LOCALES.length} languages, ${keys.length} texts each, all consistent.`)
