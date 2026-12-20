import { screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { HR_EXEC, SUPER_ADMIN } from '../../test/fixtures'
import { renderWithAuth } from '../../test/renderWithAuth'
import { StatutoryTab } from './StatutoryTab'
import { employee, mockApi, requestBody } from './testData'

afterEach(() => vi.restoreAllMocks())

describe('StatutoryTab', () => {
  it('labels masked PAN and bank account for a viewer without PII access', () => {
    renderWithAuth(<StatutoryTab employee={employee} onSaved={vi.fn()} />, HR_EXEC)
    expect(screen.getByText('ABCDEXXXXF')).toBeInTheDocument()
    expect(screen.getAllByText('Masked')).toHaveLength(2)
    expect(screen.getByText('Karnataka')).toBeInTheDocument()
  })

  it('does not label unmasked values', () => {
    const full = { ...employee, statutory: { ...employee.statutory!, pan: 'ABCDE1234F', pii_masked: false } }
    renderWithAuth(<StatutoryTab employee={full} onSaved={vi.fn()} />, SUPER_ADMIN)
    expect(screen.getByText('ABCDE1234F')).toBeInTheDocument()
    expect(screen.queryByText('Masked')).not.toBeInTheDocument()
  })

  it('never sends masked values back and shows field errors', async () => {
    const spy = mockApi({ 'PATCH /employees/7': { status: 422, body: { error: 'Validation failed', details: { uan: ['must be 12 digits'] } } } })
    renderWithAuth(<StatutoryTab employee={employee} onSaved={vi.fn()} />, HR_EXEC)
    await userEvent.click(screen.getByRole('button', { name: 'Edit' }))
    const uan = screen.getByLabelText('UAN (PF)')
    await userEvent.clear(uan)
    await userEvent.type(uan, '123')
    await userEvent.click(screen.getByRole('button', { name: 'Save' }))
    expect(await screen.findByText('must be 12 digits')).toBeInTheDocument()
    await waitFor(() => expect(requestBody(spy, 'PATCH', '/employees/7')).toEqual({ employee: { uan: '123' } }))
  })
})
