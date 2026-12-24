import { type FormEvent, useState } from 'react'
import { type Category, type Device, type KnownApp, type Studio, db, must } from './data'
import { ago } from './dates'
import { ErrorNote, useLoad } from './ui'

export function Manage({ studio, reload }: { studio: Studio; reload: () => Promise<void> }) {
  const [error, setError] = useState<string>()
  const [token, setToken] = useState<{ mac: string; value: string }>()
  const apps = useLoad(() => must<KnownApp[]>(db.rpc('known_apps')), [])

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

  return (
    <>
      {error && <p className="note error" role="alert">That did not work: {error}</p>}
      {token && (
        <section className="card token">
          <h2>Token for “{token.mac}”</h2>
          <p>Copy it now: it is shown only once. Paste it when <code>install.sh</code> asks for it on that Mac.</p>
          <code>{token.value}</code>
          <p><button type="button" onClick={() => void navigator.clipboard.writeText(token.value)}>Copy</button>{' '}
            <button type="button" className="quiet" onClick={() => setToken(undefined)}>Done</button></p>
        </section>
      )}
      <section className="card">
        <h2>Employees</h2>
        <table><tbody>{studio.employees.map((e) => (
          <tr key={e.id}><td>{e.name}{!e.active && ' (inactive)'}</td>
            <td className="n"><button type="button" className="quiet" onClick={() => void change(() => must(db.from('employees').update({ active: !e.active }).eq('id', e.id)))}>
              {e.active ? 'Mark inactive' : 'Mark active'}</button></td></tr>
        ))}</tbody></table>
        <form className="inline" onSubmit={addEmployee}>
          <label>New employee <input name="name" required maxLength={100} /></label><button>Add</button>
        </form>
      </section>
      <section className="card">
        <h2>Macs</h2>
        <table>
          <thead><tr><th>Mac</th><th>Employee</th><th>Status</th><th>Version</th><th /></tr></thead>
          <tbody>{studio.devices.map((d) => (
            <tr key={d.id}><td>{d.name}</td>
              <td><select aria-label={`Employee using ${d.name}`} value={d.employee_id}
                onChange={(e) => void change(() => must(db.from('devices').update({ employee_id: e.target.value }).eq('id', d.id)))}>
                {studio.employees.filter((e) => e.active || e.id === d.employee_id).map((e) => <option key={e.id} value={e.id}>{e.name}</option>)}</select></td>
              <td>{d.revoked_at ? 'Revoked' : d.last_seen_at ? `Seen ${ago(d.last_seen_at)}` : 'Not connected yet'}</td>
              <td>{d.agent_version ?? '–'}</td>
              <td className="n">
                <Confirm label="New token" question="The current token stops working." onConfirm={() => void reissue(d)} />
                {!d.revoked_at && <Confirm label="Revoke" question={`Stop accepting data from ${nameOf(d.employee_id)}’s Mac?`}
                  onConfirm={() => void change(() => must(db.from('devices').update({ revoked_at: new Date().toISOString() }).eq('id', d.id)))} />}
              </td></tr>
          ))}</tbody>
        </table>
        <form className="inline" onSubmit={addMac}>
          <label>New Mac <input name="name" required maxLength={100} placeholder="iMac 27, desk 2" /></label>
          <label>Used by <select name="employee" required>{studio.employees.filter((e) => e.active).map((e) => <option key={e.id} value={e.id}>{e.name}</option>)}</select></label>
          <button disabled={!studio.employees.some((e) => e.active)}>Add and get token</button>
        </form>
      </section>
      <section className="card">
        <h2>Settings</h2>
        <form className="inline" onSubmit={saveSettings} key={JSON.stringify(studio.settings)}>
          <label>Studio time zone <select name="zone" defaultValue={studio.settings.time_zone}>
            {[...new Set(['UTC', studio.settings.time_zone, ...Intl.supportedValuesOf('timeZone')])].map((z) => <option key={z}>{z}</option>)}</select></label>
          <label>Macs send data every <input name="interval" type="number" min={5} max={60} required defaultValue={studio.settings.upload_interval_minutes} /> minutes</label>
          <button>Save</button>
        </form>
        <p className="hint">Each Mac picks up a new interval the next time it sends data.</p>
      </section>
      <section className="card">
        <h2>App categories</h2>
        <p className="hint">Apps used in the last 90 days. Changes also apply to past data.</p>
        <ErrorNote message={apps.error} />
        <table><tbody>{apps.data?.map((a) => (
          <tr key={a.app_id}><td>{a.app_name}</td><td className="n"><select aria-label={`Category of ${a.app_name}`} value={a.category}
            onChange={(e) => void setCategory(a.app_id, e.target.value as Category)}>
            <option value="lightroom">Lightroom</option><option value="photoshop">Photoshop</option><option value="other">Other apps</option></select></td></tr>
        ))}</tbody></table>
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
      <button type="button" className="quiet" onClick={() => setAsking(false)}>Cancel</button>
    </span>
  )
}
