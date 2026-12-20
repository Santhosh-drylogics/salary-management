import Card from '@mui/material/Card'
import MenuItem from '@mui/material/MenuItem'
import Stack from '@mui/material/Stack'
import TextField from '@mui/material/TextField'
import Tooltip from '@mui/material/Tooltip'
import Typography from '@mui/material/Typography'
import { DataGrid, type GridColDef, type GridPaginationModel } from '@mui/x-data-grid'
import { useState } from 'react'
import { api, qs } from '../api/client'
import { ErrorBanner } from '../components/ErrorBanner'
import { Label } from '../components/Label'
import { PageHeader } from '../components/PageHeader'
import { useApi } from '../hooks/useApi'
import type { AuditLogEntry, Paged } from '../types'
import { formatDateTime } from '../utils/format'

const COLUMNS: GridColDef<AuditLogEntry>[] = [
  { field: 'created_at', headerName: 'When', width: 190, valueFormatter: (v: string) => formatDateTime(v) },
  {
    field: 'user', headerName: 'User', flex: 1, minWidth: 160,
    renderCell: ({ row }) => row.user?.name ?? <Typography variant="body2" sx={{ color: 'text.disabled', lineHeight: 'inherit' }}>anonymous</Typography>,
  },
  { field: 'action', headerName: 'Action', flex: 1, minWidth: 200, renderCell: ({ value }) => <code>{value as string}</code> },
  {
    field: 'outcome', headerName: 'Outcome', width: 110,
    renderCell: ({ row }) => <Label color={row.outcome === 'allowed' ? 'success' : 'error'}>{row.outcome}</Label>,
  },
  {
    field: 'resource', headerName: 'Resource', width: 180,
    valueGetter: (_v, row) => (row.resource_type ? `${row.resource_type} #${row.resource_id}` : '—'),
  },
  {
    field: 'metadata', headerName: 'Details', flex: 1.5, minWidth: 240,
    renderCell: ({ row }) => (
      <Tooltip title={<pre style={{ margin: 0, whiteSpace: 'pre-wrap' }}>{JSON.stringify(row.metadata, null, 2)}</pre>}>
        <Typography component="code" noWrap sx={{ display: 'block', color: 'text.secondary', fontSize: 12, lineHeight: 'inherit' }}>
          {JSON.stringify(row.metadata)}
        </Typography>
      </Tooltip>
    ),
  },
]

export function AuditLogsPage() {
  const [outcome, setOutcome] = useState('')
  const [action, setAction] = useState('')
  const [actionQuery, setActionQuery] = useState('')
  const [pagination, setPagination] = useState<GridPaginationModel>({ page: 0, pageSize: 50 })
  const { data, error, loading } = useApi(
    () => api.get<Paged<AuditLogEntry>>(`/audit_logs${qs({ outcome, action_name: actionQuery, page: pagination.page + 1, per_page: pagination.pageSize })}`),
    [outcome, actionQuery, pagination.page, pagination.pageSize],
  )
  const resetPage = () => setPagination((p) => ({ ...p, page: 0 }))

  return (
    <>
      <PageHeader title="Audit log" subtitle="Sensitive actions and denied attempts. Entries can't be edited." />
      <ErrorBanner error={error} />
      <Card>
        <Stack
          component="form" direction={{ xs: 'column', sm: 'row' }} spacing={2} sx={{ p: 2.5 }}
          onSubmit={(e) => { e.preventDefault(); resetPage(); setActionQuery(action.trim()) }}
        >
          <TextField select label="Outcome" value={outcome} onChange={(e) => { resetPage(); setOutcome(e.target.value) }} sx={{ width: 180 }}>
            <MenuItem value="">All outcomes</MenuItem>
            <MenuItem value="allowed">Allowed</MenuItem>
            <MenuItem value="denied">Denied</MenuItem>
          </TextField>
          <TextField
            label="Action" placeholder="e.g. payroll_run.approve" value={action}
            onChange={(e) => setAction(e.target.value)}
            onBlur={() => { if (action.trim() !== actionQuery) { resetPage(); setActionQuery(action.trim()) } }}
            helperText="Exact action name; press Enter to filter" sx={{ width: { xs: 1, sm: 320 } }}
          />
        </Stack>
        <DataGrid
          rows={data?.data ?? []}
          columns={COLUMNS}
          rowCount={data?.meta.total ?? 0}
          loading={loading}
          paginationMode="server"
          paginationModel={pagination}
          onPaginationModelChange={setPagination}
          pageSizeOptions={[25, 50, 100]}
          disableRowSelectionOnClick
          disableColumnMenu
          disableColumnSorting
          localeText={{ noRowsLabel: 'No audit entries match.' }}
          aria-label="Audit log"
          sx={{ border: 0, minHeight: 360 }}
        />
      </Card>
    </>
  )
}
