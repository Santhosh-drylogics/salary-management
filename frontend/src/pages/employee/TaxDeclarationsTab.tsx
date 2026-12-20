import Alert from '@mui/material/Alert'
import Box from '@mui/material/Box'
import Button from '@mui/material/Button'
import Card from '@mui/material/Card'
import CardContent from '@mui/material/CardContent'
import CardHeader from '@mui/material/CardHeader'
import Checkbox from '@mui/material/Checkbox'
import FormControl from '@mui/material/FormControl'
import FormControlLabel from '@mui/material/FormControlLabel'
import FormLabel from '@mui/material/FormLabel'
import MenuItem from '@mui/material/MenuItem'
import Radio from '@mui/material/Radio'
import RadioGroup from '@mui/material/RadioGroup'
import Stack from '@mui/material/Stack'
import TextField from '@mui/material/TextField'
import Typography from '@mui/material/Typography'
import { useState, type FormEvent } from 'react'
import { api, qs } from '../../api/client'
import { useAuth } from '../../auth/AuthContext'
import { ErrorBanner } from '../../components/ErrorBanner'
import { useApi } from '../../hooks/useApi'
import type { DeclarationCategory, Employee, TaxDeclaration, TaxRegime } from '../../types'
import { errorMessage } from '../../utils/errors'
import { financialYear, formatDateTime, formatMoney, shiftFinancialYear } from '../../utils/format'
import { fieldProps, parseFormError, type FieldErrors } from './formErrors'

interface DeclarationsResponse { data: TaxDeclaration[]; categories: Record<string, DeclarationCategory> | null }

export function TaxDeclarationsTab({ employee }: { employee: Employee }) {
  const current = financialYear()
  const [fy, setFy] = useState(current)
  const list = useApi(
    () => api.get<DeclarationsResponse>(`/employees/${employee.id}/tax_declarations${qs({ financial_year: fy })}`),
    [employee.id, fy],
  )
  const years = Array.from(new Set([
    shiftFinancialYear(current, 1), current, shiftFinancialYear(current, -1),
    ...(list.data?.data.map((d) => d.financial_year) ?? []),
  ])).sort().reverse()
  const declaration = list.data?.data.find((d) => d.financial_year === fy) ?? null

  return (
    <Card>
      <CardHeader
        title="Tax declarations"
        subheader="Investment and rent declarations used to estimate income tax (TDS)."
        action={
          <TextField select size="small" label="Financial year" value={fy} onChange={(e) => setFy(e.target.value)} sx={{ minWidth: 160 }}>
            {years.map((y) => <MenuItem key={y} value={y}>FY {y}{y === current ? ' (current)' : ''}</MenuItem>)}
          </TextField>
        }
      />
      <CardContent>
        <ErrorBanner error={list.error} />
        {list.data && (
          <DeclarationForm
            // Remount when the year or saved record changes so the form starts from it.
            key={`${fy}|${declaration?.updated_at ?? 'new'}`}
            employee={employee}
            financialYear={fy}
            declaration={declaration}
            categories={list.data.categories ?? {}}
            onSaved={list.reload}
          />
        )}
      </CardContent>
    </Card>
  )
}

function DeclarationForm({ employee, financialYear: fy, declaration, categories, onSaved }: {
  employee: Employee
  financialYear: string
  declaration: TaxDeclaration | null
  categories: Record<string, DeclarationCategory>
  onSaved: () => void
}) {
  const { can } = useAuth()
  const readOnly = !can('tax_declarations.manage')
  const [regime, setRegime] = useState<TaxRegime>(declaration?.regime ?? employee.statutory?.tax_regime ?? 'new')
  const [items, setItems] = useState<Record<string, string>>(() =>
    Object.fromEntries(Object.entries(declaration?.items ?? {}).map(([k, v]) => [k, String(Number(v))])),
  )
  const [monthlyRent, setMonthlyRent] = useState(declaration && Number(declaration.monthly_rent) ? String(Number(declaration.monthly_rent)) : '')
  const [metro, setMetro] = useState(declaration?.metro_city ?? false)
  const [saving, setSaving] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [fields, setFields] = useState<FieldErrors>({})

  const applicable = Object.entries(categories).filter(([, c]) => c.regimes.includes(regime))

  async function submit(e: FormEvent) {
    e.preventDefault()
    setSaving(true)
    setError(null)
    setFields({})
    const body = {
      regime,
      items: Object.fromEntries(applicable.filter(([code]) => items[code]).map(([code]) => [code, items[code]!])),
      monthly_rent: regime === 'old' && monthlyRent ? monthlyRent : '0',
      metro_city: regime === 'old' && metro,
    }
    try {
      await api.put(`/employees/${employee.id}/tax_declarations/${fy}`, { tax_declaration: body })
      onSaved()
    } catch (err) {
      // Item errors come back under `items`, so the banner carries the full message.
      setError(errorMessage(err))
      setFields(parseFormError(err).fields)
    } finally {
      setSaving(false)
    }
  }

  return (
    <Box component="form" onSubmit={submit}>
      <ErrorBanner error={error} />
      {readOnly && <Alert severity="info" sx={{ mb: 3 }}>You can view declarations but not change them.</Alert>}
      {declaration ? (
        <Typography variant="body2" sx={{ color: 'text.secondary', mb: 3 }}>
          Last updated{declaration.entered_by ? ` by ${declaration.entered_by.name}` : ''} on {formatDateTime(declaration.updated_at)}
        </Typography>
      ) : (
        <Typography variant="body2" sx={{ color: 'text.secondary', mb: 3 }}>Nothing declared for FY {fy} yet.</Typography>
      )}

      <FormControl disabled={readOnly} sx={{ mb: 3 }}>
        <FormLabel id="regime-label">Tax regime</FormLabel>
        <RadioGroup row aria-labelledby="regime-label" value={regime} onChange={(e) => setRegime(e.target.value as TaxRegime)}>
          <FormControlLabel value="new" control={<Radio />} label="New regime" />
          <FormControlLabel value="old" control={<Radio />} label="Old regime" />
        </RadioGroup>
      </FormControl>

      {applicable.length === 0 ? (
        <Typography variant="body2" sx={{ color: 'text.secondary', mb: 3 }}>
          {regime === 'new'
            ? 'Chapter VI-A deductions and HRA exemption don’t apply under the new regime; only the standard deduction is used.'
            : 'No declaration categories are configured in the active statutory rule set.'}
        </Typography>
      ) : (
        <Box sx={{ display: 'grid', gap: 2.5, mb: 3, gridTemplateColumns: { xs: '1fr', md: '1fr 1fr' } }}>
          {applicable.map(([code, c]) => (
            <TextField
              key={code}
              label={c.label}
              type="number"
              value={items[code] ?? ''}
              onChange={(e) => setItems({ ...items, [code]: e.target.value })}
              disabled={readOnly}
              slotProps={{ htmlInput: { min: 0, step: 1 } }}
              helperText={c.limit === null ? 'No limit' : `limit ${formatMoney(c.limit)}`}
            />
          ))}
        </Box>
      )}

      {regime === 'old' && (
        <Stack direction={{ xs: 'column', sm: 'row' }} spacing={2.5} sx={{ mb: 3, alignItems: { sm: 'center' } }}>
          <TextField
            label="Monthly rent paid (₹)"
            type="number"
            value={monthlyRent}
            onChange={(e) => setMonthlyRent(e.target.value)}
            disabled={readOnly}
            sx={{ minWidth: 240 }}
            slotProps={{ htmlInput: { min: 0, step: 1 } }}
            {...fieldProps(fields, 'monthly_rent', 'For the HRA exemption')}
          />
          <FormControlLabel
            control={<Checkbox checked={metro} onChange={(e) => setMetro(e.target.checked)} disabled={readOnly} />}
            label="Lives in a metro city"
          />
        </Stack>
      )}

      {!readOnly && (
        <Button type="submit" variant="contained" color="inherit" loading={saving}>Save declaration</Button>
      )}
    </Box>
  )
}
