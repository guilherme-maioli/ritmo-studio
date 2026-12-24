import { createClient } from '@supabase/supabase-js'

const url = import.meta.env.VITE_SUPABASE_URL as string | undefined
const key = import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY as string | undefined
export const isConfigured = Boolean(url && key?.startsWith('sb_publishable_'))
export const db = createClient(url || 'http://localhost', key || 'missing')

export type Category = 'lightroom' | 'photoshop' | 'other'
export type Kind = Category | 'processing' | 'idle'
export type Employee = { id: string; name: string; active: boolean }
export type Device = {
  id: string; employee_id: string; name: string
  agent_version: string | null; last_seen_at: string | null; revoked_at: string | null
}
export type Settings = { time_zone: string; upload_interval_minutes: number }
export type Totals = Record<Kind, number>
/** Measured across the kinds above, so never add these to them. */
export type Extras = { screen: number; mouse: number }
export type DayRow = Totals & Extras & { employee_id: string; day: string }
export type AppRow = { app_id: string; app_name: string; category: Category; seconds: number }
export type KnownApp = { app_id: string; app_name: string; category: Category }
export type SiteRow = { site: string | null; seconds: number }
export type KnownSite = { site: string; name: string }
export type Block = { app_name: string; site: string | null; category: Category; state: 'active' | 'idle' | 'processing'; started_at: string; ended_at: string }

export type Latest = {
  device_id: string; employee_id: string; last_seen_at: string | null
  app_name: string | null; state: Block['state'] | null; ended_at: string | null; last_active_at: string | null
}

export const KINDS: Kind[] = ['lightroom', 'photoshop', 'other', 'processing', 'idle']

export const kindOf = (b: Block): Kind => (b.state === 'active' ? b.category : b.state)
export const activeOf = (t: Totals) => t.lightroom + t.photoshop + t.other
export const totalOf = (t: Totals) => KINDS.reduce((sum, k) => sum + t[k], 0)

export function sumRows(rows: Totals[]): Totals {
  const sum: Totals = { lightroom: 0, photoshop: 0, other: 0, processing: 0, idle: 0 }
  for (const row of rows) for (const key of KINDS) sum[key] += row[key]
  return sum
}

export const sumExtras = (rows: Extras[]): Extras =>
  rows.reduce((sum, r) => ({ screen: sum.screen + r.screen, mouse: sum.mouse + r.mouse }), { screen: 0, mouse: 0 })

/** Joins the agent's short segments back into continuous blocks for display. */
export function mergeBlocks(blocks: Block[]): Block[] {
  const merged: Block[] = []
  for (const b of blocks) {
    const last = merged.at(-1)
    if (last && last.app_name === b.app_name && last.site === b.site && last.state === b.state &&
        Math.abs(Date.parse(b.started_at) - Date.parse(last.ended_at)) < 2000) last.ended_at = b.ended_at
    else merged.push({ ...b })
  }
  return merged
}

/** The site name in an address the admin typed or pasted, or null. Same rules as Site.swift. */
export function siteOf(address: string): string | null {
  const host = address.trim().toLowerCase().replace(/^https?:\/\//, '').split(/[/?#\\]/)[0]!.split('@').at(-1)!
    .split(':')[0]!.replace(/\.$/, '').replace(/^www\./, '')
  return /^[a-z0-9_]([a-z0-9._-]{0,251}[a-z0-9_])?$/.test(host) ? host : null
}

const STALE_AFTER_MS = 2 * 24 * 3600 * 1000
/** An active Mac that has not reported for 2 days: its missing hours are unknown, not zero. */
export const isStale = (d: Device, now = Date.now()) =>
  !d.revoked_at && d.last_seen_at !== null && now - Date.parse(d.last_seen_at) > STALE_AFTER_MS

/** From most to least telling. `away`: the Mac reports, but nobody is using it. `silent`: nothing is known. */
const STATUSES = ['active', 'processing', 'idle', 'away', 'silent'] as const
export type Status = (typeof STATUSES)[number]

const MINUTE = 60 * 1000
/** An upload lacks the open segment (5 min) and the time not yet known to be idle (5 min). */
const UNSENT_MS = 11 * MINUTE
/** Room for a slow upload or a few retries before a Mac counts as silent. */
const LATE_MS = 10 * MINUTE

export function statusOf(l: Latest, uploadMinutes: number, now = Date.now()): Status {
  if (!l.last_seen_at || now - Date.parse(l.last_seen_at) > uploadMinutes * MINUTE + LATE_MS) return 'silent'
  if (!l.state || !l.ended_at || Date.parse(l.last_seen_at) - Date.parse(l.ended_at) > UNSENT_MS) return 'away'
  return l.state
}

/** One status per person: with several Macs, the most telling one, then the most recent. */
export function currentStatus(macs: Latest[], uploadMinutes: number, now = Date.now()): (Latest & { status: Status }) | undefined {
  return macs.map((l) => ({ ...l, status: statusOf(l, uploadMinutes, now) }))
    .sort((a, b) => STATUSES.indexOf(a.status) - STATUSES.indexOf(b.status)
      || Date.parse(b.last_seen_at ?? '1970-01-01') - Date.parse(a.last_seen_at ?? '1970-01-01'))[0]
}

export async function must<T>(query: PromiseLike<{ data: T | null; error: { message: string } | null }>): Promise<T> {
  const { data, error } = await query
  if (error) throw new Error(error.message)
  return data as T
}

export async function loadStudio() {
  const [admins, employees, devices, settings] = await Promise.all([
    must<{ user_id: string }[]>(db.from('admins').select('user_id')),
    must<Employee[]>(db.from('employees').select('id, name, active').order('name')),
    must<Device[]>(db.from('devices').select('id, employee_id, name, agent_version, last_seen_at, revoked_at').order('name')),
    must<Settings[]>(db.from('settings').select('time_zone, upload_interval_minutes')),
  ])
  return { isAdmin: admins.length > 0, employees, devices, settings: settings[0] ?? { time_zone: 'UTC', upload_interval_minutes: 10 } }
}
export type Studio = Awaited<ReturnType<typeof loadStudio>>

export const dailySummary = (from: string, to: string) =>
  must<DayRow[]>(db.rpc('daily_summary', { p_from: from, p_to: to }))

export const latestActivity = () => must<Latest[]>(db.rpc('latest_activity'))

export const topApps = (employee: string, from: string, to: string) =>
  must<AppRow[]>(db.rpc('top_apps', { p_employee_id: employee, p_from: from, p_to: to }))

export const topSites = (employee: string, from: string, to: string) =>
  must<SiteRow[]>(db.rpc('top_sites', { p_employee_id: employee, p_from: from, p_to: to }))

export async function dayTimeline(employee: string, day: string): Promise<Block[]> {
  const size = 1000 // the API returns at most this many rows at a time
  const all: Block[] = []
  for (let start = 0; ; start += size) {
    const page = await must<Block[]>(db.rpc('day_timeline', { p_employee_id: employee, p_day: day }).range(start, start + size - 1))
    all.push(...page)
    if (page.length < size) return mergeBlocks(all)
  }
}
