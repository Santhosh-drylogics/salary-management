import { screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { FINANCE, HR_ADMIN } from '../../test/fixtures'
import { renderWithAuth } from '../../test/renderWithAuth'
import { financialYear } from '../../utils/format'
import { TaxDeclarationsTab } from './TaxDeclarationsTab'
import { employee, mockApi, requestBody } from './testData'

afterEach(() => vi.restoreAllMocks())

const fy = financialYear()
const response = {
  data: [{
    id: 1, employee_id: 7, financial_year: fy, regime: 'old', items: { '80C': '100000.0' }, monthly_rent: '20000.0',
    metro_city: true, updated_at: '2026-06-01T10:00:00Z', entered_by: { id: 3, name: 'Priya HR' },
  }],
  categories: {
    '80C': { label: '80C – PPF, ELSS', limit: 150000, regimes: ['old'] },
    '80D': { label: '80D – health insurance', limit: 75000, regimes: ['old'] },
  },
}

describe('TaxDeclarationsTab', () => {
  it('is read-only for a viewer with tax_declarations.read only', async () => {
    mockApi({ 'GET /employees/7/tax_declarations': response })
    renderWithAuth(<TaxDeclarationsTab employee={employee} />, FINANCE)
    const field = await screen.findByLabelText('80C – PPF, ELSS')
    expect(field).toBeDisabled()
    expect(field).toHaveValue(100000)
    expect(screen.getByLabelText('Monthly rent paid (₹)')).toBeDisabled()
    expect(screen.getByLabelText('Old regime')).toBeDisabled()
    expect(screen.queryByRole('button', { name: 'Save declaration' })).not.toBeInTheDocument()
    expect(screen.getByText(/Last updated by Priya HR/)).toBeInTheDocument()
    expect(screen.getByText('limit ₹1,50,000')).toBeInTheDocument()
  })

  it('saves the declaration for a manager', async () => {
    const spy = mockApi({
      'GET /employees/7/tax_declarations': response,
      [`PUT /employees/7/tax_declarations/${fy}`]: response.data[0],
    })
    renderWithAuth(<TaxDeclarationsTab employee={employee} />, HR_ADMIN)
    await userEvent.type(await screen.findByLabelText('80D – health insurance'), '25000')
    await userEvent.click(screen.getByRole('button', { name: 'Save declaration' }))
    await waitFor(() => expect(requestBody(spy, 'PUT', `/tax_declarations/${fy}`)).toEqual({
      tax_declaration: { regime: 'old', items: { '80C': '100000', '80D': '25000' }, monthly_rent: '20000', metro_city: true },
    }))
  })
})
