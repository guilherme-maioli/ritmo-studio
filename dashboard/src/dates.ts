import { t } from './i18n'

// Days are 'YYYY-MM-DD' strings in the studio's time zone, so no local-time surprises.
export type Period = 'day' | 'week' | 'month'
export type Range = { from: string; to: string }

const parse = (day: string) => new Date(day + 'T00:00:00Z')
const format = (d: Date) => d.toISOString().slice(0, 10)

export function today(timeZone: string, now = new Date()): string {
  return new Intl.DateTimeFormat('en-CA', { timeZone, year: 'numeric', month: '2-digit', day: '2-digit' }).format(now)
}

export function addDays(day: string, n: number): string {
  const d = parse(day)
  d.setUTCDate(d.getUTCDate() + n)
  return format(d)
}

export function rangeOf(period: Period, day: string): Range {
  if (period === 'day') return { from: day, to: day }
  const d = parse(day)
  if (period === 'week') {
    const from = addDays(day, -((d.getUTCDay() + 6) % 7)) // Monday
    return { from, to: addDays(from, 6) }
  }
  const y = d.getUTCFullYear()
  const m = d.getUTCMonth()
  return { from: format(new Date(Date.UTC(y, m, 1))), to: format(new Date(Date.UTC(y, m + 1, 0))) }
}

/** A day inside the next (+1) or previous (-1) period. */
export function shift(period: Period, day: string, by: 1 | -1): string {
  const { from, to } = rangeOf(period, day)
  return by === 1 ? addDays(to, 1) : addDays(from, -1)
}

export function daysIn({ from, to }: Range): string[] {
  const days: string[] = []
  for (let d = from; d <= to; d = addDays(d, 1)) days.push(d)
  return days
}

/**
 * Two equally long ranges to compare: this period's finished days and the same days of the
 * previous period. Today is left out because it is still running. Null when no day has finished.
 */
export function comparison(period: Period, day: string, todayDay: string): { now: Range; before: Range } | null {
  const current = rangeOf(period, day)
  const previous = rangeOf(period, shift(period, day, -1))
  if (todayDay > current.to) return { now: current, before: previous }
  if (todayDay <= current.from) return null
  const now = { from: current.from, to: addDays(todayDay, -1) }
  const cut = addDays(previous.from, daysIn(now).length - 1)
  return { now, before: { from: previous.from, to: cut < previous.to ? cut : previous.to } }
}

export function label(day: string, options: Intl.DateTimeFormatOptions): string {
  return new Intl.DateTimeFormat(t.dateLocale, { ...options, timeZone: 'UTC' }).format(parse(day))
}

export function rangeLabel(period: Period, day: string): string {
  if (period === 'month') return label(day, { month: 'long', year: 'numeric' })
  const full = { day: 'numeric', month: 'short', year: 'numeric' } as const
  if (period === 'day') return label(day, { weekday: 'short', ...full })
  const { from, to } = rangeOf(period, day)
  return `${label(from, { day: 'numeric', month: 'short' })} – ${label(to, full)}`
}

export function duration(seconds: number): string {
  const minutes = Math.round(seconds / 60)
  const h = Math.floor(minutes / 60)
  return h ? `${h}h ${String(minutes % 60).padStart(2, '0')}${t.minuteUnit}` : `${minutes}${t.minuteUnit}`
}

export function ago(iso: string, now = Date.now()): string {
  const minutes = Math.max(0, Math.floor((now - Date.parse(iso)) / 60000))
  if (minutes < 2) return t.justNow
  if (minutes < 60) return t.minutesAgo(minutes)
  const hours = Math.floor(minutes / 60)
  if (hours < 48) return t.hoursAgo(hours)
  return t.daysAgo(Math.floor(hours / 24))
}
