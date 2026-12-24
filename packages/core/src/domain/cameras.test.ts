import { describe, expect, it } from 'vitest'
import { cameraActionCall, groupEvents, toCameraAction, cameraGroups, folderGroup, inGroup, shownGroup } from './cameras'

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

describe('camera groups', () => {
  const list = [
    { entity: 'camera.front_door', name: 'Front door', group: 'Home' },
    { entity: 'camera.back_terrace', name: 'Back terrace', group: 'Home' },
    { entity: 'camera.cabin_gate', name: 'Gate', group: 'Cabin' },
    { entity: 'camera.shed', name: 'Shed' },
  ]

  it('names the groups once, in the order of the list', () => {
    expect(cameraGroups(list)).toEqual(['Home', 'Cabin'])
    expect(cameraGroups([list[3]])).toEqual([])
  })

  it('opens on the default group, on every camera without one or with one nobody carries', () => {
    expect(shownGroup(['Home', 'Cabin'], null, 'Cabin')).toBe('Cabin')
    expect(shownGroup(['Home', 'Cabin'], null)).toBe('')
    expect(shownGroup(['Home', 'Cabin'], null, 'Office')).toBe('')
    expect(shownGroup([], null, 'Home')).toBe('')
  })

  it('keeps what was touched, "every camera" included', () => {
    expect(shownGroup(['Home', 'Cabin'], 'Home', 'Cabin')).toBe('Home')
    expect(shownGroup(['Home', 'Cabin'], '', 'Cabin')).toBe('')
  })

  it('keeps only the cameras of the group, all of them without one', () => {
    expect(inGroup(list, 'Cabin').map((c) => c.name)).toEqual(['Gate'])
    expect(inGroup(list, '')).toHaveLength(4)
  })

  it('finds the group of a folder of recordings by the camera name or entity', () => {
    expect(folderGroup('Back_terrace', list)).toBe('Home')
    expect(folderGroup('cabin_gate', list)).toBe('Cabin')
    expect(folderGroup('Porte_d_entrée', [{ entity: 'camera.a', name: 'Porte d’entrée', group: 'Home' }])).toBe('Home')
    expect(folderGroup('Somewhere', list)).toBeUndefined()
  })
})
