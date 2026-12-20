import { screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { describe, expect, it } from 'vitest'
import { AUDITOR, FINANCE, HR_EXEC, SUPER_ADMIN, makeUser } from '../test/fixtures'
import { renderWithAuth } from '../test/renderWithAuth'
import { navTree } from '../navigation/navConfig'
import { permissionHelpers } from '../auth/AuthContext'
import { Sidebar } from './Sidebar'

const links = () => screen.getAllByRole('link').map((a) => a.textContent)
const menus = () => screen.queryAllByRole('button', { expanded: false }).concat(screen.queryAllByRole('button', { expanded: true })).map((b) => b.textContent)
const tree = (user: Parameters<typeof permissionHelpers>[0]) =>
  navTree(permissionHelpers(user).canAny).map((e) => (e.type === 'link' ? e.item.label : `${e.label}: ${e.items.map((i) => i.label).join(', ')}`))

describe('Sidebar', () => {
  it('groups pages into expandable menus that open and close', async () => {
    renderWithAuth(<Sidebar />, FINANCE)
    expect(links()).toEqual(['Dashboard', 'Employees', 'Audit log'])
    const payroll = screen.getByRole('button', { name: 'Payroll' })
    expect(payroll).toHaveAttribute('aria-expanded', 'false')
    await userEvent.click(payroll)
    expect(payroll).toHaveAttribute('aria-expanded', 'true')
    expect(links()).toEqual(['Dashboard', 'Employees', 'Payroll runs', 'My exports', 'Audit log'])
    await userEvent.click(payroll)
    expect(screen.queryByRole('link', { name: 'Payroll runs' })).not.toBeInTheDocument()
  })

  it('opens the menu that holds the current page', () => {
    renderWithAuth(<Sidebar />, SUPER_ADMIN, '/salary-structures/3')
    expect(screen.getByRole('button', { name: 'Payroll setup' })).toHaveAttribute('aria-expanded', 'true')
    expect(screen.getByRole('link', { name: 'Salary structures' })).toHaveClass('active')
    expect(screen.getByRole('button', { name: 'Administration' })).toHaveAttribute('aria-expanded', 'false')
  })

  it('shows only permitted pages, and a one-page section as a plain link', () => {
    expect(tree(FINANCE)).toEqual(['Dashboard', 'Employees', 'Payroll: Payroll runs, My exports', 'Audit log'])
    expect(tree(AUDITOR)).toEqual(['Dashboard', 'Employees', 'Payroll: Payroll runs, My exports', 'Audit log'])
    expect(tree(HR_EXEC)).toEqual(['Dashboard', 'Employees', 'Payroll: Payroll runs, My exports', 'Import employees'])
  })

  it('shows every menu for Super Admin', () => {
    renderWithAuth(<Sidebar />, SUPER_ADMIN)
    expect(menus().sort()).toEqual(['Administration', 'Organization', 'Payroll', 'Payroll setup'])
    expect(tree(SUPER_ADMIN).flatMap((e) => e.split(/[:,] /)).length).toBe(17) // 13 pages + 4 menu labels
  })

  it('shows nothing for a user without permissions', () => {
    renderWithAuth(<Sidebar />, makeUser('Nobody', []))
    expect(screen.queryAllByRole('link')).toHaveLength(0)
    expect(menus()).toHaveLength(0)
  })
})
