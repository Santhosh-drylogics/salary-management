import Alert from '@mui/material/Alert'
import Box from '@mui/material/Box'
import Button from '@mui/material/Button'
import Dialog from '@mui/material/Dialog'
import DialogActions from '@mui/material/DialogActions'
import DialogContent from '@mui/material/DialogContent'
import DialogTitle from '@mui/material/DialogTitle'
import Divider from '@mui/material/Divider'
import Grid from '@mui/material/Grid'
import Skeleton from '@mui/material/Skeleton'
import Stack from '@mui/material/Stack'
import Table from '@mui/material/Table'
import TableBody from '@mui/material/TableBody'
import TableCell from '@mui/material/TableCell'
import TableHead from '@mui/material/TableHead'
import TableRow from '@mui/material/TableRow'
import Typography from '@mui/material/Typography'
import { api } from '../../api/client'
import { DownloadButton } from '../../components/DownloadButton'
import { ErrorBanner } from '../../components/ErrorBanner'
import { Label } from '../../components/Label'
import { useApi } from '../../hooks/useApi'
import type { LineKind, PayrollEntry, PayrollRun } from '../../types'
import { formatAmount, formatMoney, KIND_LABELS } from '../../utils/format'

const KINDS: LineKind[] = ['earning', 'deduction', 'employer_contribution']

export function EntryDetailDialog({ entryId, run, onClose }: { entryId: number; run: PayrollRun; onClose: () => void }) {
  const { data: entry, error, loading } = useApi(() => api.get<PayrollEntry>(`/payroll_entries/${entryId}`), [entryId])

  return (
    <Dialog open onClose={onClose} fullWidth maxWidth="md">
      <DialogTitle>
        {entry ? `${entry.employee.full_name} · ${entry.employee.employee_code}` : 'Payroll entry'}
        <Typography variant="body2" sx={{ color: 'text.secondary' }}>
          {run.label}{entry ? ` · ${entry.employee.department}` : ''}
        </Typography>
      </DialogTitle>
      <DialogContent dividers>
        <ErrorBanner error={error} />
        {loading && !entry && <Skeleton variant="rounded" height={240} />}
        {entry && (
          <Stack spacing={3}>
            {entry.status === 'error' && <Alert severity="error">{entry.error}</Alert>}
            <Grid container spacing={2}>
              {([
                ['Paid days', entry.paid_days],
                ['LOP days', entry.lop_days],
                ['Gross', formatMoney(entry.gross)],
                ['Deductions', formatMoney(entry.total_deductions)],
                ['Net pay', formatMoney(entry.net_pay)],
                ['Employer cost', formatMoney(entry.employer_cost)],
              ] as const).map(([k, v]) => (
                <Grid key={k} size={{ xs: 6, sm: 4, md: 2 }}>
                  <Typography variant="caption" sx={{ color: 'text.secondary' }}>{k}</Typography>
                  <Typography variant="subtitle1">{v}</Typography>
                </Grid>
              ))}
            </Grid>
            <Grid container spacing={3}>
              {KINDS.map((kind) => {
                const lines = (entry.lines ?? []).filter((l) => l.kind === kind)
                return (
                  <Grid key={kind} size={{ xs: 12, md: 4 }}>
                    <Typography variant="subtitle2" sx={{ mb: 1 }}>{KIND_LABELS[kind]}</Typography>
                    <Table size="small">
                      <TableHead>
                        <TableRow><TableCell>Component</TableCell><TableCell align="right">₹</TableCell></TableRow>
                      </TableHead>
                      <TableBody>
                        {lines.length === 0 && (
                          <TableRow><TableCell colSpan={2} sx={{ color: 'text.disabled' }}>None</TableCell></TableRow>
                        )}
                        {lines.map((l) => (
                          <TableRow key={l.code}>
                            <TableCell>
                              {l.name}{' '}
                              {kind === 'earning' && !l.taxable && <Label color="info">Exempt</Label>}
                            </TableCell>
                            <TableCell align="right">{formatAmount(l.amount, { paise: true })}</TableCell>
                          </TableRow>
                        ))}
                        {lines.length > 0 && (
                          <TableRow>
                            <TableCell sx={{ fontWeight: 600 }}>Total</TableCell>
                            <TableCell align="right" sx={{ fontWeight: 600 }}>
                              {formatAmount(lines.reduce((s, l) => s + Number(l.amount), 0), { paise: true })}
                            </TableCell>
                          </TableRow>
                        )}
                      </TableBody>
                    </Table>
                  </Grid>
                )
              })}
            </Grid>
            <Divider />
            <div>
              <Typography variant="subtitle2" sx={{ mb: 1 }}>Calculation trace</Typography>
              {(entry.trace ?? []).length === 0
                ? <Typography variant="body2" sx={{ color: 'text.disabled' }}>No trace recorded.</Typography>
                : (
                  <Box component="ol" sx={{ m: 0, pl: 3, typography: 'body2', color: 'text.secondary', '& li': { py: 0.25 } }}>
                    {entry.trace!.map((line, i) => <li key={i}>{line}</li>)}
                  </Box>
                )}
            </div>
          </Stack>
        )}
      </DialogContent>
      <DialogActions sx={{ p: 2.5 }}>
        {entry && run.status === 'approved' && (
          <DownloadButton
            path={`/payroll_entries/${entry.id}/payslip`}
            filename={`payslip-${entry.employee.employee_code}-${run.period.slice(0, 7)}.pdf`}
          >
            Download payslip (PDF)
          </DownloadButton>
        )}
        <Button variant="contained" color="inherit" onClick={onClose}>Close</Button>
      </DialogActions>
    </Dialog>
  )
}
