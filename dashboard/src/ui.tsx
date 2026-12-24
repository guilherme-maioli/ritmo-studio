import { type ReactNode, useCallback, useEffect, useRef, useState } from 'react'
import { KINDS, type Kind, type Totals } from './data'
import { duration } from './dates'

/** Loads data, keeping the previous result on screen while it reloads. */
export function useLoad<T>(load: () => Promise<T>, deps: unknown[]) {
  const [state, setState] = useState<{ data?: T; error?: string; loading: boolean }>({ loading: true })
  const latest = useRef(0)
  // eslint-disable-next-line react-hooks/exhaustive-deps
  const run = useCallback(async () => {
    const id = ++latest.current
    setState((s) => ({ ...s, loading: true }))
    try {
      const data = await load()
      if (id === latest.current) setState({ data, loading: false })
    } catch (e) {
      if (id === latest.current) setState((s) => ({ ...s, error: e instanceof Error ? e.message : String(e), loading: false }))
    }
  }, deps)
  useEffect(() => {
    void run()
    const timer = setInterval(run, 5 * 60 * 1000)
    return () => clearInterval(timer)
  }, [run])
  return { ...state, reload: run }
}

export const ErrorNote = ({ message }: { message?: string }) =>
  message ? <p className="note error" role="alert">Could not load the data: {message}</p> : null

export const Legend = () => (
  <ul className="legend">
    {KINDS.map((k) => <li key={k.key}><i className={`fill ${k.key}`} />{k.label}</li>)}
  </ul>
)

type Tip = { x: number; y: number; body: ReactNode } | null

/** One tooltip per chart, shown on hover and on keyboard focus. */
export function useTip() {
  const [tip, setTip] = useState<Tip>(null)
  const show = (body: ReactNode) => ({
    tabIndex: 0,
    onPointerMove: (e: React.PointerEvent) => setTip({ x: e.clientX, y: e.clientY, body }),
    onPointerLeave: () => setTip(null),
    onFocus: (e: React.FocusEvent) => {
      const r = e.currentTarget.getBoundingClientRect()
      setTip({ x: r.left + r.width / 2, y: r.top, body })
    },
    onBlur: () => setTip(null),
  })
  const node = tip && (
    <div className="tip" role="status" style={{ left: Math.min(tip.x + 14, window.innerWidth - 230), top: Math.min(tip.y + 14, window.innerHeight - 180) }}>
      {tip.body}
    </div>
  )
  return { show, node }
}

export const TotalsTip = ({ title, totals }: { title: string; totals: Totals }) => (
  <>
    <p>{title}</p>
    {KINDS.map((k: { key: Kind; label: string }) => (
      <div key={k.key}><i className={`fill ${k.key}`} /><b>{duration(totals[k.key])}</b> {k.label}</div>
    ))}
  </>
)

/** A round step so an axis has at most about five ticks. */
export function hourTicks(maxSeconds: number): number[] {
  const hours = Math.max(maxSeconds / 3600, 1)
  const step = [0.5, 1, 2, 5, 10, 20, 50, 100].find((s) => hours / s <= 5) ?? 200
  return Array.from({ length: Math.ceil(hours / step) + 1 }, (_, i) => i * step)
}
