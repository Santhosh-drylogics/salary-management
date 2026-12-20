import Card from '@mui/material/Card'
import Checkbox from '@mui/material/Checkbox'
import Table from '@mui/material/Table'
import TableBody from '@mui/material/TableBody'
import TableCell from '@mui/material/TableCell'
import TableContainer from '@mui/material/TableContainer'
import TableHead from '@mui/material/TableHead'
import TableRow from '@mui/material/TableRow'
import Typography from '@mui/material/Typography'
import { useState } from 'react'
import { api } from '../api/client'
import { ErrorBanner } from '../components/ErrorBanner'
import { PageHeader } from '../components/PageHeader'
import { useApi } from '../hooks/useApi'
import type { Permission, RoleWithPermissions } from '../types'
import { errorMessage } from '../utils/errors'

interface RolesResponse { data: RoleWithPermissions[]; permissions: { key: Permission; description: string }[] }

export function RolesPage() {
  const { data, error, reload } = useApi(() => api.get<RolesResponse>('/roles'), [])
  const [saveError, setSaveError] = useState<string | null>(null)

  async function toggle(role: RoleWithPermissions, key: Permission) {
    const next = role.permissions.includes(key) ? role.permissions.filter((p) => p !== key) : [...role.permissions, key]
    setSaveError(null)
    try {
      await api.patch(`/roles/${role.id}`, { permission_keys: next })
      reload()
    } catch (err) {
      setSaveError(errorMessage(err))
    }
  }

  return (
    <>
      <PageHeader title="Roles & permissions" subtitle="Changes apply immediately and are recorded in the audit log." />
      <ErrorBanner error={error ?? saveError} />
      {data && (
        <Card>
          <TableContainer sx={{ maxHeight: '75vh' }}>
            <Table stickyHeader size="small">
              <TableHead>
                <TableRow>
                  <TableCell sx={{ minWidth: 260, position: 'sticky', left: 0, zIndex: 3 }}>Permission</TableCell>
                  {data.data.map((r) => <TableCell key={r.id} align="center" sx={{ whiteSpace: 'nowrap' }}>{r.name}</TableCell>)}
                </TableRow>
              </TableHead>
              <TableBody>
                {data.permissions.map((p) => (
                  <TableRow key={p.key} hover>
                    <TableCell sx={{ position: 'sticky', left: 0, bgcolor: 'background.paper', zIndex: 1 }}>
                      <code>{p.key}</code>
                      <Typography variant="caption" sx={{ display: 'block', color: 'text.secondary' }}>{p.description}</Typography>
                    </TableCell>
                    {data.data.map((r) => (
                      <TableCell key={r.id} align="center">
                        <Checkbox
                          checked={r.permissions.includes(p.key)}
                          onChange={() => toggle(r, p.key)}
                          slotProps={{ input: { 'aria-label': `${r.name}: ${p.key}` } }}
                        />
                      </TableCell>
                    ))}
                  </TableRow>
                ))}
              </TableBody>
            </Table>
          </TableContainer>
        </Card>
      )}
    </>
  )
}
