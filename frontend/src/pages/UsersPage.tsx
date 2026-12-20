import CloseIcon from '@mui/icons-material/Close'
import EditOutlined from '@mui/icons-material/EditOutlined'
import Avatar from '@mui/material/Avatar'
import Button from '@mui/material/Button'
import Card from '@mui/material/Card'
import Checkbox from '@mui/material/Checkbox'
import Chip from '@mui/material/Chip'
import Dialog from '@mui/material/Dialog'
import DialogActions from '@mui/material/DialogActions'
import DialogContent from '@mui/material/DialogContent'
import DialogTitle from '@mui/material/DialogTitle'
import FormControlLabel from '@mui/material/FormControlLabel'
import Grid from '@mui/material/Grid'
import IconButton from '@mui/material/IconButton'
import MenuItem from '@mui/material/MenuItem'
import Stack from '@mui/material/Stack'
import Table from '@mui/material/Table'
import TableBody from '@mui/material/TableBody'
import TableCell from '@mui/material/TableCell'
import TableContainer from '@mui/material/TableContainer'
import TableHead from '@mui/material/TableHead'
import TableRow from '@mui/material/TableRow'
import TextField from '@mui/material/TextField'
import Tooltip from '@mui/material/Tooltip'
import Typography from '@mui/material/Typography'
import { useState } from 'react'
import { api } from '../api/client'
import { ErrorBanner } from '../components/ErrorBanner'
import { Label } from '../components/Label'
import { PageHeader } from '../components/PageHeader'
import { useApi } from '../hooks/useApi'
import type { Department, ManagedUser, RoleWithPermissions } from '../types'
import { errorMessage } from '../utils/errors'
import { initials } from '../utils/format'

type ScopeInput = { scope_type: 'department' | 'country'; department_id?: number; country_code?: string }

export function UsersPage() {
  const users = useApi(() => api.get<{ data: ManagedUser[] }>('/users'), [])
  const roles = useApi(() => api.get<{ data: RoleWithPermissions[] }>('/roles'), [])
  const departments = useApi(() => api.get<{ data: Department[] }>('/departments'), [])
  const [editing, setEditing] = useState<ManagedUser | null>(null)

  return (
    <>
      <PageHeader
        title="Users"
        subtitle={<>Roles grant <em>what</em> a user can do; access scopes limit <em>which</em> employees that applies to. Neither depends on an employee’s designation.</>}
      />
      <ErrorBanner error={users.error} />
      <Card>
        <TableContainer>
          <Table sx={{ minWidth: 800 }}>
            <TableHead>
              <TableRow>
                <TableCell>User</TableCell>
                <TableCell>Roles</TableCell>
                <TableCell>Access scope</TableCell>
                <TableCell>Status</TableCell>
                <TableCell />
              </TableRow>
            </TableHead>
            <TableBody>
              {users.data?.data.map((u) => (
                <TableRow key={u.id} hover>
                  <TableCell>
                    <Stack direction="row" spacing={2} sx={{ alignItems: 'center' }}>
                      <Avatar sx={{ width: 36, height: 36, fontSize: 14 }}>{initials(u.name)}</Avatar>
                      <div>
                        <Typography variant="subtitle2">{u.name}</Typography>
                        <Typography variant="body2" sx={{ color: 'text.disabled' }}>{u.email}</Typography>
                      </div>
                    </Stack>
                  </TableCell>
                  <TableCell>
                    <Stack direction="row" sx={{ flexWrap: 'wrap', gap: 0.5 }}>
                      {u.roles.length ? u.roles.map((r) => <Label key={r.key} color="primary">{r.name}</Label>) : <Label>none</Label>}
                    </Stack>
                  </TableCell>
                  <TableCell>
                    <Stack direction="row" sx={{ flexWrap: 'wrap', gap: 0.5 }}>
                      {u.access_scopes.length
                        ? u.access_scopes.map((s) => <Label key={s.id} color="info">{s.scope_type === 'department' ? s.department_name : s.country_code}</Label>)
                        : <Typography variant="body2" sx={{ color: 'text.disabled' }}>—</Typography>}
                    </Stack>
                  </TableCell>
                  <TableCell><Label color={u.active ? 'success' : 'default'}>{u.active ? 'Active' : 'Inactive'}</Label></TableCell>
                  <TableCell align="right">
                    <Tooltip title="Edit roles and scope">
                      <IconButton aria-label={`Edit access for ${u.name}`} onClick={() => setEditing(u)}><EditOutlined /></IconButton>
                    </Tooltip>
                  </TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
        </TableContainer>
      </Card>
      {editing && (
        <AccessDialog
          user={editing}
          roles={roles.data?.data ?? []}
          departments={departments.data?.data ?? []}
          onClose={() => setEditing(null)}
          onSaved={() => { setEditing(null); users.reload() }}
        />
      )}
    </>
  )
}

function AccessDialog({ user, roles, departments, onClose, onSaved }: {
  user: ManagedUser
  roles: RoleWithPermissions[]
  departments: Department[]
  onClose: () => void
  onSaved: () => void
}) {
  const [roleKeys, setRoleKeys] = useState(user.roles.map((r) => r.key))
  const [scopes, setScopes] = useState<ScopeInput[]>(
    user.access_scopes.map((s) =>
      s.scope_type === 'department' ? { scope_type: 'department', department_id: s.department_id! } : { scope_type: 'country', country_code: s.country_code! },
    ),
  )
  const [country, setCountry] = useState('')
  const [error, setError] = useState<string | null>(null)
  const [saving, setSaving] = useState(false)

  const scopeLabel = (s: ScopeInput) =>
    s.scope_type === 'department' ? departments.find((d) => d.id === s.department_id)?.name ?? `Department ${s.department_id}` : s.country_code

  async function save() {
    setSaving(true)
    setError(null)
    try {
      await api.put(`/users/${user.id}/roles`, { role_keys: roleKeys })
      await api.put(`/users/${user.id}/access_scopes`, { access_scopes: scopes })
      onSaved()
    } catch (err) {
      setError(errorMessage(err))
    } finally {
      setSaving(false)
    }
  }

  return (
    <Dialog open onClose={onClose} fullWidth maxWidth="sm">
      <DialogTitle>Access for {user.name}</DialogTitle>
      <DialogContent>
        <ErrorBanner error={error} />
        <Typography variant="subtitle2" sx={{ mb: 1 }}>Roles</Typography>
        <Grid container>
          {roles.map((r) => (
            <Grid key={r.key} size={{ xs: 12, sm: 6 }}>
              <FormControlLabel
                label={r.name}
                control={
                  <Checkbox
                    checked={roleKeys.includes(r.key)}
                    onChange={(e) => setRoleKeys(e.target.checked ? [...roleKeys, r.key] : roleKeys.filter((k) => k !== r.key))}
                  />
                }
              />
            </Grid>
          ))}
        </Grid>
        <Typography variant="subtitle2" sx={{ mt: 3, mb: 1 }}>Access scope</Typography>
        <Typography variant="body2" sx={{ color: 'text.secondary', mb: 2 }}>
          Without organization-wide access, the user sees only employees matching these departments and countries.
        </Typography>
        <Stack direction="row" sx={{ flexWrap: 'wrap', gap: 1, mb: 2 }}>
          {scopes.map((s, i) => (
            <Chip key={`${s.scope_type}-${s.department_id ?? s.country_code}`} label={scopeLabel(s)} onDelete={() => setScopes(scopes.filter((_, j) => j !== i))} deleteIcon={<CloseIcon aria-label="Remove scope" />} />
          ))}
          {scopes.length === 0 && <Typography variant="body2" sx={{ color: 'text.disabled' }}>No scope</Typography>}
        </Stack>
        <Stack direction={{ xs: 'column', sm: 'row' }} spacing={2}>
          <TextField
            select size="small" label="Add department" value="" sx={{ flex: 1 }}
            onChange={(e) => setScopes([...scopes, { scope_type: 'department', department_id: Number(e.target.value) }])}
          >
            {departments.map((d) => <MenuItem key={d.id} value={d.id}>{d.name}</MenuItem>)}
          </TextField>
          <TextField
            size="small" label="Add country (ISO)" value={country} sx={{ flex: 1 }}
            onChange={(e) => setCountry(e.target.value.toUpperCase())}
            onKeyDown={(e) => {
              if (e.key === 'Enter' && country.length === 2) {
                e.preventDefault()
                setScopes([...scopes, { scope_type: 'country', country_code: country }])
                setCountry('')
              }
            }}
            slotProps={{ htmlInput: { maxLength: 2 } }}
            helperText="Press Enter to add"
          />
        </Stack>
      </DialogContent>
      <DialogActions sx={{ p: 3, pt: 0 }}>
        <Button variant="outlined" color="inherit" onClick={onClose}>Cancel</Button>
        <Button variant="contained" color="inherit" loading={saving} onClick={save}>Save</Button>
      </DialogActions>
    </Dialog>
  )
}
