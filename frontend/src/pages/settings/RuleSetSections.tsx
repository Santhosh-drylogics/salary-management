import AddOutlined from '@mui/icons-material/AddOutlined'
import DeleteOutlined from '@mui/icons-material/DeleteOutlined'
import Autocomplete from '@mui/material/Autocomplete'
import Box from '@mui/material/Box'
import Button from '@mui/material/Button'
import Checkbox from '@mui/material/Checkbox'
import Chip from '@mui/material/Chip'
import Divider from '@mui/material/Divider'
import FormControlLabel from '@mui/material/FormControlLabel'
import Grid from '@mui/material/Grid'
import IconButton from '@mui/material/IconButton'
import InputAdornment from '@mui/material/InputAdornment'
import MenuItem from '@mui/material/MenuItem'
import Stack from '@mui/material/Stack'
import Switch from '@mui/material/Switch'
import Tab from '@mui/material/Tab'
import Table from '@mui/material/Table'
import TableBody from '@mui/material/TableBody'
import TableCell from '@mui/material/TableCell'
import TableHead from '@mui/material/TableHead'
import TableRow from '@mui/material/TableRow'
import Tabs from '@mui/material/Tabs'
import TextField from '@mui/material/TextField'
import Tooltip from '@mui/material/Tooltip'
import Typography from '@mui/material/Typography'
import { useState, type ReactNode } from 'react'
import { useIndianStates } from '../../hooks/useIndianStates'
import { useRuleSetEditor } from './ruleSetContext'
import { getAt, hasErrorUnder, MONTHS, pointer, type CategoryParams, type PtState } from './ruleSetParams'

/* ---------- fields bound to a JSON pointer ---------- */

export function NumField({ path, label, unit, nullable = false, nullLabel = 'No limit', size = 'small' }: {
  path: string
  label?: string
  /** '%' renders as an end adornment, '₹' as a start adornment. */
  unit?: '%' | '₹'
  nullable?: boolean
  nullLabel?: string
  size?: 'small' | 'medium'
}) {
  const { params, set, readOnly, errors } = useRuleSetEditor()
  const raw = getAt(params, path)
  const value = typeof raw === 'number' ? raw : null
  const [text, setText] = useState(value === null ? '' : String(value))
  const [seen, setSeen] = useState(value)
  // Re-sync when the value changes from elsewhere (raw JSON, row removal).
  if (value !== seen) {
    setSeen(value)
    setText(value === null ? '' : String(value))
  }
  const invalid = text.trim() !== '' && Number.isNaN(Number(text))
  const apiError = errors[path]

  return (
    <TextField
      size={size} label={label} fullWidth value={text} disabled={readOnly}
      placeholder={nullable ? nullLabel : undefined}
      error={invalid || !!apiError || (!nullable && text.trim() === '' && !readOnly)}
      helperText={invalid ? 'Not a number' : apiError}
      onChange={(e) => {
        const t = e.target.value
        setText(t)
        if (t.trim() === '') {
          setSeen(null)
          set(path, null)
        } else if (!Number.isNaN(Number(t))) {
          setSeen(Number(t))
          set(path, Number(t))
        }
      }}
      slotProps={{
        htmlInput: { inputMode: 'decimal', 'aria-label': label ?? path, 'data-pointer': path },
        input: unit === '%'
          ? { endAdornment: <InputAdornment position="end">%</InputAdornment> }
          : unit === '₹' ? { startAdornment: <InputAdornment position="start">₹</InputAdornment> } : undefined,
      }}
    />
  )
}

export function SwitchField({ path, label, help }: { path: string; label: string; help?: string }) {
  const { params, set, readOnly, errors } = useRuleSetEditor()
  return (
    <Box>
      <FormControlLabel
        disabled={readOnly}
        control={<Switch checked={getAt(params, path) === true} onChange={(e) => set(path, e.target.checked)} />}
        label={
          <Box>
            <Typography variant="body2">{label}</Typography>
            {help && <Typography variant="caption" sx={{ color: 'text.secondary' }}>{help}</Typography>}
          </Box>
        }
      />
      {errors[path] && <Typography variant="caption" sx={{ color: 'error.main', display: 'block' }}>{errors[path]}</Typography>}
    </Box>
  )
}

function SelectField({ path, label, options }: { path: string; label: string; options: { value: string; label: string }[] }) {
  const { params, set, readOnly, errors } = useRuleSetEditor()
  const value = getAt(params, path)
  return (
    <TextField
      select size="small" fullWidth label={label} disabled={readOnly}
      value={typeof value === 'string' ? value : ''}
      onChange={(e) => set(path, e.target.value)}
      error={!!errors[path]} helperText={errors[path]}
    >
      {options.map((o) => <MenuItem key={o.value} value={o.value}>{o.label}</MenuItem>)}
    </TextField>
  )
}

function SectionTitle({ title, subtitle }: { title: string; subtitle?: ReactNode }) {
  return (
    <Box sx={{ mb: 2 }}>
      <Typography variant="h6">{title}</Typography>
      {subtitle && <Typography variant="body2" sx={{ color: 'text.secondary' }}>{subtitle}</Typography>}
    </Box>
  )
}

interface Column { key: string; label: string; unit?: '%' | '₹'; nullable?: boolean; nullLabel?: string }

/** Editable table of numeric rows (slabs, surcharge…) stored as an array at `path`. */
function RowsTable({ path, columns, newRow, addLabel }: {
  path: string
  columns: Column[]
  newRow: (rows: Record<string, unknown>[]) => Record<string, unknown>
  addLabel: string
}) {
  const { params, set, readOnly, errors } = useRuleSetEditor()
  const rows = (getAt(params, path) as Record<string, unknown>[] | undefined) ?? []
  return (
    <Box>
      <Table size="small">
        <TableHead>
          <TableRow>
            {columns.map((c) => <TableCell key={c.key}>{c.label}</TableCell>)}
            {!readOnly && <TableCell sx={{ width: 48 }} />}
          </TableRow>
        </TableHead>
        <TableBody>
          {rows.map((_, i) => (
            <TableRow key={i}>
              {columns.map((c) => (
                <TableCell key={c.key} sx={{ py: 1 }}>
                  <NumField path={`${path}/${i}/${c.key}`} label={`${c.label} (row ${i + 1})`} unit={c.unit} nullable={c.nullable} nullLabel={c.nullLabel} />
                </TableCell>
              ))}
              {!readOnly && (
                <TableCell sx={{ py: 1 }}>
                  <Tooltip title="Remove row">
                    <IconButton aria-label={`Remove row ${i + 1}`} color="error" size="small" onClick={() => set(`${path}/${i}`, undefined)}>
                      <DeleteOutlined fontSize="small" />
                    </IconButton>
                  </Tooltip>
                </TableCell>
              )}
            </TableRow>
          ))}
        </TableBody>
      </Table>
      {errors[path] && <Typography variant="caption" sx={{ color: 'error.main' }}>{errors[path]}</Typography>}
      {!readOnly && (
        <Button size="small" color="inherit" startIcon={<AddOutlined />} sx={{ mt: 1 }} onClick={() => set(path, [...rows, newRow(rows)])}>
          {addLabel}
        </Button>
      )}
    </Box>
  )
}

/* ---------- sections ---------- */

export function GeneralSection({ notes, onNotes }: { notes: string; onNotes: (notes: string) => void }) {
  const { params, set, readOnly } = useRuleSetEditor()
  return (
    <Stack spacing={3}>
      <SwitchField path="/unverified" label="Unverified" help="Values not yet signed off by Finance. Breakdowns and payslips show a warning while this is on." />
      <TextField label="Notes" multiline minRows={2} fullWidth value={notes} disabled={readOnly} onChange={(e) => onNotes(e.target.value)} helperText="What changed in this version and why" />
      <TextField
        label="Source notes" multiline minRows={2} fullWidth disabled={readOnly}
        value={params.source_notes ?? ''}
        onChange={(e) => set('/source_notes', e.target.value || undefined)}
        helperText="Where the values come from (Acts, notifications, circulars)"
      />
      <Divider />
      <SectionTitle title="Proration" subtitle="How a month’s salary is split per day for joiners, leavers and loss of pay." />
      <Box sx={{ maxWidth: 360 }}>
        <SelectField path="/proration/basis" label="Basis" options={[
          { value: 'calendar', label: 'Calendar days in the month' },
          { value: 'fixed_30', label: 'Fixed 30 days' },
        ]} />
      </Box>
    </Stack>
  )
}

export function ContributionsSection() {
  return (
    <Stack spacing={4}>
      <Box>
        <SectionTitle title="Provident Fund" subtitle="EPF on the PF wage (components marked “PF wage”)." />
        <Grid container spacing={2}>
          <Grid size={{ xs: 12, sm: 4 }}><NumField path="/pf/employee_rate" label="Employee rate" unit="%" /></Grid>
          <Grid size={{ xs: 12, sm: 4 }}><NumField path="/pf/employer_rate" label="Employer rate" unit="%" /></Grid>
          <Grid size={{ xs: 12, sm: 4 }}><NumField path="/pf/eps_rate" label="EPS rate (part of employer)" unit="%" /></Grid>
          <Grid size={{ xs: 12, sm: 4 }}><NumField path="/pf/wage_ceiling" label="Wage ceiling (monthly)" unit="₹" /></Grid>
          <Grid size={{ xs: 12, sm: 8 }}>
            <SwitchField path="/pf/contribute_on_actual_wage" label="Contribute on actual wage" help="Ignore the ceiling and compute PF on the full PF wage" />
          </Grid>
        </Grid>
      </Box>
      <Divider />
      <Box>
        <SectionTitle title="ESI" subtitle="Applies while monthly ESI gross is at or below the ceiling." />
        <Grid container spacing={2}>
          <Grid size={{ xs: 12, sm: 4 }}><NumField path="/esi/employee_rate" label="Employee rate" unit="%" /></Grid>
          <Grid size={{ xs: 12, sm: 4 }}><NumField path="/esi/employer_rate" label="Employer rate" unit="%" /></Grid>
          <Grid size={{ xs: 12, sm: 4 }}><NumField path="/esi/gross_ceiling" label="Gross ceiling (monthly)" unit="₹" /></Grid>
        </Grid>
      </Box>
      <Divider />
      <Box>
        <SectionTitle title="Gratuity" subtitle="Employer provision as a percentage of Basic." />
        <Box sx={{ maxWidth: 240 }}><NumField path="/gratuity/rate" label="Rate" unit="%" /></Box>
      </Box>
    </Stack>
  )
}

export function ProfessionalTaxSection() {
  const { params, set, readOnly } = useRuleSetEditor()
  const { states } = useIndianStates()
  const pt = params.professional_tax ?? {}
  const codes = Object.keys(pt).sort()
  const available = states.filter(({ code }) => !(code in pt))
  const [adding, setAdding] = useState('')

  return (
    <Stack spacing={3}>
      <SectionTitle title="Professional tax by state" subtitle="States not listed have no professional tax. Slabs are on monthly gross." />
      {codes.map((code) => <PtStateEditor key={code} code={code} state={pt[code]!} />)}
      {!codes.length && <Typography variant="body2" sx={{ color: 'text.secondary' }}>No states configured.</Typography>}
      {!readOnly && (
        <Stack direction="row" spacing={1} sx={{ alignItems: 'center' }}>
          <TextField select size="small" label="Add state" value={adding} onChange={(e) => setAdding(e.target.value)} sx={{ minWidth: 260 }}>
            {available.map(({ code, name }) => <MenuItem key={code} value={code}>{name} ({code})</MenuItem>)}
          </TextField>
          <Button
            variant="outlined" color="inherit" startIcon={<AddOutlined />} disabled={!adding}
            onClick={() => {
              set(pointer('professional_tax', adding), { frequency: 'monthly', slabs: [{ from: 0, to: null, amount: 0 }], february_amount: null } satisfies PtState)
              setAdding('')
            }}
          >
            Add
          </Button>
        </Stack>
      )}
    </Stack>
  )
}

function PtStateEditor({ code, state }: { code: string; state: PtState }) {
  const { set, readOnly, errors } = useRuleSetEditor()
  const { nameOf } = useIndianStates()
  const base = pointer('professional_tax', code)
  const months = state.deduct_in_months ?? []

  function setFrequency(frequency: PtState['frequency']) {
    const next: PtState = { ...state, frequency }
    if (frequency === 'monthly') {
      delete next.deduct_in_months
      next.february_amount = state.february_amount ?? null
    } else {
      delete next.february_amount
      next.deduct_in_months = state.deduct_in_months ?? [9, 3]
    }
    set(base, next)
  }

  return (
    <Box sx={{ p: 2.5, borderRadius: 1.5, border: 1, borderColor: hasErrorUnder(errors, base) ? 'error.main' : 'divider' }}>
      <Stack direction="row" spacing={2} sx={{ alignItems: 'center', mb: 2 }}>
        <Typography variant="subtitle1" sx={{ flexGrow: 1 }}>{nameOf(code)} <Typography component="span" variant="body2" sx={{ color: 'text.secondary' }}>({code})</Typography></Typography>
        <TextField
          select size="small" label="Frequency" value={state.frequency} disabled={readOnly} sx={{ minWidth: 180 }}
          onChange={(e) => setFrequency(e.target.value as PtState['frequency'])}
        >
          <MenuItem value="monthly">Monthly</MenuItem>
          <MenuItem value="half_yearly">Half-yearly</MenuItem>
        </TextField>
        {!readOnly && (
          <Tooltip title={`Remove ${nameOf(code)}`}>
            <IconButton aria-label={`Remove state ${code}`} color="error" onClick={() => set(base, undefined)}><DeleteOutlined /></IconButton>
          </Tooltip>
        )}
      </Stack>
      <RowsTable
        path={`${base}/slabs`}
        columns={[
          { key: 'from', label: 'From (₹)' },
          { key: 'to', label: 'To (₹)', nullable: true, nullLabel: 'and above' },
          { key: 'amount', label: state.frequency === 'monthly' ? 'PT per month (₹)' : 'PT per half-year (₹)' },
        ]}
        newRow={(rows) => {
          const last = rows[rows.length - 1] as { to?: number | null } | undefined
          return { from: typeof last?.to === 'number' ? Math.round((last.to + 0.01) * 100) / 100 : 0, to: null, amount: 0 }
        }}
        addLabel="Add slab"
      />
      <Box sx={{ mt: 2, maxWidth: 360 }}>
        {state.frequency === 'monthly' ? (
          <NumField path={`${base}/february_amount`} label="February amount (₹)" nullable nullLabel="Same as other months" />
        ) : (
          <TextField
            select size="small" fullWidth label="Deduct in months" disabled={readOnly}
            value={months}
            error={!!errors[`${base}/deduct_in_months`]} helperText={errors[`${base}/deduct_in_months`]}
            onChange={(e) => {
              const v = e.target.value as unknown as number[] | string
              set(`${base}/deduct_in_months`, (typeof v === 'string' ? v.split(',').map(Number) : v))
            }}
            slotProps={{
              select: {
                multiple: true,
                renderValue: (selected) => (
                  <Stack direction="row" spacing={0.5}>{(selected as number[]).map((m) => <Chip key={m} size="small" label={MONTHS[m - 1]} />)}</Stack>
                ),
              },
            }}
          >
            {MONTHS.map((name, i) => <MenuItem key={name} value={i + 1}>{name}</MenuItem>)}
          </TextField>
        )}
      </Box>
    </Box>
  )
}

export function IncomeTaxSection() {
  const { params, set, readOnly, errors } = useRuleSetEditor()
  const [regime, setRegime] = useState<'new' | 'old'>('new')
  const rp = `/income_tax/regimes/${regime}`
  const categories = params.income_tax?.declaration_categories ?? {}
  const hraComponents = params.income_tax?.hra?.salary_components ?? []

  return (
    <Stack spacing={4}>
      <Box sx={{ maxWidth: 240 }}>
        <NumField path="/income_tax/cess_rate" label="Health & education cess" unit="%" />
      </Box>

      <Box>
        <SectionTitle title="Tax regimes" />
        <Tabs value={regime} onChange={(_, v: 'new' | 'old') => setRegime(v)} sx={{ mb: 3 }}>
          {(['new', 'old'] as const).map((r) => (
            <Tab
              key={r} value={r}
              label={`${r === 'new' ? 'New' : 'Old'} regime${hasErrorUnder(errors, `/income_tax/regimes/${r}`) ? ' •' : ''}`}
              sx={hasErrorUnder(errors, `/income_tax/regimes/${r}`) ? { color: 'error.main' } : undefined}
            />
          ))}
        </Tabs>
        <Stack spacing={3} key={regime}>
          <Box sx={{ maxWidth: 280 }}><NumField path={`${rp}/standard_deduction`} label="Standard deduction" unit="₹" /></Box>
          <Box>
            <Typography variant="subtitle2" sx={{ mb: 1 }}>Slabs (annual taxable income)</Typography>
            <RowsTable
              path={`${rp}/slabs`}
              columns={[{ key: 'upto', label: 'Up to (₹)', nullable: true, nullLabel: 'and above' }, { key: 'rate', label: 'Rate', unit: '%' }]}
              newRow={() => ({ upto: null, rate: 0 })}
              addLabel="Add slab"
            />
          </Box>
          <Box>
            <Typography variant="subtitle2" sx={{ mb: 1 }}>Rebate (section 87A)</Typography>
            <Grid container spacing={2}>
              <Grid size={{ xs: 12, sm: 4 }}><NumField path={`${rp}/rebate/income_limit`} label="Income limit" unit="₹" /></Grid>
              <Grid size={{ xs: 12, sm: 4 }}><NumField path={`${rp}/rebate/max_rebate`} label="Maximum rebate" unit="₹" /></Grid>
              <Grid size={{ xs: 12, sm: 4 }}><SwitchField path={`${rp}/rebate/marginal_relief`} label="Marginal relief" /></Grid>
            </Grid>
          </Box>
          <Box>
            <Typography variant="subtitle2" sx={{ mb: 1 }}>Surcharge</Typography>
            <RowsTable
              path={`${rp}/surcharge`}
              columns={[{ key: 'above', label: 'Income above (₹)' }, { key: 'rate', label: 'Rate', unit: '%' }]}
              newRow={() => ({ above: 0, rate: 0 })}
              addLabel="Add surcharge band"
            />
          </Box>
          <Grid container spacing={2}>
            <Grid size={{ xs: 12, md: 4 }}><SwitchField path={`${rp}/hra_exemption`} label="HRA exemption" help="Section 10(13A)" /></Grid>
            <Grid size={{ xs: 12, md: 4 }}><SwitchField path={`${rp}/professional_tax_deduction`} label="Professional tax deductible" /></Grid>
            <Grid size={{ xs: 12, md: 4 }}><SwitchField path={`${rp}/employee_pf_in_80c`} label="Employee PF counts in 80C" /></Grid>
          </Grid>
        </Stack>
      </Box>

      <Divider />
      <Box>
        <SectionTitle title="Declaration categories" subtitle="Investments and deductions employees can declare. Leave the limit empty for no limit." />
        <Table size="small">
          <TableHead>
            <TableRow>
              <TableCell>Code</TableCell>
              <TableCell>Label</TableCell>
              <TableCell sx={{ width: 160 }}>Limit (₹)</TableCell>
              <TableCell>Regimes</TableCell>
              <TableCell sx={{ width: 150 }}>Reduces</TableCell>
              {!readOnly && <TableCell sx={{ width: 48 }} />}
            </TableRow>
          </TableHead>
          <TableBody>
            {Object.entries(categories).map(([code, cat]) => (
              <CategoryRow key={code} code={code} category={cat} />
            ))}
          </TableBody>
        </Table>
        {!readOnly && <AddCategory existing={Object.keys(categories)} onAdd={(code) => set(pointer('income_tax', 'declaration_categories', code), { label: code, limit: null, regimes: ['old'], reduces: 'deductions' } satisfies CategoryParams)} />}
      </Box>

      <Divider />
      <Box>
        <SectionTitle title="HRA exemption" subtitle="Least of actual HRA, rent minus 10% of salary, and this share of salary." />
        <Grid container spacing={2}>
          <Grid size={{ xs: 12, sm: 3 }}><NumField path="/income_tax/hra/metro_rate" label="Metro rate" unit="%" /></Grid>
          <Grid size={{ xs: 12, sm: 3 }}><NumField path="/income_tax/hra/non_metro_rate" label="Non-metro rate" unit="%" /></Grid>
          <Grid size={{ xs: 12, sm: 6 }}>
            <TextField
              size="small" fullWidth label="HRA component code" disabled={readOnly}
              value={params.income_tax?.hra?.hra_component ?? ''}
              onChange={(e) => set('/income_tax/hra/hra_component', e.target.value.toUpperCase())}
              error={!!errors['/income_tax/hra/hra_component']} helperText={errors['/income_tax/hra/hra_component']}
            />
          </Grid>
          <Grid size={12}>
            <Autocomplete
              multiple freeSolo options={[]} disabled={readOnly}
              value={hraComponents}
              onChange={(_, v) => set('/income_tax/hra/salary_components', v.map((s) => s.toUpperCase()))}
              renderInput={(p) => <TextField {...p} size="small" label="“Salary” for HRA = sum of components" helperText="Type a code and press Enter" />}
            />
          </Grid>
        </Grid>
      </Box>
    </Stack>
  )
}

function CategoryRow({ code, category }: { code: string; category: CategoryParams }) {
  const { set, readOnly, errors } = useRuleSetEditor()
  const base = pointer('income_tax', 'declaration_categories', code)
  const toggleRegime = (r: 'new' | 'old', on: boolean) =>
    set(`${base}/regimes`, on ? [...new Set([...category.regimes, r])] : category.regimes.filter((x) => x !== r))
  return (
    <TableRow>
      <TableCell><Typography variant="subtitle2" component="code">{code}</Typography></TableCell>
      <TableCell sx={{ py: 1 }}>
        <TextField
          size="small" fullWidth value={category.label} disabled={readOnly} onChange={(e) => set(`${base}/label`, e.target.value)}
          error={!!errors[`${base}/label`]} helperText={errors[`${base}/label`]}
          slotProps={{ htmlInput: { 'aria-label': `${code} label` } }}
        />
      </TableCell>
      <TableCell sx={{ py: 1 }}><NumField path={`${base}/limit`} label={`${code} limit`} nullable /></TableCell>
      <TableCell sx={{ whiteSpace: 'nowrap' }}>
        {(['new', 'old'] as const).map((r) => (
          <FormControlLabel
            key={r} disabled={readOnly} label={r === 'new' ? 'New' : 'Old'}
            control={<Checkbox size="small" checked={category.regimes.includes(r)} onChange={(e) => toggleRegime(r, e.target.checked)} />}
          />
        ))}
      </TableCell>
      <TableCell sx={{ py: 1 }}>
        <TextField
          select size="small" fullWidth disabled={readOnly} value={category.reduces ?? 'deductions'}
          onChange={(e) => set(`${base}/reduces`, e.target.value)}
        >
          <MenuItem value="deductions">Deductions</MenuItem>
          <MenuItem value="income">Income</MenuItem>
        </TextField>
      </TableCell>
      {!readOnly && (
        <TableCell>
          <Tooltip title="Remove category">
            <IconButton aria-label={`Remove category ${code}`} color="error" size="small" onClick={() => set(base, undefined)}><DeleteOutlined fontSize="small" /></IconButton>
          </Tooltip>
        </TableCell>
      )}
    </TableRow>
  )
}

function AddCategory({ existing, onAdd }: { existing: string[]; onAdd: (code: string) => void }) {
  const [code, setCode] = useState('')
  const valid = /^[A-Z0-9_]{2,20}$/.test(code) && !existing.includes(code)
  return (
    <Stack direction="row" spacing={1} sx={{ mt: 2, alignItems: 'flex-start' }}>
      <TextField
        size="small" label="New category code" value={code} onChange={(e) => setCode(e.target.value.toUpperCase())}
        error={!!code && !valid} helperText={code && !valid ? (existing.includes(code) ? 'Already exists' : 'A–Z, 0–9 and _, 2–20 characters') : 'e.g. 80DD'}
      />
      <Button variant="outlined" color="inherit" startIcon={<AddOutlined />} disabled={!valid} onClick={() => { onAdd(code); setCode('') }}>Add category</Button>
    </Stack>
  )
}
