import Button from '@mui/material/Button'
import Card from '@mui/material/Card'
import CardContent from '@mui/material/CardContent'
import CardHeader from '@mui/material/CardHeader'
import Grid from '@mui/material/Grid'
import Stack from '@mui/material/Stack'
import Typography from '@mui/material/Typography'
import { useAuth } from '../../auth/AuthContext'
import { Label } from '../../components/Label'
import type { Employee } from '../../types'
import { formatDate, formatMoney } from '../../utils/format'
import { Fact } from './Fact'

export function OverviewTab({ employee: e, onShowTab }: { employee: Employee; onShowTab: (tab: string) => void }) {
  const { can } = useAuth()
  const comp = e.current_compensation
  return (
    <Grid container spacing={3}>
      <Grid size={{ xs: 12, md: can('salaries.read') ? 6 : 12 }}>
        <Card sx={{ height: '100%' }}>
          <CardHeader title="Details" />
          <CardContent>
            <Stack spacing={2}>
              <Fact label="Employee code"><code>{e.employee_code}</code></Fact>
              <Fact label="Email">{e.email}</Fact>
              <Fact label="Department">{e.department.name}</Fact>
              <Fact label="Designation">{e.designation.name} (level {e.designation.level})</Fact>
              <Fact label="Country">{e.country_code}</Fact>
              <Fact label="Date of joining">{formatDate(e.statutory?.date_of_joining)}</Fact>
            </Stack>
          </CardContent>
        </Card>
      </Grid>
      {can('salaries.read') && (
        <Grid size={{ xs: 12, md: 6 }}>
          <Card sx={{ height: '100%' }}>
            <CardHeader title="Current compensation" />
            <CardContent>
              {comp ? (
                <Stack spacing={2}>
                  <div>
                    <Typography variant="h3" component="p">{formatMoney(comp.annual_ctc, comp.currency)}</Typography>
                    <Typography variant="body2" sx={{ color: 'text.secondary' }}>a year · {formatMoney(comp.monthly_ctc, comp.currency)} a month</Typography>
                  </div>
                  <Fact label="Effective from">{formatDate(comp.effective_from)}</Fact>
                  <Fact label="Salary structure">
                    {comp.salary_structure ? `${comp.salary_structure.name} (v${comp.salary_structure.version})` : '—'}
                  </Fact>
                  <Fact label="Status"><Label color="success">{comp.status}</Label></Fact>
                  <Stack direction="row" spacing={1.5}>
                    <Button variant="outlined" color="inherit" onClick={() => onShowTab('breakdown')}>View breakdown</Button>
                    <Button color="inherit" onClick={() => onShowTab('compensation')}>History</Button>
                  </Stack>
                </Stack>
              ) : (
                <Stack spacing={2} sx={{ alignItems: 'flex-start' }}>
                  <Typography variant="body2" sx={{ color: 'text.secondary' }}>No approved compensation yet.</Typography>
                  <Button variant="outlined" color="inherit" onClick={() => onShowTab('compensation')}>Go to compensation</Button>
                </Stack>
              )}
            </CardContent>
          </Card>
        </Grid>
      )}
    </Grid>
  )
}
