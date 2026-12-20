import { fireEvent, screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { HR_ADMIN } from '../test/fixtures'
import { renderWithAuth } from '../test/renderWithAuth'
import { ImportPage } from './ImportPage'

const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } })

describe('ImportPage', () => {
  afterEach(() => vi.restoreAllMocks())

  it('lists dry-run problems and keeps Commit disabled', async () => {
    const fetchMock = vi.spyOn(globalThis, 'fetch').mockResolvedValue(
      json({ rows: 2, created: 1, committed: false, errors: [{ row: 3, field: 'pan', message: 'is not a valid PAN' }] }),
    )
    renderWithAuth(<ImportPage />, HR_ADMIN)
    const file = new File(['x'], 'employees.xlsx')
    fireEvent.change(screen.getByTestId('import-file'), { target: { files: [file] } })
    await userEvent.click(screen.getByRole('button', { name: 'Dry run' }))
    expect(await screen.findByText('is not a valid PAN')).toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'Commit import' })).toBeDisabled()
    const [url, init] = fetchMock.mock.calls[0]!
    expect(url).toBe('/api/v1/imports')
    expect((init!.body as FormData).get('commit')).toBe('false')
  })

  it('enables Commit after a clean dry run and reports the result', async () => {
    vi.spyOn(globalThis, 'fetch')
      .mockResolvedValueOnce(json({ rows: 2, created: 2, committed: false, errors: [] }))
      .mockResolvedValueOnce(json({ rows: 2, created: 2, committed: true, errors: [] }, 201))
    renderWithAuth(<ImportPage />, HR_ADMIN)
    fireEvent.change(screen.getByTestId('import-file'), { target: { files: [new File(['x'], 'e.xlsx')] } })
    await userEvent.click(screen.getByRole('button', { name: 'Dry run' }))
    await screen.findByText(/Dry run passed/)
    await userEvent.click(screen.getByRole('button', { name: 'Commit import' }))
    await waitFor(() => expect(screen.getByText(/Imported 2 employees/)).toBeInTheDocument())
  })
})
