import { useEffect, useState } from 'react'
import { errorMessage } from '../utils/errors'

interface Result<T> {
  key: string
  data: T | null
  error: string | null
}

/**
 * Loads data on mount and whenever `deps` change; `reload()` refetches.
 * State is only set from the async callback; `loading` is derived by
 * comparing the key of the last result with the current request key.
 */
export function useApi<T>(load: () => Promise<T>, deps: unknown[]) {
  const [version, setVersion] = useState(0)
  const key = JSON.stringify([...deps, version])
  const [result, setResult] = useState<Result<T>>({ key: '', data: null, error: null })

  useEffect(() => {
    let cancelled = false
    load().then(
      (data) => !cancelled && setResult({ key, data, error: null }),
      (e: unknown) => !cancelled && setResult((prev) => ({ key, data: prev.data, error: errorMessage(e) })),
    )
    return () => {
      cancelled = true
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key])

  return {
    data: result.data,
    error: result.key === key ? result.error : null,
    loading: result.key !== key,
    reload: () => setVersion((v) => v + 1),
  }
}
