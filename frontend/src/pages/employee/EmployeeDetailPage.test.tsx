import { screen } from '@testing-library/react'
import { Route, Routes } from 'react-router-dom'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { HR_ADMIN, makeUser } from '../../test/fixtures'
import { renderWithAuth } from '../../test/renderWithAuth'
import { EmployeeDetailPage } from '../EmployeeDetailPage'
import { compensation, employee, mockApi } from './testData'

afterEach(() => vi.restoreAllMocks())

function renderPage(user: Parameters<typeof renderWithAuth>[1], path: string) {
  return renderWithAuth(<Routes><Route path="/employees/:id" element={<EmployeeDetailPage />} /></Routes>, user, path)
}

describe('EmployeeDetailPage', () => {
  it('hides tabs the viewer cannot use and falls back to Overview', async () => {
    mockApi({ 'GET /employees/7': employee })
    renderPage(makeUser('Viewer', ['employees.read']), '/employees/7?tab=compensation')
    expect(await screen.findByRole('tab', { name: 'Overview', selected: true })).toBeInTheDocument()
    expect(screen.getByRole('tab', { name: 'Statutory' })).toBeInTheDocument()
    expect(screen.queryByRole('tab', { name: 'Compensation' })).not.toBeInTheDocument()
    expect(screen.queryByRole('tab', { name: 'Tax declarations' })).not.toBeInTheDocument()
    expect(screen.queryByRole('button', { name: 'Edit' })).not.toBeInTheDocument()
  })

  it('opens the tab named in the URL', async () => {
    mockApi({
      'GET /employees/7': employee,
      'GET /employees/7/compensations': { data: [compensation()] },
    })
    renderPage(HR_ADMIN, '/employees/7?tab=compensation')
    expect(await screen.findByRole('tab', { name: 'Compensation', selected: true })).toBeInTheDocument()
    expect(await screen.findByText('Compensation history')).toBeInTheDocument()
  })
})
