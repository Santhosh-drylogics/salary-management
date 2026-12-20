import ArrowBackOutlined from '@mui/icons-material/ArrowBackOutlined'
import CalculateOutlined from '@mui/icons-material/CalculateOutlined'
import CompareArrowsOutlined from '@mui/icons-material/CompareArrowsOutlined'
import DeleteOutlined from '@mui/icons-material/DeleteOutlined'
import LockOutlined from '@mui/icons-material/LockOutlined'
import Alert from '@mui/material/Alert'
import Box from '@mui/material/Box'
import Button from '@mui/material/Button'
import Card from '@mui/material/Card'
import CardContent from '@mui/material/CardContent'
import LinearProgress from '@mui/material/LinearProgress'
import Skeleton from '@mui/material/Skeleton'
import Stack from '@mui/material/Stack'
import Tab from '@mui/material/Tab'
import Table from '@mui/material/Table'
import TableBody from '@mui/material/TableBody'
import TableCell from '@mui/material/TableCell'
import TableRow from '@mui/material/TableRow'
import Tabs from '@mui/material/Tabs'
import Typography from '@mui/material/Typography'
import { useState } from 'react'
import { Link as RouterLink, useNavigate, useParams } from 'react-router-dom'
import { api } from '../../api/client'
import { useAuth } from '../../auth/AuthContext'
import { ConfirmDialog } from '../../components/ConfirmDialog'
import { ErrorBanner } from '../../components/ErrorBanner'
import { ExportButton } from '../../components/ExportButton'
import { Label } from '../../components/Label'
import { PageHeader } from '../../components/PageHeader'
import { useApi } from '../../hooks/useApi'
import { usePolling } from '../../hooks/usePolling'
import type { PayrollRun, PayrollSummary } from '../../types'
import { errorMessage } from '../../utils/errors'
import { formatDateTime, formatMoney, formatNumber } from '../../utils/format'
import { EntriesTab } from './EntriesTab'
import { InputsTab } from './InputsTab'
import { computeProgress } from './payrollUtils'
import { ReconcileDialog } from './ReconcileDialog'
import { RunStatusLabel } from './RunStatusLabel'
import { RunSummary } from './RunSummary'

type Dialogs = 'approve' | 'delete' | 'reconcile' | null

export function PayrollRunDetailPage() {
  const { id } = useParams()
  const navigate = useNavigate()
  const { user, can } = useAuth()
  const runReq = useApi(() => api.get<PayrollRun>(`/payroll_runs/${id}`), [id])
  const run = runReq.data
  const computing = run?.status === 'computing'
  const summary = useApi(
    () => (run && run.status !== 'draft' && !computing ? api.get<PayrollSummary>(`/payroll_runs/${id}/summary`) : Promise.resolve(null)),
    [id, run?.status, run?.computed_at],
  )
  const [tab, setTab] = useState<'entries' | 'inputs'>('entries')
  const [dialog, setDialog] = useState<Dialogs>(null)
  const [busy, setBusy] = useState(false)
  const [actionError, setActionError] = useState<string | null>(null)

  usePolling(runReq.reload, computing)

  async function act(action: () => Promise<unknown>, after?: () => void) {
    setBusy(true)
    setActionError(null)
    try {
      await action()
      setDialog(null)
      if (after) after()
      else runReq.reload()
    } catch (e) {
      setActionError(errorMessage(e))
    } finally {
      setBusy(false)
    }
  }

  const back = (
    <Button component={RouterLink} to="/payroll" color="inherit" startIcon={<ArrowBackOutlined />} sx={{ mb: 2 }}>
      Payroll runs
    </Button>
  )

  if (!run) {
    return (
      <>
        {back}
        <ErrorBanner error={runReq.error} />
        {!runReq.error && <Skeleton variant="rounded" height={160} />}
      </>
    )
  }

  const rs = run.statutory_rule_set
  const preparedByMe = !!user && run.prepared_by?.id === user.id
  const showSelfApprovalHint = can('payroll.approve') && !run.can.approve && run.status === 'computed' && preparedByMe
  const totals = summary.data?.totals

  return (
    <>
      {back}
      <PageHeader
        title={run.label}
        subtitle={
          <Box component="span" sx={{ display: 'inline-flex', flexWrap: 'wrap', alignItems: 'center', gap: 1 }}>
            <RunStatusLabel status={run.status} />
            <span>FY {run.financial_year}</span>
            <span>·</span>
            <span>Rule set FY {rs.financial_year} v{rs.version}</span>
            {rs.unverified && <Label color="warning">Unverified statutory values</Label>}
          </Box>
        }
        action={
          <>
            {run.can.compute && (
              <Button
                variant={run.can.approve ? 'outlined' : 'contained'} color="inherit" startIcon={<CalculateOutlined />}
                loading={busy && dialog === null} onClick={() => void act(() => api.post(`/payroll_runs/${run.id}/compute`))}
              >
                {run.status === 'draft' ? 'Compute' : 'Recompute'}
              </Button>
            )}
            {run.can.approve && (
              <Button variant="contained" color="inherit" startIcon={<LockOutlined />} onClick={() => { setActionError(null); setDialog('approve') }}>
                Approve & lock
              </Button>
            )}
          </>
        }
      />

      {dialog === null && <ErrorBanner error={actionError} />}
      {runReq.error && <ErrorBanner error={runReq.error} />}
      {run.needs_recompute && run.status !== 'approved' && (
        <Alert severity="warning" sx={{ mb: 3 }}>Inputs changed after the last computation — recompute before approval.</Alert>
      )}
      {run.status === 'failed' && (
        <Alert severity="error" sx={{ mb: 3 }}>Computation failed{run.totals?.error ? `: ${run.totals.error}` : '.'}</Alert>
      )}
      {showSelfApprovalHint && (
        <Alert severity="info" sx={{ mb: 3 }}>You prepared this run, so another approver must approve it.</Alert>
      )}
      {computing && (
        <Card sx={{ mb: 3 }}>
          <CardContent>
            <Stack direction="row" sx={{ justifyContent: 'space-between', mb: 1 }}>
              <Typography variant="subtitle2">Computing payroll…</Typography>
              <Typography variant="body2" sx={{ color: 'text.secondary' }}>
                {formatNumber(run.progress.computed + run.progress.errors)} / {formatNumber(run.progress.total)}
              </Typography>
            </Stack>
            <LinearProgress variant="determinate" value={computeProgress(run)} aria-label="Computation progress" />
          </CardContent>
        </Card>
      )}

      <Card sx={{ mb: 3 }}>
        <CardContent>
          <Stack direction={{ xs: 'column', md: 'row' }} spacing={2} sx={{ justifyContent: 'space-between', alignItems: { md: 'center' } }}>
            <Stack direction="row" spacing={3} sx={{ flexWrap: 'wrap', rowGap: 1, typography: 'body2', color: 'text.secondary' }}>
              <span>Prepared by <Box component="strong" sx={{ color: 'text.primary' }}>{run.prepared_by?.name ?? '—'}</Box></span>
              {run.computed_at && <span>Computed {formatDateTime(run.computed_at)}</span>}
              {run.status === 'approved' && (
                <Box component="span" sx={{ display: 'inline-flex', alignItems: 'center', gap: 1 }}>
                  <Label color="success">Locked</Label>
                  Approved by <Box component="strong" sx={{ color: 'text.primary' }}>{run.approved_by?.name ?? '—'}</Box>
                  {run.approved_at && ` on ${formatDateTime(run.approved_at)}`}
                </Box>
              )}
            </Stack>
            <Stack direction="row" spacing={1.5} sx={{ flexWrap: 'wrap', rowGap: 1 }}>
              {(run.status === 'computed' || run.status === 'approved') && (
                <ExportButton kind="payroll_register_xlsx" params={{ payroll_run_id: run.id }} label="Payroll register (.xlsx)" />
              )}
              {run.can.reconcile && (
                <Button variant="outlined" color="inherit" startIcon={<CompareArrowsOutlined />} onClick={() => setDialog('reconcile')}>
                  Reconcile
                </Button>
              )}
              {run.can.destroy && (
                <Button variant="outlined" color="error" startIcon={<DeleteOutlined />} onClick={() => { setActionError(null); setDialog('delete') }}>
                  Delete
                </Button>
              )}
            </Stack>
          </Stack>
        </CardContent>
      </Card>

      <ErrorBanner error={summary.error} />
      {run.status !== 'draft' && !computing && <RunSummary summary={summary.data} loading={summary.loading} />}

      <Card>
        <Tabs value={tab} onChange={(_e, v: 'entries' | 'inputs') => setTab(v)} sx={{ px: 2.5, borderBottom: 1, borderColor: 'divider' }}>
          <Tab value="entries" label="Entries" />
          <Tab value="inputs" label="Inputs" />
        </Tabs>
        {tab === 'entries' ? <EntriesTab run={run} /> : <InputsTab run={run} onSaved={runReq.reload} />}
      </Card>

      <ConfirmDialog
        open={dialog === 'approve'}
        title={`Approve ${run.label}?`}
        confirmLabel={busy ? 'Approving…' : 'Approve & lock'}
        onClose={() => setDialog(null)}
        onConfirm={() => !busy && void act(() => api.post(`/payroll_runs/${run.id}/approve`))}
        content={
          <>
            <ErrorBanner error={actionError} />
            <Table size="small" sx={{ mb: 2 }}>
              <TableBody>
                {([
                  ['Employees', totals ? formatNumber(totals.employees) : '—'],
                  ['Gross', formatMoney(totals?.gross)],
                  ['Deductions', formatMoney(totals?.deductions)],
                  ['Net pay', formatMoney(totals?.net_pay)],
                  ['Employer cost', formatMoney(totals?.employer_cost)],
                ] as const).map(([k, v]) => (
                  <TableRow key={k}>
                    <TableCell>{k}</TableCell>
                    <TableCell align="right" sx={{ fontWeight: 600, color: 'text.primary' }}>{v}</TableCell>
                  </TableRow>
                ))}
              </TableBody>
            </Table>
            Approving locks this run permanently. Entries can’t be recomputed or edited afterwards, and this can’t be undone.
          </>
        }
      />
      <ConfirmDialog
        open={dialog === 'delete'}
        title={`Delete ${run.label}?`}
        onClose={() => setDialog(null)}
        onConfirm={() => !busy && void act(() => api.delete(`/payroll_runs/${run.id}`), () => navigate('/payroll'))}
        content={
          <>
            <ErrorBanner error={actionError} />
            The run, its computed entries and its inputs (LOP days and one-off items) will be deleted.
          </>
        }
      />
      {dialog === 'reconcile' && <ReconcileDialog run={run} onClose={() => setDialog(null)} />}
    </>
  )
}
