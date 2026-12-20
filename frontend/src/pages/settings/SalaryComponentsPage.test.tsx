import { screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { HR_ADMIN } from '../../test/fixtures'
import { renderWithAuth } from '../../test/renderWithAuth'
import type { SalaryComponent } from '../../types'
import { mockApi } from './mockApi'
import { SalaryComponentsPage } from './SalaryComponentsPage'

const base = { taxable: true, prorate_on_lop: true, pf_wage: false, esi_wage: true, active: true, in_use: false, statutory_code: null }
const components: SalaryComponent[] = [
  { ...base, id: 1, code: 'BASIC', name: 'Basic', kind: 'earning', pf_wage: true, display_order: 10, in_use: true },
  { ...base, id: 2, code: 'BONUS', name: 'Bonus', kind: 'earning', display_order: 20 },
  { ...base, id: 3, code: 'PF_EE', name: 'Provident Fund (employee)', kind: 'deduction', statutory_code: 'pf_employee', display_order: 100 },
]

afterEach(() => vi.restoreAllMocks())

describe('SalaryComponentsPage', () => {
  it('groups by kind, badges statutory components and blocks deleting them', async () => {
    mockApi((m, p) => (m === 'GET' && p === '/salary_components' ? [200, { data: components }] : undefined))
    renderWithAuth(<SalaryComponentsPage />, HR_ADMIN)

    expect(await screen.findByText('PF_EE')).toBeInTheDocument()
    expect(screen.getByText('Earnings')).toBeInTheDocument()
    expect(screen.getByText('Deductions')).toBeInTheDocument()
    const pfRow = screen.getByText('PF_EE').closest('tr')!
    expect(within(pfRow).getByText('Statutory')).toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'Delete PF_EE' })).toBeDisabled()
    expect(screen.getByRole('button', { name: 'Delete BASIC' })).toBeDisabled() // in use
    expect(screen.getByRole('button', { name: 'Delete BONUS' })).toBeEnabled()
  })

  it('shows the API refusal when a delete fails', async () => {
    mockApi((m, p) => {
      if (m === 'GET' && p === '/salary_components') return [200, { data: components }]
      if (m === 'DELETE' && p === '/salary_components/2') return [422, { error: 'Cannot delete', details: { base: ['is used by a payroll'] } }]
      return undefined
    })
    renderWithAuth(<SalaryComponentsPage />, HR_ADMIN)
    await userEvent.click(await screen.findByRole('button', { name: 'Delete BONUS' }))
    await userEvent.click(screen.getByRole('button', { name: 'Delete' }))
    expect(await screen.findByText(/is used by a payroll/)).toBeInTheDocument()
  })

  it('validates the code and shows field errors from a 422', async () => {
    const spy = mockApi((m, p) => {
      if (m === 'GET' && p === '/salary_components') return [200, { data: components }]
      if (m === 'POST' && p === '/salary_components') return [422, { error: 'Validation failed', details: { code: ['has already been taken'] } }]
      return undefined
    })
    renderWithAuth(<SalaryComponentsPage />, HR_ADMIN)
    await userEvent.click(await screen.findByRole('button', { name: 'New component' }))
    await userEvent.type(screen.getByLabelText(/Code/), 'basic')
    await userEvent.type(screen.getByLabelText(/Name/), 'Basic again')
    await userEvent.click(screen.getByRole('button', { name: 'Create' }))
    expect(await screen.findByText('has already been taken')).toBeInTheDocument()
    const post = spy.mock.calls.find(([, init]) => init?.method === 'POST')!
    expect(JSON.parse(post[1]!.body as string).salary_component.code).toBe('BASIC')
  })
})
