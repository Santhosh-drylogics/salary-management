import { screen } from '@testing-library/react'
import { describe, expect, it } from 'vitest'
import { AUDITOR, FINANCE, SUPER_ADMIN } from '../test/fixtures'
import { renderWithAuth } from '../test/renderWithAuth'
import { Can } from './Can'

function Actions() {
  return (
    <>
      <Can permission="employees.create"><button>Add employee</button></Can>
      <Can permission="salaries.update"><button>Edit salary</button></Can>
      <Can permission="salaries.approve"><button>Approve</button></Can>
      <Can permission="employees.delete"><button>Delete</button></Can>
    </>
  )
}

describe('Can', () => {
  it.each([['Finance', FINANCE], ['Auditor', AUDITOR]])('hides all write actions for %s', (_, user) => {
    renderWithAuth(<Actions />, user)
    expect(screen.queryAllByRole('button')).toHaveLength(0)
  })

  it('shows every action for Super Admin', () => {
    renderWithAuth(<Actions />, SUPER_ADMIN)
    expect(screen.getAllByRole('button')).toHaveLength(4)
  })

  it('renders a fallback when provided', () => {
    renderWithAuth(<Can permission="roles.manage" fallback={<span>read only</span>}><button>Edit</button></Can>, FINANCE)
    expect(screen.getByText('read only')).toBeInTheDocument()
  })
})
