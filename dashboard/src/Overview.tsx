import { type Studio, KINDS, activeOf, dailySummary, isStale, sumExtras, sumRows, totalOf } from './data'
import { type Period, ago, comparison, duration, rangeOf } from './dates'
import { ErrorNote, Legend, TotalsTip, hourTicks, useLoad, useTip } from './ui'

export function Overview({ studio, period, day, today }: { studio: Studio; period: Period; day: string; today: string }) {
  const range = rangeOf(period, day)
  const compared = comparison(period, day, today)
  const { data, error, loading } = useLoad(async () => {
    const [now, previous] = await Promise.all([dailySummary(range.from, range.to), compared ? dailySummary(compared.before.from, compared.before.to) : []])
    return { now, previous }
  }, [range.from, range.to, compared?.before.from, compared?.before.to])
  const tip = useTip()

  if (!data) return error ? <ErrorNote message={error} /> : <p className="note">Loading…</p>

  const people = studio.employees
    .map((e) => {
      const rows = data.now.filter((r) => r.employee_id === e.id)
      const old = data.previous.filter((r) => r.employee_id === e.id)
      const finished = compared ? rows.filter((r) => r.day <= compared.now.to) : []
      const change = finished.length && old.length ? activeOf(sumRows(finished)) - activeOf(sumRows(old)) : null
      const macs = studio.devices.filter((d) => d.employee_id === e.id && !d.revoked_at)
      const seen = macs.map((d) => d.last_seen_at).filter((s) => s !== null).sort().at(-1)
      return { ...e, hasData: rows.length > 0, totals: sumRows(rows), extras: sumExtras(rows), change, macs, seen }
    })
    .filter((p) => p.active || p.hasData)
  const ticks = hourTicks(Math.max(...people.map((p) => totalOf(p.totals)), 0))
  const max = ticks.at(-1)! * 3600
  const silent = people.flatMap((p) => p.macs.filter((d) => isStale(d)).map((d) => ({ p, d })))

  if (!people.length) return <p className="note">No employees yet. Add the first one under <a href="#/manage">Manage</a>.</p>

  return (
    <div className={loading ? 'reloading' : ''}>
      <ErrorNote message={error} />
      {studio.settings.time_zone === 'UTC' && <p className="note warning">⚠ The studio time zone is still UTC, so days may start at the wrong hour. Set it under <a href="#/manage">Manage</a>.</p>}
      {silent.map(({ p, d }) => (
        <p key={d.id} className="note warning">⚠ {p.name}’s Mac “{d.name}” last reported {ago(d.last_seen_at!)}. Missing hours are unknown, not zero.</p>
      ))}
      <section className="card">
        <h2>Time by employee</h2>
        <Legend />
        <div className="bars">
          {people.map((p) => (
            <div className="bar-row" key={p.id}>
              <a href={`#/employee/${p.id}`}>{p.name}</a>
              <div className="track">
                {ticks.map((t) => <span key={t} className="grid" style={{ left: `${(t * 3600 / max) * 100}%` }} />)}
                {p.hasData ? (
                  <div className="stack" {...tip.show(<TotalsTip title={p.name} totals={p.totals} />)}
                    aria-label={`${p.name}: ${duration(activeOf(p.totals))} active`} style={{ width: `${(totalOf(p.totals) / max) * 100}%` }}>
                    {KINDS.filter((k) => p.totals[k.key] > 0).map((k) => (
                      <i key={k.key} className={`fill ${k.key}`} style={{ flexGrow: p.totals[k.key] }} />
                    ))}
                  </div>
                ) : <span className="empty">No data for this period</span>}
              </div>
            </div>
          ))}
          <div className="bar-row axis"><span /><div className="track">
            {ticks.map((t) => <span key={t} className="tick" style={{ left: `${(t * 3600 / max) * 100}%` }}>{t}h</span>)}
          </div></div>
        </div>
        {tip.node}
      </section>
      <section className="card scroll">
        <table>
          <thead><tr>
            <th>Employee</th><th className="n">Screen time</th><th className="n">Active</th><th className="n">Mouse moving</th>
            <th className="n">vs previous {period}</th>
            {KINDS.map((k) => <th key={k.key} className="n">{k.label}</th>)}<th className="gap">Last seen</th>
          </tr></thead>
          <tbody>
            {people.map((p) => (
                <tr key={p.id}>
                  <td><a href={`#/employee/${p.id}`}>{p.name}</a></td>
                  <td className="n">{p.hasData ? duration(p.extras.screen) : '–'}</td>
                  <td className="n"><b>{p.hasData ? duration(activeOf(p.totals)) : '–'}</b></td>
                  <td className="n">{p.hasData ? duration(p.extras.mouse) : '–'}</td>
                  <td className="n">{p.change === null ? '–' : `${p.change < 0 ? '−' : '+'}${duration(Math.abs(p.change))}`}</td>
                  {KINDS.map((k) => <td key={k.key} className="n">{p.hasData ? duration(p.totals[k.key]) : '–'}</td>)}
                  <td className="gap">{p.seen ? ago(p.seen) : p.macs.length ? 'Not connected yet' : 'No Mac'}</td>
                </tr>
            ))}
          </tbody>
        </table>
      </section>
      <p className="note">Active is time in Lightroom, Photoshop and other apps. Processing is an editor working without input, such as an export. Neither processing nor idle counts as active. Screen time is all time with the Mac unlocked and the display on. Mouse moving is extra detail, not a measure of work: keyboard shortcuts and looking at photos do not move the mouse. The comparison uses finished days only, so today is left out.</p>
    </div>
  )
}
