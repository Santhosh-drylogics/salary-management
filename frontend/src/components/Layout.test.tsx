import { screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { describe, expect, it } from 'vitest'
import { HR_ADMIN } from '../test/fixtures'
import { renderWithAuth } from '../test/renderWithAuth'
import { Layout } from './Layout'

describe('Layout', () => {
  it('opens the account menu with both sign-out actions', async () => {
    renderWithAuth(<Layout />, HR_ADMIN)
    await userEvent.click(screen.getByRole('button', { name: 'Account' }))
    expect(screen.getByRole('menuitem', { name: 'Sign out' })).toBeInTheDocument()
    expect(screen.getByRole('menuitem', { name: 'Sign out on all devices' })).toBeInTheDocument()
  })
})
