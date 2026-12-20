import Add from '@mui/icons-material/Add'
import Search from '@mui/icons-material/Search'
import Avatar from '@mui/material/Avatar'
import Box from '@mui/material/Box'
import Button from '@mui/material/Button'
import Card from '@mui/material/Card'
import Dialog from '@mui/material/Dialog'
import DialogActions from '@mui/material/DialogActions'
import DialogContent from '@mui/material/DialogContent'
import DialogTitle from '@mui/material/DialogTitle'
import Grid from '@mui/material/Grid'
import InputAdornment from '@mui/material/InputAdornment'
import Link from '@mui/material/Link'
import MenuItem from '@mui/material/MenuItem'
import Stack from '@mui/material/Stack'
import TextField from '@mui/material/TextField'
import Typography from '@mui/material/Typography'
import { DataGrid, type GridColDef, type GridPaginationModel, type GridSortModel } from '@mui/x-data-grid'
import { useMemo, useState, type FormEvent } from 'react'
import { Link as RouterLink, useNavigate } from 'react-router-dom'
import { api, qs } from '../api/client'
import { useAuth } from '../auth/AuthContext'
import { Can } from '../components/Can'
import { DownloadButton } from '../components/DownloadButton'
import { ErrorBanner } from '../components/ErrorBanner'
import { ExportButton } from '../components/ExportButton'
import { Label } from '../components/Label'
import { PageHeader } from '../components/PageHeader'
import { useApi } from '../hooks/useApi'
import { INDIAN_STATES, type Department, type Designation, type Employee, type Paged } from '../types'
import { errorMessage } from '../utils/errors'
import { formatMoney, initials } from '../utils/format'

const SORT_FIELDS: Record<string, string> = { full_name: 'name', employee_code: 'employee_code', email: 'email', country_code: 'country_code' }

export function EmployeesPage() {
  const { can } = useAuth()
  const navigate = useNavigate()
  const [q, setQ] = useState('')
  const [query, setQuery] = useState('')
  const [departmentId, setDepartmentId] = useState('')
  const [country, setCountry] = useState('')
  const [pagination, setPagination] = useState<GridPaginationModel>({ page: 0, pageSize: 25 })
  const [sort, setSort] = useState<GridSortModel>([])
  const [showForm, setShowForm] = useState(false)
  const departments = useApi(() => api.get<{ data: Department[] }>('/departments').catch(() => ({ data: [] })), [])

  const filters = { q: query, department_id: departmentId, country_code: country }
  const sortParams = sort[0] ? { sort: SORT_FIELDS[sort[0].field], direction: sort[0].sort ?? 'asc' } : {}
  const { data, error, loading, reload } = useApi(
    () => api.get<Paged<Employee>>(`/employees${qs({ ...filters, ...sortParams, page: pagination.page + 1, per_page: pagination.pageSize })}`),
    [query, departmentId, country, pagination.page, pagination.pageSize, sort[0]?.field, sort[0]?.sort],
  )
  const showSalary = can('salaries.read')

  const columns = useMemo<GridColDef<Employee>[]>(() => {
    const cols: GridColDef<Employee>[] = [
      {
        field: 'full_name', headerName: 'Employee', flex: 1.6, minWidth: 240,
        renderCell: ({ row }) => (
          <Stack direction="row" spacing={1.5} sx={{ alignItems: 'center', height: 1 }}>
            <Avatar sx={{ width: 34, height: 34, fontSize: 13, bgcolor: 'primary.lighter', color: 'primary.darker' }}>{initials(row.full_name)}</Avatar>
            <Box sx={{ minWidth: 0, lineHeight: 1.3 }}>
              <Link component={RouterLink} to={`/employees/${row.id}`} color="inherit" variant="subtitle2" onClick={(e) => e.stopPropagation()}>
                {row.full_name}
              </Link>
              <Typography variant="body2" noWrap sx={{ color: 'text.disabled' }}>{row.email}</Typography>
            </Box>
          </Stack>
        ),
      },
      { field: 'employee_code', headerName: 'Code', width: 120, renderCell: ({ value }) => <code>{value as string}</code> },
      { field: 'department', headerName: 'Department', flex: 1, minWidth: 140, sortable: false, valueGetter: (_v, row) => row.department.name },
      {
        field: 'designation', headerName: 'Designation', flex: 1.2, minWidth: 180, sortable: false,
        valueGetter: (_v, row) => `${row.designation.name} · L${row.designation.level}`,
      },
      { field: 'country_code', headerName: 'Country', width: 100 },
      {
        field: 'active', headerName: 'Status', width: 110, sortable: false,
        renderCell: ({ row }) => <Label color={row.active ? 'success' : 'default'}>{row.active ? 'Active' : 'Inactive'}</Label>,
      },
    ]
    if (showSalary) {
      cols.push({
        field: 'ctc', headerName: 'Annual CTC', width: 150, align: 'right', headerAlign: 'right', sortable: false,
        valueGetter: (_v, row) => row.current_compensation?.annual_ctc ?? null,
        renderCell: ({ row }) => (row.current_compensation
          ? formatMoney(row.current_compensation.annual_ctc, row.current_compensation.currency)
          : <Typography variant="body2" sx={{ color: 'text.disabled' }}>—</Typography>),
      })
    }
    return cols
  }, [showSalary])

  const resetPage = () => setPagination((p) => ({ ...p, page: 0 }))

  return (
    <>
      <PageHeader
        title="Employees"
        subtitle={data ? `${data.meta.total} employees in your scope` : undefined}
        action={
          <>
            <DownloadButton path={`/employees/export${qs(filters)}`} filename="employees.csv">Export CSV</DownloadButton>
            {showSalary && (
              <>
                <ExportButton kind="bulk_breakdown_xlsx" params={filters} label="Breakdowns (.xlsx)" />
                <ExportButton kind="bulk_breakdown_pdf" params={filters} label="Breakdowns (PDFs)" />
              </>
            )}
            <Can permission="employees.create">
              <Button variant="contained" color="inherit" startIcon={<Add />} onClick={() => setShowForm(true)}>Add employee</Button>
            </Can>
          </>
        }
      />
      <ErrorBanner error={error} />
      <Card>
        <Stack
          component="form" direction={{ xs: 'column', md: 'row' }} spacing={2} sx={{ p: 2.5 }}
          onSubmit={(e) => { e.preventDefault(); resetPage(); setQuery(q) }}
        >
          <TextField
            type="search" placeholder="Search name, code or email…" value={q} onChange={(e) => setQ(e.target.value)}
            onBlur={() => { if (q !== query) { resetPage(); setQuery(q) } }}
            sx={{ width: { xs: 1, md: 340 } }}
            slotProps={{
              htmlInput: { 'aria-label': 'Search employees' },
              input: { startAdornment: <InputAdornment position="start"><Search sx={{ color: 'text.disabled' }} /></InputAdornment> },
            }}
          />
          <TextField select label="Department" value={departmentId} onChange={(e) => { resetPage(); setDepartmentId(e.target.value) }} sx={{ minWidth: 200 }}>
            <MenuItem value="">All departments</MenuItem>
            {departments.data?.data.map((d) => <MenuItem key={d.id} value={String(d.id)}>{d.name}</MenuItem>)}
          </TextField>
          <TextField select label="Country" value={country} onChange={(e) => { resetPage(); setCountry(e.target.value) }} sx={{ minWidth: 140 }}>
            <MenuItem value="">All countries</MenuItem>
            <MenuItem value="IN">India</MenuItem>
            <MenuItem value="US">United States</MenuItem>
          </TextField>
        </Stack>
        <DataGrid
          rows={data?.data ?? []}
          columns={columns}
          rowCount={data?.meta.total ?? 0}
          loading={loading}
          paginationMode="server"
          sortingMode="server"
          paginationModel={pagination}
          onPaginationModelChange={setPagination}
          sortModel={sort}
          onSortModelChange={(model) => { setSort(model); resetPage() }}
          pageSizeOptions={[25, 50, 100]}
          disableRowSelectionOnClick
          disableColumnMenu
          rowHeight={64}
          onRowClick={({ row }) => navigate(`/employees/${row.id}`)}
          localeText={{ noRowsLabel: 'No employees in your scope match.' }}
          aria-label="Employees"
          sx={{ border: 0, '& .MuiDataGrid-row': { cursor: 'pointer' }, minHeight: 360 }}
        />
      </Card>
      <EmployeeFormDialog open={showForm} onClose={() => setShowForm(false)} onCreated={(id) => { setShowForm(false); reload(); navigate(`/employees/${id}`) }} />
    </>
  )
}

const EMPTY = {
  employee_code: '', first_name: '', last_name: '', email: '', department_id: '', designation_id: '', country_code: 'IN',
  date_of_joining: '', work_state: '',
}

function EmployeeFormDialog({ open, onClose, onCreated }: { open: boolean; onClose: () => void; onCreated: (id: number) => void }) {
  const departments = useApi(() => (open ? api.get<{ data: Department[] }>('/departments') : Promise.resolve(null)), [open])
  const designations = useApi(() => (open ? api.get<{ data: Designation[] }>('/designations') : Promise.resolve(null)), [open])
  const [form, setForm] = useState(EMPTY)
  const [error, setError] = useState<string | null>(null)
  const [saving, setSaving] = useState(false)
  const set = (k: keyof typeof EMPTY) => (e: { target: { value: string } }) => setForm({ ...form, [k]: e.target.value })
  const options = designations.data?.data.filter((d) => String(d.department_id) === form.department_id && d.active) ?? []

  async function submit(e: FormEvent) {
    e.preventDefault()
    setSaving(true)
    try {
      const body = Object.fromEntries(Object.entries(form).filter(([, v]) => v !== ''))
      const created = await api.post<Employee>('/employees', { employee: body })
      setForm(EMPTY)
      onCreated(created.id)
    } catch (err) {
      setError(errorMessage(err))
    } finally {
      setSaving(false)
    }
  }

  return (
    <Dialog open={open} onClose={onClose} fullWidth maxWidth="sm" slotProps={{ paper: { component: 'form', onSubmit: submit } as object }}>
      <DialogTitle>Add employee</DialogTitle>
      <DialogContent>
        <ErrorBanner error={error} />
        <Grid container spacing={2.5} sx={{ pt: 1 }}>
          <Grid size={{ xs: 12, sm: 6 }}><TextField label="First name" value={form.first_name} onChange={set('first_name')} required fullWidth /></Grid>
          <Grid size={{ xs: 12, sm: 6 }}><TextField label="Last name" value={form.last_name} onChange={set('last_name')} required fullWidth /></Grid>
          <Grid size={{ xs: 12, sm: 6 }}><TextField label="Employee code" value={form.employee_code} onChange={set('employee_code')} required fullWidth /></Grid>
          <Grid size={{ xs: 12, sm: 6 }}><TextField label="Email" type="email" value={form.email} onChange={set('email')} required fullWidth /></Grid>
          <Grid size={{ xs: 12, sm: 6 }}>
            <TextField select label="Department" value={form.department_id} onChange={(e) => setForm({ ...form, department_id: e.target.value, designation_id: '' })} required fullWidth>
              {departments.data?.data.map((d) => <MenuItem key={d.id} value={String(d.id)}>{d.name}</MenuItem>)}
            </TextField>
          </Grid>
          <Grid size={{ xs: 12, sm: 6 }}>
            <TextField select label="Designation" value={form.designation_id} onChange={set('designation_id')} required fullWidth disabled={!form.department_id}>
              {options.map((d) => <MenuItem key={d.id} value={String(d.id)}>{d.name} (L{d.level})</MenuItem>)}
            </TextField>
          </Grid>
          <Grid size={{ xs: 12, sm: 4 }}>
            <TextField select label="Country" value={form.country_code} onChange={set('country_code')} required fullWidth>
              <MenuItem value="IN">India</MenuItem>
              <MenuItem value="US">United States</MenuItem>
            </TextField>
          </Grid>
          <Grid size={{ xs: 12, sm: 4 }}>
            <TextField label="Date of joining" type="date" value={form.date_of_joining} onChange={set('date_of_joining')} fullWidth slotProps={{ inputLabel: { shrink: true } }} />
          </Grid>
          <Grid size={{ xs: 12, sm: 4 }}>
            <TextField select label="Work state" value={form.work_state} onChange={set('work_state')} fullWidth disabled={form.country_code !== 'IN'} helperText="Drives Professional Tax">
              <MenuItem value="">—</MenuItem>
              {Object.entries(INDIAN_STATES).map(([code, name]) => <MenuItem key={code} value={code}>{name}</MenuItem>)}
            </TextField>
          </Grid>
        </Grid>
      </DialogContent>
      <DialogActions sx={{ p: 3, pt: 0 }}>
        <Button variant="outlined" color="inherit" onClick={onClose}>Cancel</Button>
        <Button type="submit" variant="contained" color="inherit" loading={saving}>Create</Button>
      </DialogActions>
    </Dialog>
  )
}
