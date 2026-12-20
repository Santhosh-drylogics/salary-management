import ExpandMore from '@mui/icons-material/ExpandMore'
import Accordion from '@mui/material/Accordion'
import AccordionDetails from '@mui/material/AccordionDetails'
import AccordionSummary from '@mui/material/AccordionSummary'
import Alert from '@mui/material/Alert'
import Box from '@mui/material/Box'
import Table from '@mui/material/Table'
import TableBody from '@mui/material/TableBody'
import TableCell from '@mui/material/TableCell'
import TableHead from '@mui/material/TableHead'
import TableRow from '@mui/material/TableRow'
import Typography from '@mui/material/Typography'
import { Fragment } from 'react'
import type { Statement } from '../types'
import { formatAmount, KIND_LABELS } from '../utils/format'

const SECTIONS = ['earning', 'employer_contribution', 'deduction'] as const
const SECTION_TOTAL = { earning: 'gross', employer_contribution: 'employer_contributions', deduction: 'deductions' } as const
const TOTAL_LABEL = {
  earning: 'Gross salary', employer_contribution: 'Total employer contributions', deduction: 'Total deductions (estimated)',
} as const

/**
 * Salary breakdown table: earnings, employer contributions and estimated
 * deductions × monthly / annual, with CTC and net take-home, plus the
 * income-tax working.
 */
export function StatementView({ statement, dense = false }: { statement: Statement; dense?: boolean }) {
  const t = statement.totals
  return (
    <Box>
      {statement.unverified && (
        <Alert severity="warning" sx={{ mb: 2 }}>
          Statutory values (PF, ESI, PT, income tax) use a rule set Finance hasn't verified yet. Treat deductions as indicative.
        </Alert>
      )}
      <Table size={dense ? 'small' : 'medium'} aria-label="Salary breakdown">
        <TableHead>
          <TableRow>
            <TableCell>Component</TableCell>
            <TableCell align="right">Monthly (₹)</TableCell>
            <TableCell align="right">Annual (₹)</TableCell>
          </TableRow>
        </TableHead>
        <TableBody>
          {SECTIONS.map((kind) => {
            const rows = statement.rows.filter((r) => r.kind === kind)
            if (!rows.length) return null
            const total = t[SECTION_TOTAL[kind]]
            return (
              <Fragment key={kind}>
                <TableRow>
                  <TableCell colSpan={3} sx={{ color: 'primary.dark', fontWeight: 700, pt: 2.5 }}>{KIND_LABELS[kind]}</TableCell>
                </TableRow>
                {rows.map((r) => (
                  <TableRow key={r.code} hover>
                    <TableCell>
                      {r.name}
                      <Typography component="span" variant="caption" sx={{ color: 'text.disabled', ml: 1 }}>{r.code}</Typography>
                    </TableCell>
                    <TableCell align="right">{formatAmount(r.monthly, { paise: true })}</TableCell>
                    <TableCell align="right">{formatAmount(r.annual)}</TableCell>
                  </TableRow>
                ))}
                <TableRow>
                  <TableCell sx={{ fontWeight: 600 }}>{TOTAL_LABEL[kind]}</TableCell>
                  <TableCell align="right" sx={{ fontWeight: 600 }}>{formatAmount(total.monthly, { paise: true })}</TableCell>
                  <TableCell align="right" sx={{ fontWeight: 600 }}>{formatAmount(total.annual)}</TableCell>
                </TableRow>
              </Fragment>
            )
          })}
          {([['ctc', 'Cost to company (CTC)'], ['net_pay', 'Net take-home (estimated)']] as const).map(([key, label]) => (
            <TableRow key={key} sx={{ bgcolor: key === 'net_pay' ? 'primary.lighter' : 'background.neutral' }}>
              <TableCell sx={{ fontWeight: 700 }}>{label}</TableCell>
              <TableCell align="right" sx={{ fontWeight: 700 }}>{formatAmount(t[key].monthly, { paise: true })}</TableCell>
              <TableCell align="right" sx={{ fontWeight: 700 }}>{formatAmount(t[key].annual)}</TableCell>
            </TableRow>
          ))}
        </TableBody>
      </Table>
      <Accordion disableGutters elevation={0} sx={{ mt: 2, bgcolor: 'transparent', '&:before': { display: 'none' } }}>
        <AccordionSummary expandIcon={<ExpandMore />} sx={{ px: 0 }}>
          <Typography variant="subtitle2">
            Income tax working ({statement.tax.regime} regime): ₹{formatAmount(statement.tax.annual_tax)} a year
          </Typography>
        </AccordionSummary>
        <AccordionDetails sx={{ px: 0 }}>
          <Table size="small" aria-label="Income tax working">
            <TableBody>
              <TableRow>
                <TableCell>Projected taxable salary</TableCell>
                <TableCell align="right">{formatAmount(statement.tax.projected.taxable)}</TableCell>
              </TableRow>
              {statement.tax.deductions.map((d) => (
                <TableRow key={d.label}>
                  <TableCell>less {d.label}</TableCell>
                  <TableCell align="right">−{formatAmount(d.amount)}</TableCell>
                </TableRow>
              ))}
              <TableRow>
                <TableCell sx={{ fontWeight: 600 }}>Taxable income</TableCell>
                <TableCell align="right" sx={{ fontWeight: 600 }}>{formatAmount(statement.tax.taxable_income)}</TableCell>
              </TableRow>
              <TableRow>
                <TableCell sx={{ fontWeight: 600 }}>Annual tax incl. 4% cess</TableCell>
                <TableCell align="right" sx={{ fontWeight: 600 }}>{formatAmount(statement.tax.annual_tax)}</TableCell>
              </TableRow>
            </TableBody>
          </Table>
          <Box component="ul" sx={{ mt: 2, mb: 0, pl: 2.5, color: 'text.secondary', typography: 'caption' }}>
            {statement.trace.map((line, i) => <li key={i}>{line}</li>)}
          </Box>
        </AccordionDetails>
      </Accordion>
    </Box>
  )
}
