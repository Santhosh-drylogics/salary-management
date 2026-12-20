import { ApiError } from '../api/client'

export function errorMessage(e: unknown): string {
  if (e instanceof ApiError) {
    const details = (e.body as { details?: unknown } | null)?.details
    if (details && typeof details === 'object' && !Array.isArray(details)) {
      return `${e.message}: ${Object.entries(details as Record<string, unknown>)
        .map(([k, v]) => `${k} ${Array.isArray(v) ? v.join(', ') : String(v)}`)
        .join('; ')}`
    }
    return e.message
  }
  return e instanceof Error ? e.message : 'Something went wrong'
}
