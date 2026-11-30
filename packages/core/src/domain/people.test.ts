import { describe, expect, it } from 'vitest'
import { toPerson } from './people'
import type { PersonConfig } from '../config/schema'
import type { HassEntity } from '../ha/types'

const cfg: PersonConfig = { name: 'Alex', entity: 'person.alex' }
const entity = (attributes: Record<string, unknown>) =>
  ({ entity_id: 'person.alex', state: 'home', attributes, last_changed: '2026-01-01T10:00:00Z', last_updated: '' }) as HassEntity

describe('person photo', () => {
  const photo = { entity_picture: '/api/image/serve/abc/512x512' }

  it('shows initials by default, even when Home Assistant has a picture', () => {
    expect(toPerson(cfg, entity(photo)).picture).toBeNull()
  })

  it('takes the photo Home Assistant gives the person when paddock.yaml asks for it', () => {
    expect(toPerson({ ...cfg, avatar: 'photo' }, entity(photo)).picture).toBe('/api/image/serve/abc/512x512')
  })

  it('has no photo when there is none', () => {
    expect(toPerson({ ...cfg, avatar: 'photo' }, entity({})).picture).toBeNull()
    expect(toPerson({ ...cfg, avatar: 'photo' }, undefined).picture).toBeNull()
  })
})
