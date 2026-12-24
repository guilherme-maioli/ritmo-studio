import type { Session } from '@supabase/supabase-js'
import { type FormEvent, StrictMode, useEffect, useState } from 'react'
import { createRoot } from 'react-dom/client'
import { EmployeePage } from './EmployeePage'
import { Manage } from './Manage'
import { Overview } from './Overview'
import { db, isConfigured, loadStudio } from './data'
import { type Period, rangeLabel, rangeOf, shift, today as todayIn } from './dates'
import './styles.css'
import { ErrorNote, useLoad } from './ui'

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
  const [error, setError] = useState<string>()
  const [busy, setBusy] = useState(false)
  const submit = async (e: FormEvent<HTMLFormElement>) => {
    e.preventDefault()
    const values = new FormData(e.currentTarget)
    setBusy(true)
    const result = await db.auth.signInWithPassword({ email: String(values.get('email')), password: String(values.get('password')) })
    setBusy(false)
    setError(result.error?.message)
  }
  return (
    <main className="login">
      <form className="card" onSubmit={submit}>
        <h1>Ritmo Studio</h1>
        <label>Email <input name="email" type="email" autoComplete="username" required /></label>
        <label>Password <input name="password" type="password" autoComplete="current-password" required /></label>
        {error && <p className="note error" role="alert">{error}</p>}
        <button disabled={busy}>Sign in</button>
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

  const signOut = <button type="button" className="quiet" onClick={() => void db.auth.signOut()}>Sign out</button>
  if (!studio) return <main>{error ? <><ErrorNote message={error} />{signOut}</> : <p className="note">Loading…</p>}</main>
  if (!studio.isAdmin) return <main><p className="note error">This account is not an admin, so it cannot see any data.</p>{signOut}</main>

  const today = todayIn(studio.settings.time_zone)
  const day = picked ?? today
  const isManage = route === '#/manage'
  const employee = route.match(/^#\/employee\/([0-9a-f-]+)$/)?.[1]
  return (
    <main>
      <header>
        <h1><a href="#/">Ritmo Studio</a></h1>
        <nav><a href="#/" aria-current={!isManage ? 'page' : undefined}>Overview</a><a href="#/manage" aria-current={isManage ? 'page' : undefined}>Manage</a></nav>
        {signOut}
      </header>
      <ErrorNote message={error} />
      {!isManage && (
        <div className="filters">
          <div className="segmented" role="group" aria-label="Period">
            {(['day', 'week', 'month'] as const).map((p) => (
              <button key={p} type="button" aria-pressed={p === period} onClick={() => setPeriod(p)}>{p[0]!.toUpperCase() + p.slice(1)}</button>
            ))}
          </div>
          <button type="button" className="quiet" aria-label={`Previous ${period}`} onClick={() => setPicked(shift(period, day, -1))}>‹</button>
          <b>{rangeLabel(period, day)}</b>
          <button type="button" className="quiet" aria-label={`Next ${period}`} disabled={rangeOf(period, day).to >= today} onClick={() => setPicked(shift(period, day, 1))}>›</button>
          <input type="date" aria-label="Go to date" value={day} max={today} onChange={(e) => e.target.value && setPicked(e.target.value)} />
          {day !== today && <button type="button" className="quiet" onClick={() => setPicked(undefined)}>Today</button>}
        </div>
      )}
      {isManage ? <Manage studio={studio} reload={reload} />
        : employee ? <EmployeePage key={employee} studio={studio} id={employee} period={period} day={day} today={today} />
        : <Overview studio={studio} period={period} day={day} today={today} />}
    </main>
  )
}

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    {isConfigured ? <App /> : <main><p className="note error">Not set up yet: copy <code>.env.example</code> to <code>.env.local</code>, fill in your Supabase URL and publishable key, and start again.</p></main>}
  </StrictMode>,
)
