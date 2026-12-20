import AccountBalanceOutlined from '@mui/icons-material/AccountBalanceOutlined'
import GavelOutlined from '@mui/icons-material/GavelOutlined'
import LocalHospitalOutlined from '@mui/icons-material/LocalHospitalOutlined'
import ReceiptLongOutlined from '@mui/icons-material/ReceiptLongOutlined'
import type { SvgIconComponent } from '@mui/icons-material'
import Box from '@mui/material/Box'
import Card from '@mui/material/Card'
import CardHeader from '@mui/material/CardHeader'
import Link from '@mui/material/Link'
import MenuItem from '@mui/material/MenuItem'
import Stack from '@mui/material/Stack'
import { alpha } from '@mui/material/styles'
import TextField from '@mui/material/TextField'
import Typography from '@mui/material/Typography'
import { useState } from 'react'
import { Link as RouterLink } from 'react-router-dom'
import { formatMoney, monthLabel } from '../../utils/format'
import type { CostMonth, StatutoryCode } from './types'

type Tone = 'primary' | 'info' | 'warning' | 'secondary'
interface Tile { key: string; label: string; note: string; icon: SvgIconComponent; tone: Tone; parts: { label: string; code: StatutoryCode }[] }

const TILES: Tile[] = [
  { key: 'epf', label: 'EPF', note: 'Provident Fund', icon: AccountBalanceOutlined, tone: 'primary',
    parts: [{ label: 'Employee', code: 'PF_EE' }, { label: 'Employer', code: 'PF_ER' }] },
  { key: 'esi', label: 'ESI', note: 'State Insurance', icon: LocalHospitalOutlined, tone: 'info',
    parts: [{ label: 'Employee', code: 'ESI_EE' }, { label: 'Employer', code: 'ESI_ER' }] },
  { key: 'pt', label: 'PT', note: 'Professional tax', icon: GavelOutlined, tone: 'warning', parts: [{ label: 'Employees', code: 'PT' }] },
  { key: 'tds', label: 'TDS', note: 'Income tax', icon: ReceiptLongOutlined, tone: 'secondary', parts: [{ label: 'Employees', code: 'TDS' }] },
]

/** Statutory dues to remit for a month (employee deductions plus employer contributions). */
export function StatutoryCard({ months }: { months: CostMonth[] }) {
  const withData = months.filter((m) => m.statutory)
  const [selected, setSelected] = useState<string | null>(null)
  const month = withData.find((m) => m.period === selected) ?? withData[withData.length - 1]

  return (
    <Card sx={{ height: 1 }}>
      <CardHeader
        title="Statutory deductions"
        subheader={month ? `What to remit for ${monthLabel(month.period)}${month.status === 'approved' ? '' : ' (not yet approved)'}` : 'Appears after the first payroll run'}
        action={withData.length > 0 && month && (
          <TextField select size="small" label="Month" value={month.period} onChange={(e) => setSelected(e.target.value)} sx={{ minWidth: 150 }}>
            {[...withData].reverse().map((m) => <MenuItem key={m.period} value={m.period}>{monthLabel(m.period)}</MenuItem>)}
          </TextField>
        )}
      />
      {month?.statutory && (
        <Box sx={{ p: 3, pt: 2, display: 'grid', gap: 2, gridTemplateColumns: { xs: '1fr', sm: '1fr 1fr', xl: 'repeat(4, 1fr)' } }}>
          {TILES.map((tile) => {
            const values = tile.parts.map((p) => Number(month.statutory![p.code]))
            const total = values.reduce((a, b) => a + b, 0)
            const Icon = tile.icon
            return (
              <Box key={tile.key} sx={(t) => ({ p: 2, borderRadius: 1.5, border: `1px solid ${t.palette.divider}` })}>
                <Stack direction="row" spacing={1.25} sx={{ alignItems: 'center', mb: 1.5 }}>
                  <Box sx={(t) => ({ width: 36, height: 36, borderRadius: 1, display: 'grid', placeItems: 'center', color: `${tile.tone}.dark`, bgcolor: alpha(t.palette[tile.tone].main, 0.12) })}>
                    <Icon fontSize="small" />
                  </Box>
                  <div>
                    <Typography variant="subtitle2">{tile.label}</Typography>
                    <Typography variant="caption" sx={{ color: 'text.secondary' }}>{tile.note}</Typography>
                  </div>
                </Stack>
                <Typography variant="h5" component="p" sx={{ fontVariantNumeric: 'tabular-nums' }}>{formatMoney(total)}</Typography>
                {tile.parts.length > 1 && (
                  <Typography variant="caption" sx={{ color: 'text.secondary', display: 'block', mt: 0.5 }}>
                    {tile.parts.map((p, i) => `${p.label} ${formatMoney(values[i]!)}`).join(' · ')}
                  </Typography>
                )}
              </Box>
            )
          })}
        </Box>
      )}
      {month?.run_id && (
        <Box sx={{ px: 3, pb: 2.5 }}>
          <Link component={RouterLink} to={`/payroll/${month.run_id}`} variant="body2" underline="hover">View {monthLabel(month.period)} payroll run</Link>
        </Box>
      )}
    </Card>
  )
}
