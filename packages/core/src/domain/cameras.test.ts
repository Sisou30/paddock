import { describe, expect, it } from 'vitest'
import { cameraActionCall, doorbellShowing, groupEvents, ringSeen, toCameraAction } from './cameras'

const f = (dir: string, name: string) => ({ dir, name, id: `${dir}/${name}` })

describe('camera events', () => {
  it('groups pictures and video of one detection', () => {
    const now = new Date('2026-11-21T12:00:00').getTime()
    const events = groupEvents(
      [
        f('Salon', '2026-11-21_11-00-00_Salon_motion.jpg'),
        f('Salon', '2026-11-21_11-00-03_Salon_person.jpg'),
        f('Salon', '2026-11-21_11-00-20_Salon_person.mp4'),
        f('Salon', '2026-11-21_11-30-00_Salon_live.jpg'),
        f('Garage', '2026-11-01_10-00-00_Garage_person.jpg'),
      ],
      now,
    )
    expect(events).toHaveLength(1)
    expect(events[0]).toMatchObject({ dir: 'Salon', kind: 'person', img: 'Salon/2026-11-21_11-00-03_Salon_person.jpg', video: 'Salon/2026-11-21_11-00-20_Salon_person.mp4' })
  })

  it('uses a live snapshot as thumbnail for a video-only event', () => {
    const now = new Date('2026-11-21T12:00:00').getTime()
    const events = groupEvents(
      [f('Piscine', '2026-11-21_11-00-00_Piscine_live.mp4'), f('Piscine', '2026-11-21_11-00-40_Piscine_live.jpg'), f('Piscine', '2026-11-21_11-30-00_Piscine_live.jpg')],
      now,
    )
    expect(events).toHaveLength(1)
    expect(events[0].img).toBe('Piscine/2026-11-21_11-00-40_Piscine_live.jpg')
  })

  it('keeps quiet cameras when a busy one has many events', () => {
    const now = new Date('2026-11-21T12:00:00').getTime()
    const busy = Array.from({ length: 150 }, (_, i) => f('Portail', `2026-11-21_${String(Math.floor(i / 30) + 6).padStart(2, '0')}-${String((i % 30) * 2).padStart(2, '0')}-00_Portail_motion.jpg`))
    const events = groupEvents([...busy, f('Sonnette', '2026-11-18_18-32-23_Sonnette_event.jpg')], now)
    expect(events.some((e) => e.dir === 'Sonnette')).toBe(true)
  })
})

describe('camera buttons', () => {
  const entity = (id: string, state: string) => ({ entity_id: id, state, attributes: {}, last_changed: '', last_updated: '' })
  const gate = { entity: 'cover.gate', name: 'Gate', icon: 'garage_door' }
  const lamp = { entity: 'light.yard', name: 'Yard', icon: 'lightbulb' }

  it('opens a closed gate and closes an open one', () => {
    expect(cameraActionCall(gate, toCameraAction(gate, entity(gate.entity, 'closed')))).toMatchObject({ domain: 'cover', service: 'open_cover' })
    expect(cameraActionCall(gate, toCameraAction(gate, entity(gate.entity, 'open')))).toMatchObject({ service: 'close_cover' })
  })

  it('sends nothing while the gate moves', () => {
    expect(cameraActionCall(gate, toCameraAction(gate, entity(gate.entity, 'opening')))).toBeNull()
  })

  it('switches a light on and off', () => {
    expect(cameraActionCall(lamp, toCameraAction(lamp, entity(lamp.entity, 'off')))).toMatchObject({ service: 'turn_on' })
    expect(cameraActionCall(lamp, toCameraAction(lamp, entity(lamp.entity, 'on')))).toMatchObject({ service: 'turn_off' })
  })
})

describe('doorbell', () => {
  const now = Date.parse('2026-11-21T12:00:00Z')
  const at = (secondsAgo: number) => new Date(now - secondsAgo * 1000).toISOString()

  it('does not ring on the first value seen', () => {
    expect(ringSeen(undefined, at(5), now)).toEqual({ last: at(5), ring: false })
  })
  it('rings when the time of the last ring changes', () => {
    expect(ringSeen(at(600), at(5), now)).toEqual({ last: at(5), ring: true })
  })
  it('does not ring for a ring two minutes old or more', () => {
    expect(ringSeen(at(600), at(121), now).ring).toBe(false)
  })
  it('keeps the last ring while the doorbell is away', () => {
    expect(ringSeen(at(600), 'unavailable', now)).toEqual({ last: at(600), ring: false })
    expect(ringSeen(at(600), undefined, now)).toEqual({ last: at(600), ring: false })
  })
  it('rings for the first press of a doorbell never pressed', () => {
    const { last } = ringSeen(undefined, 'unknown', now)
    expect(ringSeen(last, at(1), now).ring).toBe(true)
  })

  it('shows someone at the door for two minutes', () => {
    expect(doorbellShowing('camera.door', 'camera.door', now - 60e3, now)).toBe(true)
    expect(doorbellShowing('camera.door', 'camera.door', now - 121e3, now)).toBe(false)
    expect(doorbellShowing('camera.yard', 'camera.door', now, now)).toBe(false)
    expect(doorbellShowing(null, undefined, now, now)).toBe(false)
  })
})
