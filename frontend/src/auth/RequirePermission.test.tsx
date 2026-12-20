import { screen } from '@testing-library/react'
import { Route, Routes } from 'react-router-dom'
import { describe, expect, it } from 'vitest'
import { AccessDeniedPage } from '../pages/AccessDeniedPage'
import { AUDITOR, HR_EXEC } from '../test/fixtures'
import { renderWithAuth } from '../test/renderWithAuth'
import { RequirePermission } from './RequirePermission'

function routes() {
  return (
    <Routes>
      <Route path="/login" element={<p>Login page</p>} />
      <Route path="/403" element={<AccessDeniedPage />} />
      <Route
        path="/audit-logs"
        element={<RequirePermission anyOf={['audit_logs.read']}><p>Audit content</p></RequirePermission>}
      />
    </Routes>
  )
}

describe('RequirePermission', () => {
  it('redirects a user without the permission to the 403 page', () => {
    renderWithAuth(routes(), HR_EXEC, '/audit-logs')
    expect(screen.queryByText('Audit content')).not.toBeInTheDocument()
    expect(screen.getByRole('heading', { name: 'Access denied' })).toBeInTheDocument()
    expect(screen.getByText('audit_logs.read')).toBeInTheDocument()
    expect(screen.getByText('/audit-logs')).toBeInTheDocument()
  })

  it('renders the route for a user with the permission', () => {
    renderWithAuth(routes(), AUDITOR, '/audit-logs')
    expect(screen.getByText('Audit content')).toBeInTheDocument()
  })

  it('redirects anonymous users to login', () => {
    renderWithAuth(routes(), null, '/audit-logs')
    expect(screen.getByText('Login page')).toBeInTheDocument()
  })
})
