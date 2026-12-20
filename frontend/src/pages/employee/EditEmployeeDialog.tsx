import Button from '@mui/material/Button'
import Dialog from '@mui/material/Dialog'
import DialogActions from '@mui/material/DialogActions'
import DialogContent from '@mui/material/DialogContent'
import DialogTitle from '@mui/material/DialogTitle'
import FormControlLabel from '@mui/material/FormControlLabel'
import Stack from '@mui/material/Stack'
import Switch from '@mui/material/Switch'
import TextField from '@mui/material/TextField'
import { useState, type FormEvent } from 'react'
import { api } from '../../api/client'
import { ErrorBanner } from '../../components/ErrorBanner'
import type { Employee } from '../../types'
import { fieldProps, parseFormError, type FieldErrors } from './formErrors'

/** Edits the basic profile fields. Mounted only while open, so state starts from the employee. */
export function EditEmployeeDialog({ employee, onClose, onSaved }: { employee: Employee; onClose: () => void; onSaved: () => void }) {
  const [form, setForm] = useState({
    first_name: employee.first_name, last_name: employee.last_name, email: employee.email, active: employee.active,
  })
  const [error, setError] = useState<string | null>(null)
  const [fields, setFields] = useState<FieldErrors>({})
  const [saving, setSaving] = useState(false)

  async function submit(e: FormEvent) {
    e.preventDefault()
    setSaving(true)
    try {
      await api.patch(`/employees/${employee.id}`, { employee: form })
      onSaved()
    } catch (err) {
      const parsed = parseFormError(err)
      setError(parsed.message)
      setFields(parsed.fields)
    } finally {
      setSaving(false)
    }
  }

  return (
    <Dialog open onClose={onClose} fullWidth maxWidth="xs" slotProps={{ paper: { component: 'form', onSubmit: submit } as object }}>
      <DialogTitle>Edit employee</DialogTitle>
      <DialogContent>
        <ErrorBanner error={error} />
        <Stack spacing={2.5} sx={{ pt: 1 }}>
          <TextField label="First name" value={form.first_name} onChange={(e) => setForm({ ...form, first_name: e.target.value })} required {...fieldProps(fields, 'first_name')} />
          <TextField label="Last name" value={form.last_name} onChange={(e) => setForm({ ...form, last_name: e.target.value })} required {...fieldProps(fields, 'last_name')} />
          <TextField label="Email" type="email" value={form.email} onChange={(e) => setForm({ ...form, email: e.target.value })} required {...fieldProps(fields, 'email')} />
          <FormControlLabel control={<Switch checked={form.active} onChange={(e) => setForm({ ...form, active: e.target.checked })} />} label="Active" />
        </Stack>
      </DialogContent>
      <DialogActions sx={{ p: 3, pt: 0 }}>
        <Button variant="outlined" color="inherit" onClick={onClose}>Cancel</Button>
        <Button type="submit" variant="contained" color="inherit" loading={saving}>Save</Button>
      </DialogActions>
    </Dialog>
  )
}
