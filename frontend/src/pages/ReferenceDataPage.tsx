import Add from '@mui/icons-material/Add'
import DeleteOutlined from '@mui/icons-material/DeleteOutlined'
import Box from '@mui/material/Box'
import Button from '@mui/material/Button'
import Card from '@mui/material/Card'
import Checkbox from '@mui/material/Checkbox'
import FormControlLabel from '@mui/material/FormControlLabel'
import IconButton from '@mui/material/IconButton'
import Stack from '@mui/material/Stack'
import Table from '@mui/material/Table'
import TableBody from '@mui/material/TableBody'
import TableCell from '@mui/material/TableCell'
import TableContainer from '@mui/material/TableContainer'
import TableHead from '@mui/material/TableHead'
import TableRow from '@mui/material/TableRow'
import TextField from '@mui/material/TextField'
import Tooltip from '@mui/material/Tooltip'
import { useState, type FormEvent, type ReactNode } from 'react'
import { api } from '../api/client'
import { ConfirmDialog } from '../components/ConfirmDialog'
import { ErrorBanner } from '../components/ErrorBanner'
import { PageHeader } from '../components/PageHeader'
import { useApi } from '../hooks/useApi'
import { errorMessage } from '../utils/errors'

export interface Field {
  name: string
  label: string
  type?: 'text' | 'number' | 'checkbox' | 'json'
  required?: boolean
}

type Row = Record<string, unknown>

interface Props {
  title: string
  subtitle?: string
  endpoint: string
  paramKey: string
  fields: Field[]
  columns: { label: string; render: (row: Row) => ReactNode }[]
}

/** Generic CRUD page for departments, designations and salary structures. Only rendered for *.manage holders. */
export function ReferenceDataPage({ title, subtitle, endpoint, paramKey, fields, columns }: Props) {
  const { data, error, reload } = useApi(() => api.get<{ data: Row[] }>(endpoint), [endpoint])
  const [form, setForm] = useState<Record<string, string | boolean>>({})
  const [formError, setFormError] = useState<string | null>(null)
  const [pendingDelete, setPendingDelete] = useState<Row | null>(null)

  async function submit(e: FormEvent) {
    e.preventDefault()
    setFormError(null)
    try {
      const body = Object.fromEntries(
        fields.map((f) => [f.name, f.type === 'json' ? JSON.parse(String(form[f.name] || '{}')) : form[f.name] ?? (f.type === 'checkbox' ? false : '')]),
      )
      await api.post(endpoint, { [paramKey]: body })
      setForm({})
      reload()
    } catch (err) {
      setFormError(err instanceof SyntaxError ? 'Components must be valid JSON' : errorMessage(err))
    }
  }

  async function remove() {
    const row = pendingDelete
    setPendingDelete(null)
    try {
      await api.delete(`${endpoint}/${row?.id}`)
      reload()
    } catch (err) {
      setFormError(errorMessage(err))
    }
  }

  return (
    <>
      <PageHeader title={title} subtitle={subtitle} />
      <ErrorBanner error={error ?? formError} />
      <Card>
        <Box component="form" onSubmit={submit} sx={(t) => ({ p: 2.5, borderBottom: `1px dashed ${t.palette.divider}` })}>
          <Stack direction={{ xs: 'column', md: 'row' }} spacing={2} sx={{ alignItems: { md: 'center' } }}>
            {fields.map((f) =>
              f.type === 'checkbox' ? (
                <FormControlLabel
                  key={f.name}
                  label={f.label}
                  control={<Checkbox checked={Boolean(form[f.name])} onChange={(e) => setForm({ ...form, [f.name]: e.target.checked })} />}
                />
              ) : (
                <TextField
                  key={f.name}
                  size="small"
                  label={f.label}
                  type={f.type === 'number' ? 'number' : 'text'}
                  value={String(form[f.name] ?? '')}
                  onChange={(e) => setForm({ ...form, [f.name]: e.target.value })}
                  required={f.required}
                  sx={{ flex: f.type === 'json' ? 2 : 1 }}
                />
              ),
            )}
            <Button type="submit" variant="contained" color="inherit" startIcon={<Add />} sx={{ flexShrink: 0 }}>Add</Button>
          </Stack>
        </Box>
        <TableContainer>
          <Table>
            <TableHead>
              <TableRow>
                {columns.map((c) => <TableCell key={c.label}>{c.label}</TableCell>)}
                <TableCell />
              </TableRow>
            </TableHead>
            <TableBody>
              {data?.data.map((row) => (
                <TableRow key={String(row.id)} hover>
                  {columns.map((c) => <TableCell key={c.label}>{c.render(row)}</TableCell>)}
                  <TableCell align="right">
                    <Tooltip title="Delete">
                      <IconButton aria-label="Delete" color="error" onClick={() => setPendingDelete(row)}><DeleteOutlined /></IconButton>
                    </Tooltip>
                  </TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
        </TableContainer>
      </Card>
      <ConfirmDialog
        open={!!pendingDelete}
        title={`Delete ${String(pendingDelete?.name ?? 'record')}?`}
        content="Records still in use can't be deleted; the server will refuse."
        onClose={() => setPendingDelete(null)}
        onConfirm={remove}
      />
    </>
  )
}
