import AddOutlined from '@mui/icons-material/AddOutlined'
import DeleteOutlined from '@mui/icons-material/DeleteOutlined'
import SearchOutlined from '@mui/icons-material/SearchOutlined'
import Alert from '@mui/material/Alert'
import Button from '@mui/material/Button'
import Checkbox from '@mui/material/Checkbox'
import Dialog from '@mui/material/Dialog'
import DialogActions from '@mui/material/DialogActions'
import DialogContent from '@mui/material/DialogContent'
import DialogTitle from '@mui/material/DialogTitle'
import FormControlLabel from '@mui/material/FormControlLabel'
import IconButton from '@mui/material/IconButton'
import InputAdornment from '@mui/material/InputAdornment'
import LinearProgress from '@mui/material/LinearProgress'
import MenuItem from '@mui/material/MenuItem'
import Stack from '@mui/material/Stack'
import Switch from '@mui/material/Switch'
import Table from '@mui/material/Table'
import TableBody from '@mui/material/TableBody'
import TableCell from '@mui/material/TableCell'
import TableContainer from '@mui/material/TableContainer'
import TableHead from '@mui/material/TableHead'
import TablePagination from '@mui/material/TablePagination'
import TableRow from '@mui/material/TableRow'
import TextField from '@mui/material/TextField'
import Typography from '@mui/material/Typography'
import { useEffect, useState } from 'react'
import { api, qs } from '../../api/client'
import { ErrorBanner } from '../../components/ErrorBanner'
import { Label } from '../../components/Label'
import { useApi } from '../../hooks/useApi'
import type { PayrollInputItem, PayrollInputRow, PayrollRun } from '../../types'
import { errorMessage } from '../../utils/errors'
import { formatAmount } from '../../utils/format'

interface InputsPage {
  data: PayrollInputRow[]
  meta: { page: number; per_page: number; total: number; editable: boolean }
}

export function InputsTab({ run, onSaved }: { run: PayrollRun; onSaved: () => void }) {
  const [page, setPage] = useState(0)
  const [perPage, setPerPage] = useState(25)
  const [search, setSearch] = useState('')
  const [q, setQ] = useState('')
  const [onlyWithInput, setOnlyWithInput] = useState(false)
  const [version, setVersion] = useState(0)

  useEffect(() => {
    const t = window.setTimeout(() => setQ(search.trim()), 300)
    return () => window.clearTimeout(t)
  }, [search])

  const inputs = useApi(
    () => api.get<InputsPage>(`/payroll_runs/${run.id}/inputs${qs({
      page: page + 1, per_page: perPage, q, only_with_input: onlyWithInput ? 'true' : undefined,
    })}`),
    [run.id, run.status, page, perPage, q, onlyWithInput, version],
  )
  const editable = inputs.data?.meta.editable ?? false

  return (
    <>
      <Stack direction={{ xs: 'column', sm: 'row' }} spacing={2} sx={{ p: 2.5, alignItems: { sm: 'center' } }}>
        <TextField
          size="small" placeholder="Search name or code…" value={search} sx={{ width: { sm: 320 } }}
          onChange={(e) => { setSearch(e.target.value); setPage(0) }}
          slotProps={{
            htmlInput: { 'aria-label': 'Search inputs' },
            input: { startAdornment: <InputAdornment position="start"><SearchOutlined fontSize="small" /></InputAdornment> },
          }}
        />
        <FormControlLabel
          label="Only employees with inputs"
          control={<Switch checked={onlyWithInput} onChange={(e) => { setOnlyWithInput(e.target.checked); setPage(0) }} />}
        />
        {inputs.data && !editable && <Label>Read-only</Label>}
      </Stack>
      <ErrorBanner error={inputs.error} />
      {inputs.loading && <LinearProgress sx={{ height: 2 }} />}
      <TableContainer>
        <Table sx={{ minWidth: 820 }}>
          <TableHead>
            <TableRow>
              <TableCell>Employee</TableCell>
              <TableCell>Department</TableCell>
              <TableCell width={140}>LOP days</TableCell>
              <TableCell>One-off items</TableCell>
              <TableCell align="right" />
            </TableRow>
          </TableHead>
          <TableBody>
            {inputs.data?.data.length === 0 && (
              <TableRow><TableCell colSpan={5} sx={{ color: 'text.disabled', textAlign: 'center', py: 3 }}>No employees</TableCell></TableRow>
            )}
            {inputs.data?.data.map((row) => (
              <InputRowEditor
                key={`${row.employee.id}-${row.updated_at ?? ''}`}
                runId={run.id}
                row={row}
                editable={editable}
                onSaved={() => { setVersion((v) => v + 1); onSaved() }}
              />
            ))}
          </TableBody>
        </Table>
      </TableContainer>
      <TablePagination
        component="div"
        count={inputs.data?.meta.total ?? 0}
        page={page}
        rowsPerPage={perPage}
        rowsPerPageOptions={[25, 50, 100]}
        onPageChange={(_e, p) => setPage(p)}
        onRowsPerPageChange={(e) => { setPerPage(Number(e.target.value)); setPage(0) }}
      />
    </>
  )
}

function itemsSummary(items: PayrollInputItem[]) {
  if (items.length === 0) return '—'
  return items.map((i) => `${i.label} ${i.kind === 'deduction' ? '−' : '+'}${formatAmount(i.amount)}`).join(', ')
}

function InputRowEditor({ runId, row, editable, onSaved }: {
  runId: number
  row: PayrollInputRow
  editable: boolean
  onSaved: () => void
}) {
  const [lop, setLop] = useState(row.lop_days)
  const [saving, setSaving] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [itemsOpen, setItemsOpen] = useState(false)
  const lopNumber = Number(lop)
  const lopValid = lop !== '' && Number.isFinite(lopNumber) && lopNumber >= 0 && lopNumber <= 31 && (lopNumber * 2) % 1 === 0
  const dirty = Number(lop) !== Number(row.lop_days)

  async function save(items: PayrollInputItem[]) {
    setSaving(true)
    setError(null)
    try {
      await api.put(`/payroll_runs/${runId}/inputs/${row.employee.id}`, { payroll_input: { lop_days: lop, items } })
      setSaving(false)
      setItemsOpen(false)
      onSaved()
      return true
    } catch (e) {
      setError(errorMessage(e))
      setSaving(false)
      return false
    }
  }

  return (
    <>
      <TableRow hover>
        <TableCell>
          <Typography variant="subtitle2">{row.employee.full_name}</Typography>
          <Typography variant="caption" sx={{ color: 'text.disabled' }}>{row.employee.employee_code}</Typography>
        </TableCell>
        <TableCell>{row.employee.department}</TableCell>
        <TableCell>
          {editable
            ? (
              <TextField
                size="small" type="number" value={lop} onChange={(e) => setLop(e.target.value)} error={!lopValid}
                slotProps={{ htmlInput: { min: 0, max: 31, step: 0.5, 'aria-label': `LOP days for ${row.employee.full_name}` } }}
              />
            )
            : <Typography variant="body2">{row.lop_days}</Typography>}
        </TableCell>
        <TableCell>
          <Stack direction="row" spacing={1} sx={{ alignItems: 'center' }}>
            <Typography variant="body2" sx={{ color: row.items.length ? 'text.primary' : 'text.disabled' }}>{itemsSummary(row.items)}</Typography>
            {(editable || row.items.length > 0) && (
              <Button size="small" color="inherit" onClick={() => setItemsOpen(true)}>{editable ? 'Edit' : 'View'}</Button>
            )}
          </Stack>
          {error && <Alert severity="error" sx={{ mt: 1, py: 0 }}>{error}</Alert>}
        </TableCell>
        <TableCell align="right">
          {editable && (
            <Button variant="outlined" color="inherit" size="small" loading={saving} disabled={!dirty || !lopValid} onClick={() => void save(row.items)}>
              Save
            </Button>
          )}
        </TableCell>
      </TableRow>
      {itemsOpen && (
        <ItemsDialog
          name={row.employee.full_name}
          initial={row.items}
          editable={editable}
          saving={saving}
          error={error}
          onClose={() => setItemsOpen(false)}
          onSave={(items) => void save(items)}
        />
      )}
    </>
  )
}

const BLANK: PayrollInputItem = { label: '', kind: 'earning', amount: '', taxable: true }

function ItemsDialog({ name, initial, editable, saving, error, onClose, onSave }: {
  name: string
  initial: PayrollInputItem[]
  editable: boolean
  saving: boolean
  error: string | null
  onClose: () => void
  onSave: (items: PayrollInputItem[]) => void
}) {
  const [items, setItems] = useState<PayrollInputItem[]>(initial)
  const update = (i: number, patch: Partial<PayrollInputItem>) => setItems(items.map((it, j) => (j === i ? { ...it, ...patch } : it)))
  const valid = items.every((i) => i.label.trim() !== '' && Number(i.amount) > 0)

  return (
    <Dialog open onClose={onClose} fullWidth maxWidth="md">
      <DialogTitle>One-off items · {name}</DialogTitle>
      <DialogContent>
        <Typography variant="body2" sx={{ color: 'text.secondary', mb: 2 }}>
          Bonuses, reimbursements, recoveries and other amounts for this month only.
        </Typography>
        <ErrorBanner error={error} />
        <Table size="small">
          <TableHead>
            <TableRow>
              <TableCell>Label</TableCell>
              <TableCell width={150}>Kind</TableCell>
              <TableCell width={160}>Amount (₹)</TableCell>
              <TableCell width={90}>Taxable</TableCell>
              {editable && <TableCell width={56} />}
            </TableRow>
          </TableHead>
          <TableBody>
            {items.length === 0 && (
              <TableRow><TableCell colSpan={5} sx={{ color: 'text.disabled' }}>No items</TableCell></TableRow>
            )}
            {items.map((item, i) => (
              <TableRow key={i}>
                <TableCell>
                  <TextField size="small" fullWidth value={item.label} disabled={!editable} onChange={(e) => update(i, { label: e.target.value })}
                    slotProps={{ htmlInput: { 'aria-label': 'Label' } }} />
                </TableCell>
                <TableCell>
                  <TextField select size="small" fullWidth value={item.kind} disabled={!editable}
                    onChange={(e) => update(i, { kind: e.target.value as PayrollInputItem['kind'] })}
                    slotProps={{ htmlInput: { 'aria-label': 'Kind' } }}>
                    <MenuItem value="earning">Earning</MenuItem>
                    <MenuItem value="deduction">Deduction</MenuItem>
                  </TextField>
                </TableCell>
                <TableCell>
                  <TextField size="small" type="number" fullWidth value={item.amount} disabled={!editable}
                    onChange={(e) => update(i, { amount: e.target.value })}
                    slotProps={{ htmlInput: { min: 0, step: 1, 'aria-label': 'Amount' } }} />
                </TableCell>
                <TableCell>
                  <Checkbox checked={item.taxable} disabled={!editable} onChange={(e) => update(i, { taxable: e.target.checked })}
                    slotProps={{ input: { 'aria-label': 'Taxable' } }} />
                </TableCell>
                {editable && (
                  <TableCell>
                    <IconButton aria-label="Remove item" onClick={() => setItems(items.filter((_, j) => j !== i))}><DeleteOutlined /></IconButton>
                  </TableCell>
                )}
              </TableRow>
            ))}
          </TableBody>
        </Table>
        {editable && (
          <Button size="small" color="inherit" startIcon={<AddOutlined />} sx={{ mt: 1.5 }} onClick={() => setItems([...items, BLANK])}>
            Add item
          </Button>
        )}
      </DialogContent>
      <DialogActions sx={{ p: 3, pt: 0 }}>
        <Button variant="outlined" color="inherit" onClick={onClose}>{editable ? 'Cancel' : 'Close'}</Button>
        {editable && (
          <Button variant="contained" color="inherit" loading={saving} disabled={!valid} onClick={() => onSave(items)}>Save</Button>
        )}
      </DialogActions>
    </Dialog>
  )
}
