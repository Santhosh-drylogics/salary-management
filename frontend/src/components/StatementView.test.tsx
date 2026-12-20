import { screen } from '@testing-library/react'
import { describe, expect, it } from 'vitest'
import { renderWithAuth } from '../test/renderWithAuth'
import { SUPER_ADMIN } from '../test/fixtures'
import type { Statement } from '../types'
import { StatementView } from './StatementView'

const statement: Statement = {
  annual_ctc: '1200000.0',
  rows: [
    { code: 'BASIC', name: 'Basic', kind: 'earning', monthly: '40000.0', annual: '480000.0' },
    { code: 'PF_ER', name: 'Provident Fund (employer)', kind: 'employer_contribution', monthly: '1800.0', annual: '21600.0' },
    { code: 'PF_EE', name: 'Provident Fund (employee)', kind: 'deduction', monthly: '1800.0', annual: '21600.0' },
  ],
  totals: {
    gross: { monthly: '96276.0', annual: '1155312.0' },
    employer_contributions: { monthly: '3724.0', annual: '44688.0' },
    ctc: { monthly: '100000.0', annual: '1200000.0' },
    deductions: { monthly: '2008.33', annual: '24100.0' },
    net_pay: { monthly: '94267.67', annual: '1131212.0' },
  },
  tax: {
    regime: 'new', months_remaining: 12, projected: { taxable: '1155312.0' },
    deductions: [{ label: 'Standard deduction', amount: '75000.0' }],
    taxable_income: '1080312.0', annual_tax: '0.0', tds_so_far: '0.0', monthly_tds: '0.0',
  },
  trace: ['BASIC = 40% of CTC'],
  unverified: true,
}

describe('StatementView', () => {
  it('shows sections, Indian-grouped totals and the unverified warning', () => {
    renderWithAuth(<StatementView statement={statement} />, SUPER_ADMIN)
    expect(screen.getByText('Earnings')).toBeInTheDocument()
    expect(screen.getByText('Employer contributions')).toBeInTheDocument()
    expect(screen.getByText('Cost to company (CTC)')).toBeInTheDocument()
    expect(screen.getByText('12,00,000')).toBeInTheDocument()
    expect(screen.getByText('11,31,212')).toBeInTheDocument()
    expect(screen.getByText(/hasn't verified/)).toBeInTheDocument()
  })
})
