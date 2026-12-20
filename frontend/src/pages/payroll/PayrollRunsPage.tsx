import AddOutlined from '@mui/icons-material/AddOutlined'
import Button from '@mui/material/Button'
import Card from '@mui/material/Card'
import Dialog from '@mui/material/Dialog'
import DialogActions from '@mui/material/DialogActions'
import DialogContent from '@mui/material/DialogContent'
import DialogTitle from '@mui/material/DialogTitle'
import Skeleton from '@mui/material/Skeleton'
import Table from '@mui/material/Table'
import TableBody from '@mui/material/TableBody'
import TableCell from '@mui/material/TableCell'
import TableContainer from '@mui/material/TableContainer'
import TableHead from '@mui/material/TableHead'
import TableRow from '@mui/material/TableRow'
import TextField from '@mui/material/TextField'
import Typography from '@mui/material/Typography'
import { useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { api } from '../../api/client'
import { useAuth } from '../../auth/AuthContext'
import { ErrorBanner } from '../../components/ErrorBanner'
import { PageHeader } from '../../components/PageHeader'
import type { PayrollRun } from '../../types'
import { useApi } from '../../hooks/useApi'
import { errorMessage } from '../../utils/errors'
import { formatAmount, formatNumber } from '../../utils/format'
import { defaultNewPeriod } from './payrollUtils'
import { RunStatusLabel } from './RunStatusLabel'

export function PayrollRunsPage() {
  const { can } = useAuth()
  const navigate = useNavigate()
  const runs = useApi(() => api.get<{ data: PayrollRun[] }>('/payroll_runs'), [])
  const [creating, setCreating] = useState(false)
  const list = runs.data?.data ?? []

  return (
    <>
      <PageHeader
        title="Payroll runs"
        subtitle="One run per month for the whole organization. HR prepares and computes; Finance approves and locks."
        action={can('payroll.prepare') && (
          <Button variant="contained" color="inherit" startIcon={<AddOutlined />} onClick={() => setCreating(true)}>
            New payroll run
          </Button>
        )}
      />
      <ErrorBanner error={runs.error} />
      <Card>
        <TableContainer>
          <Table sx={{ minWidth: 860 }}>
            <TableHead>
              <TableRow>
                <TableCell>Period</TableCell>
                <TableCell>FY</TableCell>
                <TableCell>Status</TableCell>
                <TableCell align="right">Employees</TableCell>
                <TableCell align="right">Net pay (₹)</TableCell>
                <TableCell>Prepared by</TableCell>
                <TableCell>Approved by</TableCell>
              </TableRow>
            </TableHead>
            <TableBody>
              {runs.loading && !runs.data && (
                <TableRow><TableCell colSpan={7}><Skeleton height={48} /></TableCell></TableRow>
              )}
              {runs.data && list.length === 0 && (
                <TableRow>
                  <TableCell colSpan={7}>
                    <Typography variant="body2" sx={{ color: 'text.secondary', py: 3, textAlign: 'center' }}>No payroll runs yet.</Typography>
                  </TableCell>
                </TableRow>
              )}
              {list.map((r) => (
                <TableRow key={r.id} hover sx={{ cursor: 'pointer' }} onClick={() => navigate(`/payroll/${r.id}`)}>
                  <TableCell><Typography variant="subtitle2">{r.label}</Typography></TableCell>
                  <TableCell>{r.financial_year}</TableCell>
                  <TableCell><RunStatusLabel status={r.status} /></TableCell>
                  <TableCell align="right">{formatNumber(r.progress.total)}</TableCell>
                  <TableCell align="right">{formatAmount(r.totals?.net_pay)}</TableCell>
                  <TableCell>{r.prepared_by?.name ?? '—'}</TableCell>
                  <TableCell>{r.approved_by?.name ?? '—'}</TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
        </TableContainer>
      </Card>
      {creating && (
        <NewRunDialog
          defaultPeriod={defaultNewPeriod(list)}
          onClose={() => setCreating(false)}
          onCreated={(run) => navigate(`/payroll/${run.id}`)}
        />
      )}
    </>
  )
}

function NewRunDialog({ defaultPeriod, onClose, onCreated }: {
  defaultPeriod: string
  onClose: () => void
  onCreated: (run: PayrollRun) => void
}) {
  const [period, setPeriod] = useState(defaultPeriod)
  const [saving, setSaving] = useState(false)
  const [error, setError] = useState<string | null>(null)

  async function create() {
    setSaving(true)
    setError(null)
    try {
      onCreated(await api.post<PayrollRun>('/payroll_runs', { period }))
    } catch (e) {
      setError(errorMessage(e))
      setSaving(false)
    }
  }

  return (
    <Dialog open onClose={onClose} fullWidth maxWidth="xs">
      <DialogTitle>New payroll run</DialogTitle>
      <DialogContent>
        <ErrorBanner error={error} />
        <TextField
          type="month" label="Month" value={period} onChange={(e) => setPeriod(e.target.value)}
          fullWidth sx={{ mt: 1 }} slotProps={{ inputLabel: { shrink: true } }}
          helperText="Employees active in this month are included."
        />
      </DialogContent>
      <DialogActions sx={{ p: 3, pt: 0 }}>
        <Button variant="outlined" color="inherit" onClick={onClose}>Cancel</Button>
        <Button variant="contained" color="inherit" loading={saving} disabled={!period} onClick={() => void create()}>Create</Button>
      </DialogActions>
    </Dialog>
  )
}
