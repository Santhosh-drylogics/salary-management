import { vi } from 'vitest'

export type Handler = (method: string, path: string, body: unknown) => [number, unknown] | undefined

/** Routes fetch calls to `handler` by method and API path (without /api/v1). */
export function mockApi(handler: Handler) {
  return vi.spyOn(globalThis, 'fetch').mockImplementation(async (input, init) => {
    const url = typeof input === 'string' ? input : input instanceof URL ? input.href : input.url
    const path = url.replace(/^.*\/api\/v1/, '')
    const method = init?.method ?? 'GET'
    const body = typeof init?.body === 'string' ? JSON.parse(init.body) : undefined
    const [status, json] = handler(method, path, body) ?? [404, { error: 'Not found' }]
    return new Response(status === 204 ? null : JSON.stringify(json), { status, headers: { 'Content-Type': 'application/json' } })
  })
}
