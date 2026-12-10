import { describe, expect, it } from 'vitest'
import { allOffCall, brightnessCall, colorCall, countLit, displayedLevel, hasTints, hueToRgb, sameColor, sameWhite, toggleCall, toLight, whiteCall } from './lights'
import type { HassEntity } from '../ha/types'

const cfg = { id: 'desk', entity: 'light.desk', name: 'Desk', room: 'Office', icon: 'table_lamp' }
const entity = (state: string, attributes: Record<string, unknown> = {}) =>
  ({ entity_id: 'light.desk', state, attributes, last_changed: '', last_updated: '' }) as HassEntity

describe('lights', () => {
  it('converts HA brightness (0–255) to percent', () => {
    expect(toLight(cfg, entity('on', { brightness: 128 })).brightness).toBe(50)
  })

  it('remembers the last brightness while off', () => {
    const before = toLight(cfg, entity('on', { brightness: 230 }))
    const after = toLight(cfg, entity('off'), before)
    expect(after.brightness).toBe(90)
    expect(displayedLevel(after)).toBe(0)
  })

  it('treats an unavailable entity as offline and not lit', () => {
    const light = toLight(cfg, entity('unavailable'))
    expect(light.available).toBe(false)
    expect(countLit([light])).toBe(0)
  })

  it('turns the light off at 0 % and caps at 100 %', () => {
    const light = toLight(cfg, entity('on', { brightness: 200 }))
    expect(brightnessCall(light, 0).service).toBe('turn_off')
    expect(brightnessCall(light, 0.4).data).toEqual({ brightness_pct: 1 })
    expect(brightnessCall(light, 140).data).toEqual({ brightness_pct: 100 })
  })

  it('knows what can only be switched: a switch, a lamp without brightness, or one paddock.yaml says so', () => {
    expect(toLight(cfg, entity('on', { brightness: 128, supported_color_modes: ['brightness'] })).dimmable).toBe(true)
    expect(toLight(cfg, entity('on')).dimmable).toBe(true)
    expect(toLight(cfg, entity('on', { supported_color_modes: ['onoff'] })).dimmable).toBe(false)
    expect(toLight({ ...cfg, dimmable: false }, entity('on', { brightness: 128 })).dimmable).toBe(false)
    expect(toLight({ ...cfg, entity: 'switch.cellar' }, entity('on')).dimmable).toBe(false)
  })

  it('switches what cannot dim, with the service of its own kind', () => {
    const relay = toLight({ ...cfg, entity: 'switch.cellar' }, entity('off'))
    expect(toggleCall(relay)).toEqual({ domain: 'switch', service: 'toggle', target: 'switch.cellar' })
    expect(brightnessCall(relay, 60)).toEqual({ domain: 'switch', service: 'turn_on', target: 'switch.cellar' })
    expect(brightnessCall(relay, 0).service).toBe('turn_off')
    const plain = toLight(cfg, entity('on', { supported_color_modes: ['onoff'] }))
    expect(brightnessCall(plain, 60)).toEqual({ domain: 'light', service: 'turn_on', target: 'light.desk' })
  })

  it('turns lamps and switches off together', () => {
    const lamp = toLight(cfg, entity('on', { brightness: 255 }))
    const relay = toLight({ ...cfg, id: 'c', entity: 'switch.cellar' }, entity('on'))
    expect(allOffCall([lamp, relay])).toEqual({ domain: 'homeassistant', service: 'turn_off', target: ['light.desk', 'switch.cellar'] })
    expect(allOffCall([lamp])?.domain).toBe('light')
  })

  it('turns off only the lights that are lit', () => {
    const on = toLight(cfg, entity('on', { brightness: 255 }))
    const off = toLight({ ...cfg, id: 'b', entity: 'light.b' }, entity('off'))
    expect(allOffCall([on, off])?.target).toEqual(['light.desk'])
    expect(allOffCall([off])).toBeNull()
  })

  it('knows a colour lamp, a lamp of whites, and one with neither', () => {
    const hue = toLight(cfg, entity('on', { supported_color_modes: ['color_temp', 'xy'], color_mode: 'xy', rgb_color: [255, 40, 30] }))
    expect(hue).toMatchObject({ color: true, whites: true, rgb: [255, 40, 30], kelvin: null })
    expect(hasTints(hue)).toBe(true)
    const white = toLight(cfg, entity('on', { supported_color_modes: ['color_temp'], color_mode: 'color_temp', color_temp_kelvin: 2700 }))
    expect(white).toMatchObject({ color: false, whites: true, kelvin: 2700 })
    const plain = toLight(cfg, entity('on', { supported_color_modes: ['brightness'] }))
    expect(hasTints(plain)).toBe(false)
    // a switch never has colours, whatever its attributes say
    expect(hasTints(toLight({ ...cfg, entity: 'switch.cellar' }, entity('on', { supported_color_modes: ['rgb'] })))).toBe(false)
  })

  it('sets a colour or a white with the light service', () => {
    const lamp = toLight(cfg, entity('on', { supported_color_modes: ['rgb', 'color_temp'] }))
    expect(colorCall(lamp, [300, 12.4, -5])).toEqual({ domain: 'light', service: 'turn_on', target: 'light.desk', data: { rgb_color: [255, 12, 0] } })
    expect(whiteCall(lamp, 2700.4)).toEqual({ domain: 'light', service: 'turn_on', target: 'light.desk', data: { color_temp_kelvin: 2700 } })
  })

  it('tells which preset is the current one', () => {
    expect(sameColor([250, 50, 20], [255, 40, 30])).toBe(true)
    expect(sameColor([40, 90, 255], [255, 40, 30])).toBe(false)
    expect(sameColor(null, [255, 40, 30])).toBe(false)
    expect(sameWhite(2850, 2700)).toBe(true)
    expect(sameWhite(null, 2700)).toBe(false)
  })

  it('turns a hue into a full colour', () => {
    expect(hueToRgb(0)).toEqual([255, 0, 0])
    expect(hueToRgb(120)).toEqual([0, 255, 0])
    expect(hueToRgb(240)).toEqual([0, 0, 255])
    expect(hueToRgb(-60)).toEqual([255, 0, 255])
  })
})
