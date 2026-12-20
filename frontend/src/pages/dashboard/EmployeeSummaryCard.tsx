import Box from '@mui/material/Box'
import Card from '@mui/material/Card'
import CardHeader from '@mui/material/CardHeader'
import Divider from '@mui/material/Divider'
import Link from '@mui/material/Link'
import Stack from '@mui/material/Stack'
import Typography from '@mui/material/Typography'
import { Link as RouterLink } from 'react-router-dom'
import { formatLakh, formatMoney, formatNumber } from '../../utils/format'
import type { Dashboard } from './types'

/** Headcount in scope, movements this month, and the annual salary bill. */
export function EmployeeSummaryCard({ data }: { data: Dashboard }) {
  const e = data.employees
  const rows: [string, number][] = [
    ['India payroll', e.india],
    ['Other countries', e.active - e.india],
    ['Joined this month', e.joined_this_month],
    ['Leaving this month', e.leaving_this_month],
  ]
  return (
    <Card sx={{ height: 1 }}>
      <CardHeader title="Employees" subheader="Active, in your access scope" />
      <Box sx={{ px: 3, pt: 2 }}>
        <Typography variant="h2" component="p">{formatNumber(e.active)}</Typography>
        <Link component={RouterLink} to="/employees" variant="body2" underline="hover">View employees</Link>
      </Box>
      <Stack spacing={1.25} sx={{ p: 3, pt: 2 }}>
        {rows.map(([label, value]) => (
          <Stack key={label} direction="row" sx={{ justifyContent: 'space-between' }}>
            <Typography variant="body2" sx={{ color: 'text.secondary' }}>{label}</Typography>
            <Typography variant="subtitle2">{formatNumber(value)}</Typography>
          </Stack>
        ))}
        {e.missing_statutory_details > 0 && (
          <Typography variant="body2" sx={{ color: 'warning.dark' }}>
            {e.missing_statutory_details} India employee(s) missing statutory details
          </Typography>
        )}
        {data.payroll && Object.keys(data.payroll).length > 0 && (
          <>
            <Divider sx={{ borderStyle: 'dashed', my: 0.5 }} />
            <Typography variant="overline" sx={{ color: 'text.secondary' }}>Annual CTC</Typography>
            {Object.entries(data.payroll).map(([currency, total]) => (
              <Stack key={currency} direction="row" sx={{ justifyContent: 'space-between' }}>
                <Typography variant="body2" sx={{ color: 'text.secondary' }}>{currency}</Typography>
                <Typography variant="subtitle2" title={formatMoney(total, currency)}>
                  {currency === 'INR' ? formatLakh(total) : formatMoney(total, currency)}
                </Typography>
              </Stack>
            ))}
          </>
        )}
      </Stack>
    </Card>
  )
}
