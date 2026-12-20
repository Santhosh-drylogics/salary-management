import ArrowForward from '@mui/icons-material/ArrowForward'
import InfoOutlined from '@mui/icons-material/InfoOutlined'
import PlayArrowOutlined from '@mui/icons-material/PlayArrowOutlined'
import Alert from '@mui/material/Alert'
import Box from '@mui/material/Box'
import Button from '@mui/material/Button'
import Card from '@mui/material/Card'
import CardContent from '@mui/material/CardContent'
import Divider from '@mui/material/Divider'
import LinearProgress from '@mui/material/LinearProgress'
import Stack from '@mui/material/Stack'
import Step from '@mui/material/Step'
import StepLabel from '@mui/material/StepLabel'
import Stepper from '@mui/material/Stepper'
import Typography from '@mui/material/Typography'
import { useState } from 'react'
import { Link as RouterLink, useNavigate } from 'react-router-dom'
import { api } from '../../api/client'
import { Label } from '../../components/Label'
import type { PayrollRun } from '../../types'
import { errorMessage } from '../../utils/errors'
import { formatDate, formatMoney, formatNumber, monthLabel } from '../../utils/format'
import type { PayRun } from './types'

const STEPS = ['Created', 'Computed', 'Approved & locked']
const STATUS = {
  draft: { step: 0, color: 'default', text: 'Draft' },
  computing: { step: 1, color: 'info', text: 'Computing' },
  failed: { step: 1, color: 'error', text: 'Failed' },
  computed: { step: 1, color: 'warning', text: 'Waiting for approval' },
  approved: { step: 3, color: 'success', text: 'Locked' },
} as const

/** The month's pay run: where it stands, what it costs, and the next thing to do. */
export function PayRunCard({ payRun }: { payRun: PayRun }) {
  const { run, next_period: nextPeriod } = payRun
  return (
    <Card sx={{ height: 1 }}>
      <CardContent sx={{ p: 3 }}>
        {run ? <CurrentRun payRun={payRun} /> : (
          <Stack spacing={1}>
            <Typography variant="h6">Pay run</Typography>
            <Typography variant="body2" sx={{ color: 'text.secondary' }}>No payroll has been run yet.</Typography>
          </Stack>
        )}
        {nextPeriod && (
          <>
            {run && <Divider sx={{ my: 2.5, borderStyle: 'dashed' }} />}
            <StartNextRun period={nextPeriod} />
          </>
        )}
      </CardContent>
    </Card>
  )
}

function CurrentRun({ payRun }: { payRun: PayRun }) {
  const run = payRun.run!
  const totals = payRun.totals!
  const status = STATUS[run.status]
  const action = run.can.approve
    ? { label: 'Review & approve', variant: 'contained' as const }
    : run.can.compute && (run.status === 'draft' || run.status === 'failed' || run.needs_recompute)
      ? { label: run.status === 'draft' ? 'Add inputs & compute' : 'Recompute', variant: 'contained' as const }
      : { label: 'View details', variant: 'outlined' as const }
  const done = run.progress.computed + run.progress.errors

  return (
    <>
      <Stack direction={{ xs: 'column', sm: 'row' }} spacing={1.5} sx={{ alignItems: { sm: 'center' }, justifyContent: 'space-between', mb: 2.5 }}>
        <Stack direction="row" spacing={1.5} sx={{ alignItems: 'center', flexWrap: 'wrap', rowGap: 1 }}>
          <Typography variant="h6">Pay run for {run.label}</Typography>
          <Label color={status.color}>{status.text}</Label>
          {run.needs_recompute && <Label color="warning">Inputs changed</Label>}
        </Stack>
        <Button
          component={RouterLink} to={`/payroll/${run.id}`} variant={action.variant} color="inherit"
          endIcon={<ArrowForward />} sx={{ whiteSpace: 'nowrap', flexShrink: 0 }}
        >
          {action.label}
        </Button>
      </Stack>

      <Box
        sx={(t) => ({
          display: 'grid', gridTemplateColumns: { xs: '1fr 1fr', md: 'repeat(4, 1fr)' }, gap: 2,
          p: 2.5, borderRadius: 1.5, border: `1px dashed ${t.palette.divider}`,
        })}
      >
        <Figure label="Employees' net pay" value={formatMoney(totals.net_pay)} strong />
        <Figure label="Pay date" value={formatDate(run.pay_date)} />
        <Figure label="Employees" value={formatNumber(totals.employees)} />
        <Figure label="Total cost" value={formatMoney(totals.employer_cost)} />
      </Box>

      {run.status === 'computing' && (
        <Box sx={{ mt: 2 }}>
          <LinearProgress variant="determinate" value={run.progress.total ? (done / run.progress.total) * 100 : 0} aria-label="Computation progress" />
          <Typography variant="caption" sx={{ color: 'text.secondary' }}>{done} of {run.progress.total} employees computed</Typography>
        </Box>
      )}

      <Stepper activeStep={status.step} alternativeLabel sx={{ mt: 3 }}>
        {STEPS.map((s) => <Step key={s}><StepLabel>{s}</StepLabel></Step>)}
      </Stepper>

      <Stack direction="row" spacing={1} sx={{ mt: 2.5, alignItems: 'flex-start', color: 'text.secondary' }}>
        <InfoOutlined sx={{ fontSize: 18, mt: 0.25 }} />
        <Typography variant="body2">
          {hint(payRun)}
        </Typography>
      </Stack>
    </>
  )
}

function hint({ run, totals }: PayRun) {
  if (!run || !totals) return ''
  if (totals.errors > 0) return `${totals.errors} employee(s) have calculation errors. Fix them and recompute before approval.`
  if (run.needs_recompute) return 'Inputs changed after the last computation. Recompute before the run can be approved.'
  if (run.status === 'approved') return `Approved and locked. Payslips and the payroll register are ready; pay employees by ${formatDate(run.pay_date)}.`
  if (run.can.approve) return `Check the summary and variances, then approve to lock the run before ${formatDate(run.pay_date)}.`
  if (run.status === 'computed') return 'Waiting for Finance to approve. The person who computed the run cannot approve it.'
  if (run.status === 'draft') return 'Enter loss-of-pay days and one-off items, then compute the run.'
  return 'Statutory deductions are calculated per employee; open the run for details.'
}

function StartNextRun({ period }: { period: string }) {
  const navigate = useNavigate()
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const label = monthLabel(period)
  async function start() {
    setBusy(true)
    setError(null)
    try {
      const run = await api.post<PayrollRun>('/payroll_runs', { period: period.slice(0, 7) })
      navigate(`/payroll/${run.id}`)
    } catch (e) {
      setError(errorMessage(e))
      setBusy(false)
    }
  }
  return (
    <Stack spacing={1.5}>
      <Stack direction={{ xs: 'column', sm: 'row' }} spacing={1.5} sx={{ alignItems: { sm: 'center' }, justifyContent: 'space-between' }}>
        <div>
          <Typography variant="subtitle1">Ready for {label}</Typography>
          <Typography variant="body2" sx={{ color: 'text.secondary' }}>Create the run, enter loss-of-pay and one-off items, then compute.</Typography>
        </div>
        <Button variant="contained" color="primary" startIcon={<PlayArrowOutlined />} loading={busy} onClick={() => void start()} sx={{ whiteSpace: 'nowrap', flexShrink: 0 }}>
          Start {label} payroll
        </Button>
      </Stack>
      {error && <Alert severity="error">{error}</Alert>}
    </Stack>
  )
}

function Figure({ label, value, strong }: { label: string; value: string; strong?: boolean }) {
  return (
    <div>
      <Typography variant="overline" sx={{ color: 'text.secondary', lineHeight: 1.5, display: 'block' }}>{label}</Typography>
      <Typography variant={strong ? 'h5' : 'subtitle1'} component="p" sx={{ mt: 0.5, fontVariantNumeric: 'tabular-nums' }}>{value}</Typography>
    </div>
  )
}
