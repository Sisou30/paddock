import { describe, expect, it } from 'vitest'
import { bulkCovers, coverGroups } from './covers'

describe('covers', () => {
  const covers = [
    { id: 'shutter', group: 'Bedroom' },
    { id: 'skylight', group: 'Bedroom', window: true },
    { id: 'living', group: 'Living room' },
  ]

  it('never moves a window that opens with the bulk commands', () => {
    expect(bulkCovers(covers).map((c) => c.id)).toEqual(['shutter', 'living'])
  })

  it('keeps the window in its group, for its own tile', () => {
    expect(coverGroups(covers)[0].covers.map((c) => c.id)).toEqual(['shutter', 'skylight'])
  })
})
