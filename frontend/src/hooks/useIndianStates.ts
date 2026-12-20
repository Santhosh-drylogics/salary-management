import { useEffect, useMemo, useState } from 'react'
import { api } from '../api/client'
import type { IndianState } from '../types'

// Loaded once per session from the backend's own list (GET /reference/indian_states)
// and shared by every screen that shows or picks a state.
let loaded: IndianState[] | null = null
let pending: Promise<IndianState[]> | null = null

export function loadIndianStates(): Promise<IndianState[]> {
  if (loaded) return Promise.resolve(loaded)
  pending ??= api.get<{ data: IndianState[] }>('/reference/indian_states').then(
    ({ data }) => (loaded = data),
    (error: unknown) => {
      pending = null // let the next screen try again
      throw error
    },
  )
  return pending
}

/** Test helper: forget the cached list. */
export function resetIndianStates() {
  loaded = null
  pending = null
}

/**
 * The Indian states and union territories, in the backend's order.
 * Until the list arrives (or if it can't be loaded) `states` is empty and
 * `nameOf` returns the code itself.
 */
export function useIndianStates() {
  const [states, setStates] = useState<IndianState[]>(() => loaded ?? [])
  useEffect(() => {
    if (loaded) return
    let cancelled = false
    loadIndianStates().then((list) => !cancelled && setStates(list), () => undefined)
    return () => {
      cancelled = true
    }
  }, [])
  const names = useMemo(() => new Map(states.map((s) => [s.code, s.name])), [states])
  return { states, nameOf: (code: string) => names.get(code) ?? code }
}
