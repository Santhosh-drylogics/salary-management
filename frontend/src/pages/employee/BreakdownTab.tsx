import Card from '@mui/material/Card'
import CardContent from '@mui/material/CardContent'
import CardHeader from '@mui/material/CardHeader'
import Stack from '@mui/material/Stack'
import Typography from '@mui/material/Typography'
import { ApiError, api } from '../../api/client'
import { DownloadButton } from '../../components/DownloadButton'
import { ErrorBanner } from '../../components/ErrorBanner'
import { StatementView } from '../../components/StatementView'
import { useApi } from '../../hooks/useApi'
import type { Employee, Statement } from '../../types'
import { formatDate, formatMoney } from '../../utils/format'

/** The current approved compensation's breakdown, with Excel / PDF downloads. */
export function BreakdownTab({ employee }: { employee: Employee }) {
  // 404 means there's no approved compensation yet: an empty state, not an error.
  const { data, error, loading } = useApi(
    () => api.get<Statement>(`/employees/${employee.id}/breakdown`).catch((e: unknown) => {
      if (e instanceof ApiError && e.status === 404) return null
      throw e
    }),
    [employee.id],
  )
  const comp = data?.compensation
  const base = `/employees/${employee.id}/breakdown`
  const file = `${employee.employee_code}-salary-breakdown`

  return (
    <Card>
      <CardHeader
        title="Salary breakdown"
        subheader={comp
          ? `${formatMoney(comp.annual_ctc, comp.currency)} a year, effective ${formatDate(comp.effective_from)}${comp.salary_structure ? ` · ${comp.salary_structure.name} (v${comp.salary_structure.version})` : ''}`
          : 'Current approved compensation'}
        action={data && (
          <Stack direction="row" spacing={1.5}>
            <DownloadButton path={`${base}.xlsx`} filename={`${file}.xlsx`}>Download Excel</DownloadButton>
            <DownloadButton path={`${base}.pdf`} filename={`${file}.pdf`}>Download PDF</DownloadButton>
          </Stack>
        )}
      />
      <CardContent>
        <ErrorBanner error={error} />
        {data && <StatementView statement={data} />}
        {!loading && !error && !data && (
          <Stack spacing={1} sx={{ py: 6, alignItems: 'center', textAlign: 'center' }}>
            <Typography variant="h6">No approved compensation yet</Typography>
            <Typography variant="body2" sx={{ color: 'text.secondary', maxWidth: 420 }}>
              The breakdown appears once a salary revision for {employee.full_name} has been proposed and approved.
            </Typography>
          </Stack>
        )}
      </CardContent>
    </Card>
  )
}
