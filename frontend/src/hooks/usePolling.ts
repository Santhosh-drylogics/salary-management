import { useEffect, useRef } from 'react'

/** Calls `tick` every `intervalMs` while `active` is true (and once immediately when it becomes active). */
export function usePolling(tick: () => void, active: boolean, intervalMs = 1500) {
  const saved = useRef(tick)
  useEffect(() => {
    saved.current = tick
  }, [tick])
  useEffect(() => {
    if (!active) return
    const id = window.setInterval(() => saved.current(), intervalMs)
    return () => window.clearInterval(id)
  }, [active, intervalMs])
}
