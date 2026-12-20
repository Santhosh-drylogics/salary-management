import { screen } from '@testing-library/react'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { AUDITOR } from '../../test/fixtures'
import { renderWithAuth } from '../../test/renderWithAuth'
import { BreakdownTab } from './BreakdownTab'
import { compensation, employee, mockApi, statement } from './testData'

afterEach(() => vi.restoreAllMocks())

describe('BreakdownTab', () => {
  it('renders the statement with Excel and PDF downloads', async () => {
    mockApi({ 'GET /employees/7/breakdown': { ...statement, compensation: compensation({ status: 'approved' }) } })
    renderWithAuth(<BreakdownTab employee={employee} />, AUDITOR)
    expect(await screen.findByRole('button', { name: 'Download Excel' })).toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'Download PDF' })).toBeInTheDocument()
    expect(screen.getByText('Net take-home (estimated)')).toBeInTheDocument()
  })

  it('shows an empty state when there is no approved compensation', async () => {
    mockApi({})
    renderWithAuth(<BreakdownTab employee={employee} />, AUDITOR)
    expect(await screen.findByText('No approved compensation yet')).toBeInTheDocument()
    expect(screen.queryByRole('button', { name: 'Download Excel' })).not.toBeInTheDocument()
  })
})
