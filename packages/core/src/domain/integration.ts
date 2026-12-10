/**
 * The Paddock integration in Home Assistant: every home needs it (it serves paddock.yaml, keeps the automations
 * and the alarm). A screen asks its version (`paddock/info`, from 0.12.0) and says when it needs a newer one.
 */

/** The version this interface was made for: what it shows works with it. Raise it with custom_components/paddock/manifest.json. */
export const MIN_INTEGRATION = '0.12.0'

/** "0.11.0" < "0.12.0" < "0.12.1" < "1.0" ; anything unreadable counts as older. */
export function olderThan(version: string | null | undefined, wanted = MIN_INTEGRATION): boolean {
  const parse = (v: string) => v.split('.').map((part) => parseInt(part, 10))
  if (!version || !/^\d+(\.\d+)*$/.test(version)) return true
  const a = parse(version)
  const b = parse(wanted)
  for (let i = 0; i < Math.max(a.length, b.length); i++) {
    const x = a[i] ?? 0
    const y = b[i] ?? 0
    if (x !== y) return x < y
  }
  return false
}
