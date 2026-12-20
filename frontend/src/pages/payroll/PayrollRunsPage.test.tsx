import { fireEvent, screen } from '@testing-library/react'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { FINANCE, HR_ADMIN } from '../../test/fixtures'
import { renderWithAuth } from '../../test/renderWithAuth'
import { PayrollRunsPage } from './PayrollRunsPage'
import { defaultNewPeriod } from './payrollUtils'
import { makeRun, mockApi } from './testData'

afterEach(() => vi.restoreAllMocks())

describe('PayrollRunsPage', () => {
  it('lists runs with status and net pay, and hides "New payroll run" without payroll.prepare', async () => {
    mockApi([[/GET \/api\/v1\/payroll_runs$/, { data: [makeRun({ status: 'approved', approved_by: { id: 2, name: 'Farah Finance' } })] }]])
    renderWithAuth(<PayrollRunsPage />, FINANCE)
    expect(await screen.findByText('November 2026')).toBeInTheDocument()
    expect(screen.getByText('Locked')).toBeInTheDocument()
    expect(screen.getByText('2,70,000')).toBeInTheDocument()
    expect(screen.getByText('Farah Finance')).toBeInTheDocument()
    expect(screen.queryByRole('button', { name: /new payroll run/i })).not.toBeInTheDocument()
  })

  it('shows "—" for net pay when totals are hidden from a scoped viewer', async () => {
    mockApi([[/GET \/api\/v1\/payroll_runs$/, { data: [makeRun({ totals: null })] }]])
    renderWithAuth(<PayrollRunsPage />, FINANCE)
    expect(await screen.findByText('November 2026')).toBeInTheDocument()
    expect(screen.getAllByText('—').length).toBeGreaterThan(0)
  })

  it('lets HR create a run for the month after the latest and shows 422 errors', async () => {
    const fetch = mockApi([
      [/POST \/api\/v1\/payroll_runs$/, { error: 'Approve the November 2026 run first' }, 422],
      [/GET \/api\/v1\/payroll_runs$/, { data: [makeRun()] }],
    ])
    renderWithAuth(<PayrollRunsPage />, HR_ADMIN)
    await screen.findByText('November 2026')
    fireEvent.click(screen.getByRole('button', { name: /new payroll run/i }))
    expect(screen.getByLabelText('Month')).toHaveValue('2026-12')
    fireEvent.click(screen.getByRole('button', { name: 'Create' }))
    expect(await screen.findByText('Approve the November 2026 run first')).toBeInTheDocument()
    const post = fetch.mock.calls.find(([, init]) => init?.method === 'POST')
    expect(JSON.parse(String(post![1]!.body))).toEqual({ period: '2026-12' })
  })
})

describe('defaultNewPeriod', () => {
  it('rolls over the year and falls back to the current month', () => {
    expect(defaultNewPeriod([makeRun({ period: '2026-12-01' })])).toBe('2027-01')
    expect(defaultNewPeriod([], new Date(2026, 4, 10))).toBe('2026-05')
  })
})
