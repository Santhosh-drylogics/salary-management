import Card from '@mui/material/Card'
import CardContent from '@mui/material/CardContent'
import CardHeader from '@mui/material/CardHeader'
import Grid from '@mui/material/Grid'
import Skeleton from '@mui/material/Skeleton'
import Table from '@mui/material/Table'
import TableBody from '@mui/material/TableBody'
import TableCell from '@mui/material/TableCell'
import TableContainer from '@mui/material/TableContainer'
import TableHead from '@mui/material/TableHead'
import TableRow from '@mui/material/TableRow'
import Typography from '@mui/material/Typography'
import { Label } from '../../components/Label'
import type { LineKind, PayrollSummary } from '../../types'
import { formatAmount, formatMoney, formatNumber, KIND_LABELS } from '../../utils/format'

export function RunSummary({ summary, loading }: { summary: PayrollSummary | null; loading: boolean }) {
  if (!summary) return loading ? <Skeleton variant="rounded" height={120} sx={{ mb: 3 }} /> : null
  const t = summary.totals
  const stats: { title: string; value: string; tone?: 'error' }[] = [
    { title: 'Employees', value: formatNumber(t.employees) },
    { title: 'Gross', value: formatMoney(t.gross) },
    { title: 'Deductions', value: formatMoney(t.deductions) },
    { title: 'Net pay', value: formatMoney(t.net_pay) },
    { title: 'Employer cost', value: formatMoney(t.employer_cost) },
    { title: 'Errors', value: formatNumber(t.errors), tone: t.errors > 0 ? 'error' : undefined },
  ]

  return (
    <Grid container spacing={3} sx={{ mb: 3 }}>
      {stats.map((s) => (
        <Grid key={s.title} size={{ xs: 6, sm: 4, md: 2 }}>
          <Card sx={{ height: 1 }}>
            <CardContent>
              <Typography variant="subtitle2" sx={{ color: 'text.secondary' }}>{s.title}</Typography>
              <Typography variant="h5" component="p" sx={{ mt: 0.5, color: s.tone ? `${s.tone}.main` : 'text.primary' }}>{s.value}</Typography>
            </CardContent>
          </Card>
        </Grid>
      ))}
      <Grid size={{ xs: 12, md: 6 }}>
        <GroupTable title="By department" rows={summary.by_department} />
      </Grid>
      <Grid size={{ xs: 12, md: 6 }}>
        <GroupTable title="By country" rows={summary.by_country} />
      </Grid>
      <Grid size={{ xs: 12, md: 6 }}>
        <ComponentTotals components={summary.by_component} />
      </Grid>
      <Grid size={{ xs: 12, md: 6 }}>
        <Variances variances={summary.variances} />
      </Grid>
    </Grid>
  )
}

function GroupTable({ title, rows }: { title: string; rows: PayrollSummary['by_department'] }) {
  return (
    <Card sx={{ height: 1 }}>
      <CardHeader title={title} />
      <TableContainer>
        <Table size="small">
          <TableHead>
            <TableRow>
              <TableCell>Name</TableCell>
              <TableCell align="right">Employees</TableCell>
              <TableCell align="right">Gross (₹)</TableCell>
              <TableCell align="right">Net pay (₹)</TableCell>
              <TableCell align="right">Employer cost (₹)</TableCell>
            </TableRow>
          </TableHead>
          <TableBody>
            {rows.length === 0 && <EmptyRow cols={5} />}
            {rows.map((r) => (
              <TableRow key={r.name}>
                <TableCell>{r.name}</TableCell>
                <TableCell align="right">{formatNumber(r.employees)}</TableCell>
                <TableCell align="right">{formatAmount(r.gross)}</TableCell>
                <TableCell align="right">{formatAmount(r.net_pay)}</TableCell>
                <TableCell align="right">{formatAmount(r.employer_cost)}</TableCell>
              </TableRow>
            ))}
          </TableBody>
        </Table>
      </TableContainer>
    </Card>
  )
}

const KINDS: LineKind[] = ['earning', 'deduction', 'employer_contribution']

function ComponentTotals({ components }: { components: PayrollSummary['by_component'] }) {
  return (
    <Card sx={{ height: 1 }}>
      <CardHeader title="Component totals" />
      <TableContainer>
        <Table size="small">
          <TableBody>
            {components.length === 0 && <EmptyRow cols={2} />}
            {KINDS.map((kind) => {
              const rows = components.filter((c) => c.kind === kind)
              if (rows.length === 0) return null
              return [
                <TableRow key={kind}>
                  <TableCell colSpan={2} sx={{ typography: 'overline', color: 'text.secondary', bgcolor: 'background.neutral' }}>
                    {KIND_LABELS[kind]}
                  </TableCell>
                </TableRow>,
                ...rows.map((c) => (
                  <TableRow key={`${kind}-${c.code}`}>
                    <TableCell>{c.name} <Typography component="span" variant="caption" sx={{ color: 'text.disabled' }}>{c.code}</Typography></TableCell>
                    <TableCell align="right">{formatAmount(c.amount)}</TableCell>
                  </TableRow>
                )),
              ]
            })}
          </TableBody>
        </Table>
      </TableContainer>
    </Card>
  )
}

function Variances({ variances }: { variances: PayrollSummary['variances'] }) {
  return (
    <Card sx={{ height: 1 }}>
      <CardHeader
        title="Variance flags"
        subheader="Net pay changed by 10% or more since the previous approved run, or new this month"
        action={variances.length > 0 ? <Label color="warning">{`${variances.length} flagged`}</Label> : undefined}
      />
      <TableContainer sx={{ maxHeight: 360 }}>
        <Table size="small" stickyHeader>
          <TableHead>
            <TableRow>
              <TableCell>Employee</TableCell>
              <TableCell align="right">Previous (₹)</TableCell>
              <TableCell align="right">Now (₹)</TableCell>
              <TableCell>Reason</TableCell>
            </TableRow>
          </TableHead>
          <TableBody>
            {variances.length === 0 && <EmptyRow cols={4} text="No variances" />}
            {variances.map((v) => (
              <TableRow key={v.employee_id}>
                <TableCell>
                  <Typography variant="subtitle2">{v.name}</Typography>
                  <Typography variant="caption" sx={{ color: 'text.disabled' }}>{v.employee_code}</Typography>
                </TableCell>
                <TableCell align="right">{formatAmount(v.previous_net_pay)}</TableCell>
                <TableCell align="right">{formatAmount(v.net_pay)}</TableCell>
                <TableCell>{v.reason}</TableCell>
              </TableRow>
            ))}
          </TableBody>
        </Table>
      </TableContainer>
    </Card>
  )
}

function EmptyRow({ cols, text = 'Nothing yet' }: { cols: number; text?: string }) {
  return (
    <TableRow>
      <TableCell colSpan={cols} sx={{ color: 'text.disabled', textAlign: 'center', py: 2 }}>{text}</TableCell>
    </TableRow>
  )
}
