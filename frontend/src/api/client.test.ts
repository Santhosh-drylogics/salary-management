import { afterEach, describe, expect, it, vi } from 'vitest'
import { api, ApiError, qs, setApiHandlers } from './client'

const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } })

describe('api client', () => {
  afterEach(() => vi.restoreAllMocks())

  it('relies on the session cookie and sends the CSRF header, never a bearer token', async () => {
    const fetchMock = vi.spyOn(globalThis, 'fetch').mockResolvedValue(json({ ok: true }))
    await api.post('/payroll_runs', { period: '2026-12' })
    const [url, init] = fetchMock.mock.calls[0]!
    const headers = new Headers(init!.headers)
    expect(url).toBe('/api/v1/payroll_runs')
    expect(init!.credentials).toBe('same-origin')
    expect(headers.get('X-Requested-With')).toBe('XMLHttpRequest')
    expect(headers.get('Authorization')).toBeNull()
    expect(headers.get('Content-Type')).toBe('application/json')
    expect(localStorage.length).toBe(0)
  })

  it('reports 401 to the app, except for the session check itself', async () => {
    const onUnauthorized = vi.fn()
    setApiHandlers({ onUnauthorized })
    vi.spyOn(globalThis, 'fetch').mockImplementation(async () => json({ error: 'Not signed in' }, 401))
    await expect(api.get('/me')).rejects.toBeInstanceOf(ApiError)
    expect(onUnauthorized).not.toHaveBeenCalled()
    await expect(api.get('/employees')).rejects.toMatchObject({ status: 401 })
    expect(onUnauthorized).toHaveBeenCalledOnce()
  })

  it('does not redirect when a download is forbidden or expired', async () => {
    const onForbidden = vi.fn()
    setApiHandlers({ onForbidden })
    vi.spyOn(globalThis, 'fetch').mockImplementation(async () => json({ error: 'This export has expired' }, 410))
    await expect(api.download('/exports/1/download', 'x.xlsx')).rejects.toMatchObject({ status: 410, message: 'This export has expired' })
    expect(onForbidden).not.toHaveBeenCalled()
  })

  it('builds query strings without empty values', () => {
    expect(qs({ q: '', page: 2, active: true, x: undefined })).toBe('?page=2&active=true')
    expect(qs({})).toBe('')
  })
})
