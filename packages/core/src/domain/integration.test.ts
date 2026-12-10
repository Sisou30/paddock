import { describe, expect, it } from 'vitest'
import { olderThan } from './integration'

describe('olderThan', () => {
  it('compares versions part by part', () => {
    expect(olderThan('0.11.0', '0.12.0')).toBe(true)
    expect(olderThan('0.12.0', '0.12.0')).toBe(false)
    expect(olderThan('0.12.1', '0.12.0')).toBe(false)
    expect(olderThan('0.9.0', '0.12.0')).toBe(true)
    expect(olderThan('1.0', '0.12.0')).toBe(false)
  })
  it('counts an integration that cannot say its version as older', () => {
    expect(olderThan(null)).toBe(true)
    expect(olderThan('')).toBe(true)
    expect(olderThan('dev')).toBe(true)
  })
})
