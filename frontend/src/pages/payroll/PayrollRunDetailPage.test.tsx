import { fireEvent, screen, waitFor, within } from '@testing-library/react'
import { Route, Routes } from 'react-router-dom'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { AUDITOR, FINANCE, HR_ADMIN } from '../../test/fixtures'
import { renderWithAuth } from '../../test/renderWithAuth'
import type { CurrentUser, PayrollInputRow, PayrollRun } from '../../types'
import { PayrollRunDetailPage } from './PayrollRunDetailPage'
import { makeRun, mockApi, SUMMARY } from './testData'

afterEach(() => vi.restoreAllMocks())

const INPUT_ROW: PayrollInputRow = {
  employee: { id: 1, employee_code: 'E001', full_name: 'Asha Rao', department: 'Engineering' },
  lop_days: '2.0', items: [{ label: 'Bonus', kind: 'earning', amount: '5000', taxable: true }], updated_at: null,
}

function setup(run: PayrollRun, user: CurrentUser, opts: { editable?: boolean; extra?: Parameters<typeof mockApi>[0] } = {}) {
  const fetch = mockApi([
    ...(opts.extra ?? []),
    [/\/summary$/, SUMMARY],
    [/\/entries\?/, { data: [], meta: { page: 1, per_page: 25, total: 0 } }],
    [/\/inputs\?/, { data: [INPUT_ROW], meta: { page: 1, per_page: 25, total: 1, editable: opts.editable ?? true } }],
    [/GET \/api\/v1\/payroll_runs\/7$/, run],
  ])
  renderWithAuth(
    <Routes><Route path="/payroll/:id" element={<PayrollRunDetailPage />} /></Routes>,
    user,
    '/payroll/7',
  )
  return fetch
}

describe('PayrollRunDetailPage', () => {
  it('shows Approve when can.approve is true and approves after confirming', async () => {
    const run = makeRun({ can: { compute: false, approve: true, destroy: false, edit_inputs: false, reconcile: true } })
    const fetch = setup(run, FINANCE, { extra: [[/POST .*\/approve$/, { ...run, status: 'approved' }]] })
    fireEvent.click(await screen.findByRole('button', { name: /approve & lock/i }))
    const dialog = await screen.findByRole('dialog')
    expect(within(dialog).getByText(/can’t be undone/)).toBeInTheDocument()
    await waitFor(() => expect(within(dialog).getByText('₹2,70,000')).toBeInTheDocument())
    fireEvent.click(within(dialog).getByRole('button', { name: /approve & lock/i }))
    await waitFor(() => expect(fetch.mock.calls.some(([u, i]) => String(u).endsWith('/payroll_runs/7/approve') && i?.method === 'POST')).toBe(true))
  })

  it('hides Approve when can.approve is false and explains maker-checker to the preparer', async () => {
    const run = makeRun({ prepared_by: { id: FINANCE.id, name: FINANCE.name }, can: { compute: false, approve: false, destroy: false, edit_inputs: false, reconcile: true } })
    setup(run, FINANCE)
    expect(await screen.findByText('November 2026')).toBeInTheDocument()
    expect(screen.queryByRole('button', { name: /approve & lock/i })).not.toBeInTheDocument()
    expect(screen.getByText(/You prepared this run, so another approver must approve it/)).toBeInTheDocument()
  })

  it('shows Compute, the unverified warning and the needs-recompute banner for HR', async () => {
    setup(makeRun({ needs_recompute: true }), HR_ADMIN)
    expect(await screen.findByRole('button', { name: /recompute/i })).toBeInTheDocument()
    expect(screen.getByText('Unverified statutory values')).toBeInTheDocument()
    expect(screen.getByText('Rule set FY 2026-27 v1')).toBeInTheDocument()
    expect(screen.getByText(/recompute before approval/)).toBeInTheDocument()
    expect(await screen.findByText('not in October 2026')).toBeInTheDocument()
  })

  it('shows a locked run as Locked with no Compute or Delete', async () => {
    const run = makeRun({
      status: 'approved', approved_by: { id: 2, name: 'Farah Finance' }, approved_at: '2026-12-02T10:00:00Z',
      can: { compute: false, approve: false, destroy: false, edit_inputs: false, reconcile: true },
    })
    setup(run, AUDITOR)
    expect(await screen.findAllByText('Locked')).not.toHaveLength(0)
    expect(screen.getByText('Farah Finance')).toBeInTheDocument()
    expect(screen.queryByRole('button', { name: /compute/i })).not.toBeInTheDocument()
    expect(screen.queryByRole('button', { name: /delete/i })).not.toBeInTheDocument()
  })

  it('shows inputs read-only when meta.editable is false', async () => {
    setup(makeRun({ status: 'approved', can: { compute: false, approve: false, destroy: false, edit_inputs: false, reconcile: false } }), AUDITOR, { editable: false })
    fireEvent.click(await screen.findByRole('tab', { name: 'Inputs' }))
    expect(await screen.findByText('Asha Rao')).toBeInTheDocument()
    expect(screen.getByText('Read-only')).toBeInTheDocument()
    expect(screen.queryByLabelText(/LOP days for/)).not.toBeInTheDocument()
    expect(screen.queryByRole('button', { name: 'Save' })).not.toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'View' })).toBeInTheDocument()
  })

  it('saves edited LOP days and reloads the run', async () => {
    const fetch = setup(makeRun(), HR_ADMIN, { extra: [[/PUT .*\/inputs\/1$/, { ...INPUT_ROW, lop_days: '3.5' }]] })
    fireEvent.click(await screen.findByRole('tab', { name: 'Inputs' }))
    const lop = await screen.findByLabelText('LOP days for Asha Rao')
    fireEvent.change(lop, { target: { value: '3.5' } })
    fireEvent.click(screen.getByRole('button', { name: 'Save' }))
    await waitFor(() => {
      const put = fetch.mock.calls.find(([, i]) => i?.method === 'PUT')
      expect(JSON.parse(String(put![1]!.body))).toEqual({ payroll_input: { lop_days: '3.5', items: INPUT_ROW.items } })
    })
    await waitFor(() => expect(fetch.mock.calls.filter(([u]) => String(u).endsWith('/payroll_runs/7')).length).toBeGreaterThan(1))
  })
})
