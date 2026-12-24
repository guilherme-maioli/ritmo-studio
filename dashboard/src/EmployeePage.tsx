import { useState } from 'react'
import { type Block, type Studio, KINDS, activeOf, dailySummary, dayTimeline, kindOf, sumExtras, sumRows, topApps, topSites, totalOf } from './data'
import { type Period, daysIn, duration, label, rangeOf } from './dates'
import { t } from './i18n'
import { ErrorNote, Legend, TotalsTip, fill, hourLabel, hourTicks, useLoad, useTip } from './ui'

export function EmployeePage({ studio, id, period, day, today }: { studio: Studio; id: string; period: Period; day: string; today: string }) {
  const employee = studio.employees.find((e) => e.id === id)
  const range = rangeOf(period, day)
  const [picked, setPicked] = useState<string | null>(null)
  const { data, error, loading } = useLoad(async () => {
    const [rows, apps, sites] = await Promise.all([dailySummary(range.from, range.to), topApps(id, range.from, range.to), topSites(id, range.from, range.to)])
    return { rows: rows.filter((r) => r.employee_id === id), apps, sites }
  }, [id, range.from, range.to])
  const tip = useTip()

  if (!employee) return <p className="note">{fill(t.noSuchEmployee, { overview: <a href="#/">{t.overview}</a> })}</p>
  if (!data) return error ? <ErrorNote message={error} /> : <p className="note">{t.loading}</p>

  const days = daysIn(range)
  const byDay = new Map(data.rows.map((r) => [r.day, r]))
  const sum = sumRows(data.rows)
  const extras = sumExtras(data.rows)
  const ticks = hourTicks(Math.max(...data.rows.map(totalOf), 0))
  const max = ticks.at(-1)! * 3600
  const inRange = (d: string | null): d is string => d !== null && d >= range.from && d <= range.to
  const latest = data.rows.map((r) => r.day).sort().at(-1)
  const shown = inRange(picked) ? picked : latest ?? (inRange(today) ? today : range.from)
  const maxSite = Math.max(...data.sites.map((s) => s.seconds), 1)
  const maxApp = Math.max(...data.apps.map((a) => a.seconds), 1)

  return (
    <div className={loading ? 'reloading' : ''}>
      <ErrorNote message={error} />
      <p className="crumb"><a href="#/">{t.overview}</a> / {employee.name}</p>
      <div className="tiles">
        <div className="card tile"><span>{t.active}</span><strong>{duration(activeOf(sum))}</strong></div>
        <div className="card tile"><span>{t.averagePerDay}</span><strong>{duration(data.rows.length ? activeOf(sum) / data.rows.length : 0)}</strong></div>
        <div className="card tile"><span>{t.kinds.processing}</span><strong>{duration(sum.processing)}</strong></div>
        <div className="card tile"><span>{t.kinds.idle}</span><strong>{duration(sum.idle)}</strong></div>
        <div className="card tile"><span>{t.screenTime}</span><strong>{duration(extras.screen)}</strong></div>
        <div className="card tile"><span>{t.mouseMoving}</span><strong>{duration(extras.mouse)}</strong></div>
      </div>
      {period !== 'day' && (
        <section className="card">
          <h2>{t.hoursPerDay}</h2>
          <Legend />
          <div className="columns">
            <div className="yaxis">{ticks.map((h) => <span key={h} style={{ bottom: `${(h * 3600 / max) * 100}%` }}>{hourLabel(h)}</span>)}</div>
            <div className="plot">
              {ticks.map((h) => <span key={h} className="hgrid" style={{ bottom: `${(h * 3600 / max) * 100}%` }} />)}
              {days.map((d, i) => {
                const row = byDay.get(d)
                const name = label(d, { weekday: 'short', day: 'numeric', month: 'short' })
                return (
                  <button key={d} type="button" className={d === shown ? 'column shown' : 'column'} onClick={() => setPicked(d)}
                    aria-label={row ? t.activeLabel(name, duration(activeOf(row))) : t.noDataLabel(name)}
                    {...tip.show(row ? <TotalsTip title={name} totals={row} /> : <p>{t.noDataLabel(name)}</p>)}>
                    <span className="vstack" style={{ height: row ? `${(totalOf(row) / max) * 100}%` : 0 }}>
                      {row && KINDS.filter((k) => row[k] > 0).map((k) => <i key={k} className={`fill ${k}`} style={{ flexGrow: row[k] }} />)}
                    </span>
                    <span className="day">{period === 'week' ? label(d, { weekday: 'short', day: 'numeric' }) : i % 5 === 0 ? label(d, { day: 'numeric' }) : ''}</span>
                  </button>
                )
              })}
            </div>
          </div>
          {tip.node}
          <details>
            <summary>{t.showTable}</summary>
            <table>
              <thead><tr><th>{t.day}</th><th className="n">{t.active}</th>{KINDS.map((k) => <th key={k} className="n">{t.kinds[k]}</th>)}<th className="n">{t.screenTime}</th><th className="n">{t.mouseMoving}</th></tr></thead>
              <tbody>{data.rows.map((r) => (
                <tr key={r.day}><td>{label(r.day, { weekday: 'short', day: 'numeric', month: 'short' })}</td><td className="n"><b>{duration(activeOf(r))}</b></td>
                  {KINDS.map((k) => <td key={k} className="n">{duration(r[k])}</td>)}
                  <td className="n">{duration(r.screen)}</td><td className="n">{duration(r.mouse)}</td></tr>
              ))}</tbody>
            </table>
          </details>
        </section>
      )}
      <Timeline id={id} day={shown} timeZone={studio.settings.time_zone} pickable={period !== 'day'} />
      <section className="card">
        <h2>{t.topApps}</h2>
        {data.apps.length === 0 && <p className="empty">{t.noDataPeriod}</p>}
        <div className="bars apps">
          {data.apps.map((a) => (
            <div className="bar-row" key={a.app_id}>
              <span>{a.app_name}</span>
              <div className="track"><div className="stack" style={{ width: `${(a.seconds / maxApp) * 82}%` }}><i className={`fill ${a.category}`} style={{ flexGrow: 1 }} /></div>
                <span className="value">{duration(a.seconds)}</span></div>
            </div>
          ))}
        </div>
      </section>
      <section className="card">
        <h2>{t.websites}</h2>
        <p className="hint">{t.websitesHelp}</p>
        {data.sites.length === 0 && <p className="empty">{t.noDataPeriod}</p>}
        <div className="bars apps">
          {data.sites.map((s) => (
            <div className="bar-row" key={s.site ?? ''}>
              <span>{s.site ?? t.unknownSite}</span>
              <div className="track"><div className="stack" style={{ width: `${(s.seconds / maxSite) * 82}%` }}><i className="fill other" style={{ flexGrow: 1 }} /></div>
                <span className="value">{duration(s.seconds)}</span></div>
            </div>
          ))}
        </div>
      </section>
    </div>
  )
}

function Timeline({ id, day, timeZone, pickable }: { id: string; day: string; timeZone: string; pickable: boolean }) {
  const { data, error, loading } = useLoad(async () => ({ day, blocks: await dayTimeline(id, day) }), [id, day])
  const tip = useTip()
  const time = (ms: number) => new Intl.DateTimeFormat(t.dateLocale, { timeZone, hour: '2-digit', minute: '2-digit' }).format(ms)
  const blocks = data?.blocks ?? []
  const hour = 3600 * 1000
  const start = blocks.length ? Math.floor(Date.parse(blocks[0]!.started_at) / hour) * hour : 0
  const end = blocks.length ? Math.ceil(Math.max(...blocks.map((b) => Date.parse(b.ended_at))) / hour) * hour : 1
  const at = (ms: number) => ((ms - start) / (end - start)) * 100
  const hours = Array.from({ length: blocks.length ? (end - start) / hour + 1 : 0 }, (_, i) => start + i * hour)
  const every = Math.ceil(hours.length / 12)
  const name = (b: Block) => t.kinds[kindOf(b)]
  const app = (b: Block) => (b.site ? `${b.app_name} · ${b.site}` : b.app_name)
  const text = (b: Block) => `${time(Date.parse(b.started_at))}–${time(Date.parse(b.ended_at))}`

  return (
    <section className={loading ? 'card reloading' : 'card'}>
      <h2>{t.dayTimeline(label(day, { weekday: 'long', day: 'numeric', month: 'long' }))}</h2>
      {pickable && <p className="hint">{t.chooseDay}</p>}
      <ErrorNote message={error} />
      {data && !blocks.length && <p className="empty">{t.noDataDay}</p>}
      {blocks.length > 0 && (
        <>
          <Legend />
          <div className="timeline">
            {blocks.map((b) => {
              const from = Date.parse(b.started_at)
              const to = Date.parse(b.ended_at)
              return <i key={b.started_at + b.app_name} className={`fill ${kindOf(b)}`} style={{ left: `${at(from)}%`, width: `${at(to) - at(from)}%` }}
                {...tip.show(<><p>{text(b)}</p><div><b>{duration((to - from) / 1000)}</b> {app(b)}{b.state !== 'active' && `, ${t.kinds[b.state].toLowerCase()}`}</div></>)} />
            })}
          </div>
          <div className="hours">{hours.map((h, i) => i % every === 0 && <span key={h} style={{ left: `${at(h)}%` }}>{time(h)}</span>)}</div>
          {tip.node}
          <details>
            <summary>{t.showTable}</summary>
            <table><thead><tr><th>{t.time}</th><th>{t.app}</th><th>{t.type}</th><th className="n">{t.duration}</th></tr></thead>
              <tbody>{blocks.map((b) => <tr key={b.started_at + b.app_name}><td>{text(b)}</td><td>{app(b)}</td><td>{name(b)}</td>
                <td className="n">{duration((Date.parse(b.ended_at) - Date.parse(b.started_at)) / 1000)}</td></tr>)}</tbody></table>
          </details>
        </>
      )}
    </section>
  )
}
