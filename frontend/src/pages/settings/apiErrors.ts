import { ApiError } from '../../api/client'
import { errorMessage } from '../../utils/errors'

/** `details` of a 422 response (`{field: [messages]}`), or {} for other errors. */
export function errorDetails(e: unknown): Record<string, string[]> {
  if (!(e instanceof ApiError)) return {}
  const details = (e.body as { details?: unknown } | null)?.details
  if (!details || typeof details !== 'object' || Array.isArray(details)) return {}
  const out: Record<string, string[]> = {}
  for (const [k, v] of Object.entries(details as Record<string, unknown>)) {
    out[k] = Array.isArray(v) ? v.map(String) : [String(v)]
  }
  return out
}

/**
 * Human-readable messages for an API error: `details.base` (and any other
 * detail fields) when present, otherwise the top-level `error`.
 */
export function errorMessages(e: unknown): string[] {
  const details = errorDetails(e)
  const messages = Object.entries(details).flatMap(([field, msgs]) =>
    field === 'base' ? msgs : msgs.map((m) => `${field.replace(/_/g, ' ')} ${m}`),
  )
  return messages.length ? messages : [errorMessage(e)]
}
