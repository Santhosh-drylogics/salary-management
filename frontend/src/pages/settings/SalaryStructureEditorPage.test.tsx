import { screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { Route, Routes } from 'react-router-dom'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { HR_ADMIN } from '../../test/fixtures'
import { renderWithAuth } from '../../test/renderWithAuth'
import type { SalaryComponent, SalaryStructure } from '../../types'
import { mockApi, type Handler } from './mockApi'
import { SalaryStructureEditorPage } from './SalaryStructureEditorPage'

const flags = { taxable: true, prorate_on_lop: true, pf_wage: false, esi_wage: true, active: true, in_use: true, statutory_code: null }
const components: SalaryComponent[] = [
  { ...flags, id: 1, code: 'BASIC', name: 'Basic', kind: 'earning', display_order: 10 },
  { ...flags, id: 2, code: 'HRA', name: 'House Rent Allowance', kind: 'earning', display_order: 20 },
  { ...flags, id: 3, code: 'SPECIAL', name: 'Special Allowance', kind: 'earning', display_order: 30 },
  { ...flags, id: 4, code: 'PF_EE', name: 'PF (employee)', kind: 'deduction', display_order: 100, statutory_code: 'pf_employee' },
]
const structure: SalaryStructure = {
  id: 7, name: 'Default', country_code: 'IN', version: 1, lineage_id: 7, active: true, description: null,
  ctc_includes_employer_contributions: true, in_use: false,
  components: [
    { id: 1, salary_component_id: 1, code: 'BASIC', calc_type: 'percent_of_ctc', value: '50.0', base_component_id: null },
    { id: 2, salary_component_id: 2, code: 'HRA', calc_type: 'percent_of_component', value: '40.0', base_component_id: 1 },
    { id: 3, salary_component_id: 3, code: 'SPECIAL', calc_type: 'balancing', value: '0.0', base_component_id: null },
  ],
}

function routes(extra: Handler = () => undefined): Handler {
  return (m, p, b) => {
    const hit = extra(m, p, b)
    if (hit) return hit
    if (m === 'GET' && p === '/salary_components') return [200, { data: components }]
    if (m === 'GET' && p === '/salary_structures/7') return [200, structure]
    return undefined
  }
}

function renderEditor(path = '/salary-structures/7') {
  return renderWithAuth(
    <Routes>
      <Route path="/salary-structures/new" element={<SalaryStructureEditorPage />} />
      <Route path="/salary-structures/:id" element={<SalaryStructureEditorPage />} />
    </Routes>,
    HR_ADMIN, path,
  )
}

afterEach(() => vi.restoreAllMocks())

describe('SalaryStructureEditorPage', () => {
  it('shows the API’s 422 explanation instead of the preview', async () => {
    const spy = mockApi(routes((m, p) => (m === 'POST' && p === '/salary_structures/preview'
      ? [422, { error: 'Validation failed', details: { base: ['needs exactly one balancing component (e.g. Special Allowance)'] } }]
      : undefined)))
    renderEditor()
    expect(await screen.findByText(/needs exactly one balancing component/, {}, { timeout: 3000 })).toBeInTheDocument()
    expect(screen.queryByRole('table', { name: 'Salary breakdown' })).not.toBeInTheDocument()

    const preview = spy.mock.calls.find(([url]) => String(url).endsWith('/salary_structures/preview'))!
    const body = JSON.parse(preview[1]!.body as string)
    expect(body).toMatchObject({ annual_ctc: '1200000', work_state: 'KA', tax_regime: 'new' })
    expect(body.salary_structure.components).toEqual([
      { salary_component_id: 1, calc_type: 'percent_of_ctc', value: '50', base_component_id: null },
      { salary_component_id: 2, calc_type: 'percent_of_component', value: '40', base_component_id: 1 },
      { salary_component_id: 3, calc_type: 'balancing', value: '0', base_component_id: null },
    ])
  })

  it('shows a business-rule error (error only) from the preview', async () => {
    mockApi(routes((m, p) => (m === 'POST' && p === '/salary_structures/preview'
      ? [422, { error: 'Structure doesn’t fit a CTC of ₹12,00,000' }] : undefined)))
    renderEditor()
    expect(await screen.findByText(/doesn’t fit a CTC/, {}, { timeout: 3000 })).toBeInTheDocument()
  })

  it('only offers components placed earlier as the base component', async () => {
    mockApi(routes((m, p) => (m === 'POST' && p === '/salary_structures/preview' ? [422, { error: 'x' }] : undefined)))
    renderEditor()
    const rule2 = await screen.findByTestId('rule-2')
    await userEvent.click(within(rule2).getByRole('combobox', { name: /Of component/ }))
    const options = within(screen.getByRole('listbox')).getAllByRole('option').map((o) => o.textContent)
    expect(options).toEqual(['BASIC · Basic'])
  })

  it('only offers earning components', async () => {
    mockApi(routes((m, p) => (m === 'POST' && p === '/salary_structures/preview' ? [422, { error: 'x' }] : undefined)))
    renderEditor()
    const rule1 = await screen.findByTestId('rule-1')
    await userEvent.click(within(rule1).getByRole('combobox', { name: /Component/ }))
    const options = within(screen.getByRole('listbox')).getAllByRole('option').map((o) => o.textContent)
    expect(options).toEqual(['BASIC · Basic'])
  })

  it('warns before saving an in-use structure and opens the new version', async () => {
    const inUse = { ...structure, in_use: true }
    const v2 = { ...structure, id: 8, version: 2 }
    const spy = mockApi((m, p) => {
      if (m === 'GET' && p === '/salary_components') return [200, { data: components }]
      if (m === 'GET' && p === '/salary_structures/7') return [200, inUse]
      if (m === 'GET' && p === '/salary_structures/8') return [200, v2]
      if (m === 'PATCH' && p === '/salary_structures/7') return [201, v2]
      if (m === 'POST' && p === '/salary_structures/preview') return [422, { error: 'x' }]
      return undefined
    })
    renderEditor()
    await userEvent.click(await screen.findByRole('button', { name: 'Save as new version' }))
    expect(screen.getByText(/Saving creates version 2/)).toBeInTheDocument()
    await userEvent.click(screen.getByRole('button', { name: 'Create v2' }))
    expect(await screen.findByText('Default · v2')).toBeInTheDocument()
    await waitFor(() => expect(spy.mock.calls.some(([url, init]) => String(url).endsWith('/salary_structures/7') && init?.method === 'PATCH')).toBe(true))
  })
})
