import { screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { Route, Routes } from 'react-router-dom'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { HR_ADMIN } from '../../test/fixtures'
import { renderWithAuth } from '../../test/renderWithAuth'
import type { StatutoryRuleSet } from '../../types'
import { mockApi } from './mockApi'
import { StatutoryRuleSetPage } from './StatutoryRuleSetPage'
import { StatutorySettingsPage } from './StatutorySettingsPage'

const regime = {
  standard_deduction: 75000, slabs: [{ upto: 400000, rate: 0 }, { upto: null, rate: 30 }],
  rebate: { income_limit: 1200000, max_rebate: 60000, marginal_relief: true }, surcharge: [],
  hra_exemption: false, professional_tax_deduction: false, employee_pf_in_80c: false,
}
const params = {
  unverified: true,
  proration: { basis: 'calendar' },
  pf: { employee_rate: 12, employer_rate: 12, eps_rate: 8.33, wage_ceiling: 15000, contribute_on_actual_wage: false },
  esi: { employee_rate: 0.75, employer_rate: 3.25, gross_ceiling: 21000 },
  gratuity: { rate: 4.81 },
  professional_tax: { KA: { frequency: 'monthly', slabs: [{ from: 0, to: 24999.99, amount: 0 }, { from: 25000, to: null, amount: 200 }], february_amount: 300 } },
  income_tax: {
    cess_rate: 4, regimes: { new: regime, old: regime },
    declaration_categories: { '80C': { label: '80C', limit: 150000, regimes: ['old'], reduces: 'deductions' } },
    hra: { metro_rate: 50, non_metro_rate: 40, hra_component: 'HRA', salary_components: ['BASIC'] },
  },
}
const ruleSet = (overrides: Partial<StatutoryRuleSet>): StatutoryRuleSet => ({
  id: 1, country_code: 'IN', financial_year: '2026-27', version: 1, status: 'active', notes: 'Seeded', unverified: true,
  activated_at: '2026-04-01T00:00:00Z', created_at: '2026-03-01T00:00:00Z', created_by: null, activated_by: { id: 1, name: 'Admin' },
  in_use: true, params, diff_from_active: [], ...overrides,
})
const active = ruleSet({})
const draft = ruleSet({
  id: 2, version: 2, status: 'draft', activated_at: null, activated_by: null, in_use: false, notes: 'Raise PF ceiling',
  diff_from_active: [{ path: '/pf/wage_ceiling', from: 15000, to: 18000 }],
})

function renderRuleSet(id: number) {
  return renderWithAuth(
    <Routes>
      <Route path="/statutory" element={<div>Rule set list</div>} />
      <Route path="/statutory/:id" element={<StatutoryRuleSetPage />} />
    </Routes>,
    HR_ADMIN, `/statutory/${id}`,
  )
}

afterEach(() => vi.restoreAllMocks())

describe('StatutoryRuleSetPage', () => {
  it('is read-only for an active rule set', async () => {
    mockApi((m, p) => (m === 'GET' && p === '/statutory_rule_sets/1' ? [200, active] : undefined))
    renderRuleSet(1)
    expect(await screen.findByText(/Active and retired rule sets can’t be edited/)).toBeInTheDocument()
    expect(screen.queryByRole('button', { name: 'Activate' })).not.toBeInTheDocument()
    expect(screen.queryByRole('button', { name: 'Save draft' })).not.toBeInTheDocument()
    expect(screen.getByRole('button', { name: /New draft from this version/ })).toBeInTheDocument()
    await userEvent.click(screen.getByRole('tab', { name: 'PF, ESI & gratuity' }))
    expect(screen.getAllByLabelText('Employee rate')[0]).toBeDisabled()
  })

  it('shows Activate for a draft, lists the diff and activates', async () => {
    const spy = mockApi((m, p) => {
      if (m === 'GET' && p === '/statutory_rule_sets/2') return [200, draft]
      if (m === 'POST' && p === '/statutory_rule_sets/2/activate') return [200, { ...draft, status: 'active' }]
      return undefined
    })
    renderRuleSet(2)
    expect(await screen.findByRole('button', { name: 'Activate' })).toBeEnabled()
    expect(screen.getByText('/pf/wage_ceiling')).toBeInTheDocument()
    await userEvent.click(screen.getByRole('button', { name: 'Activate' }))
    expect(screen.getByText(/retires the currently active version/)).toBeInTheDocument()
    await userEvent.click(screen.getAllByRole('button', { name: 'Activate' }).at(-1)!)
    await waitFor(() => expect(spy.mock.calls.some(([url, init]) => String(url).endsWith('/statutory_rule_sets/2/activate') && init?.method === 'POST')).toBe(true))
  })

  it('shows JSON-pointer errors from a 422 and highlights the field', async () => {
    const spy = mockApi((m, p) => {
      if (m === 'GET' && p === '/statutory_rule_sets/2') return [200, draft]
      if (m === 'PATCH' && p === '/statutory_rule_sets/2') {
        return [422, { error: 'Validation failed', details: { params: ['/pf/employee_rate: number at `/pf/employee_rate` is greater than 100'] } }]
      }
      return undefined
    })
    renderRuleSet(2)
    await userEvent.click(await screen.findByRole('tab', { name: 'PF, ESI & gratuity' }))
    const field = screen.getAllByLabelText('Employee rate')[0]!
    await userEvent.clear(field)
    await userEvent.type(field, '120')
    expect(screen.getByRole('button', { name: 'Activate' })).toBeDisabled() // unsaved changes
    await userEvent.click(screen.getByRole('button', { name: 'Save draft' }))

    expect(await screen.findByText(/\/pf\/employee_rate: number/)).toBeInTheDocument()
    expect(field).toHaveAttribute('aria-invalid', 'true')
    const patch = spy.mock.calls.find(([, init]) => init?.method === 'PATCH')!
    expect(JSON.parse(patch[1]!.body as string).statutory_rule_set.params.pf.employee_rate).toBe(120)
  })

  it('keeps the raw JSON tab in sync and reports parse errors', async () => {
    mockApi((m, p) => (m === 'GET' && p === '/statutory_rule_sets/2' ? [200, draft] : undefined))
    renderRuleSet(2)
    await userEvent.click(await screen.findByRole('tab', { name: 'Advanced: raw JSON' }))
    const json = screen.getByLabelText('Raw JSON')
    expect((json as HTMLTextAreaElement).value).toContain('"wage_ceiling": 15000')
    await userEvent.type(json, '{{garbage')
    expect(screen.getByText(/JSON error/)).toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'Save draft' })).toBeDisabled()
  })
})

describe('StatutorySettingsPage', () => {
  it('groups versions by financial year and starts a new year from the latest active version', async () => {
    const spy = mockApi((m, p) => {
      if (m === 'GET' && p === '/statutory_rule_sets') return [200, { data: [draft, active] }]
      if (m === 'POST' && p === '/statutory_rule_sets') return [201, ruleSet({ id: 9, financial_year: '2027-28', status: 'draft' })]
      return undefined
    })
    renderWithAuth(
      <Routes>
        <Route path="/statutory" element={<StatutorySettingsPage />} />
        <Route path="/statutory/:id" element={<div>Rule set 9</div>} />
      </Routes>,
      HR_ADMIN, '/statutory',
    )
    expect(await screen.findByText('FY 2026-27')).toBeInTheDocument()
    expect(screen.getByText('Raise PF ceiling')).toBeInTheDocument()
    expect(screen.getAllByText('Unverified')).toHaveLength(2)

    await userEvent.click(screen.getByRole('button', { name: 'New financial year' }))
    expect(screen.getByLabelText('Financial year')).toHaveValue('2027-28')
    await userEvent.click(screen.getByRole('button', { name: 'Create draft' }))
    expect(await screen.findByText('Rule set 9')).toBeInTheDocument()
    const post = spy.mock.calls.find(([, init]) => init?.method === 'POST')!
    expect(JSON.parse(post[1]!.body as string)).toEqual({ copy_from_id: 1, statutory_rule_set: { financial_year: '2027-28', notes: null } })
  })
})
