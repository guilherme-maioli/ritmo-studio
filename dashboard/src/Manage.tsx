import { type FormEvent, useState } from 'react'
import { type Category, type Device, type KnownApp, type KnownSite, type Studio, db, must, siteOf } from './data'
import { ago } from './dates'
import { t } from './i18n'
import { ErrorNote, fill, useLoad } from './ui'

export function Manage({ studio, reload }: { studio: Studio; reload: () => Promise<void> }) {
  const [error, setError] = useState<string>()
  const [token, setToken] = useState<{ mac: string; value: string }>()
  const apps = useLoad(() => must<KnownApp[]>(db.rpc('known_apps')), [])

  const sites = useLoad(async () => {
    const [seen, named] = await Promise.all([
      must<KnownSite[]>(db.rpc('known_sites')),
      must<KnownSite[]>(db.from('site_names').select('site, name').order('name')),
    ])
    return { seen, named }
  }, [])

  /** Runs a change, reports a failure, then refreshes the page's data. */
  const change = async (action: () => Promise<unknown>): Promise<boolean> => {
    setError(undefined)
    try {
      await action()
      await reload()
      return true
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e))
      return false
    }
  }
  const nameOf = (id: string) => studio.employees.find((e) => e.id === id)?.name ?? '?'

  const addEmployee = async (e: FormEvent<HTMLFormElement>) => {
    e.preventDefault()
    const form = e.currentTarget
    const name = String(new FormData(form).get('name')).trim()
    if (name && (await change(() => must(db.from('employees').insert({ name }))))) form.reset()
  }
  const addMac = async (e: FormEvent<HTMLFormElement>) => {
    e.preventDefault()
    const form = e.currentTarget
    const values = new FormData(form)
    const name = String(values.get('name')).trim()
    if (!name) return
    const done = await change(async () => {
      setToken({ mac: name, value: await must<string>(db.rpc('create_device', { p_employee_id: values.get('employee'), p_name: name })) })
    })
    if (done) form.reset()
  }
  const reissue = (d: Device) => change(async () => {
    setToken({ mac: d.name, value: await must<string>(db.rpc('reissue_device_token', { p_device_id: d.id })) })
  })
  const saveSettings = (e: FormEvent<HTMLFormElement>) => {
    e.preventDefault()
    const values = new FormData(e.currentTarget)
    void change(() => must(db.from('settings').update({
      time_zone: String(values.get('zone')), upload_interval_minutes: Number(values.get('interval')),
    }).eq('id', true)))
  }
  const setCategory = async (app_id: string, category: Category) => {
    if (await change(() => must(db.from('app_categories').upsert({ app_id, category })))) await apps.reload()
  }

  const nameSite = async (e: FormEvent<HTMLFormElement>) => {
    e.preventDefault()
    const form = e.currentTarget
    const values = new FormData(form)
    const site = siteOf(String(values.get('site')))
    const name = String(values.get('name')).trim()
    if (!site) return setError(t.badSite)
    if (name && (await change(() => must(db.from('site_names').upsert({ site, name }))))) {
      form.reset()
      await sites.reload()
    }
  }
  const forgetSite = async (site: string) => {
    if (await change(() => must(db.from('site_names').delete().eq('site', site)))) await sites.reload()
  }

  return (
    <>
      {error && <p className="note error" role="alert">{t.failed(error)}</p>}
      {token && (
        <section className="card token">
          <h2>{t.tokenFor(token.mac)}</h2>
          <p>{fill(t.tokenHelp, { script: <code>install.sh</code> })}</p>
          <code>{token.value}</code>
          <p><button type="button" onClick={() => void navigator.clipboard.writeText(token.value)}>{t.copy}</button>{' '}
            <button type="button" className="quiet" onClick={() => setToken(undefined)}>{t.done}</button></p>
        </section>
      )}
      <section className="card">
        <h2>{t.employees}</h2>
        <table><tbody>{studio.employees.map((e) => (
          <tr key={e.id}><td>{e.active ? e.name : t.inactive(e.name)}</td>
            <td className="n"><button type="button" className="quiet" onClick={() => void change(() => must(db.from('employees').update({ active: !e.active }).eq('id', e.id)))}>
              {e.active ? t.markInactive : t.markActive}</button></td></tr>
        ))}</tbody></table>
        <form className="inline" onSubmit={addEmployee}>
          <label>{t.newEmployee} <input name="name" required maxLength={100} /></label><button>{t.add}</button>
        </form>
      </section>
      <section className="card">
        <h2>{t.macs}</h2>
        <table>
          <thead><tr><th>Mac</th><th>{t.employee}</th><th>{t.status}</th><th>{t.version}</th><th /></tr></thead>
          <tbody>{studio.devices.map((d) => (
            <tr key={d.id}><td>{d.name}</td>
              <td><select aria-label={t.employeeUsing(d.name)} value={d.employee_id}
                onChange={(e) => void change(() => must(db.from('devices').update({ employee_id: e.target.value }).eq('id', d.id)))}>
                {studio.employees.filter((e) => e.active || e.id === d.employee_id).map((e) => <option key={e.id} value={e.id}>{e.name}</option>)}</select></td>
              <td>{d.revoked_at ? t.revoked : d.last_seen_at ? t.seen(ago(d.last_seen_at)) : t.notConnected}</td>
              <td>{d.agent_version ?? '–'}</td>
              <td className="n">
                <Confirm label={t.newToken} question={t.newTokenQuestion} onConfirm={() => void reissue(d)} />
                {!d.revoked_at && <Confirm label={t.revoke} question={t.revokeQuestion(nameOf(d.employee_id))}
                  onConfirm={() => void change(() => must(db.from('devices').update({ revoked_at: new Date().toISOString() }).eq('id', d.id)))} />}
              </td></tr>
          ))}</tbody>
        </table>
        <form className="inline" onSubmit={addMac}>
          <label>{t.newMac} <input name="name" required maxLength={100} placeholder={t.macExample} /></label>
          <label>{t.usedBy} <select name="employee" required>{studio.employees.filter((e) => e.active).map((e) => <option key={e.id} value={e.id}>{e.name}</option>)}</select></label>
          <button disabled={!studio.employees.some((e) => e.active)}>{t.addMac}</button>
        </form>
      </section>
      <section className="card">
        <h2>{t.settings}</h2>
        <form className="inline" onSubmit={saveSettings} key={JSON.stringify(studio.settings)}>
          <label>{t.timeZone} <select name="zone" defaultValue={studio.settings.time_zone}>
            {[...new Set(['UTC', studio.settings.time_zone, ...Intl.supportedValuesOf('timeZone')])].map((z) => <option key={z}>{z}</option>)}</select></label>
          <label>{fill(t.interval, { minutes: <input name="interval" type="number" min={5} max={60} required defaultValue={studio.settings.upload_interval_minutes} /> })}</label>
          <button>{t.save}</button>
        </form>
        <p className="hint">{t.intervalHelp}</p>
      </section>
      <section className="card">
        <h2>{t.appCategories}</h2>
        <p className="hint">{t.appCategoriesHelp}</p>
        <ErrorNote message={apps.error} />
        <table><tbody>{apps.data?.map((a) => (
          <tr key={a.app_id}><td>{a.app_name}</td><td className="n"><select aria-label={t.categoryOf(a.app_name)} value={a.category}
            onChange={(e) => void setCategory(a.app_id, e.target.value as Category)}>
            <option value="lightroom">Lightroom</option><option value="photoshop">Photoshop</option><option value="other">{t.kinds.other}</option></select></td></tr>
        ))}</tbody></table>
      </section>
      <section className="card">
        <h2>{t.siteNames}</h2>
        <p className="hint">{t.siteNamesHelp}</p>
        <ErrorNote message={sites.error} />
        <table><tbody>{sites.data?.named.map((s) => (
          <tr key={s.site}><td>{s.name}</td><td>{s.site}</td>
            <td className="n"><button type="button" className="quiet" aria-label={t.removeName(s.name)} onClick={() => void forgetSite(s.site)}>{t.remove}</button></td></tr>
        ))}</tbody></table>
        <form className="inline" onSubmit={nameSite}>
          <label>{t.siteAddress} <input name="site" required maxLength={2000} list="seen-sites" autoComplete="off" placeholder="example.com" /></label>
          <label>{t.siteName} <input name="name" required maxLength={100} /></label>
          <button>{t.save}</button>
          <datalist id="seen-sites">{sites.data?.seen.map((s) => <option key={s.site} value={s.site} />)}</datalist>
        </form>
        <details>
          <summary>{t.seenSites(sites.data?.seen.length ?? 0)}</summary>
          <table><tbody>{sites.data?.seen.map((s) => <tr key={s.site}><td>{s.site}</td><td>{s.name === s.site ? '–' : s.name}</td></tr>)}</tbody></table>
        </details>
      </section>
    </>
  )
}

function Confirm({ label, question, onConfirm }: { label: string; question: string; onConfirm: () => void }) {
  const [asking, setAsking] = useState(false)
  if (!asking) return <button type="button" className="quiet" onClick={() => setAsking(true)}>{label}</button>
  return (
    <span className="confirm">{question}{' '}
      <button type="button" onClick={() => { setAsking(false); onConfirm() }}>{label}</button>
      <button type="button" className="quiet" onClick={() => setAsking(false)}>{t.cancel}</button>
    </span>
  )
}
