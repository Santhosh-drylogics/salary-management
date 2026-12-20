import { ApiError } from '../../api/client'
import { errorMessage } from '../../utils/errors'

export type FieldErrors = Record<string, string[]>

/** Splits an API error into per-field messages (422 `details`) and a banner message. */
export function parseFormError(err: unknown): { message: string; fields: FieldErrors } {
  if (err instanceof ApiError) {
    const details = (err.body as { details?: unknown } | null)?.details
    if (details && typeof details === 'object' && !Array.isArray(details)) {
      const fields: FieldErrors = {}
      for (const [k, v] of Object.entries(details as Record<string, unknown>)) {
        fields[k] = Array.isArray(v) ? v.map(String) : [String(v)]
      }
      return { message: err.message, fields }
    }
    return { message: err.message, fields: {} }
  }
  return { message: errorMessage(err), fields: {} }
}

/** Props for a TextField showing the field's server errors. */
export function fieldProps(fields: FieldErrors, name: string, helperText?: string) {
  const msgs = fields[name]
  return { error: !!msgs?.length, helperText: msgs?.length ? msgs.join(', ') : helperText }
}
