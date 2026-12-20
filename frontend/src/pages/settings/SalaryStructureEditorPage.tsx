import AddOutlined from '@mui/icons-material/AddOutlined'
import ArrowDownwardOutlined from '@mui/icons-material/ArrowDownwardOutlined'
import ArrowUpwardOutlined from '@mui/icons-material/ArrowUpwardOutlined'
import DeleteOutlined from '@mui/icons-material/DeleteOutlined'
import Alert from '@mui/material/Alert'
import Box from '@mui/material/Box'
import Button from '@mui/material/Button'
import Card from '@mui/material/Card'
import CardContent from '@mui/material/CardContent'
import CardHeader from '@mui/material/CardHeader'
import CircularProgress from '@mui/material/CircularProgress'
import FormControlLabel from '@mui/material/FormControlLabel'
import Grid from '@mui/material/Grid'
import IconButton from '@mui/material/IconButton'
import InputAdornment from '@mui/material/InputAdornment'
import MenuItem from '@mui/material/MenuItem'
import Stack from '@mui/material/Stack'
import Switch from '@mui/material/Switch'
import TextField from '@mui/material/TextField'
import Tooltip from '@mui/material/Tooltip'
import Typography from '@mui/material/Typography'
import { useEffect, useState } from 'react'
import { useNavigate, useParams } from 'react-router-dom'
import { api } from '../../api/client'
import { ConfirmDialog } from '../../components/ConfirmDialog'
import { ErrorBanner } from '../../components/ErrorBanner'
import { Label } from '../../components/Label'
import { PageHeader } from '../../components/PageHeader'
import { StatementView } from '../../components/StatementView'
import { useApi } from '../../hooks/useApi'
import { useIndianStates } from '../../hooks/useIndianStates'
import type { CalcType, SalaryComponent, SalaryStructure, Statement, TaxRegime } from '../../types'
import { errorMessages } from './apiErrors'

const CALC_TYPES: { value: CalcType; label: string }[] = [
  { value: 'percent_of_ctc', label: '% of CTC' },
  { value: 'percent_of_component', label: '% of another component' },
  { value: 'fixed', label: 'Fixed ₹ per month' },
  { value: 'balancing', label: 'Balancing (rest of CTC)' },
]
const COUNTRIES = [{ code: 'IN', name: 'India' }, { code: 'US', name: 'United States' }]
const PREVIEW_DEBOUNCE_MS = 400

interface RuleDraft {
  key: number
  salary_component_id: number | ''
  calc_type: CalcType
  value: string
  base_component_id: number | ''
}

interface Draft {
  name: string
  country_code: string
  description: string
  active: boolean
  ctc_includes_employer_contributions: boolean
  rules: RuleDraft[]
}

let nextKey = 1

function draftFrom(s: SalaryStructure | null): Draft {
  return {
    name: s?.name ?? '',
    country_code: s?.country_code ?? 'IN',
    description: s?.description ?? '',
    active: s?.active ?? true,
    ctc_includes_employer_contributions: s?.ctc_includes_employer_contributions ?? true,
    rules: (s?.components ?? []).map((r) => ({
      key: nextKey++,
      salary_component_id: r.salary_component_id,
      calc_type: r.calc_type,
      value: r.calc_type === 'balancing' ? '' : String(Number(r.value)),
      base_component_id: r.base_component_id ?? '',
    })),
  }
}

function rulesPayload(rules: RuleDraft[]) {
  return rules.map((r) => ({
    salary_component_id: r.salary_component_id,
    calc_type: r.calc_type,
    value: r.calc_type === 'balancing' ? '0' : r.value || '0',
    base_component_id: r.calc_type === 'percent_of_component' ? r.base_component_id || null : null,
  }))
}

export function SalaryStructureEditorPage() {
  const { id } = useParams()
  const components = useApi(() => api.get<{ data: SalaryComponent[] }>('/salary_components'), [])
  const structure = useApi(() => (id ? api.get<SalaryStructure>(`/salary_structures/${id}`) : Promise.resolve(null)), [id])

  const ready = components.data && !structure.loading && (!id || structure.data)
  return (
    <>
      <ErrorBanner error={components.error ?? structure.error} />
      {ready ? (
        <StructureForm
          key={id ?? 'new'}
          structure={id ? structure.data : null}
          components={components.data!.data}
          onSaved={structure.reload}
        />
      ) : (
        !components.error && !structure.error && <Box sx={{ py: 10, textAlign: 'center' }}><CircularProgress /></Box>
      )}
    </>
  )
}

function StructureForm({ structure, components, onSaved }: {
  structure: SalaryStructure | null
  components: SalaryComponent[]
  onSaved: () => void
}) {
  const navigate = useNavigate()
  const [draft, setDraft] = useState<Draft>(() => draftFrom(structure))
  const [saving, setSaving] = useState(false)
  const [saveErrors, setSaveErrors] = useState<string[]>([])
  const [saved, setSaved] = useState(false)
  const [confirmVersion, setConfirmVersion] = useState(false)

  const usedIds = new Set(draft.rules.map((r) => r.salary_component_id))
  const earnings = components.filter((c) => c.kind === 'earning' && (c.active || usedIds.has(c.id)))
  const byId = new Map(components.map((c) => [c.id, c]))
  const balancingCount = draft.rules.filter((r) => r.calc_type === 'balancing').length

  const update = (patch: Partial<Draft>) => { setDraft((d) => ({ ...d, ...patch })); setSaved(false) }
  const updateRule = (key: number, patch: Partial<RuleDraft>) =>
    update({ rules: draft.rules.map((r) => (r.key === key ? { ...r, ...patch } : r)) })
  const move = (index: number, by: number) => {
    const rules = [...draft.rules]
    const [rule] = rules.splice(index, 1)
    rules.splice(index + by, 0, rule!)
    update({ rules })
  }
  const addRule = () => update({
    rules: [...draft.rules, {
      key: nextKey++, salary_component_id: '', calc_type: balancingCount ? 'percent_of_ctc' : 'balancing', value: '', base_component_id: '',
    }],
  })

  async function save() {
    setConfirmVersion(false)
    setSaving(true)
    setSaveErrors([])
    const body = {
      salary_structure: {
        name: draft.name.trim(), country_code: draft.country_code, description: draft.description.trim() || null,
        active: draft.active, ctc_includes_employer_contributions: draft.ctc_includes_employer_contributions,
        components: rulesPayload(draft.rules),
      },
    }
    try {
      const result = structure
        ? await api.patch<SalaryStructure>(`/salary_structures/${structure.id}`, body)
        : await api.post<SalaryStructure>('/salary_structures', body)
      if (!structure || result.id !== structure.id) {
        navigate(`/salary-structures/${result.id}`)
      } else {
        setSaved(true)
        onSaved()
      }
    } catch (err) {
      setSaveErrors(errorMessages(err))
    } finally {
      setSaving(false)
    }
  }

  const title = structure ? `${structure.name} · v${structure.version}` : 'New salary structure'

  return (
    <>
      <PageHeader
        title={title}
        subtitle={structure && (
          <Stack component="span" direction="row" spacing={0.5} sx={{ display: 'inline-flex' }}>
            <Label color={structure.active ? 'success' : 'default'}>{structure.active ? 'Active' : 'Inactive'}</Label>
            {structure.in_use && <Label color="primary">In use</Label>}
          </Stack>
        )}
        action={
          <>
            <Button variant="outlined" color="inherit" onClick={() => navigate('/salary-structures')}>Back</Button>
            <Button
              variant="contained" color="inherit" loading={saving}
              disabled={!draft.name.trim()}
              onClick={() => (structure?.in_use ? setConfirmVersion(true) : save())}
            >
              {structure?.in_use ? 'Save as new version' : 'Save'}
            </Button>
          </>
        }
      />
      {structure?.in_use && (
        <Alert severity="info" sx={{ mb: 3 }}>
          Compensations use this structure, so saving creates version {structure.version + 1}; v{structure.version} is kept for history.
        </Alert>
      )}
      {saved && <Alert severity="success" sx={{ mb: 3 }}>Saved.</Alert>}
      {saveErrors.length > 0 && (
        <Alert severity="error" sx={{ mb: 3 }}>
          <Typography variant="subtitle2">Couldn’t save the structure</Typography>
          <Box component="ul" sx={{ m: 0, pl: 2 }}>{saveErrors.map((m) => <li key={m}>{m}</li>)}</Box>
        </Alert>
      )}

      <Grid container spacing={3}>
        <Grid size={{ xs: 12, lg: 7 }}>
          <Card sx={{ mb: 3 }}>
            <CardHeader title="Details" />
            <CardContent>
              <Grid container spacing={2}>
                <Grid size={{ xs: 12, sm: 8 }}>
                  <TextField label="Name" required fullWidth value={draft.name} onChange={(e) => update({ name: e.target.value })} />
                </Grid>
                <Grid size={{ xs: 12, sm: 4 }}>
                  <TextField select label="Country" fullWidth value={draft.country_code} onChange={(e) => update({ country_code: e.target.value })}>
                    {COUNTRIES.map((c) => <MenuItem key={c.code} value={c.code}>{c.name}</MenuItem>)}
                  </TextField>
                </Grid>
                <Grid size={12}>
                  <TextField label="Description" fullWidth multiline minRows={2} value={draft.description} onChange={(e) => update({ description: e.target.value })} />
                </Grid>
                <Grid size={{ xs: 12, sm: 8 }}>
                  <FormControlLabel
                    control={<Switch checked={draft.ctc_includes_employer_contributions} onChange={(e) => update({ ctc_includes_employer_contributions: e.target.checked })} />}
                    label="CTC includes employer contributions (PF, ESI, gratuity)"
                  />
                </Grid>
                <Grid size={{ xs: 12, sm: 4 }}>
                  <FormControlLabel control={<Switch checked={draft.active} onChange={(e) => update({ active: e.target.checked })} />} label="Active" />
                </Grid>
              </Grid>
            </CardContent>
          </Card>

          <Card>
            <CardHeader
              title="Components"
              subheader="Calculated top to bottom. A percentage of another component can only use a component placed above it."
              action={<Button variant="outlined" color="inherit" startIcon={<AddOutlined />} onClick={addRule}>Add component</Button>}
            />
            <CardContent>
              {balancingCount !== 1 && (
                <Alert severity="warning" sx={{ mb: 2 }}>
                  {balancingCount === 0
                    ? 'Add exactly one balancing component (e.g. Special Allowance) to absorb the rest of the CTC.'
                    : 'Only one component can be the balancing component.'}
                </Alert>
              )}
              <Stack spacing={2}>
                {draft.rules.map((rule, index) => (
                  <RuleRow
                    key={rule.key}
                    rule={rule}
                    index={index}
                    count={draft.rules.length}
                    options={earnings.filter((c) => c.id === rule.salary_component_id || !usedIds.has(c.id))}
                    earlier={draft.rules.slice(0, index).flatMap((r) => (r.salary_component_id ? [byId.get(r.salary_component_id)!].filter(Boolean) : []))}
                    byId={byId}
                    onChange={(patch) => updateRule(rule.key, patch)}
                    onMove={(by) => move(index, by)}
                    onRemove={() => update({ rules: draft.rules.filter((r) => r.key !== rule.key) })}
                  />
                ))}
                {!draft.rules.length && (
                  <Typography variant="body2" sx={{ color: 'text.secondary', textAlign: 'center', py: 3 }}>
                    No components yet. Add Basic, HRA… and a balancing component.
                  </Typography>
                )}
              </Stack>
            </CardContent>
          </Card>
        </Grid>

        <Grid size={{ xs: 12, lg: 5 }}>
          <Box sx={{ position: { lg: 'sticky' }, top: { lg: 88 } }}>
            <PreviewCard draft={draft} />
          </Box>
        </Grid>
      </Grid>

      <ConfirmDialog
        open={confirmVersion}
        title="Save as a new version?"
        confirmLabel={`Create v${(structure?.version ?? 0) + 1}`}
        content={
          <>
            This structure is used by existing compensations. Saving creates version {(structure?.version ?? 0) + 1} and
            keeps v{structure?.version} unchanged for history; the old version becomes inactive.
          </>
        }
        onClose={() => setConfirmVersion(false)}
        onConfirm={save}
      />
    </>
  )
}

function RuleRow({ rule, index, count, options, earlier, byId, onChange, onMove, onRemove }: {
  rule: RuleDraft
  index: number
  count: number
  options: SalaryComponent[]
  earlier: SalaryComponent[]
  byId: Map<number, SalaryComponent>
  onChange: (patch: Partial<RuleDraft>) => void
  onMove: (by: number) => void
  onRemove: () => void
}) {
  const position = index + 1
  const isPercent = rule.calc_type === 'percent_of_ctc' || rule.calc_type === 'percent_of_component'
  const baseMisplaced = rule.calc_type === 'percent_of_component' && rule.base_component_id !== '' && !earlier.some((c) => c.id === rule.base_component_id)
  const valueInvalid = rule.calc_type !== 'balancing' && (rule.value === '' || Number(rule.value) < 0 || (isPercent && Number(rule.value) > 100))
  const misplacedBase = baseMisplaced ? byId.get(rule.base_component_id as number) : undefined

  return (
    <Box sx={{ p: 2, borderRadius: 1.5, border: 1, borderColor: 'divider', borderStyle: 'dashed' }} data-testid={`rule-${position}`}>
      <Stack direction="row" spacing={1} sx={{ alignItems: 'center', mb: 2 }}>
        <Label>{position}</Label>
        <TextField
          select size="small" label="Component" fullWidth value={rule.salary_component_id}
          onChange={(e) => onChange({ salary_component_id: Number(e.target.value) })}
          error={rule.salary_component_id === ''}
          slotProps={{ htmlInput: { 'aria-label': `Component ${position}` } }}
        >
          {options.map((c) => <MenuItem key={c.id} value={c.id}>{c.code} · {c.name}</MenuItem>)}
        </TextField>
        <Tooltip title="Move up">
          <span><IconButton aria-label={`Move component ${position} up`} disabled={index === 0} onClick={() => onMove(-1)}><ArrowUpwardOutlined /></IconButton></span>
        </Tooltip>
        <Tooltip title="Move down">
          <span><IconButton aria-label={`Move component ${position} down`} disabled={index === count - 1} onClick={() => onMove(1)}><ArrowDownwardOutlined /></IconButton></span>
        </Tooltip>
        <Tooltip title="Remove">
          <IconButton aria-label={`Remove component ${position}`} color="error" onClick={onRemove}><DeleteOutlined /></IconButton>
        </Tooltip>
      </Stack>
      <Grid container spacing={2}>
        <Grid size={{ xs: 12, sm: rule.calc_type === 'percent_of_component' ? 4 : 7 }}>
          <TextField
            select size="small" label="Calculation" fullWidth value={rule.calc_type}
            onChange={(e) => onChange({ calc_type: e.target.value as CalcType })}
            slotProps={{ htmlInput: { 'aria-label': `Calculation ${position}` } }}
          >
            {CALC_TYPES.map((t) => <MenuItem key={t.value} value={t.value}>{t.label}</MenuItem>)}
          </TextField>
        </Grid>
        {rule.calc_type !== 'balancing' && (
          <Grid size={{ xs: 12, sm: rule.calc_type === 'percent_of_component' ? 3 : 5 }}>
            <TextField
              size="small" label="Value" type="number" fullWidth value={rule.value}
              onChange={(e) => onChange({ value: e.target.value })}
              error={valueInvalid}
              helperText={valueInvalid ? (isPercent ? '0–100' : 'Required') : undefined}
              slotProps={{
                htmlInput: { min: 0, step: 'any', 'aria-label': `Value ${position}` },
                input: isPercent
                  ? { endAdornment: <InputAdornment position="end">%</InputAdornment> }
                  : { startAdornment: <InputAdornment position="start">₹</InputAdornment>, endAdornment: <InputAdornment position="end">/mo</InputAdornment> },
              }}
            />
          </Grid>
        )}
        {rule.calc_type === 'percent_of_component' && (
          <Grid size={{ xs: 12, sm: 5 }}>
            <TextField
              select size="small" label="Of component" fullWidth value={rule.base_component_id}
              onChange={(e) => onChange({ base_component_id: Number(e.target.value) })}
              error={rule.base_component_id === '' || baseMisplaced}
              helperText={
                baseMisplaced ? 'Must be placed above this component'
                  : earlier.length === 0 ? 'Place the base component above this one' : undefined
              }
              slotProps={{ htmlInput: { 'aria-label': `Base component ${position}` } }}
            >
              {earlier.map((c) => <MenuItem key={c.id} value={c.id}>{c.code} · {c.name}</MenuItem>)}
              {misplacedBase && <MenuItem value={misplacedBase.id} disabled>{misplacedBase.code} (not above)</MenuItem>}
            </TextField>
          </Grid>
        )}
        {rule.calc_type === 'balancing' && (
          <Grid size={{ xs: 12, sm: 5 }} sx={{ display: 'flex', alignItems: 'center' }}>
            <Typography variant="body2" sx={{ color: 'text.secondary' }}>Takes whatever is left of the CTC.</Typography>
          </Grid>
        )}
      </Grid>
    </Box>
  )
}

interface PreviewResult {
  key: string
  statement: Statement | null
  errors: string[]
}

function PreviewCard({ draft }: { draft: Draft }) {
  const [ctc, setCtc] = useState('1200000')
  const [workState, setWorkState] = useState('KA')
  const { states } = useIndianStates()
  const [regime, setRegime] = useState<TaxRegime>('new')
  const [result, setResult] = useState<PreviewResult>({ key: '', statement: null, errors: [] })

  const incomplete = draft.rules.length === 0 || draft.rules.some((r) => r.salary_component_id === '')
  const ctcValid = Number(ctc) > 0
  const body = {
    annual_ctc: ctc,
    work_state: workState,
    tax_regime: regime,
    salary_structure: {
      name: draft.name || 'Preview',
      country_code: draft.country_code,
      ctc_includes_employer_contributions: draft.ctc_includes_employer_contributions,
      components: rulesPayload(draft.rules),
    },
  }
  const key = incomplete || !ctcValid ? '' : JSON.stringify(body)

  useEffect(() => {
    if (!key) return
    let cancelled = false
    const timer = setTimeout(() => {
      api.post<Statement>('/salary_structures/preview', JSON.parse(key)).then(
        (statement) => !cancelled && setResult({ key, statement, errors: [] }),
        (err: unknown) => !cancelled && setResult({ key, statement: null, errors: errorMessages(err) }),
      )
    }, PREVIEW_DEBOUNCE_MS)
    return () => {
      cancelled = true
      clearTimeout(timer)
    }
  }, [key])

  const loading = !!key && result.key !== key
  // While a new preview loads, the previous one stays visible (faded).
  const shown = result.key ? result : null

  return (
    <Card>
      <CardHeader title="Live preview" subheader="Breakdown for a sample employee using the active statutory rules." />
      <CardContent>
        <Grid container spacing={2} sx={{ mb: 2 }}>
          <Grid size={{ xs: 12, sm: 5 }}>
            <TextField
              size="small" label="Sample annual CTC" type="number" fullWidth value={ctc}
              onChange={(e) => setCtc(e.target.value)} error={!ctcValid}
              slotProps={{ input: { startAdornment: <InputAdornment position="start">₹</InputAdornment> } }}
            />
          </Grid>
          <Grid size={{ xs: 6, sm: 4 }}>
            <TextField select size="small" label="Work state" fullWidth value={workState} onChange={(e) => setWorkState(e.target.value)}>
              {states.map(({ code, name }) => <MenuItem key={code} value={code}>{name}</MenuItem>)}
            </TextField>
          </Grid>
          <Grid size={{ xs: 6, sm: 3 }}>
            <TextField select size="small" label="Regime" fullWidth value={regime} onChange={(e) => setRegime(e.target.value as TaxRegime)}>
              <MenuItem value="new">New</MenuItem>
              <MenuItem value="old">Old</MenuItem>
            </TextField>
          </Grid>
        </Grid>

        {incomplete ? (
          <Typography variant="body2" sx={{ color: 'text.secondary', py: 4, textAlign: 'center' }}>
            Choose a component for every row to see the preview.
          </Typography>
        ) : !ctcValid ? (
          <Typography variant="body2" sx={{ color: 'text.secondary', py: 4, textAlign: 'center' }}>Enter a sample CTC.</Typography>
        ) : (
          <Box sx={{ position: 'relative', minHeight: 120 }}>
            {loading && (
              <Box sx={{ position: 'absolute', top: 8, right: 8, zIndex: 1 }}><CircularProgress size={20} /></Box>
            )}
            {shown?.errors.length ? (
              <Alert severity="error" sx={{ opacity: loading ? 0.5 : 1 }}>
                <Typography variant="subtitle2">The structure can’t be calculated yet</Typography>
                <Box component="ul" sx={{ m: 0, pl: 2 }}>{shown.errors.map((m) => <li key={m}>{m}</li>)}</Box>
              </Alert>
            ) : shown?.statement ? (
              <Box sx={{ opacity: loading ? 0.5 : 1, transition: 'opacity 150ms' }}>
                <StatementView statement={shown.statement} dense />
              </Box>
            ) : null}
          </Box>
        )}
      </CardContent>
    </Card>
  )
}
