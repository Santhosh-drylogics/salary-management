import EditOutlined from '@mui/icons-material/EditOutlined'
import Box from '@mui/material/Box'
import Button from '@mui/material/Button'
import Card from '@mui/material/Card'
import CardContent from '@mui/material/CardContent'
import CardHeader from '@mui/material/CardHeader'
import Checkbox from '@mui/material/Checkbox'
import Dialog from '@mui/material/Dialog'
import DialogActions from '@mui/material/DialogActions'
import DialogContent from '@mui/material/DialogContent'
import DialogTitle from '@mui/material/DialogTitle'
import FormControlLabel from '@mui/material/FormControlLabel'
import Grid from '@mui/material/Grid'
import MenuItem from '@mui/material/MenuItem'
import Stack from '@mui/material/Stack'
import TextField from '@mui/material/TextField'
import Tooltip from '@mui/material/Tooltip'
import { useState, type FormEvent, type ReactNode } from 'react'
import { api } from '../../api/client'
import { Can } from '../../components/Can'
import { ErrorBanner } from '../../components/ErrorBanner'
import { Label } from '../../components/Label'
import { useIndianStates } from '../../hooks/useIndianStates'
import type { Employee, EmployeeStatutory, TaxRegime } from '../../types'
import { formatDate } from '../../utils/format'
import { Fact } from './Fact'
import { fieldProps, parseFormError, type FieldErrors } from './formErrors'

const MASK_HINT = 'Shown masked. Seeing the full value needs the employees.pii.read permission.'

function Masked({ children, masked }: { children: ReactNode; masked: boolean }) {
  return (
    <Stack direction="row" spacing={1} sx={{ alignItems: 'center' }}>
      <span>{children}</span>
      {masked && (
        <Tooltip title={MASK_HINT}>
          <span><Label>Masked</Label></span>
        </Tooltip>
      )}
    </Stack>
  )
}

export function StatutoryTab({ employee, onSaved }: { employee: Employee; onSaved: () => void }) {
  const [editing, setEditing] = useState(false)
  const { nameOf } = useIndianStates()
  const s = employee.statutory
  if (!s) return null
  const stateName = s.work_state ? (s.work_state_name ?? nameOf(s.work_state)) : '—'

  return (
    <Card>
      <CardHeader
        title="Statutory details"
        subheader="Used for PF, ESI, Professional Tax and income-tax (TDS) calculations."
        action={
          <Can permission="employees.update">
            <Button variant="outlined" color="inherit" startIcon={<EditOutlined />} onClick={() => setEditing(true)}>Edit</Button>
          </Can>
        }
      />
      <CardContent>
        <Grid container spacing={3}>
          <Grid size={{ xs: 12, sm: 6, md: 4 }}><Fact label="Date of joining">{formatDate(s.date_of_joining)}</Fact></Grid>
          <Grid size={{ xs: 12, sm: 6, md: 4 }}><Fact label="Date of leaving">{formatDate(s.date_of_leaving)}</Fact></Grid>
          <Grid size={{ xs: 12, sm: 6, md: 4 }}><Fact label="Work state">{stateName}</Fact></Grid>
          <Grid size={{ xs: 12, sm: 6, md: 4 }}><Fact label="PAN"><Masked masked={s.pii_masked}>{s.pan ?? '—'}</Masked></Fact></Grid>
          <Grid size={{ xs: 12, sm: 6, md: 4 }}><Fact label="UAN (PF)">{s.uan ?? '—'}</Fact></Grid>
          <Grid size={{ xs: 12, sm: 6, md: 4 }}><Fact label="ESI number">{s.esi_number ?? '—'}</Fact></Grid>
          <Grid size={{ xs: 12, sm: 6, md: 4 }}><Fact label="Bank account"><Masked masked={s.pii_masked}>{s.bank_account_number ?? '—'}</Masked></Fact></Grid>
          <Grid size={{ xs: 12, sm: 6, md: 4 }}><Fact label="IFSC">{s.ifsc ?? '—'}</Fact></Grid>
          <Grid size={{ xs: 12, sm: 6, md: 4 }}>
            <Fact label="Provident Fund">
              {s.pf_opted_out ? <Label color="warning">Opted out</Label> : <Label color="success">Enrolled</Label>}
            </Fact>
          </Grid>
          <Grid size={{ xs: 12, sm: 6, md: 4 }}><Fact label="Tax regime"><Label color="info">{`${s.tax_regime} regime`}</Label></Fact></Grid>
        </Grid>
      </CardContent>
      {editing && (
        <StatutoryDialog employee={employee} statutory={s} onClose={() => setEditing(false)} onSaved={() => { setEditing(false); onSaved() }} />
      )}
    </Card>
  )
}

type Form = {
  date_of_joining: string
  date_of_leaving: string
  pan: string
  uan: string
  esi_number: string
  work_state: string
  bank_account_number: string
  ifsc: string
  pf_opted_out: boolean
  tax_regime: TaxRegime
}

function StatutoryDialog({ employee, statutory: s, onClose, onSaved }: {
  employee: Employee
  statutory: EmployeeStatutory
  onClose: () => void
  onSaved: () => void
}) {
  const { states } = useIndianStates()
  // Masked values are never pre-filled (and so never sent back).
  const initial: Form = {
    date_of_joining: s.date_of_joining ?? '',
    date_of_leaving: s.date_of_leaving ?? '',
    pan: s.pii_masked ? '' : (s.pan ?? ''),
    uan: s.uan ?? '',
    esi_number: s.esi_number ?? '',
    work_state: s.work_state ?? '',
    bank_account_number: s.pii_masked ? '' : (s.bank_account_number ?? ''),
    ifsc: s.ifsc ?? '',
    pf_opted_out: s.pf_opted_out,
    tax_regime: s.tax_regime,
  }
  const [form, setForm] = useState<Form>(initial)
  const [error, setError] = useState<string | null>(null)
  const [fields, setFields] = useState<FieldErrors>({})
  const [saving, setSaving] = useState(false)
  const set = <K extends keyof Form>(key: K, value: Form[K]) => setForm((f) => ({ ...f, [key]: value }))

  async function submit(e: FormEvent) {
    e.preventDefault()
    const body: Record<string, string | boolean | null> = {}
    for (const key of Object.keys(form) as (keyof Form)[]) {
      if (form[key] === initial[key]) continue
      // Blank masked fields mean "keep the current value".
      if (s.pii_masked && (key === 'pan' || key === 'bank_account_number')) {
        if (form[key] === '') continue
      }
      const v = form[key]
      body[key] = typeof v === 'string' && v.trim() === '' ? null : v
    }
    if (Object.keys(body).length === 0) return onClose()
    setSaving(true)
    try {
      await api.patch(`/employees/${employee.id}`, { employee: body })
      onSaved()
    } catch (err) {
      const parsed = parseFormError(err)
      setError(parsed.message)
      setFields(parsed.fields)
    } finally {
      setSaving(false)
    }
  }

  const maskedHint = s.pii_masked ? 'Masked — leave blank to keep the current value' : undefined

  return (
    <Dialog open onClose={onClose} fullWidth maxWidth="sm" slotProps={{ paper: { component: 'form', onSubmit: submit } as object }}>
      <DialogTitle>Edit statutory details</DialogTitle>
      <DialogContent>
        <ErrorBanner error={error} />
        <Box sx={{ display: 'grid', gap: 2.5, pt: 1, gridTemplateColumns: { xs: '1fr', sm: '1fr 1fr' } }}>
          <TextField label="Date of joining" type="date" value={form.date_of_joining} onChange={(e) => set('date_of_joining', e.target.value)}
            slotProps={{ inputLabel: { shrink: true } }} {...fieldProps(fields, 'date_of_joining')} />
          <TextField label="Date of leaving" type="date" value={form.date_of_leaving} onChange={(e) => set('date_of_leaving', e.target.value)}
            slotProps={{ inputLabel: { shrink: true } }} {...fieldProps(fields, 'date_of_leaving')} />
          <TextField label="PAN" value={form.pan} onChange={(e) => set('pan', e.target.value.toUpperCase())}
            placeholder={s.pii_masked ? (s.pan ?? '') : 'ABCDE1234F'} slotProps={{ htmlInput: { maxLength: 10 }, inputLabel: { shrink: true } }}
            {...fieldProps(fields, 'pan', maskedHint)} />
          <TextField label="UAN (PF)" value={form.uan} onChange={(e) => set('uan', e.target.value)}
            slotProps={{ htmlInput: { maxLength: 12 } }} {...fieldProps(fields, 'uan')} />
          <TextField label="ESI number" value={form.esi_number} onChange={(e) => set('esi_number', e.target.value)} {...fieldProps(fields, 'esi_number')} />
          <TextField select label="Work state" value={form.work_state} onChange={(e) => set('work_state', e.target.value)}
            {...fieldProps(fields, 'work_state', 'Decides Professional Tax')}>
            <MenuItem value=""><em>Not set</em></MenuItem>
            {states.map(({ code, name }) => <MenuItem key={code} value={code}>{name}</MenuItem>)}
          </TextField>
          <TextField label="Bank account number" value={form.bank_account_number} onChange={(e) => set('bank_account_number', e.target.value)}
            placeholder={s.pii_masked ? (s.bank_account_number ?? '') : undefined} slotProps={{ inputLabel: { shrink: true } }}
            {...fieldProps(fields, 'bank_account_number', maskedHint)} />
          <TextField label="IFSC" value={form.ifsc} onChange={(e) => set('ifsc', e.target.value.toUpperCase())}
            slotProps={{ htmlInput: { maxLength: 11 } }} {...fieldProps(fields, 'ifsc')} />
          <TextField select label="Tax regime" value={form.tax_regime} onChange={(e) => set('tax_regime', e.target.value as TaxRegime)}
            {...fieldProps(fields, 'tax_regime')}>
            <MenuItem value="new">New regime</MenuItem>
            <MenuItem value="old">Old regime</MenuItem>
          </TextField>
          <FormControlLabel
            control={<Checkbox checked={form.pf_opted_out} onChange={(e) => set('pf_opted_out', e.target.checked)} />}
            label="Opted out of PF"
          />
        </Box>
      </DialogContent>
      <DialogActions sx={{ p: 3, pt: 0 }}>
        <Button variant="outlined" color="inherit" onClick={onClose}>Cancel</Button>
        <Button type="submit" variant="contained" color="inherit" loading={saving}>Save</Button>
      </DialogActions>
    </Dialog>
  )
}
