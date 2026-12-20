import AddOutlined from '@mui/icons-material/AddOutlined'
import Button from '@mui/material/Button'
import Card from '@mui/material/Card'
import FormControlLabel from '@mui/material/FormControlLabel'
import Stack from '@mui/material/Stack'
import Switch from '@mui/material/Switch'
import Table from '@mui/material/Table'
import TableBody from '@mui/material/TableBody'
import TableCell from '@mui/material/TableCell'
import TableContainer from '@mui/material/TableContainer'
import TableHead from '@mui/material/TableHead'
import TableRow from '@mui/material/TableRow'
import Typography from '@mui/material/Typography'
import { useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { api } from '../../api/client'
import { ErrorBanner } from '../../components/ErrorBanner'
import { Label } from '../../components/Label'
import { PageHeader } from '../../components/PageHeader'
import { useApi } from '../../hooks/useApi'
import type { SalaryStructure } from '../../types'

export function SalaryStructuresPage() {
  const navigate = useNavigate()
  const { data, error } = useApi(() => api.get<{ data: SalaryStructure[] }>('/salary_structures'), [])
  const [showInactive, setShowInactive] = useState(false)

  const all = data?.data ?? []
  const rows = showInactive ? all : all.filter((s) => s.active)
  const hiddenCount = all.length - all.filter((s) => s.active).length

  return (
    <>
      <PageHeader
        title="Salary structures"
        subtitle="How an annual CTC is split into components. Editing a structure that compensations use creates a new version."
        action={
          <Button variant="contained" color="inherit" startIcon={<AddOutlined />} onClick={() => navigate('/salary-structures/new')}>
            New structure
          </Button>
        }
      />
      <ErrorBanner error={error} />
      <Card>
        <Stack direction="row" sx={{ px: 2.5, py: 1.5, justifyContent: 'flex-end' }}>
          <FormControlLabel
            control={<Switch checked={showInactive} onChange={(e) => setShowInactive(e.target.checked)} />}
            label={`Show inactive versions${hiddenCount ? ` (${hiddenCount})` : ''}`}
          />
        </Stack>
        <TableContainer>
          <Table sx={{ minWidth: 800 }}>
            <TableHead>
              <TableRow>
                <TableCell>Name</TableCell>
                <TableCell>Country</TableCell>
                <TableCell>Version</TableCell>
                <TableCell>Status</TableCell>
                <TableCell align="right">Components</TableCell>
                <TableCell>CTC includes employer contributions</TableCell>
              </TableRow>
            </TableHead>
            <TableBody>
              {rows.map((s) => (
                <TableRow
                  key={s.id} hover sx={{ cursor: 'pointer' }}
                  onClick={() => navigate(`/salary-structures/${s.id}`)}
                >
                  <TableCell>
                    <Typography variant="subtitle2">{s.name}</Typography>
                    {s.description && <Typography variant="body2" sx={{ color: 'text.secondary' }}>{s.description}</Typography>}
                  </TableCell>
                  <TableCell>{s.country_code}</TableCell>
                  <TableCell>v{s.version}</TableCell>
                  <TableCell>
                    <Stack direction="row" spacing={0.5}>
                      <Label color={s.active ? 'success' : 'default'}>{s.active ? 'Active' : 'Inactive'}</Label>
                      {s.in_use && <Label color="primary">In use</Label>}
                    </Stack>
                  </TableCell>
                  <TableCell align="right">{s.components.length}</TableCell>
                  <TableCell>{s.ctc_includes_employer_contributions ? 'Yes' : 'No'}</TableCell>
                </TableRow>
              ))}
              {data && !rows.length && (
                <TableRow>
                  <TableCell colSpan={6} align="center" sx={{ py: 6, color: 'text.secondary' }}>No salary structures yet.</TableCell>
                </TableRow>
              )}
            </TableBody>
          </Table>
        </TableContainer>
      </Card>
    </>
  )
}
