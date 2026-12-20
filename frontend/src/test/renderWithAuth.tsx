import { render } from '@testing-library/react'
import type { ReactNode } from 'react'
import { MemoryRouter } from 'react-router-dom'
import { vi } from 'vitest'
import { AuthContext, permissionHelpers, type AuthState } from '../auth/AuthContext'
import { AppThemeProvider } from '../theme/AppThemeProvider'
import type { CurrentUser } from '../types'

export function renderWithAuth(ui: ReactNode, user: CurrentUser | null, path = '/') {
  const value: AuthState = {
    user,
    loading: false,
    sessionExpired: false,
    login: vi.fn(),
    logout: vi.fn(),
    expire: vi.fn(),
    refresh: vi.fn(),
    ...permissionHelpers(user),
  }
  return render(
    <AppThemeProvider>
      <AuthContext.Provider value={value}>
        <MemoryRouter initialEntries={[path]}>{ui}</MemoryRouter>
      </AuthContext.Provider>
    </AppThemeProvider>,
  )
}
