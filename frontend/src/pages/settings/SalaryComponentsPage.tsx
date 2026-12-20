import AddOutlined from '@mui/icons-material/AddOutlined'
import CheckOutlined from '@mui/icons-material/CheckOutlined'
import DeleteOutlined from '@mui/icons-material/DeleteOutlined'
import EditOutlined from '@mui/icons-material/EditOutlined'
import Alert from '@mui/material/Alert'
import Box from '@mui/material/Box'
import Button from '@mui/material/Button'
import Card from '@mui/material/Card'
import Dialog from '@mui/material/Dialog'
import DialogActions from '@mui/material/DialogActions'
import DialogContent from '@mui/material/DialogContent'
import DialogTitle from '@mui/material/DialogTitle'
import FormControlLabel from '@mui/material/FormControlLabel'
import Grid from '@mui/material/Grid'
import IconButton from '@mui/material/IconButton'
import MenuItem from '@mui/material/MenuItem'
import Stack from '@mui/material/Stack'
import Switch from '@mui/material/Switch'
import Table from '@mui/material/Table'
import TableBody from '@mui/material/TableBody'
import TableCell from '@mui/material/TableCell'
import TableContainer from '@mui/material/TableContainer'
import TableHead from '@mui/material/TableHead'
import TableRow from '@mui/material/TableRow'
import TextField from '@mui/material/TextField'
import Tooltip from '@mui/material/Tooltip'
import Typography from '@mui/material/Typography'
import { Fragment, useState } from 'react'
import { api } from '../../api/client'
import { ConfirmDialog } from '../../components/ConfirmDialog'
import { ErrorBanner } from '../../components/ErrorBanner'
import { Label } from '../../components/Label'
import { PageHeader } from '../../components/PageHeader'
import { useApi } from '../../hooks/useApi'
import type { LineKind, SalaryComponent } from '../../types'
import { KIND_LABELS } from '../../utils/format'
import { errorDetails, errorMessages } from './apiErrors'

const KINDS: LineKind[] = ['earning', 'deduction', 'employer_contribution']
const KIND_SINGULAR: Record<LineKind, string> = {
  earning: 'Earning', deduction: 'Deduction', employer_contribution: 'Employer contribution',
}
const FLAGS = [
  { key: 'taxable', label: 'Taxable', help: 'Counts towards taxable salary' },
  { key: 'prorate_on_lop', label: 'Prorate on LOP', help: 'Reduced for loss-of-pay days' },
  { key: 'pf_wage', label: 'PF wage', help: 'Part of the wage PF is computed on' },
  { key: 'esi_wage', label: 'ESI wage', help: 'Part of the gross ESI eligibility is tested on' },
] as const
type FlagKey = (typeof FLAGS)[number]['key']

const CODE_PATTERN = /^[A-Z][A-Z0-9_]{1,19}$/

/** Why a component can't be deleted, or null when it can. */
function deleteBlockedReason(c: SalaryComponent): string | null {
  if (c.statutory_code) return 'Statutory components can’t be deleted'
  if (c.in_use) return 'Used by a salary structure; deactivate it instead'
  return null
}

export function SalaryComponentsPage() {
  const { data, error, reload } = useApi(() => api.get<{ data: SalaryComponent[] }>('/salary_components'), [])
  const [editing, setEditing] = useState<SalaryComponent | 'new' | null>(null)
  const [deleting, setDeleting] = useState<SalaryComponent | null>(null)
  const [actionError, setActionError] = useState<string | null>(null)

  async function destroy(c: SalaryComponent) {
    setDeleting(null)
    setActionError(null)
    try {
      await api.delete(`/salary_components/${c.id}`)
      reload()
    } catch (err) {
      setActionError(`Couldn’t delete ${c.code}: ${errorMessages(err).join('; ')}`)
    }
  }

  const components = data?.data ?? []

  return (
    <>
      <PageHeader
        title="Salary components"
        subtitle="The building blocks of salary structures and payslips. Statutory components (PF, ESI, PT, TDS) are computed from the statutory rules."
        action={
          <Button variant="contained" color="inherit" startIcon={<AddOutlined />} onClick={() => setEditing('new')}>
            New component
          </Button>
        }
      />
      <ErrorBanner error={error ?? actionError} />
      <Card>
        <TableContainer>
          <Table sx={{ minWidth: 960 }}>
            <TableHead>
              <TableRow>
                <TableCell>Code</TableCell>
                <TableCell>Name</TableCell>
                <TableCell>Kind</TableCell>
                {FLAGS.map((f) => <TableCell key={f.key} align="center">{f.label}</TableCell>)}
                <TableCell align="right">Order</TableCell>
                <TableCell>Status</TableCell>
                <TableCell />
              </TableRow>
            </TableHead>
            <TableBody>
              {KINDS.map((kind) => {
                const rows = components.filter((c) => c.kind === kind)
                if (!rows.length) return null
                return (
                  <Fragment key={kind}>
                    <TableRow>
                      <TableCell colSpan={4 + FLAGS.length + 3} sx={{ bgcolor: 'background.neutral', typography: 'overline', color: 'text.secondary', py: 1 }}>
                        {KIND_LABELS[kind]}
                      </TableCell>
                    </TableRow>
                    {rows.map((c) => {
                      const blocked = deleteBlockedReason(c)
                      return (
                        <TableRow key={c.id} hover>
                          <TableCell><Typography variant="subtitle2" component="code">{c.code}</Typography></TableCell>
                          <TableCell>
                            <Stack direction="row" spacing={1} sx={{ alignItems: 'center' }}>
                              <span>{c.name}</span>
                              {c.statutory_code && <Label color="info">Statutory</Label>}
                            </Stack>
                          </TableCell>
                          <TableCell>{KIND_SINGULAR[c.kind]}</TableCell>
                          {FLAGS.map((f) => (
                            <TableCell key={f.key} align="center">
                              {c[f.key]
                                ? <CheckOutlined fontSize="small" sx={{ color: 'success.main' }} aria-label={`${f.label}: yes`} />
                                : <Typography variant="body2" component="span" sx={{ color: 'text.disabled' }}>—</Typography>}
                            </TableCell>
                          ))}
                          <TableCell align="right">{c.display_order}</TableCell>
                          <TableCell>
                            <Stack direction="row" spacing={0.5}>
                              <Label color={c.active ? 'success' : 'default'}>{c.active ? 'Active' : 'Inactive'}</Label>
                              {c.in_use && <Label color="primary">In use</Label>}
                            </Stack>
                          </TableCell>
                          <TableCell align="right" sx={{ whiteSpace: 'nowrap' }}>
                            <Tooltip title="Edit">
                              <IconButton aria-label={`Edit ${c.code}`} onClick={() => setEditing(c)}><EditOutlined /></IconButton>
                            </Tooltip>
                            <Tooltip title={blocked ?? 'Delete'}>
                              <span>
                                <IconButton aria-label={`Delete ${c.code}`} color="error" disabled={!!blocked} onClick={() => setDeleting(c)}>
                                  <DeleteOutlined />
                                </IconButton>
                              </span>
                            </Tooltip>
                          </TableCell>
                        </TableRow>
                      )
                    })}
                  </Fragment>
                )
              })}
              {data && !components.length && (
                <TableRow>
                  <TableCell colSpan={4 + FLAGS.length + 3} align="center" sx={{ py: 6, color: 'text.secondary' }}>
                    No salary components yet.
                  </TableCell>
                </TableRow>
              )}
            </TableBody>
          </Table>
        </TableContainer>
      </Card>

      {editing && (
        <ComponentDialog
          component={editing === 'new' ? null : editing}
          nextOrder={Math.max(0, ...components.map((c) => c.display_order)) + 10}
          onClose={() => setEditing(null)}
          onSaved={() => { setEditing(null); reload() }}
        />
      )}
      <ConfirmDialog
        open={!!deleting}
        title={`Delete ${deleting?.code ?? ''}?`}
        content={<>“{deleting?.name}” will be removed. This can’t be undone.</>}
        onClose={() => setDeleting(null)}
        onConfirm={() => deleting && destroy(deleting)}
      />
    </>
  )
}

interface FormState {
  code: string
  name: string
  kind: LineKind
  taxable: boolean
  prorate_on_lop: boolean
  pf_wage: boolean
  esi_wage: boolean
  display_order: string
  active: boolean
}

function ComponentDialog({ component, nextOrder, onClose, onSaved }: {
  component: SalaryComponent | null
  nextOrder: number
  onClose: () => void
  onSaved: () => void
}) {
  const [form, setForm] = useState<FormState>(() => component
    ? {
        code: component.code, name: component.name, kind: component.kind, taxable: component.taxable,
        prorate_on_lop: component.prorate_on_lop, pf_wage: component.pf_wage, esi_wage: component.esi_wage,
        display_order: String(component.display_order), active: component.active,
      }
    : { code: '', name: '', kind: 'earning', taxable: true, prorate_on_lop: true, pf_wage: false, esi_wage: true, display_order: String(nextOrder), active: true })
  const [fieldErrors, setFieldErrors] = useState<Record<string, string[]>>({})
  const [error, setError] = useState<string | null>(null)
  const [saving, setSaving] = useState(false)
  const [touched, setTouched] = useState(false)

  const statutory = !!component?.statutory_code
  const codeInvalid = touched && !CODE_PATTERN.test(form.code)
  const set = <K extends keyof FormState>(key: K, value: FormState[K]) => setForm((f) => ({ ...f, [key]: value }))
  const fieldError = (key: string) => fieldErrors[key]?.join(', ')

  async function save() {
    setTouched(true)
    if (!CODE_PATTERN.test(form.code) || !form.name.trim()) return
    setSaving(true)
    setError(null)
    setFieldErrors({})
    const body = { salary_component: { ...form, name: form.name.trim(), display_order: Number(form.display_order) || 0 } }
    try {
      if (component) await api.patch(`/salary_components/${component.id}`, body)
      else await api.post('/salary_components', body)
      onSaved()
    } catch (err) {
      const details = errorDetails(err)
      setFieldErrors(details)
      const general = Object.entries(details).filter(([k]) => !(k in form)).flatMap(([k, v]) => (k === 'base' ? v : v.map((m) => `${k} ${m}`)))
      setError(Object.keys(details).length ? (general.length ? general.join('; ') : null) : errorMessages(err).join('; '))
    } finally {
      setSaving(false)
    }
  }

  return (
    <Dialog open onClose={onClose} fullWidth maxWidth="sm">
      <DialogTitle>{component ? `Edit ${component.code}` : 'New salary component'}</DialogTitle>
      <DialogContent>
        <ErrorBanner error={error} />
        {statutory && (
          <Alert severity="info" sx={{ mb: 2 }}>
            This is a statutory component; its amount comes from the statutory rules. You can rename it or change its order.
          </Alert>
        )}
        <Grid container spacing={2} sx={{ pt: 1 }}>
          <Grid size={{ xs: 12, sm: 5 }}>
            <TextField
              label="Code" fullWidth required value={form.code}
              onChange={(e) => set('code', e.target.value.toUpperCase().replace(/\s/g, '_'))}
              onBlur={() => setTouched(true)}
              error={codeInvalid || !!fieldError('code')}
              helperText={fieldError('code') ?? (codeInvalid ? 'Capital letters, digits and _; starts with a letter (2–20)' : 'e.g. BASIC, HRA')}
              slotProps={{ htmlInput: { maxLength: 20, style: { fontFamily: 'monospace' } } }}
            />
          </Grid>
          <Grid size={{ xs: 12, sm: 7 }}>
            <TextField
              label="Name" fullWidth required value={form.name} onChange={(e) => set('name', e.target.value)}
              error={(touched && !form.name.trim()) || !!fieldError('name')} helperText={fieldError('name')}
            />
          </Grid>
          <Grid size={{ xs: 12, sm: 7 }}>
            <TextField
              select label="Kind" fullWidth value={form.kind} disabled={statutory}
              onChange={(e) => set('kind', e.target.value as LineKind)}
              error={!!fieldError('kind')} helperText={fieldError('kind') ?? 'Only earnings can be placed in a salary structure'}
            >
              {KINDS.map((k) => <MenuItem key={k} value={k}>{KIND_SINGULAR[k]}</MenuItem>)}
            </TextField>
          </Grid>
          <Grid size={{ xs: 12, sm: 5 }}>
            <TextField
              label="Display order" type="number" fullWidth value={form.display_order}
              onChange={(e) => set('display_order', e.target.value)}
              error={!!fieldError('display_order')} helperText={fieldError('display_order')}
            />
          </Grid>
          {FLAGS.map((f) => (
            <Grid key={f.key} size={{ xs: 12, sm: 6 }}>
              <FormControlLabel
                control={<Switch checked={form[f.key as FlagKey]} onChange={(e) => set(f.key as FlagKey, e.target.checked)} />}
                label={
                  <Box>
                    <Typography variant="body2">{f.label}</Typography>
                    <Typography variant="caption" sx={{ color: 'text.secondary' }}>{f.help}</Typography>
                  </Box>
                }
              />
            </Grid>
          ))}
          <Grid size={12}>
            <FormControlLabel control={<Switch checked={form.active} onChange={(e) => set('active', e.target.checked)} />} label="Active" />
          </Grid>
        </Grid>
      </DialogContent>
      <DialogActions sx={{ p: 2.5 }}>
        <Button variant="outlined" color="inherit" onClick={onClose}>Cancel</Button>
        <Button variant="contained" color="inherit" loading={saving} onClick={save}>{component ? 'Save' : 'Create'}</Button>
      </DialogActions>
    </Dialog>
  )
}
