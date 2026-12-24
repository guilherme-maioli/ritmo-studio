import type { Session } from '@supabase/supabase-js'
import { type FormEvent, StrictMode, useEffect, useState, useSyncExternalStore } from 'react'
import { createRoot } from 'react-dom/client'
import { EmployeePage } from './EmployeePage'
import { Manage } from './Manage'
import { Overview } from './Overview'
import { db, isConfigured, loadStudio } from './data'
import { type Period, oldestDay, rangeLabel, rangeOf, shift, today as todayIn } from './dates'
import { LANGUAGES, type Lang, lang, setLang, subscribe, t } from './i18n'
import './styles.css'
import { ErrorNote, fill, useLoad } from './ui'

/** Subscribes the page to language changes, so everything below is redrawn. */
function Root() {
  useSyncExternalStore(subscribe, () => lang)
  if (isConfigured) return <App />
  return <main><p className="note error">{fill(t.notSetUp, { example: <code>.env.example</code>, local: <code>.env.local</code> })}</p></main>
}

const LanguageMenu = () => (
  <select aria-label={t.language} value={lang} onChange={(e) => setLang(e.target.value as Lang)}>
    {Object.entries(LANGUAGES).map(([code, name]) => <option key={code} value={code} lang={code}>{name}</option>)}
  </select>
)

function App() {
  const [session, setSession] = useState<Session | null>()
  useEffect(() => {
    const { data } = db.auth.onAuthStateChange((_event, next) => setSession(next))
    return () => data.subscription.unsubscribe()
  }, [])
  if (session === undefined) return null
  return session ? <Dashboard key={session.user.id} /> : <Login />
}

function Login() {
  const [code, setCode] = useState<string>()
  const [detail, setDetail] = useState<string>()
  const [busy, setBusy] = useState(false)
  const submit = async (e: FormEvent<HTMLFormElement>) => {
    e.preventDefault()
    const values = new FormData(e.currentTarget)
    setBusy(true)
    const result = await db.auth.signInWithPassword({ email: String(values.get('email')), password: String(values.get('password')) })
    setBusy(false)
    setCode(result.error?.code)
    setDetail(result.error?.message)
  }
  return (
    <main className="login">
      <form className="card" onSubmit={submit}>
        <h1>Ritmo Studio</h1>
        <label>{t.email} <input name="email" type="email" autoComplete="username" required /></label>
        <label>{t.password} <input name="password" type="password" autoComplete="current-password" required /></label>
        {detail && <p className="note error" role="alert">{code === 'invalid_credentials' ? t.wrongLogin : detail}</p>}
        <button disabled={busy}>{t.signIn}</button>
        <LanguageMenu />
      </form>
    </main>
  )
}

function Dashboard() {
  const { data: studio, error, reload } = useLoad(loadStudio, [])
  const [route, setRoute] = useState(location.hash)
  const [period, setPeriod] = useState<Period>('week')
  const [picked, setPicked] = useState<string>()
  useEffect(() => {
    const update = () => {
      setRoute(location.hash)
      scrollTo(0, 0)
    }
    addEventListener('hashchange', update)
    return () => removeEventListener('hashchange', update)
  }, [])

  const signOut = <button type="button" className="quiet" onClick={() => void db.auth.signOut()}>{t.signOut}</button>
  if (!studio) return <main>{error ? <><ErrorNote message={error} />{signOut}</> : <p className="note">{t.loading}</p>}</main>
  if (!studio.isAdmin) return <main><p className="note error">{t.notAdmin}</p>{signOut}</main>

  const today = todayIn(studio.settings.time_zone)
  const oldest = oldestDay(today)
  const day = picked ?? today
  const isManage = route === '#/manage'
  const employee = route.match(/^#\/employee\/([0-9a-f-]+)$/)?.[1]
  return (
    <main>
      <header>
        <h1><a href="#/">Ritmo Studio</a></h1>
        <nav><a href="#/" aria-current={!isManage ? 'page' : undefined}>{t.overview}</a><a href="#/manage" aria-current={isManage ? 'page' : undefined}>{t.manage}</a></nav>
        <LanguageMenu />
        {signOut}
      </header>
      <ErrorNote message={error} />
      {!isManage && (
        <div className="filters">
          <div className="segmented" role="group" aria-label={t.period}>
            {(['day', 'week'] as const).map((p) => (
              <button key={p} type="button" aria-pressed={p === period} onClick={() => setPeriod(p)}>{t.periods[p]}</button>
            ))}
          </div>
          <button type="button" className="quiet" aria-label={t.previous[period]} disabled={rangeOf(period, day).from <= oldest} onClick={() => setPicked(shift(period, day, -1))}>‹</button>
          <b>{rangeLabel(period, day)}</b>
          <button type="button" className="quiet" aria-label={t.next[period]} disabled={rangeOf(period, day).to >= today} onClick={() => setPicked(shift(period, day, 1))}>›</button>
          <input type="date" aria-label={t.goToDate} value={day} min={oldest} max={today} onChange={(e) => e.target.value >= oldest && e.target.value <= today && setPicked(e.target.value)} />
          {day !== today && <button type="button" className="quiet" onClick={() => setPicked(undefined)}>{t.today}</button>}
        </div>
      )}
      {isManage ? <Manage studio={studio} reload={reload} />
        : employee ? <EmployeePage key={employee} studio={studio} id={employee} period={period} day={day} today={today} />
        : <Overview studio={studio} period={period} day={day} today={today} />}
    </main>
  )
}

createRoot(document.getElementById('root')!).render(<StrictMode><Root /></StrictMode>)
