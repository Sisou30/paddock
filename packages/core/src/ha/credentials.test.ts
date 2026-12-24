import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { loadOtherCredentials, saveOtherCredentials } from './credentials'

describe('the token of the other home', () => {
  beforeEach(() => {
    const stored = new Map<string, string>()
    vi.stubGlobal('localStorage', { getItem: (k: string) => stored.get(k) ?? null, setItem: (k: string, v: string) => void stored.set(k, v) })
  })
  afterEach(() => vi.unstubAllGlobals())

  it('is kept apart from the credentials of this home', () => {
    saveOtherCredentials({ url: 'https://cabin.example.org', token: 't' })
    expect(loadOtherCredentials('https://cabin.example.org')).toEqual({ url: 'https://cabin.example.org', token: 't' })
    expect(localStorage.getItem('ha_token')).toBeNull()
  })

  it('is never given for another address than the one it was made at', () => {
    saveOtherCredentials({ url: 'https://cabin.example.org', token: 't' })
    expect(loadOtherCredentials('https://barn.example.org')).toBeNull()
    expect(loadOtherCredentials('http://cabin.example.org')).toBeNull()
  })

  it('is null when there is none or what is kept cannot be read', () => {
    expect(loadOtherCredentials('https://cabin.example.org')).toBeNull()
    localStorage.setItem('paddock_other', '{broken')
    expect(loadOtherCredentials('https://cabin.example.org')).toBeNull()
  })
})
