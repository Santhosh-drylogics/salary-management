import BarChartOutlined from '@mui/icons-material/BarChartOutlined'
import TableRowsOutlined from '@mui/icons-material/TableRowsOutlined'
import Box from '@mui/material/Box'
import Card from '@mui/material/Card'
import CardHeader from '@mui/material/CardHeader'
import Stack from '@mui/material/Stack'
import Table from '@mui/material/Table'
import TableBody from '@mui/material/TableBody'
import TableCell from '@mui/material/TableCell'
import TableContainer from '@mui/material/TableContainer'
import TableHead from '@mui/material/TableHead'
import TableRow from '@mui/material/TableRow'
import ToggleButton from '@mui/material/ToggleButton'
import ToggleButtonGroup from '@mui/material/ToggleButtonGroup'
import Typography from '@mui/material/Typography'
import { BarChart } from '@mui/x-charts/BarChart'
import { barClasses } from '@mui/x-charts/BarChart'
import { useState } from 'react'
import { chartSeries } from '../../theme/chartPalette'
import { formatAmount, formatLakh, formatMoney } from '../../utils/format'
import { SERIES, toRows, type Key } from './costRows'
import type { CostMonth } from './types'

export function CostTrendCard({ months, financialYear }: { months: CostMonth[]; financialYear: string }) {
  const [view, setView] = useState<'chart' | 'table'>('chart')
  const rows = toRows(months)
  const run = rows.filter((r) => r.net !== null)
  const sum = (k: Key | 'total') => run.reduce((a, r) => a + (r[k] ?? 0), 0)

  return (
    <Card>
      <CardHeader
        title="Payroll cost summary"
        subheader={`FY ${financialYear} · what each month's payroll cost is made of`}
        action={(
          <ToggleButtonGroup size="small" exclusive value={view} onChange={(_, v: 'chart' | 'table' | null) => v && setView(v)} aria-label="Chart or table">
            <ToggleButton value="chart" aria-label="Chart view"><BarChartOutlined fontSize="small" /></ToggleButton>
            <ToggleButton value="table" aria-label="Table view"><TableRowsOutlined fontSize="small" /></ToggleButton>
          </ToggleButtonGroup>
        )}
      />
      <Stack direction="row" spacing={4} sx={{ px: 3, pt: 2, flexWrap: 'wrap', rowGap: 1.5 }}>
        <Total label="Total cost (year to date)" value={formatLakh(sum('total'))} />
        <Total label="Net pay" value={formatLakh(sum('net'))} />
        <Total label="Taxes withheld" value={formatLakh(sum('tax'))} />
        <Total label="PF & ESI" value={formatLakh(sum('statutory'))} />
      </Stack>
      {run.length === 0 ? (
        <Typography variant="body2" sx={{ p: 3, color: 'text.secondary' }}>No payroll computed in this financial year yet.</Typography>
      ) : view === 'chart' ? (
        <Box sx={{ px: 1, pb: 1 }}>
          <BarChart
            height={340}
            dataset={rows}
            xAxis={[{ scaleType: 'band', dataKey: 'label', categoryGapRatio: 0.45 }]}
            yAxis={[{ valueFormatter: (v: number | null) => (v === null ? '' : formatLakh(v).replace('₹', '')), width: 56 }]}
            series={SERIES.map((s, i) => ({
              dataKey: s.key, label: s.label, stack: 'cost', color: chartSeries[i],
              valueFormatter: (v: number | null) => (v === null ? 'Not run' : formatMoney(v)),
            }))}
            borderRadius={4}
            grid={{ horizontal: true }}
            slotProps={{ legend: { direction: 'horizontal', position: { vertical: 'top', horizontal: 'end' } } }}
            sx={(t) => ({
              [`& .${barClasses.element}`]: { stroke: t.palette.background.paper, strokeWidth: 2 },
              '& .MuiChartsGrid-line': { strokeDasharray: '3 3', stroke: t.palette.divider },
              '& .MuiChartsAxis-line, & .MuiChartsAxis-tick': { display: 'none' },
            })}
          />
        </Box>
      ) : (
        <TableContainer sx={{ p: 1 }}>
          <Table size="small" aria-label="Payroll cost by month">
            <TableHead>
              <TableRow>
                <TableCell>Month</TableCell>
                {SERIES.map((s) => <TableCell key={s.key} align="right">{s.label} (₹)</TableCell>)}
                <TableCell align="right">Total cost (₹)</TableCell>
              </TableRow>
            </TableHead>
            <TableBody>
              {run.map((r) => (
                <TableRow key={r.period} hover>
                  <TableCell>{r.label}</TableCell>
                  {SERIES.map((s) => <TableCell key={s.key} align="right">{formatAmount(r[s.key])}</TableCell>)}
                  <TableCell align="right" sx={{ fontWeight: 600 }}>{formatAmount(r.total)}</TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
        </TableContainer>
      )}
    </Card>
  )
}

function Total({ label, value }: { label: string; value: string }) {
  return (
    <div>
      <Typography variant="caption" sx={{ color: 'text.secondary' }}>{label}</Typography>
      <Typography variant="h6" component="p">{value}</Typography>
    </div>
  )
}
