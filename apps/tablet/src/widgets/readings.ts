import { numericState, readingDigits, type HassEntity } from '@paddock/core'
import { decimal } from '../i18n'

/** A sensor as a list writes it: "6,3 °C", "1,08 €", "Blue". */
export function readingValue(entity: HassEntity): string {
  const n = numericState(entity)
  if (n === null) return entity.state
  const { digits, unit } = readingDigits(entity.attributes.unit_of_measurement as string | undefined, n)
  return `${decimal(n, digits)}${unit ? ` ${unit}` : ''}`
}
