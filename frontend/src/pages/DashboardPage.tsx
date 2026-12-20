import Box from '@mui/material/Box'
import Card from '@mui/material/Card'
import CardContent from '@mui/material/CardContent'
import CardHeader from '@mui/material/CardHeader'
import Grid from '@mui/material/Grid'
import LinearProgress from '@mui/material/LinearProgress'
import Skeleton from '@mui/material/Skeleton'
import Stack from '@mui/material/Stack'
import { alpha } from '@mui/material/styles'
import Typography from '@mui/material/Typography'
import { api } from '../api/client'
import { useAuth } from '../auth/AuthContext'
import { ErrorBanner } from '../components/ErrorBanner'
import { PageHeader } from '../components/PageHeader'
import { useApi } from '../hooks/useApi'
import { formatDate, formatNumber } from '../utils/format'
import { CostTrendCard } from './dashboard/CostTrendCard'
import { EmployeeSummaryCard } from './dashboard/EmployeeSummaryCard'
import { PayRunCard } from './dashboard/PayRunCard'
import { StatutoryCard } from './dashboard/StatutoryCard'
import { TodoCard } from './dashboard/TodoCard'
import type { Dashboard } from './dashboard/types'

type Tone = 'primary' | 'info' | 'warning' | 'secondary'
const TONES: Tone[] = ['primary', 'info', 'warning', 'secondary']

/**
 * Payroll at a glance: this month's pay run and its next step, what is waiting on the user,
 * statutory dues, headcount, and the year's payroll cost. Every figure is limited to the
 * user's access scope by the API.
 */
export function DashboardPage() {
  const { user } = useAuth()
  const { data, error, loading } = useApi(() => api.get<Dashboard>('/dashboard'), [])
  const scope = user?.org_wide ? 'the whole organization' : 'your access scope'

  return (
    <>
      <PageHeader
        title={`Welcome back, ${user?.name.split(' ')[0] ?? ''}`}
        subtitle={`Payroll at a glance for ${scope}${data ? ` · ${formatDate(data.today)}` : ''}`}
      />
      <ErrorBanner error={error} />
      {loading && !data && <DashboardSkeleton />}
      {data && (
        <Grid container spacing={3}>
          {data.pay_run && (
            <Grid size={{ xs: 12, lg: 8 }}>
              <PayRunCard payRun={data.pay_run} />
            </Grid>
          )}
          <Grid size={{ xs: 12, lg: data.pay_run ? 4 : 12 }}>
            <TodoCard todos={data.todos} />
          </Grid>
          {data.cost_trend && (
            <Grid size={{ xs: 12, lg: 8 }}>
              <StatutoryCard months={data.cost_trend.months} />
            </Grid>
          )}
          <Grid size={{ xs: 12, lg: data.cost_trend ? 4 : 12 }}>
            <EmployeeSummaryCard data={data} />
          </Grid>
          {data.cost_trend && (
            <Grid size={12}>
              <CostTrendCard months={data.cost_trend.months} financialYear={data.cost_trend.financial_year} />
            </Grid>
          )}
          <Grid size={{ xs: 12, md: 6 }}>
            <Breakdown title="Headcount by department" rows={data.by_department} />
          </Grid>
          <Grid size={{ xs: 12, md: 6 }}>
            <Breakdown title="Headcount by country" rows={data.by_country} />
          </Grid>
        </Grid>
      )}
    </>
  )
}

function DashboardSkeleton() {
  return (
    <Grid container spacing={3} aria-busy="true" aria-label="Loading dashboard">
      <Grid size={{ xs: 12, lg: 8 }}><Skeleton variant="rounded" height={300} /></Grid>
      <Grid size={{ xs: 12, lg: 4 }}><Skeleton variant="rounded" height={300} /></Grid>
      <Grid size={{ xs: 12, lg: 8 }}><Skeleton variant="rounded" height={220} /></Grid>
      <Grid size={{ xs: 12, lg: 4 }}><Skeleton variant="rounded" height={220} /></Grid>
    </Grid>
  )
}

function Breakdown({ title, rows }: { title: string; rows: Record<string, number> }) {
  const entries = Object.entries(rows)
  const total = entries.reduce((sum, [, v]) => sum + v, 0) || 1
  return (
    <Card sx={{ height: 1 }}>
      <CardHeader title={title} subheader={`${formatNumber(entries.reduce((s, [, v]) => s + v, 0))} employees`} />
      <CardContent>
        <Stack spacing={2.5}>
          {entries.map(([label, count], i) => (
            <div key={label}>
              <Stack direction="row" sx={{ justifyContent: 'space-between', mb: 1 }}>
                <Typography variant="subtitle2">{label}</Typography>
                <Typography variant="body2" sx={{ color: 'text.secondary' }}>
                  {count} <Box component="span" sx={{ color: 'text.disabled' }}>({Math.round((count / total) * 100)}%)</Box>
                </Typography>
              </Stack>
              <LinearProgress
                variant="determinate"
                value={(count / total) * 100}
                color={TONES[i % TONES.length]}
                sx={(t) => ({ height: 8, borderRadius: 1, bgcolor: alpha(t.palette.grey[500], 0.12) })}
              />
            </div>
          ))}
        </Stack>
      </CardContent>
    </Card>
  )
}
