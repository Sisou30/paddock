import { describe, expect, it } from 'vitest'
import { linkAsked, linkPage, linkReturn, takeLink } from './link'

const multi = { name: 'Cabin', others: [{ name: 'Home', url: 'http://homeassistant.local:8123' }] }
const from = encodeURIComponent('http://homeassistant.local:8123')

describe('a home asking to watch this one', () => {
  it('is sent to the other home with what it asked and where it comes from', () => {
    const page = new URL(linkPage('https://cabin.example.org', 'n1', 'http://homeassistant.local:8123'))
    expect(page.pathname).toBe('/local/paddock.html')
    expect(Object.fromEntries(page.searchParams)).toEqual({ visit: '1', link: 'n1', from: 'http://homeassistant.local:8123' })
  })

  it('is recognised when paddock.yaml declares the address it comes from', () => {
    expect(linkAsked(`?link=n1&from=${from}`, multi)).toEqual({ nonce: 'n1', home: { name: 'Home', url: 'http://homeassistant.local:8123' } })
  })

  it('is refused from any other address: nothing may be sent there', () => {
    expect(linkAsked(`?link=n1&from=${encodeURIComponent('https://thief.example.org')}`, multi)).toBe('unknown')
    expect(linkAsked(`?link=n1&from=${from}`, undefined)).toBe('unknown')
  })

  it('is nothing on an ordinary visit', () => {
    expect(linkAsked('?visit=1', multi)).toBeNull()
  })
})

describe('the token on its way back', () => {
  const asked = JSON.stringify({ nonce: 'n1', url: 'https://cabin.example.org' })
  const hash = (url: string) => new URL(url).hash

  it('travels after the #, which no server is sent', () => {
    const back = new URL(linkReturn('http://homeassistant.local:8123', 'to.k+en', 'n1'))
    expect(back.pathname).toBe('/local/paddock.html')
    expect(back.search).toBe('')
    expect(takeLink(back.hash, asked)).toEqual({ url: 'https://cabin.example.org', token: 'to.k+en' })
  })

  it('is dropped when this device did not just ask for it', () => {
    expect(takeLink(hash(linkReturn('http://homeassistant.local:8123', 't', 'n2')), asked)).toBeNull()
    expect(takeLink(hash(linkReturn('http://homeassistant.local:8123', 't', 'n1')), null)).toBeNull()
    expect(takeLink('#pd_link=t&pd_nonce=n1', '{broken')).toBeNull()
    expect(takeLink('#settings', asked)).toBeNull()
  })
})
