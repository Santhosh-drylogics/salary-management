import { renderHook, waitFor } from '@testing-library/react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { loadIndianStates, resetIndianStates, useIndianStates } from './useIndianStates'

const LIST = [{ code: 'KA', name: 'Karnataka' }, { code: 'TN', name: 'Tamil Nadu' }]

function serve(status: number, body: unknown) {
  return vi.spyOn(globalThis, 'fetch').mockImplementation(async () =>
    new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } }))
}

describe('useIndianStates', () => {
  beforeEach(() => resetIndianStates())
  afterEach(() => vi.restoreAllMocks())

  it("loads the backend's list once and shares it", async () => {
    const fetch = serve(200, { data: LIST })
    const first = renderHook(() => useIndianStates())
    await waitFor(() => expect(first.result.current.states).toEqual(LIST))
    expect(first.result.current.nameOf('KA')).toBe('Karnataka')

    const second = renderHook(() => useIndianStates())
    expect(second.result.current.states).toEqual(LIST) // already cached: no flash of codes
    expect(fetch).toHaveBeenCalledTimes(1)
    expect(String(fetch.mock.calls[0][0])).toContain('/reference/indian_states')
  })

  it('shows the code until the list arrives, or if it cannot load', async () => {
    serve(500, { error: 'down' })
    const { result } = renderHook(() => useIndianStates())
    expect(result.current.nameOf('KA')).toBe('KA')
    await expect(loadIndianStates()).rejects.toThrow()
    expect(result.current.states).toEqual([])
  })

  it('tries again after a failed load', async () => {
    serve(500, { error: 'down' })
    await expect(loadIndianStates()).rejects.toThrow()
    serve(200, { data: LIST })
    await expect(loadIndianStates()).resolves.toEqual(LIST)
  })
})
