import DeleteOutlined from '@mui/icons-material/DeleteOutlined'
import EditOutlined from '@mui/icons-material/EditOutlined'
import Avatar from '@mui/material/Avatar'
import Box from '@mui/material/Box'
import Button from '@mui/material/Button'
import Card from '@mui/material/Card'
import CardContent from '@mui/material/CardContent'
import Stack from '@mui/material/Stack'
import Tab from '@mui/material/Tab'
import Tabs from '@mui/material/Tabs'
import Typography from '@mui/material/Typography'
import { useState } from 'react'
import { useNavigate, useParams, useSearchParams } from 'react-router-dom'
import { ApiError, api } from '../api/client'
import { useAuth } from '../auth/AuthContext'
import { Can } from '../components/Can'
import { ConfirmDialog } from '../components/ConfirmDialog'
import { ErrorBanner } from '../components/ErrorBanner'
import { Label } from '../components/Label'
import { useApi } from '../hooks/useApi'
import type { Employee, Permission } from '../types'
import { errorMessage } from '../utils/errors'
import { initials } from '../utils/format'
import { BreakdownTab } from './employee/BreakdownTab'
import { CompensationTab } from './employee/CompensationTab'
import { EditEmployeeDialog } from './employee/EditEmployeeDialog'
import { OverviewTab } from './employee/OverviewTab'
import { StatutoryTab } from './employee/StatutoryTab'
import { TaxDeclarationsTab } from './employee/TaxDeclarationsTab'
import { NotFoundPage } from './NotFoundPage'

const TABS: { value: string; label: string; permission?: Permission }[] = [
  { value: 'overview', label: 'Overview' },
  { value: 'statutory', label: 'Statutory' },
  { value: 'compensation', label: 'Compensation', permission: 'salaries.read' },
  { value: 'breakdown', label: 'Salary breakdown', permission: 'salaries.read' },
  { value: 'tax', label: 'Tax declarations', permission: 'tax_declarations.read' },
]

export function EmployeeDetailPage() {
  const { id } = useParams()
  const { can } = useAuth()
  const navigate = useNavigate()
  const [searchParams, setSearchParams] = useSearchParams()
  const [notFound, setNotFound] = useState(false)
  const [actionError, setActionError] = useState<string | null>(null)
  const [editing, setEditing] = useState(false)
  const [confirmDelete, setConfirmDelete] = useState(false)
  const employee = useApi(
    () => api.get<Employee>(`/employees/${id}`).catch((e) => {
      if (e instanceof ApiError && e.status === 404) setNotFound(true)
      throw e
    }),
    [id],
  )

  const tabs = TABS.filter((t) => !t.permission || can(t.permission))
  const requested = searchParams.get('tab')
  const tab = tabs.find((t) => t.value === requested)?.value ?? 'overview'

  if (notFound) return <NotFoundPage />
  const e = employee.data

  function selectTab(value: string) {
    const next = new URLSearchParams(searchParams)
    if (value === 'overview') next.delete('tab')
    else next.set('tab', value)
    setSearchParams(next, { replace: true })
  }

  async function remove() {
    setConfirmDelete(false)
    try {
      await api.delete(`/employees/${id}`)
      navigate('/employees')
    } catch (err) {
      setActionError(errorMessage(err))
    }
  }

  return (
    <>
      <ErrorBanner error={employee.error ?? actionError} />
      {e && (
        <>
          <Card sx={{ mb: 3 }}>
            <CardContent sx={{ display: 'flex', flexWrap: 'wrap', alignItems: 'center', gap: 3 }}>
              <Avatar sx={{ width: 64, height: 64, fontSize: 24, bgcolor: 'primary.lighter', color: 'primary.darker' }}>{initials(e.full_name)}</Avatar>
              <Box sx={{ flexGrow: 1 }}>
                <Stack direction="row" spacing={1.5} sx={{ alignItems: 'center' }}>
                  <Typography variant="h4" component="h1">{e.full_name}</Typography>
                  <Label color={e.active ? 'success' : 'default'}>{e.active ? 'Active' : 'Inactive'}</Label>
                </Stack>
                <Typography sx={{ color: 'text.secondary' }}>
                  {e.designation.name} · {e.department.name} · <Box component="code" sx={{ typography: 'body2' }}>{e.employee_code}</Box>
                </Typography>
              </Box>
              <Stack direction="row" spacing={1.5}>
                <Can permission="employees.update">
                  <Button variant="outlined" color="inherit" startIcon={<EditOutlined />} onClick={() => setEditing(true)}>Edit</Button>
                </Can>
                <Can permission="employees.delete">
                  <Button variant="outlined" color="error" startIcon={<DeleteOutlined />} onClick={() => setConfirmDelete(true)}>Delete</Button>
                </Can>
              </Stack>
            </CardContent>
            <Box sx={(t) => ({ px: 3, borderTop: `1px dashed ${t.palette.divider}` })}>
              <Tabs value={tab} onChange={(_, v: string) => selectTab(v)} variant="scrollable" scrollButtons="auto" aria-label="Employee sections">
                {tabs.map((t) => <Tab key={t.value} value={t.value} label={t.label} />)}
              </Tabs>
            </Box>
          </Card>

          {tab === 'overview' && <OverviewTab employee={e} onShowTab={selectTab} />}
          {tab === 'statutory' && <StatutoryTab employee={e} onSaved={employee.reload} />}
          {tab === 'compensation' && <CompensationTab employee={e} onChanged={employee.reload} />}
          {tab === 'breakdown' && <BreakdownTab employee={e} />}
          {tab === 'tax' && <TaxDeclarationsTab employee={e} />}

          {editing && (
            <EditEmployeeDialog employee={e} onClose={() => setEditing(false)} onSaved={() => { setEditing(false); employee.reload() }} />
          )}
        </>
      )}
      <ConfirmDialog
        open={confirmDelete}
        title="Delete employee?"
        content="This deletes the employee and their salary history. It can't be undone."
        onClose={() => setConfirmDelete(false)}
        onConfirm={remove}
      />
    </>
  )
}
