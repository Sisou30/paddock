import { describe, expect, it } from 'vitest'
import { barScreens, movePinned, navigation, togglePinned } from './navigation'

const SCREENS = ['home', 'lights', 'covers', 'heating', 'cinema', 'music', 'energy', 'cameras', 'automations']

describe('navigation', () => {
  it('puts the first five screens in the bar when paddock.yaml says nothing', () => {
    expect(navigation(SCREENS, undefined)).toEqual({ main: ['home', 'lights', 'covers', 'heating', 'cinema'], more: ['music', 'energy', 'cameras', 'automations'] })
  })

  it('follows paddock.yaml, and never shows a screen the home does not have', () => {
    const nav = navigation(SCREENS, { main: ['home', 'cameras', 'gaming', 'lights'], more: ['energy', 'gaming', 'music'] })
    expect(nav.main).toEqual(['home', 'cameras', 'lights'])
    // what `more` leaves out still comes after: no screen is lost
    expect(nav.more).toEqual(['energy', 'music', 'covers', 'heating', 'cinema', 'automations'])
  })

  it('takes the screens chosen on a screen over paddock.yaml', () => {
    expect(navigation(SCREENS, { main: ['home'] }, ['lights', 'home']).main).toEqual(['lights', 'home'])
  })

  it('always keeps one screen in the bar, and takes as many as the home wants', () => {
    expect(navigation(SCREENS, { main: ['gaming'] }).main).toEqual(['home'])
    expect(navigation(SCREENS, { main: SCREENS })).toEqual({ main: SCREENS, more: [] })
  })
})

describe('the bar', () => {
  const nav = navigation(SCREENS, undefined)
  it('shows a screen opened from ⋯ at its end while it is open', () => {
    expect(barScreens(nav, 'lights')).toEqual(nav.main)
    expect(barScreens(nav, 'energy')).toEqual([...nav.main, 'energy'])
  })

  it('pins and unpins, never the last one, with no limit unless one is given', () => {
    expect(togglePinned(['home', 'lights'], 'lights')).toEqual(['home'])
    expect(togglePinned(['home'], 'home')).toEqual(['home'])
    expect(togglePinned(['home'], 'energy')).toEqual(['home', 'energy'])
    expect(togglePinned(SCREENS.slice(0, -1), 'automations')).toEqual(SCREENS)
    expect(togglePinned(['home', 'lights'], 'energy', 2)).toEqual(['home', 'lights'])
  })

  it('moves a pinned screen one place', () => {
    expect(movePinned(['home', 'lights', 'covers'], 'covers', -1)).toEqual(['home', 'covers', 'lights'])
    expect(movePinned(['home', 'lights'], 'home', -1)).toEqual(['home', 'lights'])
  })
})

describe('the phone', () => {
  it('has its own tabs, from navigation.phone or the first four screens, as many as wanted', () => {
    expect(navigation(SCREENS, undefined, null, 'phone').main).toEqual(['home', 'lights', 'covers', 'heating'])
    const nav = navigation(SCREENS, { main: ['home', 'energy'], phone: ['home', 'cameras', 'lights'] }, null, 'phone')
    expect(nav.main).toEqual(['home', 'cameras', 'lights'])
    expect(nav.more).not.toContain('cameras')
    expect(navigation(SCREENS, { phone: SCREENS }, null, 'phone').main).toEqual(SCREENS)
    expect(togglePinned(['home', 'lights', 'covers', 'heating'], 'energy')).toHaveLength(5)
  })
})
