import Alert from '@mui/material/Alert'
import Box from '@mui/material/Box'
import Button from '@mui/material/Button'
import Dialog from '@mui/material/Dialog'
import DialogActions from '@mui/material/DialogActions'
import DialogContent from '@mui/material/DialogContent'
import DialogTitle from '@mui/material/DialogTitle'
import LinearProgress from '@mui/material/LinearProgress'
import MenuItem from '@mui/material/MenuItem'
import Stack from '@mui/material/Stack'
import TextField from '@mui/material/TextField'
import Typography from '@mui/material/Typography'
import { useEffect, useState, type FormEvent } from 'react'
import { api, qs } from '../../api/client'
import { useAuth } from '../../auth/AuthContext'
import { ErrorBanner } from '../../components/ErrorBanner'
import { StatementView } from '../../components/StatementView'
import { useApi } from '../../hooks/useApi'
import type { Compensation, Employee, SalaryStructure, Statement } from '../../types'
import { errorMessage } from '../../utils/errors'
import { fieldProps, parseFormError, type FieldErrors } from './formErrors'

const PREVIEW_DELAY_MS = 400
const SHOWN_FIELDS = ['annual_ctc', 'effective_from', 'salary_structure_id', 'salary_structure']

interface Preview { key: string; statement: Statement | null; error: string | null }

/**
 * Propose a salary revision (or edit a pending one) with a live breakdown
 * preview. Mounted only while open, so the form starts from its props.
 */
export function CompensationDialog({ employee, compensation, onClose, onSaved }: {
  employee: Employee
  /** The pending compensation being edited; omit to propose a new one. */
  compensation?: Compensation
  onClose: () => void
  onSaved: () => void
}) {
  const { can } = useAuth()
  const base = compensation ?? employee.current_compensation ?? null
  const [form, setForm] = useState({
    annual_ctc: compensation ? String(Number(compensation.annual_ctc)) : '',
    effective_from: compensation?.effective_from ?? '',
    salary_structure_id: base?.salary_structure ? String(base.salary_structure.id) : '',
  })
  const [error, setError] = useState<string | null>(null)
  const [fields, setFields] = useState<FieldErrors>({})
  const [saving, setSaving] = useState(false)
  const [preview, setPreview] = useState<Preview>({ key: '', statement: null, error: null })

  const structures = useApi(() => api.get<{ data: SalaryStructure[] }>(`/salary_structures${qs({ active: true })}`), [])
  const options = (structures.data?.data ?? []).filter((s) => s.country_code === employee.country_code)
  // Fall back to the first structure for the employee's country.
  const structureId = form.salary_structure_id || (options[0] ? String(options[0].id) : '')

  // The preview endpoint needs salaries.create; editors without it just don't get a preview.
  const ctc = Number(form.annual_ctc)
  const canPreview = can('salaries.create') && ctc > 0 && !!structureId
  const previewKey = canPreview ? `${ctc}|${structureId}|${form.effective_from}` : ''

  useEffect(() => {
    if (!previewKey) return
    let cancelled = false
    const timer = setTimeout(() => {
      const path = `/employees/${employee.id}/breakdown/preview${qs({
        annual_ctc: ctc, salary_structure_id: structureId, effective_from: form.effective_from,
      })}`
      api.get<Statement>(path).then(
        (statement) => !cancelled && setPreview({ key: previewKey, statement, error: null }),
        (e: unknown) => !cancelled && setPreview({ key: previewKey, statement: null, error: errorMessage(e) }),
      )
    }, PREVIEW_DELAY_MS)
    return () => {
      cancelled = true
      clearTimeout(timer)
    }
  }, [previewKey, employee.id, ctc, structureId, form.effective_from])

  const previewLoading = !!previewKey && preview.key !== previewKey
  const current = preview.key === previewKey ? preview : null

  const structureFields = { salary_structure_id: [...(fields.salary_structure_id ?? []), ...(fields.salary_structure ?? [])] }

  async function submit(e: FormEvent) {
    e.preventDefault()
    setSaving(true)
    setError(null)
    setFields({})
    const body = { compensation: { annual_ctc: form.annual_ctc, effective_from: form.effective_from, salary_structure_id: structureId } }
    try {
      if (compensation) await api.patch(`/compensations/${compensation.id}`, body)
      else await api.post(`/employees/${employee.id}/compensations`, body)
      onSaved()
    } catch (err) {
      const parsed = parseFormError(err)
      setFields(parsed.fields)
      const other = Object.entries(parsed.fields).filter(([k]) => !SHOWN_FIELDS.includes(k))
      setError(Object.keys(parsed.fields).length && !other.length
        ? null
        : `${parsed.message}${other.length ? `: ${other.map(([k, v]) => `${k.replace(/_/g, ' ')} ${v.join(', ')}`).join('; ')}` : ''}`)
    } finally {
      setSaving(false)
    }
  }

  return (
    <Dialog open onClose={onClose} fullWidth maxWidth="md" slotProps={{ paper: { component: 'form', onSubmit: submit } as object }}>
      <DialogTitle>{compensation ? 'Edit pending revision' : 'Propose salary revision'}</DialogTitle>
      <DialogContent>
        <ErrorBanner error={error ?? structures.error} />
        <Typography variant="body2" sx={{ color: 'text.secondary', mb: 2.5 }}>
          The revision takes effect once someone other than the proposer approves it.
        </Typography>
        <Stack direction={{ xs: 'column', sm: 'row' }} spacing={2} sx={{ pt: 1 }}>
          <TextField
            label="Annual CTC (₹)" type="number" value={form.annual_ctc} required autoFocus sx={{ flex: 1 }}
            onChange={(e) => setForm({ ...form, annual_ctc: e.target.value })}
            slotProps={{ htmlInput: { min: 1, step: 1 } }}
            {...fieldProps(fields, 'annual_ctc')}
          />
          <TextField
            label="Effective from" type="date" value={form.effective_from} required sx={{ flex: 1 }}
            onChange={(e) => setForm({ ...form, effective_from: e.target.value })}
            slotProps={{ inputLabel: { shrink: true } }}
            {...fieldProps(fields, 'effective_from')}
          />
          <TextField
            select label="Salary structure" value={structureId} required sx={{ flex: 1.4 }}
            onChange={(e) => setForm({ ...form, salary_structure_id: e.target.value })}
            {...fieldProps(structureFields, 'salary_structure_id', options.length || structures.loading ? undefined : `No active structure for ${employee.country_code}`)}
          >
            {options.map((s) => <MenuItem key={s.id} value={String(s.id)}>{s.name} (v{s.version})</MenuItem>)}
          </TextField>
        </Stack>

        {can('salaries.create') && (
          <Box sx={(t) => ({ mt: 3, p: 2, borderRadius: 1.5, border: `1px dashed ${t.palette.divider}` })}>
            <Typography variant="subtitle2" sx={{ mb: 1.5 }}>Breakdown preview</Typography>
            {previewLoading && <LinearProgress sx={{ mb: 2 }} aria-label="Updating preview" />}
            {!previewKey && (
              <Typography variant="body2" sx={{ color: 'text.secondary' }}>Enter an annual CTC and pick a structure to see the breakdown.</Typography>
            )}
            {current?.error && <Alert severity="warning">{current.error}</Alert>}
            {current?.statement && <StatementView statement={current.statement} dense />}
          </Box>
        )}
      </DialogContent>
      <DialogActions sx={{ p: 3, pt: 0 }}>
        <Button variant="outlined" color="inherit" onClick={onClose}>Cancel</Button>
        <Button type="submit" variant="contained" color="inherit" loading={saving} disabled={!structureId}>
          {compensation ? 'Save' : 'Submit for approval'}
        </Button>
      </DialogActions>
    </Dialog>
  )
}
