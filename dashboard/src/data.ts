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
export type Block = { app_name: string; category: Category; state: 'active' | 'idle' | 'processing'; started_at: string; ended_at: string }

export const KINDS: { key: Kind; label: string }[] = [
  { key: 'lightroom', label: 'Lightroom' },
  { key: 'photoshop', label: 'Photoshop' },
  { key: 'other', label: 'Other apps' },
  { key: 'processing', label: 'Processing' },
  { key: 'idle', label: 'Idle' },
]

export const kindOf = (b: Block): Kind => (b.state === 'active' ? b.category : b.state)
export const activeOf = (t: Totals) => t.lightroom + t.photoshop + t.other
export const totalOf = (t: Totals) => KINDS.reduce((sum, k) => sum + t[k.key], 0)

export function sumRows(rows: Totals[]): Totals {
  const sum: Totals = { lightroom: 0, photoshop: 0, other: 0, processing: 0, idle: 0 }
  for (const row of rows) for (const { key } of KINDS) sum[key] += row[key]
  return sum
}

export const sumExtras = (rows: Extras[]): Extras =>
  rows.reduce((sum, r) => ({ screen: sum.screen + r.screen, mouse: sum.mouse + r.mouse }), { screen: 0, mouse: 0 })

/** Joins the agent's short segments back into continuous blocks for display. */
export function mergeBlocks(blocks: Block[]): Block[] {
  const merged: Block[] = []
  for (const b of blocks) {
    const last = merged.at(-1)
    if (last && last.app_name === b.app_name && last.state === b.state &&
        Math.abs(Date.parse(b.started_at) - Date.parse(last.ended_at)) < 2000) last.ended_at = b.ended_at
    else merged.push({ ...b })
  }
  return merged
}

const STALE_AFTER_MS = 2 * 24 * 3600 * 1000
/** An active Mac that has not reported for 2 days: its missing hours are unknown, not zero. */
export const isStale = (d: Device, now = Date.now()) =>
  !d.revoked_at && d.last_seen_at !== null && now - Date.parse(d.last_seen_at) > STALE_AFTER_MS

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

export const topApps = (employee: string, from: string, to: string) =>
  must<AppRow[]>(db.rpc('top_apps', { p_employee_id: employee, p_from: from, p_to: to }))

export async function dayTimeline(employee: string, day: string): Promise<Block[]> {
  const size = 1000 // the API returns at most this many rows at a time
  const all: Block[] = []
  for (let start = 0; ; start += size) {
    const page = await must<Block[]>(db.rpc('day_timeline', { p_employee_id: employee, p_day: day }).range(start, start + size - 1))
    all.push(...page)
    if (page.length < size) return mergeBlocks(all)
  }
}
