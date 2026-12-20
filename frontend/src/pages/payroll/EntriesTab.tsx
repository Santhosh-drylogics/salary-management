import SearchOutlined from '@mui/icons-material/SearchOutlined'
import FormControlLabel from '@mui/material/FormControlLabel'
import InputAdornment from '@mui/material/InputAdornment'
import Stack from '@mui/material/Stack'
import { alpha } from '@mui/material/styles'
import Switch from '@mui/material/Switch'
import TextField from '@mui/material/TextField'
import Tooltip from '@mui/material/Tooltip'
import Typography from '@mui/material/Typography'
import { DataGrid, type GridColDef } from '@mui/x-data-grid'
import { useEffect, useState } from 'react'
import { api, qs } from '../../api/client'
import { ErrorBanner } from '../../components/ErrorBanner'
import { Label } from '../../components/Label'
import { useApi } from '../../hooks/useApi'
import { useServerPagination } from '../../hooks/useServerPagination'
import type { Paged, PayrollEntry, PayrollRun } from '../../types'
import { formatAmount } from '../../utils/format'
import { EntryDetailDialog } from './EntryDetailDialog'

const money = (field: keyof PayrollEntry, headerName: string): GridColDef<PayrollEntry> => ({
  field, headerName, type: 'number', width: 130, sortable: false, align: 'right', headerAlign: 'right',
  valueGetter: (v) => Number(v),
  valueFormatter: (_v, row) => formatAmount(row[field] as string),
})

const COLUMNS: GridColDef<PayrollEntry>[] = [
  { field: 'code', headerName: 'Code', width: 110, sortable: false, valueGetter: (_v, row) => row.employee.employee_code },
  { field: 'name', headerName: 'Name', flex: 1, minWidth: 180, sortable: false, valueGetter: (_v, row) => row.employee.full_name },
  { field: 'department', headerName: 'Department', width: 150, sortable: false, valueGetter: (_v, row) => row.employee.department },
  { field: 'paid_days', headerName: 'Paid days', width: 95, sortable: false, align: 'right', headerAlign: 'right' },
  { field: 'lop_days', headerName: 'LOP', width: 70, sortable: false, align: 'right', headerAlign: 'right' },
  money('gross', 'Gross'),
  money('total_deductions', 'Deductions'),
  money('net_pay', 'Net pay'),
  {
    field: 'status', headerName: 'Status', width: 220, sortable: false,
    renderCell: ({ row }) => row.status === 'ok'
      ? <Label color="success">OK</Label>
      : (
        <Tooltip title={row.error ?? ''}>
          <Stack direction="row" spacing={1} sx={{ alignItems: 'center', height: 1, minWidth: 0 }}>
            <Label color="error">Error</Label>
            <Typography variant="caption" noWrap sx={{ color: 'error.main' }}>{row.error}</Typography>
          </Stack>
        </Tooltip>
      ),
  },
]

export function EntriesTab({ run }: { run: PayrollRun }) {
  const { gridProps, params, resetPage } = useServerPagination()
  const [search, setSearch] = useState('')
  const [q, setQ] = useState('')
  const [onlyErrors, setOnlyErrors] = useState(false)
  const [entryId, setEntryId] = useState<number | null>(null)

  useEffect(() => {
    const t = window.setTimeout(() => setQ(search.trim()), 300)
    return () => window.clearTimeout(t)
  }, [search])

  const entries = useApi(
    () => api.get<Paged<PayrollEntry>>(`/payroll_runs/${run.id}/entries${qs({
      ...params, status: onlyErrors ? 'error' : undefined, q,
    })}`),
    [run.id, run.status, run.computed_at, params.page, params.per_page, onlyErrors, q],
  )

  return (
    <>
      <Stack direction={{ xs: 'column', sm: 'row' }} spacing={2} sx={{ p: 2.5, alignItems: { sm: 'center' } }}>
        <TextField
          size="small" placeholder="Search name or code…" value={search} sx={{ width: { sm: 320 } }}
          onChange={(e) => { setSearch(e.target.value); resetPage() }}
          slotProps={{
            htmlInput: { 'aria-label': 'Search entries' },
            input: { startAdornment: <InputAdornment position="start"><SearchOutlined fontSize="small" /></InputAdornment> },
          }}
        />
        <FormControlLabel
          label="Only errors"
          control={<Switch checked={onlyErrors} onChange={(e) => { setOnlyErrors(e.target.checked); resetPage() }} />}
        />
      </Stack>
      <ErrorBanner error={entries.error} />
      <DataGrid
        rows={entries.data?.data ?? []}
        columns={COLUMNS}
        rowCount={entries.data?.meta.total ?? 0}
        loading={entries.loading}
        {...gridProps}
        disableColumnMenu
        disableRowSelectionOnClick
        autoHeight
        getRowClassName={({ row }) => (row.status === 'error' ? 'row-error' : '')}
        onRowClick={({ row }) => setEntryId(row.id)}
        localeText={{ noRowsLabel: run.status === 'draft' ? 'Compute the run to see entries' : 'No entries' }}
        sx={(t) => ({
          border: 0,
          '& .MuiDataGrid-row': { cursor: 'pointer' },
          '& .row-error': { bgcolor: alpha(t.palette.error.main, 0.08) },
          '& .row-error:hover': { bgcolor: alpha(t.palette.error.main, 0.14) },
        })}
      />
      {entryId !== null && <EntryDetailDialog entryId={entryId} run={run} onClose={() => setEntryId(null)} />}
    </>
  )
}
