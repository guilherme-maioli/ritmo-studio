import { type Studio, KINDS, activeOf, currentStatus, dailySummary, isStale, latestActivity, sumExtras, sumRows, totalOf } from './data'
import { type Period, ago, comparison, duration, rangeOf } from './dates'
import { t } from './i18n'
import { ErrorNote, Legend, TotalsTip, fill, hourLabel, hourTicks, useLoad, useTip } from './ui'

export function Overview({ studio, period, day, today }: { studio: Studio; period: Period; day: string; today: string }) {
  const range = rangeOf(period, day)
  const compared = comparison(period, day, today)
  const { data, error, loading } = useLoad(async () => {
    const [now, previous] = await Promise.all([dailySummary(range.from, range.to), compared ? dailySummary(compared.before.from, compared.before.to) : []])
    return { now, previous }
  }, [range.from, range.to, compared?.before.from, compared?.before.to])
  const tip = useTip()

  if (!data) return error ? <ErrorNote message={error} /> : <p className="note">{t.loading}</p>

  const people = studio.employees
    .map((e) => {
      const rows = data.now.filter((r) => r.employee_id === e.id)
      const old = data.previous.filter((r) => r.employee_id === e.id)
      const finished = compared ? rows.filter((r) => r.day <= compared.now.to) : []
      const change = finished.length && old.length ? activeOf(sumRows(finished)) - activeOf(sumRows(old)) : null
      const macs = studio.devices.filter((d) => d.employee_id === e.id && !d.revoked_at)
      return { ...e, hasData: rows.length > 0, totals: sumRows(rows), extras: sumExtras(rows), change, macs }
    })
    .filter((p) => p.active || p.hasData)
  const ticks = hourTicks(Math.max(...people.map((p) => totalOf(p.totals)), 0))
  const max = ticks.at(-1)! * 3600
  const silent = people.flatMap((p) => p.macs.filter((d) => isStale(d)).map((d) => ({ p, d })))

  if (!people.length) return <p className="note">{fill(t.noEmployees, { manage: <a href="#/manage">{t.manage}</a> })}</p>

  return (
    <div className={loading ? 'reloading' : ''}>
      <ErrorNote message={error} />
      {studio.settings.time_zone === 'UTC' && <p className="note warning">⚠ {fill(t.zoneIsUtc, { manage: <a href="#/manage">{t.manage}</a> })}</p>}
      {silent.map(({ p, d }) => (
        <p key={d.id} className="note warning">⚠ {t.silentMac(p.name, d.name, ago(d.last_seen_at!))}</p>
      ))}
      <RightNow studio={studio} />
      <section className="card">
        <h2>{t.timeByEmployee}</h2>
        <Legend />
        <div className="bars">
          {people.map((p) => (
            <div className="bar-row" key={p.id}>
              <a href={`#/employee/${p.id}`}>{p.name}</a>
              <div className="track">
                {ticks.map((h) => <span key={h} className="grid" style={{ left: `${(h * 3600 / max) * 100}%` }} />)}
                {p.hasData ? (
                  <div className="stack" {...tip.show(<TotalsTip title={p.name} totals={p.totals} />)}
                    aria-label={t.activeLabel(p.name, duration(activeOf(p.totals)))} style={{ width: `${(totalOf(p.totals) / max) * 100}%` }}>
                    {KINDS.filter((k) => p.totals[k] > 0).map((k) => (
                      <i key={k} className={`fill ${k}`} style={{ flexGrow: p.totals[k] }} />
                    ))}
                  </div>
                ) : <span className="empty">{t.noDataPeriod}</span>}
              </div>
            </div>
          ))}
          <div className="bar-row axis"><span /><div className="track">
            {ticks.map((h) => <span key={h} className="tick" style={{ left: `${(h * 3600 / max) * 100}%` }}>{hourLabel(h)}</span>)}
          </div></div>
        </div>
        {tip.node}
      </section>
      <section className="card scroll">
        <table>
          <thead><tr>
            <th>{t.employee}</th><th className="n">{t.screenTime}</th><th className="n">{t.active}</th><th className="n">{t.mouseMoving}</th>
            <th className="n">{t.versusPrevious[period]}</th>
            {KINDS.map((k) => <th key={k} className="n">{t.kinds[k]}</th>)}
          </tr></thead>
          <tbody>
            {people.map((p) => (
                <tr key={p.id}>
                  <td><a href={`#/employee/${p.id}`}>{p.name}</a></td>
                  <td className="n">{p.hasData ? duration(p.extras.screen) : '–'}</td>
                  <td className="n"><b>{p.hasData ? duration(activeOf(p.totals)) : '–'}</b></td>
                  <td className="n">{p.hasData ? duration(p.extras.mouse) : '–'}</td>
                  <td className="n">{p.change === null ? '–' : `${p.change < 0 ? '−' : '+'}${duration(Math.abs(p.change))}`}</td>
                  {KINDS.map((k) => <td key={k} className="n">{p.hasData ? duration(p.totals[k]) : '–'}</td>)}
                </tr>
            ))}
          </tbody>
        </table>
      </section>
      <p className="note">{t.explanation}</p>
    </div>
  )
}

/** Always about now, whatever period is chosen. Loaded apart, so it can refresh every minute. */
function RightNow({ studio }: { studio: Studio }) {
  const { data, error } = useLoad(latestActivity, [], 1)
  const { time_zone: timeZone, upload_interval_minutes: interval } = studio.settings
  const time = (iso: string) => new Intl.DateTimeFormat(t.dateLocale, { timeZone, hour: '2-digit', minute: '2-digit' }).format(Date.parse(iso))
  return (
    <section className="card scroll">
      <h2>{t.rightNow}</h2>
      <p className="hint">{t.rightNowHelp(interval)}</p>
      <ErrorNote message={error} />
      {data && (
        <table>
          <thead><tr><th>{t.employee}</th><th>{t.status}</th><th>{t.latestActivity}</th><th>{t.lastUpdate}</th></tr></thead>
          <tbody>
            {studio.employees.filter((e) => e.active).map((e) => {
              const now = currentStatus(data.filter((l) => l.employee_id === e.id), interval)
              const current = now && now.status !== 'away' && now.status !== 'silent'
              return (
                <tr key={e.id}>
                  <td><a href={`#/employee/${e.id}`}>{e.name}</a></td>
                  <td>{now?.last_seen_at ? <span className={`status ${now.status}`}>{t.statuses[now.status]}</span> : now ? t.notConnected : t.noMac}</td>
                  <td>{current ? t.asOf(now.app_name!, time(now.ended_at!)) : now?.last_active_at ? t.lastActive(ago(now.last_active_at)) : '–'}</td>
                  <td>{now?.last_seen_at ? ago(now.last_seen_at) : '–'}</td>
                </tr>
              )
            })}
          </tbody>
        </table>
      )}
    </section>
  )
}
