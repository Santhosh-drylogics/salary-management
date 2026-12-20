import { fireEvent, screen, waitFor, within } from '@testing-library/react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { resetIndianStates } from '../hooks/useIndianStates'
import { renderWithAuth } from '../test/renderWithAuth'
import { StateSelect } from './StateSelect'

const LIST = [{ code: 'KA', name: 'Karnataka' }, { code: 'TN', name: 'Tamil Nadu' }]

describe('StateSelect', () => {
  beforeEach(() => {
    resetIndianStates()
    vi.spyOn(globalThis, 'fetch').mockImplementation(async () =>
      new Response(JSON.stringify({ data: LIST }), { status: 200, headers: { 'Content-Type': 'application/json' } }))
  })
  afterEach(() => vi.restoreAllMocks())

  it("lists the backend's states by name and reports the picked code", async () => {
    const onChange = vi.fn()
    renderWithAuth(<StateSelect allowEmpty value="" onChange={onChange} />, null)
    fireEvent.mouseDown(screen.getByRole('combobox', { name: 'Work state' }))
    const list = within(await screen.findByRole('listbox'))
    await waitFor(() => expect(list.getAllByRole('option').map((o) => o.textContent)).toEqual(['Not set', 'Karnataka', 'Tamil Nadu']))
    fireEvent.click(list.getByRole('option', { name: 'Tamil Nadu' }))
    expect(onChange).toHaveBeenCalledWith(expect.objectContaining({ target: expect.objectContaining({ value: 'TN' }) }), expect.anything())
  })

  it('shows the current state by name once loaded, and its code before', async () => {
    renderWithAuth(<StateSelect value="KA" onChange={() => undefined} />, null)
    expect(screen.getByRole('combobox', { name: 'Work state' })).toHaveTextContent('KA')
    await waitFor(() => expect(screen.getByRole('combobox', { name: 'Work state' })).toHaveTextContent('Karnataka'))
  })
})
