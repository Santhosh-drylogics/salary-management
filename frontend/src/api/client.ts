/**
 * API client. Authentication is an httpOnly session cookie set by the
 * server (JavaScript never sees it); every request carries the
 * X-Requested-With header the API requires on state-changing requests.
 */
export class ApiError extends Error {
  status: number
  body: unknown

  constructor(status: number, message: string, body: unknown) {
    super(message)
    this.status = status
    this.body = body
  }
}

type Handlers = { onUnauthorized?: () => void; onForbidden?: () => void }
const handlers: Handlers = {}

/** Registered by the app shell so API errors can drive navigation. */
export function setApiHandlers(next: Handlers) {
  Object.assign(handlers, next)
}

/** Paths whose 401/403 must not redirect (session checks, file downloads report inline). */
const QUIET = [/^\/session/, /^\/me$/]

async function request(path: string, init: RequestInit = {}, opts: { redirectOn403?: boolean } = {}): Promise<Response> {
  const headers = new Headers(init.headers)
  if (!headers.has('Accept')) headers.set('Accept', 'application/json')
  headers.set('X-Requested-With', 'XMLHttpRequest')
  if (init.body && !(init.body instanceof FormData) && !headers.has('Content-Type')) {
    headers.set('Content-Type', 'application/json')
  }

  const response = await fetch(`/api/v1${path}`, { ...init, headers, credentials: 'same-origin' })
  if (response.ok) return response

  const body = await response.json().catch(() => null)
  const message = (body as { error?: string } | null)?.error ?? response.statusText
  const quiet = QUIET.some((re) => re.test(path))
  if (response.status === 401 && !quiet) handlers.onUnauthorized?.()
  if (response.status === 403 && !quiet && opts.redirectOn403 !== false) handlers.onForbidden?.()
  throw new ApiError(response.status, message, body)
}

async function json<T>(path: string, init?: RequestInit, opts?: { redirectOn403?: boolean }): Promise<T> {
  const response = await request(path, init, opts)
  if (response.status === 204) return undefined as T
  return response.json() as Promise<T>
}

/** Query string from an object, skipping empty values. */
export function qs(params: Record<string, string | number | boolean | null | undefined>) {
  const search = new URLSearchParams()
  for (const [k, v] of Object.entries(params)) if (v !== undefined && v !== null && v !== '') search.set(k, String(v))
  const s = search.toString()
  return s ? `?${s}` : ''
}

function filenameFrom(response: Response, fallback: string) {
  const cd = response.headers.get('Content-Disposition') ?? ''
  const star = /filename\*=UTF-8''([^;]+)/i.exec(cd)
  if (star) return decodeURIComponent(star[1]!)
  const plain = /filename="?([^";]+)"?/i.exec(cd)
  return plain ? plain[1]! : fallback
}

export const api = {
  get: <T>(path: string) => json<T>(path),
  post: <T>(path: string, body?: unknown) =>
    json<T>(path, { method: 'POST', body: body === undefined ? undefined : JSON.stringify(body) }),
  patch: <T>(path: string, body: unknown) => json<T>(path, { method: 'PATCH', body: JSON.stringify(body) }),
  put: <T>(path: string, body: unknown) => json<T>(path, { method: 'PUT', body: JSON.stringify(body) }),
  delete: (path: string) => json<void>(path, { method: 'DELETE' }),
  /** multipart/form-data upload (e.g. an .xlsx file). */
  upload: <T>(path: string, form: FormData) => json<T>(path, { method: 'POST', body: form }, { redirectOn403: false }),
  /** Upload a file and receive a file back (e.g. reconciliation). */
  uploadForFile: async (path: string, form: FormData, fallbackName: string) => {
    const response = await request(path, { method: 'POST', body: form, headers: { Accept: '*/*' } }, { redirectOn403: false })
    saveBlob(await response.blob(), filenameFrom(response, fallbackName))
  },
  /** Download a file the API generates; saves it with the server's filename. */
  download: async (path: string, fallbackName: string) => {
    const response = await request(path, { headers: { Accept: '*/*' } }, { redirectOn403: false })
    saveBlob(await response.blob(), filenameFrom(response, fallbackName))
  },
}

export function saveBlob(blob: Blob, filename: string) {
  const url = URL.createObjectURL(blob)
  const a = document.createElement('a')
  a.href = url
  a.download = filename
  document.body.appendChild(a)
  a.click()
  a.remove()
  setTimeout(() => URL.revokeObjectURL(url), 1000)
}
