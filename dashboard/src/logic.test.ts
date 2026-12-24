import { afterEach, describe, expect, it } from 'vitest'
import { type Block, type Device, type Latest, activeOf, currentStatus, isStale, mergeBlocks, siteOf, statusOf, sumExtras, sumRows, totalOf } from './data'
import { ago, comparison, daysIn, duration, oldestDay, rangeLabel, rangeOf, shift, today } from './dates'
import { detect, dictionaries, setLang } from './i18n'

describe('dates', () => {
  it('uses the studio day, not the computer day', () => {
    const now = new Date('2026-12-24T02:00:00Z')
    expect(today('America/Sao_Paulo', now)).toBe('2026-12-23')
    expect(today('Asia/Tokyo', now)).toBe('2026-12-24')
  })
  it('starts weeks on Monday, also for a Sunday', () => {
    expect(rangeOf('week', '2026-12-27')).toEqual({ from: '2026-12-21', to: '2026-12-27' })
    expect(rangeOf('week', '2026-12-21').from).toBe('2026-12-21')
  })
  it('handles month lengths and year ends', () => {
    expect(shift('day', '2028-02-28', 1)).toBe('2028-02-29')
    expect(shift('week', '2026-12-31', 1)).toBe('2027-01-04')
    expect(daysIn(rangeOf('week', '2026-12-31'))).toHaveLength(7)
  })
  it('keeps 15 days, counting today', () => {
    expect(daysIn({ from: oldestDay('2026-12-24'), to: '2026-12-24' })).toHaveLength(15)
  })
  it('compares finished days only', () => {
    expect(comparison('week', '2026-12-24', '2026-12-24')).toEqual({
      now: { from: '2026-12-21', to: '2026-12-23' }, before: { from: '2026-12-14', to: '2026-12-16' } })
    expect(comparison('week', '2026-12-21', '2026-12-21')).toBeNull()
    expect(comparison('day', '2026-12-24', '2026-12-24')).toBeNull()
    expect(comparison('day', '2026-12-16', '2026-12-24')?.before).toEqual({ from: '2026-12-15', to: '2026-12-15' })
  })
  it('never compares with days that are already deleted', () => {
    expect(comparison('week', '2026-12-16', '2026-12-24')).toBeNull()
    expect(comparison('day', '2026-12-10', '2026-12-24')).toBeNull()
    expect(comparison('week', '2026-12-27', '2026-12-27')?.before.from).toBe('2026-12-14')
  })
  it('formats durations', () => {
    expect(duration(0)).toBe('0m')
    expect(duration(3599)).toBe('1h 00m')
    expect(duration(3900)).toBe('1h 05m')
    expect(ago('2026-12-20T00:00:00Z', Date.parse('2026-12-24T00:00:00Z'))).toBe('4 days ago')
  })
})

describe('data', () => {
  const block = (from: string, to: string, app_name = 'A', state: Block['state'] = 'active'): Block =>
    ({ app_name, site: null, category: 'other', state, started_at: `2026-12-24T${from}Z`, ended_at: `2026-12-24T${to}Z` })
  it('joins touching blocks only', () => {
    const merged = mergeBlocks([block('10:00:00', '10:05:00'), block('10:05:00', '10:08:00'),
      block('10:08:00', '10:09:00', 'B'), block('11:00:00', '11:01:00', 'B'), block('11:01:00', '11:02:00', 'B', 'idle')])
    expect(merged.map((b) => b.ended_at.slice(11, 16))).toEqual(['10:08', '10:09', '11:01', '11:02'])
  })
  it('keeps different websites apart', () => {
    const a = { ...block('10:00:00', '10:05:00', 'Chrome'), site: 'WhatsApp' }
    const b = { ...block('10:05:00', '10:06:00', 'Chrome'), site: 'Halora' }
    expect(mergeBlocks([a, b])).toHaveLength(2)
    expect(mergeBlocks([a, { ...b, site: 'WhatsApp' }])).toHaveLength(1)
  })
  it('reduces a pasted address to its site', () => {
    expect(siteOf(' https://www.Halora.example:443/photos?id=1 ')).toBe('halora.example')
    expect(siteOf('web.whatsapp.com')).toBe('web.whatsapp.com')
    expect(siteOf('not a site')).toBeNull()
    expect(siteOf('')).toBeNull()
  })
  it('does not count processing or idle as active', () => {
    const t = sumRows([{ lightroom: 1, photoshop: 2, other: 3, processing: 50, idle: 70 }, { lightroom: 1, photoshop: 0, other: 0, processing: 0, idle: 0 }])
    expect(activeOf(t)).toBe(7)
  })
  it('keeps screen and mouse time out of the other totals', () => {
    const row = { lightroom: 60, photoshop: 0, other: 0, processing: 30, idle: 10, screen: 70, mouse: 25 }
    expect(totalOf(sumRows([row, row]))).toBe(200)
    expect(sumExtras([row, row])).toEqual({ screen: 140, mouse: 50 })
  })
  it('flags Macs silent for two days, except revoked or never connected', () => {
    const now = Date.parse('2026-12-24T00:00:00Z')
    const d: Device = { id: '', employee_id: '', name: '', agent_version: null, last_seen_at: '2026-12-21T00:00:00Z', revoked_at: null }
    expect(isStale(d, now)).toBe(true)
    expect(isStale({ ...d, revoked_at: '2026-12-22T00:00:00Z' }, now)).toBe(false)
    expect(isStale({ ...d, last_seen_at: null }, now)).toBe(false)
    expect(isStale({ ...d, last_seen_at: '2026-12-23T00:00:00Z' }, now)).toBe(false)
  })
})

describe('status', () => {
  const now = Date.parse('2026-12-24T12:00:00Z')
  const ago = (minutes: number) => new Date(now - minutes * 60000).toISOString()
  const mac = (seen: number | null, ended: number | null, state: Latest['state'] = 'active'): Latest => ({
    device_id: '', employee_id: '', app_name: 'A', state: ended === null ? null : state,
    last_seen_at: seen === null ? null : ago(seen), ended_at: ended === null ? null : ago(ended), last_active_at: null })
  it('keeps a working person active until the next upload', () => {
    expect(statusOf(mac(0, 10), 10, now)).toBe('active')
    expect(statusOf(mac(10, 20), 10, now)).toBe('active')
    expect(statusOf(mac(60, 70), 60, now)).toBe('active')
    expect(statusOf(mac(1, 2, 'idle'), 10, now)).toBe('idle')
  })
  it('tells an unused Mac from one that stopped reporting', () => {
    expect(statusOf(mac(0, 12), 10, now)).toBe('away')
    expect(statusOf(mac(0, null), 10, now)).toBe('away')
    expect(statusOf(mac(21, 21), 10, now)).toBe('silent')
    expect(statusOf(mac(null, null), 10, now)).toBe('silent')
  })
  it('shows the Mac in use when a person has several', () => {
    expect(currentStatus([mac(1, 90), mac(5, 6), mac(200, 200)], 10, now)?.status).toBe('active')
    expect(currentStatus([mac(300, 300), mac(200, 200)], 10, now)?.last_seen_at).toBe(ago(200))
    expect(currentStatus([], 10, now)).toBeUndefined()
  })
})

describe('languages', () => {
  afterEach(() => setLang('en'))
  it('follows the browser, with English as the fallback', () => {
    expect(detect(['pt-PT', 'en'])).toBe('pt-BR')
    expect(detect(['fr-FR', 'es-419', 'en'])).toBe('es')
    expect(detect(['ja'])).toBe('en')
    expect(detect([])).toBe('en')
  })
  it('formats dates and times in the chosen language', () => {
    setLang('pt-BR')
    expect(rangeLabel('day', '2026-12-24')).toContain('dez')
    expect(duration(3900)).toBe('1h 05min')
    setLang('es')
    expect(rangeLabel('day', '2026-12-24')).toContain('dic')
    expect(ago('2026-12-23T23:00:00Z', Date.parse('2026-12-24T00:00:00Z'))).toBe('hace 1 h')
  })
  it('keeps every {placeholder} in every language', () => {
    const slots = (text: unknown) => (typeof text === 'string' ? (text.match(/\{\w+\}/g) ?? []) : [])
    for (const texts of Object.values(dictionaries))
      for (const [key, english] of Object.entries(dictionaries.en)) expect(slots(texts[key as keyof typeof texts]), key).toEqual(slots(english))
  })
})
