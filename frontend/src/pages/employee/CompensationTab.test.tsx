import { screen, within } from '@testing-library/react'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { HR_ADMIN, makeUser } from '../../test/fixtures'
import { renderWithAuth } from '../../test/renderWithAuth'
import { CompensationTab } from './CompensationTab'
import { compensation, employee, mockApi } from './testData'

afterEach(() => vi.restoreAllMocks())

describe('CompensationTab', () => {
  it('hides Approve on a pending revision the viewer proposed (maker-checker)', async () => {
    mockApi({ 'GET /employees/7/compensations': { data: [compensation({ created_by: { id: HR_ADMIN.id, name: 'Me' } })] } })
    renderWithAuth(<CompensationTab employee={employee} onChanged={vi.fn()} />, HR_ADMIN)
    const row = (await screen.findByText('Me')).closest('tr')!
    expect(within(row).getByText('Pending')).toBeInTheDocument()
    expect(within(row).getByRole('button', { name: 'Edit' })).toBeInTheDocument()
    expect(within(row).queryByRole('button', { name: 'Approve' })).not.toBeInTheDocument()
  })

  it('shows Approve to another approver', async () => {
    mockApi({ 'GET /employees/7/compensations': { data: [compensation({ created_by: { id: 99, name: 'Someone else' } })] } })
    renderWithAuth(<CompensationTab employee={employee} onChanged={vi.fn()} />, HR_ADMIN)
    const row = (await screen.findByText('Someone else')).closest('tr')!
    expect(within(row).getByRole('button', { name: 'Approve' })).toBeInTheDocument()
    expect(within(row).getByRole('button', { name: /Excel/ })).toBeInTheDocument()
  })

  it('shows no write actions to a read-only viewer', async () => {
    const reader = makeUser('Auditor', ['employees.read', 'salaries.read'], { id: 5 })
    mockApi({ 'GET /employees/7/compensations': { data: [compensation({ created_by: { id: 99, name: 'Someone else' } })] } })
    renderWithAuth(<CompensationTab employee={employee} onChanged={vi.fn()} />, reader)
    const row = (await screen.findByText('Someone else')).closest('tr')!
    expect(within(row).queryByRole('button', { name: 'Approve' })).not.toBeInTheDocument()
    expect(within(row).queryByRole('button', { name: 'Edit' })).not.toBeInTheDocument()
    expect(screen.queryByRole('button', { name: 'Propose revision' })).not.toBeInTheDocument()
  })
})
