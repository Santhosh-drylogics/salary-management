import { screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { FINANCE, HR_ADMIN } from '../../test/fixtures'
import { renderWithAuth } from '../../test/renderWithAuth'
import { toRows } from './costRows'
import { PayRunCard } from './PayRunCard'
import { TodoCard } from './TodoCard'
import type { CostMonth, PayRun } from './types'

const totals = { employees: 9, errors: 0, gross: '1336629', deductions: '157796', net_pay: '1178833', employer_cost: '1379250' }
const run = (over: Partial<NonNullable<PayRun['run']>> = {}): PayRun['run'] => ({
  id: 9, label: 'December 2026', period: '2026-12-01', status: 'computed', needs_recompute: false, pay_date: '2026-12-31',
  unverified: true, progress: { total: 9, computed: 9, errors: 0 }, can: { compute: false, approve: false }, ...over,
})

describe('PayRunCard', () => {
  afterEach(() => vi.restoreAllMocks())

  it('leads the approver to review and approve, with Indian-formatted totals', () => {
    renderWithAuth(<PayRunCard payRun={{ run: run({ can: { compute: false, approve: true } }), totals, next_period: null }} />, FINANCE)
    expect(screen.getByRole('link', { name: /Review & approve/ })).toHaveAttribute('href', '/payroll/9')
    expect(screen.getByText('₹11,78,833')).toBeInTheDocument()
    expect(screen.getByText('Waiting for approval')).toBeInTheDocument()
  })

  it('explains maker-checker to the preparer instead of offering approval', () => {
    renderWithAuth(<PayRunCard payRun={{ run: run({ can: { compute: true, approve: false } }), totals, next_period: null }} />, HR_ADMIN)
    expect(screen.queryByText(/Review & approve/)).not.toBeInTheDocument()
    expect(screen.getByText(/cannot approve it/)).toBeInTheDocument()
  })

  it('starts the next month and opens the new run', async () => {
    const fetchMock = vi.spyOn(globalThis, 'fetch').mockResolvedValue(new Response(JSON.stringify({ id: 10 }), { status: 201 }))
    renderWithAuth(<PayRunCard payRun={{ run: run({ status: 'approved' }), totals, next_period: '2027-01-01' }} />, HR_ADMIN)
    expect(screen.getByText('Locked')).toBeInTheDocument()
    await userEvent.click(screen.getByRole('button', { name: 'Start January 2027 payroll' }))
    await waitFor(() => expect(fetchMock).toHaveBeenCalled())
    const [url, init] = fetchMock.mock.calls[0]!
    expect(url).toBe('/api/v1/payroll_runs')
    expect(JSON.parse(init!.body as string)).toEqual({ period: '2027-01' })
  })
})

describe('TodoCard', () => {
  it('lists the worst items first and links straight to the work', async () => {
    renderWithAuth(
      <TodoCard todos={[
        { key: 'info', label: 'Employees without an approved salary', count: 2, severity: 'info',
          items: [{ label: 'Asha (EMP0001)', link: '/employees/1?tab=compensation' }, { label: 'Ben (EMP0002)', link: '/employees/2?tab=compensation' }] },
        { key: 'approve_runs', label: 'Payroll runs waiting for your approval', count: 1, severity: 'warning',
          items: [{ label: 'December 2026', link: '/payroll/9' }] },
      ]}
      />,
      FINANCE,
    )
    const labels = screen.getAllByText(/waiting for your approval|without an approved salary/).map((n) => n.textContent)
    expect(labels[0]).toMatch(/waiting for your approval/)
    expect(screen.getByRole('link', { name: 'December 2026' })).toHaveAttribute('href', '/payroll/9')
    await userEvent.click(screen.getByRole('button', { name: /Show Employees without/ }))
    expect(screen.getByRole('link', { name: 'Ben (EMP0002)' })).toBeInTheDocument()
  })

  it('says when there is nothing to do', () => {
    renderWithAuth(<TodoCard todos={[]} />, FINANCE)
    expect(screen.getByText(/all caught up/)).toBeInTheDocument()
  })
})

describe('cost rows', () => {
  it('splits each month so the stack adds up to the payroll cost', () => {
    const month: CostMonth = {
      period: '2026-12-01', label: 'Dec', run_id: 9, status: 'computed', employees: 9,
      gross: '1336629', net_pay: '1178833', employer_cost: '1379250', taxes: '142196', employee_statutory: '15600',
      other_deductions: '0', employer_contributions: '42621',
      statutory: { PF_EE: '15480', PF_ER: '15480', ESI_EE: '120', ESI_ER: '519', PT: '1800', TDS: '140396' },
    }
    const [row, empty] = toRows([month, { period: '2027-01-01', label: 'Jan', run_id: null, status: null, employees: 0 }])
    expect(row!.statutory).toBe(15480 + 15480 + 120 + 519)
    expect(row!.other).toBe(42621 - 15480 - 519) // gratuity
    expect(row!.net! + row!.tax! + row!.statutory! + row!.other!).toBe(1379250)
    expect(empty!.net).toBeNull()
  })
})
